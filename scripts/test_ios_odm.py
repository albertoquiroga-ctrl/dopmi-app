import unittest
from check_ios_odm import check


class TestOdm(unittest.TestCase):
    def test_requires_generation_after_linking_and_debug(self):
        signal = "I-ACS023087 User property set. Name, value: _psmvalue_gads, synthetic"
        start = ["I-ACS023009", "I-ACS023278"]
        self.assertFalse(check(start)["generated"])
        self.assertFalse(check([signal, *start])["generated"])
        self.assertFalse(check([*start, signal.replace("synthetic", "")])["generated"])
        for placeholder in ["null", "(null)", '""', "<private>", "XXXXXXXXXXXXXXXX", "redacted"]:
            masked = signal.replace("synthetic", placeholder)
            self.assertFalse(check([*start, masked])["generated"])
        result = check([*start, signal])
        self.assertTrue(result["generated"])
        self.assertNotIn("synthetic", repr(result))
        self.assertTrue(check([*start, signal, "I-ACS023279"])["disabled"])


if __name__ == "__main__":
    unittest.main()
