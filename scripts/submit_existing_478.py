"""Submit Apple's already processed build 478, preserving other store work."""
import json
import re
import subprocess
from datetime import datetime, timezone
from pathlib import Path

APP = "6468691532"
BUNDLE = "com.mycompany.dopmi"
TARGET = "2.3.21"
PRIOR = "2.3.14"
NOTE = "Las rescatistas pueden abrir Tienda desde el aviso de primera aprobación. Agregamos cuatro presentaciones de croquetas y mejoramos el acceso y las opciones de privacidad."
LIVE = {"READY_FOR_DISTRIBUTION", "READY_FOR_SALE"}
SUBMITTED = LIVE | {"WAITING_FOR_REVIEW", "IN_REVIEW", "ACCEPTED", "PENDING_APPLE_RELEASE", "PROCESSING_FOR_DISTRIBUTION"}
RECEIPT = Path("asc-review-478.json")
evidence = {"app": APP, "bundle": BUNDLE, "buildNumber": "478", "marketing": TARGET}


def record(**fields):
    evidence.update(fields)
    evidence["checkedUtc"] = datetime.now(timezone.utc).isoformat()
    RECEIPT.write_text(json.dumps(evidence, indent=2, ensure_ascii=False), encoding="utf-8")


def cli(*args, json_output=True):
    cmd = ["app-store-connect", *args, "--log-stream", "stderr", "--no-color", "--disable-jwt-cache", "--api-server-error-retries", "1"]
    if json_output:
        cmd.append("--json")
    result = subprocess.run(cmd, capture_output=True, encoding="utf-8", timeout=180)
    if result.returncode:
        # Never retain raw tool logs or resource bodies, which can contain private metadata.
        messages = [line[:550] for line in result.stderr.splitlines() if re.search(r"failed|error|forbidden|invalid|required|missing|not found|unauthorized|cannot|must|argument|not allowed|not permitted|already|not acceptable|permission", line, re.I)]
        messages = [line for line in messages if not re.search(r"BEGIN |Bearer |eyJ|authorization:|@|private.key=", line, re.I)]
        raise RuntimeError(f"{args[0]} {args[1]} exited {result.returncode}: " + " ".join(messages[-7:]))
    if json_output:
        return json.loads(result.stdout)
    return result.stdout + result.stderr


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def state(version):
    attrs = version["attributes"]
    return attrs.get("appVersionState") or attrs["appStoreState"]


def build(version, number):
    builds = cli("apps", "builds", APP, "--platform", "IOS", "--pre-release-version", version, "--build-version-number", number,
                 "--processing-state", "VALID", "--not-expired")
    require(len(builds) == 1 and builds[0]["attributes"]["version"] == number, f"Could not identify unique valid build {number}")
    return builds[0]["id"]


def reviews():
    rows = cli("apps", "list-review-submissions", APP, "--platform", "IOS")
    return [{"id": r["id"], "state": r["attributes"]["state"], "submittedDate": r["attributes"].get("submittedDate")} for r in rows if r["attributes"]["state"] != "COMPLETE"]


def version_for(build_id):
    return cli("builds", "app-store-version", build_id)


def confirm_target(build_id, response=""):
    version = version_for(build_id)
    require(version["attributes"]["versionString"] == TARGET, "Unexpected associated version")
    require(version["attributes"]["releaseType"] == "AFTER_APPROVAL", "Unexpected release setting")
    active = reviews()
    match = re.search(r"reviewsubmissions/details/([a-f0-9-]{36})", response, re.I)
    submission_id = match.group(1) if match else None
    for item in active:
        if item["id"] == submission_id:
            break
        members = cli("review-submissions", "items", item["id"])
        for member in members:
            related = ((member.get("relationships") or {}).get("appStoreVersion") or {}).get("data") or {}
            if related.get("id") == version["id"]:
                submission_id = item["id"]
    locales = cli("app-store-versions", "localizations", version["id"])
    match_notes = any(r["attributes"].get("whatsNew") == NOTE for r in locales)
    record(versionId=version["id"], storeState=state(version), releaseType=version["attributes"]["releaseType"],
           submissionId=submission_id, activeReviews=active, releaseNotesVerified=match_notes)
    require(state(version) in SUBMITTED and match_notes, "Review or release-note readback requires inspection")


def main():
    target_id = build(TARGET, "478")
    baseline_id = build(PRIOR, "459")
    app = cli("builds", "app", target_id)
    require(app["id"] == APP and app["attributes"]["bundleId"] == BUNDLE, "Unexpected app identity")
    previous = version_for(baseline_id)
    require(previous["attributes"]["versionString"] == PRIOR and state(previous) in LIVE, "Build 459 is not in distribution")
    versions = cli("apps", "app-store-versions", APP, "--platform", "IOS")
    active = reviews()
    selected = [v for v in versions if v["attributes"]["versionString"] == TARGET]
    record(buildId=target_id, previousVersionId=previous["id"], previousState=state(previous), activeReviews=active,
           versions=[{"id": v["id"], "marketing": v["attributes"]["versionString"], "state": state(v)} for v in versions[:6]])
    if selected and state(selected[0]) in SUBMITTED:
        confirm_target(target_id)
        return
    require(not active, "Existing active App Review submission requires inspection")
    require(not selected, "Existing draft for target requires inspection of its build and review items")
    protected_states = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "INVALID_BINARY", "METADATA_REJECTED", "REJECTED", "WAITING_FOR_REVIEW", "IN_REVIEW", "READY_FOR_REVIEW"}
    require(not any(state(v) in protected_states or tuple(map(int, v["attributes"]["versionString"].split("."))) > (2, 3, 21) for v in versions),
            "An editable or later store version needs inspection")
    localizations = cli("app-store-versions", "localizations", previous["id"])
    locales = [row["attributes"]["locale"] for row in localizations]
    require(len(locales) == 1 and locales[0].startswith("es"), "Release notes require review of the prior locales")
    record(notesLocale=locales[0], submissionAttemptUtc=datetime.now(timezone.utc).isoformat())
    response = cli("builds", "submit-to-app-store", target_id, "--platform", "IOS", "--version-string", TARGET,
                   "--release-type", "AFTER_APPROVAL", "--locale", locales[0], "--whats-new", NOTE, json_output=False)
    confirm_target(target_id, response)


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        record(error=str(error))
        print(json.dumps(evidence, ensure_ascii=False), flush=True)
        raise SystemExit(1)
    print(json.dumps(evidence, ensure_ascii=False), flush=True)
