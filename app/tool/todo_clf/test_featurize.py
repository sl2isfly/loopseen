import unicodedata
import unittest

from featurize import features, fnv1a32, prep


class FeaturizeTest(unittest.TestCase):
    def test_fnv_known(self):
        self.assertEqual(fnv1a32(b""), 0x811C9DC5)
        self.assertEqual(fnv1a32(b"a"), 0xE40C292C)

    def test_empty(self):
        self.assertEqual(len(features("")), 2)

    def test_count_short(self):
        self.assertEqual(len(features("우유")), 10)

    def test_nfd_same(self):
        self.assertEqual(features(unicodedata.normalize("NFD", "우유 사야 돼")),
                         features("우유 사야 돼"))

    def test_invisible_same(self):
        self.assertEqual(features("우유\u200b 사야\ufeff돼"), features("우유 사야돼"))

    def test_space_collapse(self):
        self.assertEqual(features("  우유   사야  "), features("우유 사야"))

    def test_long_truncated(self):
        s = "가" * 500 + "우유 사야 돼"
        self.assertEqual(features(s), features(s[-64:]))

    def test_emoji_codepoint(self):
        # 3 codepoints + 2 markers = 5 -> 2-gram 4 + 3-gram 3 + tails (4 + 3 -> i>=1: 3, i>=1:... )
        p = prep("샀어😀")
        self.assertEqual(len(p), 3)
        self.assertEqual(len([0x02] + [ord(c) for c in p] + [0x03]), 5)
        # L=5: 2-gram i=0..3 (4) + 3-gram i=0..2 (3) + tail i>=1: 3 + i>=1: 2
        self.assertEqual(len(features("샀어😀")), 4 + 3 + 3 + 2)

    def test_ascii_lower_only(self):
        self.assertEqual(prep("ABC Éa"), "abc Éa")


if __name__ == "__main__":
    unittest.main()
