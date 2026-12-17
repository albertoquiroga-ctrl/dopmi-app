#!/usr/bin/env python3
"""Verify the default no-tracking build or its explicitly selected iOS profile."""

import argparse
from ios_measurement import PROFILES, flags, verify
import json
from pathlib import Path, PurePosixPath
import plistlib
from zipfile import BadZipFile, ZipFile


IOS = Path(__file__).resolve().parents[1] / "apps/mobile/ios"


def check_tracking(info, manifests):
    if "NSUserTrackingUsageDescription" in info:
        raise ValueError("Runner still declares an ATT prompt")
    for name, data in manifests:
        manifest = plistlib.loads(data)
        if (manifest.get("NSPrivacyTracking", False)
                or manifest.get("NSPrivacyTrackingDomains")
                or any(entry.get("NSPrivacyCollectedDataTypeTracking", False)
                       for entry in manifest.get("NSPrivacyCollectedDataTypes", []))):
            raise ValueError(f"Tracking is declared in {name}")


def verify_source(profile="off"):
    project = (IOS / "Runner.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
    if "MetaLifecycleBridge" in project or "MetaLifecyclePolicy" in project:
        raise ValueError("Runner still includes the native Meta lifecycle implementation")
    runner = IOS / "Runner"
    verify(plistlib.loads((runner / "Info.plist").read_bytes()),
           plistlib.loads((runner / "PrivacyInfo.xcprivacy").read_bytes()), profile)
    check_tracking({}, ((str(item.name), item.read_bytes()) for item in runner.rglob("*.xcprivacy")
                        if item != runner / "PrivacyInfo.xcprivacy"))


def verify_bundle(names, read, profile="off"):
    if any(part.lower().startswith(("fbsdk", "facebookcore", "facebooklogin"))
           for name in names for part in PurePosixPath(name).parts
           if part.endswith(".framework")):
        raise ValueError("The iOS bundle includes a Meta SDK framework")
    manifests = [name for name in names if name.endswith(".xcprivacy")]
    if not manifests:
        raise ValueError("No packaged privacy manifests found")
    if "PrivacyInfo.xcprivacy" not in manifests:
        raise ValueError("Missing app manifest")
    info = plistlib.loads(read("Info.plist"))
    verify(info, plistlib.loads(read("PrivacyInfo.xcprivacy")), profile)
    executable = info["CFBundleExecutable"]
    targets = {executable, executable + ".debug.dylib"}
    compiled = any(b"io.dopmi.app/ios_meta_ads" in read(name)
                   for name in names if name in targets)
    if compiled != flags(profile)[0]:
        raise ValueError("Native ATT channel and selected profile differ")
    check_tracking({}, ((name, read(name)) for name in manifests if name != "PrivacyInfo.xcprivacy"))
    state = "IOS_META_ATT_VERIFIED" if flags(profile)[0] else "IOS_TRACKING_OFF_VERIFIED"
    return {"state": state, "profile": profile, "privacy_manifests": len(manifests)}


def from_ipa(path, profile="off"):
    with ZipFile(path) as archive:
        roots = [name[:-len("Info.plist")] for name in archive.namelist()
                 if name.startswith("Payload/") and name.count("/") == 2
                 and name.endswith(".app/Info.plist")]
        if len(roots) != 1:
            raise ValueError("Exactly one iOS payload app required")
        prefix = roots[0]
        names = [name[len(prefix):] for name in archive.namelist()
                 if name.startswith(prefix)]
        return verify_bundle(names, lambda name: archive.read(prefix + name), profile)


def from_app(path, profile="off"):
    names = [item.relative_to(path).as_posix()
             for item in path.rglob("*") if item.is_file()]
    return verify_bundle(names, lambda name: (path / name).read_bytes(), profile)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--ipa", type=Path)
    group.add_argument("--app", type=Path)
    parser.add_argument("--profile", choices=PROFILES, default="off")
    args = parser.parse_args()
    try:
        verify_source(args.profile)
        if args.ipa:
            result = from_ipa(args.ipa, args.profile)
        elif args.app:
            result = from_app(args.app, args.profile)
        else:
            result = {"state": "IOS_RUNNER_VERIFIED", "profile": args.profile}
        print(json.dumps(result))
    except (BadZipFile, ValueError, KeyError, OSError) as error:
        parser.exit(1, f"iOS privacy check failed: {error}\n")


if __name__ == "__main__":
    main()
