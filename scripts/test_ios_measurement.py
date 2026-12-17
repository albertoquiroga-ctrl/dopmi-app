import json
from pathlib import Path
import plistlib
import tempfile
import unittest

from ios_measurement import configure, verify


class Profiles(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.runner = self.root / "ios/Runner"
        self.runner.mkdir(parents=True)
        (self.root / "ios/Flutter").mkdir()
        (self.runner / "Info.plist").write_bytes(plistlib.dumps({"OtherKey": "kept"}))
        (self.root / "config.json").write_text(json.dumps({
            "DOPMI_ENVIRONMENT": "production", "DOPMI_ADOPTION_ONLY": "true",
            "ENABLE_GUARDIAN": "false", "ENABLE_GUARDIAN_TEST": "false",
            "ENABLE_META_ADS_MEASUREMENT": "false", "META_LIFECYCLE_ENABLED": "false",
        }))

    def read(self):
        return (plistlib.loads((self.runner / "Info.plist").read_bytes()),
                plistlib.loads((self.runner / "PrivacyInfo.xcprivacy").read_bytes()),
                json.loads((self.root / "config.json").read_text()))

    def test_independent_channels_and_return_to_untracked_profile(self):
        for profile in ["both", "skan", "direct", "off"]:
            with self.subTest(profile=profile):
                configure(self.root, profile)
                info, manifest, cfg = self.read()
                direct = profile in ("both", "direct")
                skan = profile in ("both", "skan")
                self.assertEqual(info["OtherKey"], "kept")
                self.assertEqual("NSUserTrackingUsageDescription" in info, direct)
                self.assertNotIn("NSPrivacyTrackingDomains", manifest)
                self.assertNotIn("NSPrivacyTracking", manifest)
                self.assertEqual(len(manifest["NSPrivacyCollectedDataTypes"]), 2 if direct else 0)
                self.assertTrue(all(t["NSPrivacyCollectedDataTypeTracking"]
                                    for t in manifest["NSPrivacyCollectedDataTypes"]))
                self.assertIs(info.get("GOOGLE_ANALYTICS_REGISTRATION_WITH_AD_NETWORK_ENABLED", True), not skan)
                self.assertEqual(cfg["IOS_SKAN_MEASUREMENT"], str(skan).lower())
                self.assertEqual(cfg["IOS_META_ADS_MEASUREMENT"], str(direct).lower())
                verify(info, manifest, profile)

    def test_duplicate_writer_and_undeclared_tracking_rejected(self):
        configure(self.root, "both")
        info, manifest, _ = self.read()
        with self.assertRaises(ValueError):
            verify(info, {**manifest, "NSPrivacyTracking": True, "NSPrivacyTrackingDomains": []}, "both")
        with self.assertRaises(ValueError):
            verify({**info, "GOOGLE_ANALYTICS_REGISTRATION_WITH_AD_NETWORK_ENABLED": True}, manifest, "both")
        with self.assertRaises(ValueError):
            verify(info, manifest, "off")

    def test_no_ambient_enablement_on_unrelated_profiles(self):
        with self.assertRaises(ValueError):
            configure(self.root, "true")
        cfg = self.root / "config.json"
        original = json.loads(cfg.read_text())
        for k, v in [("DOPMI_ADOPTION_ONLY", "false"), ("ENABLE_GUARDIAN", "true"),
                     ("META_LIFECYCLE_ENABLED", "true"), ("ENABLE_META_ADS_MEASUREMENT", "true"),
                     ("DOPMI_ENVIRONMENT", "test")]:
            cfg.write_text(json.dumps({**original, k: v}))
            with self.assertRaises(ValueError):
                configure(self.root, "both")


if __name__ == "__main__":
    unittest.main()
