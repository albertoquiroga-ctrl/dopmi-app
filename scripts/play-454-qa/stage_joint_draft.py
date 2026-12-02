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
NEIGHBORS = ("production", "samsung-meta-qa")
ORIGIN = "https://androidpublisher.googleapis.com"
API = f"/androidpublisher/v3/applications/{PACKAGE}"
LIFECYCLE = "RELEASE_LIFECYCLE_STATE_"
OUTPUT = signed.OUTPUT


class QaError(ValueError):
    pass


class ChangesFlagInapplicable(QaError):
    """Play requires a draft-only commit without the separate review toggle."""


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
    except urllib.error.HTTPError as error:
        try:
            report = json.loads(error.read()).get("error", {})
        except (json.JSONDecodeError, UnicodeError):
            report = {}
        details = report.get("details", [])
        error.dopmi_reason = next((item["reason"] for item in details
                                  if re.fullmatch(r"[A-Z0-9_]{1,100}", item.get("reason", ""))), None)
        endpoint = path.split("?")[0].split("/")[-1].split(":")[-1]
        error.dopmi_endpoint = f"{method} {'edit' if endpoint.isdecimal() else endpoint}"
        error.dopmi_message = safe_error_message(report.get("message", ""))
        raise
    finally:
        if isinstance(value, Path):
            body.close()


def create_edit(token):
    entry = request("POST", API + "/edits", token, {})
    identifier = urllib.parse.quote(entry["id"], safe="")
    return entry["id"], f"{API}/edits/{identifier}"


def discard_edit(token, edit):
    try:
        request("DELETE", edit, token)
    except urllib.error.HTTPError as error:
        if error.code not in (400, 404, 409, 410):
            raise


def safe_error_message(message):
    message = re.sub(r"https?://[^\s<>]+", "[URL]", str(message))
    message = re.sub(r"\b[a-zA-Z0-9_+./~=-]{42,}\b", "[redacted]", message)
    message = re.sub(r"\b\d{12,}\b", "[id]", message)
    return " ".join(message.split())[:360]


def read_tracks(token, edit, internal=None):
    response = request("GET", edit + "/tracks", token)
    mapping = {entry["track"]: entry for entry in response.get("tracks", [])}
    candidates = {"internal", "qa"}.intersection(mapping)
    require(len(candidates) == 1, "Play did not return a single internal testing track.")
    name, = candidates
    require(not internal or internal == name, "The internal track changed identity.")
    require(set(NEIGHBORS).issubset(mapping), "Play did not return both protected tracks.")
    return {track: mapping[track] for track in (*NEIGHBORS, name)}, name


def read_independent(token, name):
    _, edit = create_edit(token)
    try:
        tracks, _ = read_tracks(token, edit, name)
        return tracks
    finally:
        discard_edit(token, edit)


def release_rows(track):
    states = {"completed": "PUBLISHED", "inProgress": "PUBLISHED", "halted": "HALTED", "draft": "DRAFT"}
    return sorted(
        (LIFECYCLE + states[row["status"]], row.get("name", ""),
         tuple(sorted(int(code) for code in row.get("versionCodes", []))))
        for row in track.get("releases", [])
    )


def release_states(tracks, internal):
    return {"qa" if name == internal else name: release_rows(track) for name, track in tracks.items()}


def has_version(rows, state, code):
    return any(phase == LIFECYCLE + state and code in codes for phase, _, codes in rows)


def draft_release(code):
    return {"name": f"{RELEASE} ({code}) QA", "status": "draft", "versionCodes": [str(code)]}


def updated_internal_track(track, code):
    require(track["track"] in {"internal", "qa"}, "API returned a different track.")
    old = track.get("releases", [])
    require(old and all(r["status"] == "completed" for r in old), "Internal track is not an unoccupied draft slot.")
    require(any("456" in r["versionCodes"] for r in old), "Previously serving 456 was not found.")
    require(all(str(code) not in r["versionCodes"] for r in old), "Candidate is already serving.")
    return {"track": track["track"], "releases": [*old, draft_release(code)]}


def track_content(track):
    def normalized(release):
        fields = dict(release)
        if fields.get("inAppUpdatePriority", 0) == 0:
            fields.pop("inAppUpdatePriority", None)
        return json.dumps(fields, sort_keys=True)

    return track["track"], sorted(normalized(release) for release in track.get("releases", []))


def check_snapshot(before, code):
    require(has_version(before["production"], "PUBLISHED", 452), "Previously serving production 452 was not found.")
    production_drafts = [row for row in before["production"] if row[0] == LIFECYCLE + "DRAFT"]
    require(not production_drafts or (len(production_drafts) == 1 and 454 in production_drafts[0][2]),
            "A different production draft was found.")
    require(has_version(before["samsung-meta-qa"], "PUBLISHED", 454), "Previously serving Samsung QA 454 was not found.")
    require(has_version(before["qa"], "PUBLISHED", 456), "Previously serving internal 456 was not found.")
    require(not any(code in versions for track in NEIGHBORS for _, _, versions in before[track]),
            "Candidate already exists on another track.")
    current = [versions for state, _, versions in before["qa"] if state == LIFECYCLE + "DRAFT"]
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


def stage(token, identifier, edit, internal, before, bundle, code, expected_hash, include_review_toggle):
    track_path = f"{edit}/tracks/{urllib.parse.quote(internal, safe='')}"
    target = updated_internal_track(before[internal], code)
    media = f"/upload{edit}/bundles?uploadType=media"
    accepted = request("POST", media, token, bundle)
    require(int(accepted["versionCode"]) == code and accepted["sha256"].lower() == expected_hash,
            "Play bundle version or SHA-256 differs.")
    readback = request("PUT", track_path, token, target)
    require(track_content(readback) == track_content(target), "Play modified the releases in the draft edit.")
    request("POST", edit + ":validate", token)
    staged, _ = read_tracks(token, edit, internal)
    require(all(track_content(staged[name]) == track_content(before[name]) for name in NEIGHBORS),
            "Existing release changed while the draft edit was prepared.")
    require(track_content(staged[internal]) == track_content(target), "Internal draft changed before commit.")
    persist("commit_pending", buildCode=code, bundleSha256=expected_hash, includeReviewToggle=include_review_toggle)
    query = "?changesInReviewBehavior=ERROR_IF_IN_REVIEW"
    if include_review_toggle:
        query += "&changesNotSentForReview=true"
    try:
        result = request("POST", edit + ":commit" + query, token)
        require(result.get("id") == identifier, "Google did not acknowledge the exact edit.")
    except (urllib.error.HTTPError, OSError, ValueError) as error:
        current = read_independent(token, internal)
        message = getattr(error, "dopmi_message", "")
        persist("commit_requires_readback", http=getattr(error, "code", None), buildCode=code,
                reason=getattr(error, "dopmi_reason", None), message=message,
                state=release_states(current, internal))
        rejected_only_toggle = re.search(r"changesNotSentForReview must not be set", message, flags=re.IGNORECASE)
        if include_review_toggle and getattr(error, "code", None) == 400 and rejected_only_toggle:
            require(all(track_content(current[name]) == track_content(before[name]) for name in before),
                    "The protected snapshot changed after the rejected edit.")
            raise ChangesFlagInapplicable("Play rejected only the changesNotSentForReview toggle.") from None
        raise QaError("No automatic retry of the Play edit or review.") from None


def read_after(token, before, internal, code):
    current = read_independent(token, internal)
    require(all(track_content(current[name]) == track_content(before[name]) for name in NEIGHBORS),
            "A neighboring track changed.")
    untouched = lambda track: {**track, "releases": [r for r in track["releases"] if r["status"] != "draft"]}
    require(track_content(untouched(current[internal])) == track_content(untouched(before[internal])),
            "An existing internal release changed.")
    state = release_states(current, internal)
    require(has_version(state["qa"], "DRAFT", code), "The draft was not visible on independent readback.")
    return state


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


def probe_apks(token, code):
    signed.PUBLISHER = ORIGIN + f"{API}/generatedApks/{code}"
    try:
        with signed.play_get(token) as source:
            data = json.load(source)
    except urllib.error.HTTPError as error:
        if error.code == 404:
            return False
        raise
    return any(signed.signing_hash(group["certificateSha256Hash"]) == signed.CERT
               for group in data.get("generatedApks", []))


def stage_with_readback(token, bundle, code, digest, include_review_toggle):
    identifier, edit = create_edit(token)
    try:
        before, internal = read_tracks(token, edit)
        states_before = release_states(before, internal)
        exists = check_snapshot(states_before, code)
        persist("checked_tracks", buildCode=code, before=states_before, actualInternalTrack=internal,
                productionDraftVisible=has_version(states_before["production"], "DRAFT", 454))
        if not exists:
            stage(token, identifier, edit, internal, before, bundle, code, digest, include_review_toggle)
    finally:
        discard_edit(token, edit)
    return read_after(token, before, internal, code)


def main():
    scratch = Path(sys.argv[1]).resolve()
    code = int(os.environ["DOPMI_QA_AAB_CODE"])
    digest = os.environ["DOPMI_QA_AAB_SHA256"].lower()
    require(code > 457 and re.fullmatch(r"[a-f0-9]{64}", digest), "Invalid artifact identity.")
    OUTPUT.mkdir(exist_ok=True)
    token = signed.get_token()
    generated = probe_apks(token, code)
    persist("checked_generated_apks", buildCode=code, knownPlaySigningKeyAvailable=generated)
    if generated:
        _, edit = create_edit(token)
        try:
            tracks, internal = read_tracks(token, edit)
        finally:
            discard_edit(token, edit)
        current = release_states(tracks, internal)
        check_snapshot(current, code)
        persist("read_only_artifact_confirmed", buildCode=code, bundleSha256=digest, tracks=current)
    else:
        bundle = scratch / "verified.aab"
        receive_artifact(bundle, digest)
        try:
            current = stage_with_readback(token, bundle, code, digest, include_review_toggle=True)
        except ChangesFlagInapplicable:
            current = stage_with_readback(token, bundle, code, digest, include_review_toggle=False)
        bundle.unlink()
        persist("draft_confirmed", buildCode=code, bundleSha256=digest, tracks=current)
    files = fetch_apks(token, scratch, code)
    persist("play_signature_verified", buildCode=code, bundleSha256=digest, tracks=current,
            certificateSha256=signed.CERT, apks=files)


if __name__ == "__main__":
    try:
        main()
    except urllib.error.HTTPError as error:
        endpoint = getattr(error, "dopmi_endpoint", "artifact read")
        reason = getattr(error, "dopmi_reason", None)
        message = getattr(error, "dopmi_message", "")
        print(f"Official service returned HTTP {error.code} at {endpoint} ({reason}). {message}", file=sys.stderr)
        raise SystemExit(1)
    except (OSError, ValueError, KeyError) as error:
        message = str(error) if isinstance(error, QaError) else error.__class__.__name__
        print(f"QA stopped: {message.splitlines()[0]}", file=sys.stderr)
        raise SystemExit(1)
