"""Explicit, reversible profiles for the iOS adoption build. Run before signing."""
import argparse
import json
from pathlib import Path
import plistlib

PROFILES = ("off", "skan", "direct", "both")
FIREBASE = "GOOGLE_ANALYTICS_REGISTRATION_WITH_AD_NETWORK_ENABLED"
ATT = "NSUserTrackingUsageDescription"
PURPOSE = ("Con tu permiso, Dopmi comparte con Meta el identificador publicitario "
           "y señales de primer mensaje y envío de ficha para medir y mejorar "
           "anuncios de adopción. No compartimos mensajes ni fotos.")


def privacy(direct):
    # The app calls only its own service. The worker talks to Meta.
    return {
        "NSPrivacyAccessedAPITypes": [{
            "NSPrivacyAccessedAPIType": "NSPrivacyAccessedAPICategoryUserDefaults",
            "NSPrivacyAccessedAPITypeReasons": ["CA92.1"],
        }],
        "NSPrivacyCollectedDataTypes": [{
            "NSPrivacyCollectedDataType": "NSPrivacyCollectedDataType" + kind,
            "NSPrivacyCollectedDataTypeLinked": True,
            "NSPrivacyCollectedDataTypeTracking": True,
            "NSPrivacyCollectedDataTypePurposes": [
                "NSPrivacyCollectedDataTypePurposeDeveloperAdvertising",
                "NSPrivacyCollectedDataTypePurposeAnalytics",
            ],
        } for kind in ("DeviceID", "ProductInteraction")] if direct else [],
    }


def flags(profile):
    if profile not in PROFILES:
        raise ValueError("Unknown iOS measurement profile")
    return profile in ("direct", "both"), profile in ("skan", "both")


def verify(info, manifest, profile):
    direct, skan = flags(profile)
    if (info.get("DopmiSKANEnabled", False) is not skan or
            info.get(FIREBASE, True) is not (not skan) or
            info.get("DopmiMetaAdsEnabled", False) is not direct or
            info.get(ATT) != (PURPOSE if direct else None) or
            manifest != privacy(direct)):
        raise ValueError("iOS profile, usage description, SKAN writer or privacy manifest mismatch")


def configure(root, profile):
    direct, skan = flags(profile)
    config = root / "config.json"
    cfg = json.loads(config.read_text(encoding="utf-8"))
    if (direct or skan) and any(cfg.get(k) != v for k, v in {
        "DOPMI_ENVIRONMENT": "production", "DOPMI_ADOPTION_ONLY": "true",
        "ENABLE_GUARDIAN": "false", "ENABLE_GUARDIAN_TEST": "false",
        "ENABLE_META_ADS_MEASUREMENT": "false", "META_LIFECYCLE_ENABLED": "false",
    }.items()):
        raise ValueError("Requires the separate iOS adoption profile")
    runner = root / "ios/Runner"
    plist = runner / "Info.plist"
    info = plistlib.loads(plist.read_bytes())
    for key in (ATT, FIREBASE, "DopmiSKANEnabled", "DopmiMetaAdsEnabled"):
        info.pop(key, None)
    if direct:
        info.update({ATT: PURPOSE, "DopmiMetaAdsEnabled": True})
    if skan:
        info.update({FIREBASE: False, "DopmiSKANEnabled": True})
    manifest = privacy(direct)
    verify(info, manifest, profile)
    cfg.update(IOS_SKAN_MEASUREMENT=str(skan).lower(),
               IOS_META_ADS_MEASUREMENT=str(direct).lower())
    plist.write_bytes(plistlib.dumps(info, sort_keys=False))
    (runner / "PrivacyInfo.xcprivacy").write_bytes(plistlib.dumps(manifest))
    settings = root / "ios/Flutter/DopmiMeasurement.local.xcconfig"
    settings.write_text("SWIFT_ACTIVE_COMPILATION_CONDITIONS = $(inherited) DOPMI_IOS_META\n"
                        if direct else "", encoding="utf-8")
    config.write_text(json.dumps(cfg, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("profile", choices=PROFILES)
    args = parser.parse_args()
    configure(Path(__file__).resolve().parents[1] / "apps/mobile", args.profile)
    print("iOS measurement:", args.profile)
