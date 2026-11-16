import os
import unicodedata
import unittest

from featurize import FORMAT_VERSION, features, fnv1a32, jamo, prep


class VectorsFileTest(unittest.TestCase):
    def test_vectors_tsv_current(self):
        path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "android", "app",
                            "src", "test", "resources", "todo_clf", "vectors.tsv")
        with open(path, encoding="utf-8") as f:
            lines = [ln for ln in f.read().split("\n") if ln]
        self.assertGreaterEqual(len(lines), 20)
        for n, line in enumerate(lines, 1):
            hx, feats, _ = line.split("\t", 2)
            text = bytes.fromhex(hx).decode("utf-8")
            want = [int(x) for x in feats.split(" ")] if feats else []
            self.assertEqual(want, list(features(text)), "line %d (rerun make_vectors.py)" % n)


class FeaturizeTest(unittest.TestCase):
    def test_fnv_known(self):
        self.assertEqual(fnv1a32(b""), 0x811C9DC5)
        self.assertEqual(fnv1a32(b"a"), 0xE40C292C)

    def test_empty(self):
        self.assertEqual(len(features("")), 4)  # jamo 2-gram+tail, syllable 2-gram+tail

    def test_count_short(self):
        # jamo seq len 6 (all inside tail): 2-gram 5*2 + 3-gram 4*2; syllable seq len 4: 3*2
        self.assertEqual(len(features("우유")), 10 + 8 + 6)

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
        p = prep("샀어😀")
        self.assertEqual(len(p), 3)
        # jamo: 2 + (ㅅㅏㅆ ㅇㅓ 😀) + 3 = 8; syllable: 5
        self.assertEqual(len(jamo([ord(c) for c in p])), 6)
        self.assertEqual(len(features("샀어😀")), 7 * 2 + 6 * 2 + 4 + 3)  # syllable tail: i >= 1

    def test_jamo_arith(self):
        self.assertEqual(jamo([ord("각"), ord("하"), ord("a"), ord("ㅋ")]),
                         [0x1100, 0x1161, 0x11A8, 0x1112, 0x1161, ord("a"), ord("ㅋ")])
        self.assertEqual(jamo([0xD7A3]), [0x1112, 0x1175, 0x11C2])
        self.assertEqual(jamo([0xAC00 - 1, 0xD7A4]), [0xAC00 - 1, 0xD7A4])

    def test_typo_shares_features(self):
        # one-jamo typo must keep most n-grams (the point of jamo features)
        for a, b in (("우유 샀어", "우유 삿어"), ("과제 해야 돼", "과제 헤야 돼"), ("이따 보낼게", "이따 보낼꼐")):
            fa, fb = set(features(a)), set(features(b))
            self.assertGreater(len(fa & fb) / len(fa | fb), 0.45, (a, b))

    def test_format_version(self):
        self.assertEqual(FORMAT_VERSION, 2)

    def test_ascii_lower_only(self):
        self.assertEqual(prep("ABC Éa"), "abc Éa")


if __name__ == "__main__":
    unittest.main()
