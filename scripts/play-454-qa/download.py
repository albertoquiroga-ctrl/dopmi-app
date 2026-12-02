"""Fetch the Play-issued external-distribution artifacts of DopMi 456 for one QA handset."""
import base64
import binascii
import copy
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request

PACKAGE = "com.mycompany.dopmi"
VERSION_CODE = "456"
VERSION_NAME = "2.3.13"
CERT = "1ff930410c43b6daaa179cbe9946c79134f36ba0f0e00a00b793ce21336faa87"
PUBLISHER = f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PACKAGE}/generatedApks/{VERSION_CODE}"
DEVICE = {"supportedAbis": ["arm64-v8a"], "supportedLocales": ["es-US"], "screenDensity": 420, "sdkVersion": 37}
HERE = Path(__file__).resolve().parent
OUTPUT = Path("qa-apk-output")


def signing_hash(value):
    normalized = value.replace(":", "").lower()
    if re.fullmatch(r"[0-9a-f]{64}", normalized):
        return normalized
    try:
        return base64.b64decode(value, validate=True).hex()
    except (ValueError, binascii.Error):
        return ""


def get_token():
    from google.auth.transport.requests import Request
    from google.oauth2.service_account import Credentials

    payload = os.environ.pop("GCLOUD_SERVICE_ACCOUNT_CREDENTIALS").strip()
    if not payload.startswith("{"):
        payload = base64.b64decode(payload, validate=True).decode("utf-8")
    key = json.loads(payload)
    if key.get("token_uri") != "https://oauth2.googleapis.com/token" or key.get("type") != "service_account":
        raise ValueError("Unexpected Play service-account configuration")
    cred = Credentials.from_service_account_info(key, scopes=["https://www.googleapis.com/auth/androidpublisher"])
    cred.refresh(Request())
    return cred.token


def play_get(token, download_id=None):
    url = PUBLISHER
    if download_id is not None:
        url += "/downloads/" + urllib.parse.quote(download_id, safe="") + ":download?alt=media"
    req = urllib.request.Request(url, method="GET")
    req.add_unredirected_header("Authorization", "Bearer " + token)
    return urllib.request.urlopen(req, timeout=90)


def external_key(kind, variant, module="", split=""):
    return kind, int(variant), module, split


def official_catalog(group):
    if group.get("generatedAssetPackSlices") or group.get("targetingInfo", {}).get("assetSliceSet"):
        raise ValueError("This QA recipient does not support separately delivered asset packs")
    entries = {}
    for label, kind in [("unprotectedGeneratedSplitApks", "split"), ("unprotectedGeneratedStandaloneApks", "standalone")]:
        for apk in group.get(label, []):
            key = external_key(kind, apk.get("variantId", 0), apk.get("moduleName", ""), apk.get("splitId", ""))
            if key in entries or not apk.get("downloadId"):
                raise ValueError("Ambiguous Google Play external-distribution metadata")
            entries[key] = apk["downloadId"]
    return entries


def selection_input(group, entries):
    variants = copy.deepcopy(group.get("targetingInfo", {}).get("variant", []))
    if not variants:
        raise ValueError("Google did not return targeting information for official bundletool selection")
    paths = {}
    index = 0
    for variant in variants:
        number = variant.get("variantNumber", 0)
        for apk_set in variant.get("apkSet", []):
            module = apk_set["moduleMetadata"]["name"]
            for item in apk_set.get("apkDescription", []):
                if "splitApkMetadata" in item:
                    metadata = item["splitApkMetadata"]
                    split = metadata.get("splitId", "")
                    key = external_key("split", number, module, split)
                elif "standaloneApkMetadata" in item:
                    key = external_key("standalone", number)
                else:
                    raise ValueError("Unsupported APK kind in the Google targeting table")
                # Only rename catalog paths. The signed APK bytes are downloaded unchanged.
                index += 1
                path = f"selection-{index}.apk"
                item["path"] = path
                paths[path] = (key, entries.get(key))
    table = {"packageName": PACKAGE, "variant": variants, "bundletool": {"version": "1.18.3"}}
    return table, paths


def matching_files(group, work):
    entries = official_catalog(group)
    if not entries:
        return []
    table, paths = selection_input(group, entries)
    table_path = work / "targeting.json"
    table_path.write_text(json.dumps(table), encoding="utf-8")
    device_path = work / "device.json"
    device_path.write_text(json.dumps(DEVICE), encoding="utf-8")
    command = ["java", "-cp", str(work / "bundletool.jar"), str(HERE / "SelectPlayApks.java"), str(table_path), str(device_path)]
    selection = subprocess.run(command, capture_output=True, text=True)
    if selection.returncode:
        # This comes from public targeting metadata. Avoid including AWS/Google download IDs in logs.
        error_type = re.search(r"(?:Exception|Error) in thread [^\n]*?([\w.$]+(?:Exception|Error))", selection.stderr)
        raise ValueError("Official bundletool selection failed" + (" (" + error_type.group(1) + ")" if error_type else ""))
    chosen = [paths[p] for p in selection.stdout.splitlines() if p]
    if not chosen or any(not download_id for _, download_id in chosen):
        return []
    if len({identifier for _, identifier in chosen}) != len(chosen):
        raise ValueError("Duplicate selected APK")
    return chosen


def android_tools():
    home = Path(os.environ.get("ANDROID_HOME") or os.environ["ANDROID_SDK_ROOT"])
    versions = [v for v in (home / "build-tools").iterdir() if re.fullmatch(r"\d+\.\d+\.\d+", v.name)]
    return max(versions, key=lambda v: tuple(map(int, v.name.split("."))))


def validate(path, tools, key):
    certs = subprocess.run([str(tools / "apksigner"), "verify", "--print-certs", str(path)], capture_output=True, text=True, check=True)
    fingerprints = re.findall(r"Signer #\d+ certificate SHA-256 digest:\s*([\da-fA-F:]+)", certs.stdout)
    if {signing_hash(p) for p in fingerprints} != {CERT}:
        raise ValueError("APK signing certificate differs from the installed official app")
    badging = subprocess.run([str(tools / "aapt"), "dump", "badging", str(path)], capture_output=True, text=True, check=True)
    package = next((line for line in badging.stdout.splitlines() if line.startswith("package: ")), "")
    tags = dict(re.findall(r"([\w]+)='([^']*)'", package))
    if tags.get("name") != PACKAGE or tags.get("versionCode") != VERSION_CODE:
        raise ValueError("Package or version code mismatch")
    kind, _, module, split = key
    if kind == "split" and module == "base" and tags.get("split", "") != split:
        raise ValueError("APK manifest split differs from Google Play's selected split")
    if tags.get("versionName") not in (VERSION_NAME, "", None):
        raise ValueError("Unexpected release name")
    label = "base" if not split else re.sub(r"[^a-zA-Z0-9._-]", "_", split)
    return label + ".apk"


def main():
    work = Path(sys.argv[1]).resolve()
    token = get_token()
    with play_get(token) as response:
        data = json.load(response)
    groups = [g for g in data.get("generatedApks", []) if signing_hash(g.get("certificateSha256Hash", "")) == CERT]
    if len(groups) > 1:
        raise ValueError("Ambiguous signing key metadata")
    jobs = matching_files(groups[0], work) if groups else []
    if not jobs:
        OUTPUT.mkdir()
        (OUTPUT / "no-variant.txt").write_text("No complete Google-issued external-distribution APK set matched the registered signer and Samsung device spec for com.mycompany.dopmi version 456.\n", encoding="utf-8")
        print("Google Play returned no matching external-distribution set for this device.")
        return
    tools = android_tools()
    accepted = {}
    for i, (key, download_id) in enumerate(jobs):
        path = work / f"play-{i}.apk"
        with play_get(token, download_id) as response, path.open("xb") as out:
            shutil.copyfileobj(response, out)
        filename = validate(path, tools, key)
        if filename in accepted:
            raise ValueError("Duplicate APK split name")
        accepted[filename] = path
    if "base.apk" not in accepted:
        raise ValueError("Expected a base or standalone APK")
    OUTPUT.mkdir()
    for filename, path in accepted.items():
        shutil.copyfile(path, OUTPUT / filename)
    print(f"Verified {len(accepted)} Google-issued APK(s) for {PACKAGE} version {VERSION_CODE}.")


if __name__ == "__main__":
    try:
        main()
    except urllib.error.HTTPError as error:
        raise SystemExit(f"Google Play returned HTTP {error.code}.") from None
    except ValueError as error:
        raise SystemExit(str(error)) from None
    except Exception as error:
        raise SystemExit("QA artifact retrieval failed (" + type(error).__name__ + ").") from None
