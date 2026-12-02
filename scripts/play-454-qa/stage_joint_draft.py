"""Stage exactly one verified Dopmi bundle as an internal draft, then fetch Play-signed QA APKs."""
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

import download as signed

PACKAGE = "com.mycompany.dopmi"
RELEASE = "2.3.14"
APK_TRACK = "qa"
NEIGHBORS = ("production", "samsung-meta-qa")
ORIGIN = "https://androidpublisher.googleapis.com"
API = f"/androidpublisher/v3/applications/{PACKAGE}"
LIFECYCLE = "RELEASE_LIFECYCLE_STATE_"
REVIEW_STATES = {LIFECYCLE + label for label in ("IN_REVIEW", "NOT_SENT_FOR_REVIEW", "APPROVED_NOT_PUBLISHED", "NOT_APPROVED")}
OUTPUT = signed.OUTPUT


class QaError(ValueError):
    pass


def require(is_valid, problem):
    if not is_valid:
        raise QaError(problem)


def sha256(file):
    digest = hashlib.sha256()
    with file.open("rb") as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def request(method, path, token, value=None):
    headers = {}
    body = None
    if isinstance(value, Path):
        headers = {"Content-Type": "application/octet-stream", "Content-Length": str(value.stat().st_size)}
        body = value.open("rb")
    elif value is not None:
        headers = {"Content-Type": "application/json"}
        body = json.dumps(value).encode("utf-8")
    try:
        message = urllib.request.Request(ORIGIN + path, headers=headers, data=body, method=method)
        message.add_unredirected_header("Authorization", "Bearer " + token)
        with urllib.request.urlopen(message, timeout=150 if isinstance(value, Path) else 45) as response:
            data = response.read()
        return json.loads(data) if data else None
    finally:
        if isinstance(value, Path):
            body.close()


def read_track(token, track):
    path = f"{API}/tracks/{urllib.parse.quote(track, safe='')}/releases"
    rows = request("GET", path, token).get("releases", [])
    return sorted(
        (
            row["releaseLifecycleState"],
            row.get("releaseName", ""),
            tuple(sorted(int(a["versionCode"]) for a in row.get("activeArtifacts", []))),
        )
        for row in rows
    )


def has_version(rows, state, code):
    return any(phase == LIFECYCLE + state and code in codes for phase, _, codes in rows)


def draft_release(code):
    return {"name": f"{RELEASE} ({code}) QA", "status": "draft", "versionCodes": [str(code)]}


def updated_internal_track(track, code):
    require(track["track"] == APK_TRACK, "API returned a different track.")
    old = track.get("releases", [])
    require(old and all(r["status"] == "completed" for r in old), "Internal track is not an unoccupied draft slot.")
    require(any("456" in r["versionCodes"] for r in old), "Previously serving 456 was not found.")
    require(all(str(code) not in r["versionCodes"] for r in old), "Candidate is already serving.")
    return {"track": APK_TRACK, "releases": [*old, draft_release(code)]}


def track_content(track):
    return track["track"], sorted(json.dumps(release, sort_keys=True) for release in track["releases"])


def check_snapshot(before, code):
    require(not any(phase in REVIEW_STATES for rows in before.values() for phase, _, _ in rows),
            "Pending review changes exist on a protected track.")
    require(has_version(before["production"], "PUBLISHED", 452), "Previously serving production 452 was not found.")
    production_drafts = [row for row in before["production"] if row[0] == LIFECYCLE + "DRAFT"]
    require(len(production_drafts) == 1 and 454 in production_drafts[0][2], "Production draft with 454 was not found as expected.")
    require(has_version(before["samsung-meta-qa"], "PUBLISHED", 454), "Previously serving Samsung QA 454 was not found.")
    require(has_version(before[APK_TRACK], "PUBLISHED", 456), "Previously serving internal 456 was not found.")
    require(not any(code in versions for track in NEIGHBORS for _, _, versions in before[track]),
            "Candidate already exists on another track.")
    current = [versions for state, _, versions in before[APK_TRACK] if state == LIFECYCLE + "DRAFT"]
    require(not current or current == [(code,)], "Another internal draft already exists.")
    return current == [(code,)]


class ArtifactRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, message, headers, newurl):
        url = urllib.parse.urlsplit(newurl)
        allow = url.hostname in {"api.codemagic.io", "storage.googleapis.com"} or str(url.hostname).endswith(".storage.googleapis.com")
        require(url.scheme == "https" and allow and not url.username, "Unexpected artifact redirect host.")
        return urllib.request.Request(newurl)


def receive_artifact(destination, expected_hash):
    url = os.environ.pop("DOPMI_QA_AAB_TEMP_URL")
    parts = urllib.parse.urlsplit(url)
    require(parts.scheme == "https" and parts.hostname == "api.codemagic.io" and parts.path.startswith("/artifacts/"),
            "Unexpected Codemagic artifact URL.")
    with urllib.request.build_opener(ArtifactRedirect).open(url, timeout=75) as received, destination.open("wb") as stream:
        shutil.copyfileobj(received, stream)
    require(sha256(destination) == expected_hash, "AAB SHA-256 differs from the verified source.")


def persist(phase, **fields):
    record = {"phase": phase, "package": PACKAGE, "version": RELEASE, **fields}
    (OUTPUT / "receipt.json").write_text(json.dumps(record, indent=2), encoding="utf-8")
    print(json.dumps(record, sort_keys=True), flush=True)


def stage(token, before, bundle, code, expected_hash):
    fresh = request("POST", API + "/edits", token, {})
    edit_id = urllib.parse.quote(fresh["id"], safe="")
    edit = f"{API}/edits/{edit_id}"
    internal = f"{edit}/tracks/{APK_TRACK}"
    track = request("GET", internal, token)
    target = updated_internal_track(track, code)
    media = f"/upload{edit}/bundles?uploadType=media"
    accepted = request("POST", media, token, bundle)
    require(int(accepted["versionCode"]) == code and accepted["sha256"].lower() == expected_hash,
            "Play bundle version or SHA-256 differs.")
    readback = request("PUT", internal, token, target)
    require(track_content(readback) == track_content(target), "Play modified the releases in the draft edit.")
    request("POST", edit + ":validate", token)
    require(all(read_track(token, name) == snapshot for name, snapshot in before.items()),
            "Existing release changed while the draft edit was prepared.")
    persist("commit_pending", buildCode=code, bundleSha256=expected_hash)
    query = "?changesInReviewBehavior=ERROR_IF_IN_REVIEW&changesNotSentForReview=true"
    try:
        result = request("POST", edit + ":commit" + query, token)
        require(result.get("id") == fresh["id"], "Google did not acknowledge the exact edit.")
    except (urllib.error.HTTPError, OSError, ValueError) as error:
        public_state = {name: read_track(token, name) for name in before}
        persist("commit_requires_readback", http=getattr(error, "code", None), buildCode=code, state=public_state)
        raise QaError("No automatic retry of the Play edit or review.") from None


def read_after(token, before, code):
    for _ in range(12):
        current = {name: read_track(token, name) for name in before}
        require(all(current[name] == before[name] for name in NEIGHBORS), "A neighboring track changed.")
        phase = LIFECYCLE + "DRAFT"
        previous_active = [row for row in before[APK_TRACK] if row[0] != phase]
        require([row for row in current[APK_TRACK] if row[0] != phase] == previous_active,
                "An existing internal release changed.")
        if has_version(current[APK_TRACK], "DRAFT", code):
            return current
        time.sleep(5)
    raise QaError("The draft was not visible on readback.")


def fetch_apks(token, scratch, code):
    signed.VERSION_CODE = str(code)
    signed.VERSION_NAME = RELEASE
    signed.PUBLISHER = ORIGIN + f"{API}/generatedApks/{code}"
    android_tools = signed.android_tools()
    for _ in range(24):
        try:
            with signed.play_get(token) as source:
                data = json.load(source)
        except urllib.error.HTTPError as error:
            if error.code != 404:
                raise
            data = {}
        groups = [g for g in data.get("generatedApks", []) if signed.signing_hash(g["certificateSha256Hash"]) == signed.CERT]
        require(len(groups) <= 1, "Play returned ambiguous signing keys.")
        if groups:
            group = groups[0]
            selection = signed.matching_files(group, scratch)
            if not selection:
                universal = group.get("generatedUniversalApk", {}).get("downloadId")
                if universal:
                    selection = [(("universal", 0, "", ""), universal)]
            if selection:
                results = []
                for index, (key, download_id) in enumerate(selection):
                    temporary = scratch / f"play-{index}.apk"
                    with signed.play_get(token, download_id) as response, temporary.open("wb") as destination:
                        shutil.copyfileobj(response, destination)
                    final_name = signed.validate(temporary, android_tools, key)
                    output = OUTPUT / ("universal.apk" if key[0] == "universal" else final_name)
                    require(not output.exists(), "Duplicate APK split.")
                    temporary.replace(output)
                    results.append({"name": output.name, "sha256": sha256(output), "bytes": output.stat().st_size})
                return results
        time.sleep(10)
    raise QaError("Play-signed APKs are not ready for this draft or device.")


def main():
    scratch = Path(sys.argv[1]).resolve()
    code = int(os.environ["DOPMI_QA_AAB_CODE"])
    digest = os.environ["DOPMI_QA_AAB_SHA256"].lower()
    require(code > 457 and re.fullmatch(r"[a-f0-9]{64}", digest), "Invalid artifact identity.")
    OUTPUT.mkdir(exist_ok=True)
    token = signed.get_token()
    before = {name: read_track(token, name) for name in (*NEIGHBORS, APK_TRACK)}
    exists = check_snapshot(before, code)
    persist("checked_tracks", buildCode=code, before=before)
    if not exists:
        bundle = scratch / "verified.aab"
        receive_artifact(bundle, digest)
        stage(token, before, bundle, code, digest)
        bundle.unlink()
    current = read_after(token, before, code)
    persist("draft_confirmed", buildCode=code, bundleSha256=digest, tracks=current)
    files = fetch_apks(token, scratch, code)
    persist("play_signature_verified", buildCode=code, bundleSha256=digest, tracks=current,
            certificateSha256=signed.CERT, apks=files)


if __name__ == "__main__":
    try:
        main()
    except urllib.error.HTTPError as error:
        print(f"Official service returned HTTP {error.code}. No automatic write retry.", file=sys.stderr)
        raise SystemExit(1)
    except (OSError, ValueError, KeyError) as error:
        message = str(error) if isinstance(error, QaError) else error.__class__.__name__
        print(f"QA stopped: {message.splitlines()[0]}", file=sys.stderr)
        raise SystemExit(1)
