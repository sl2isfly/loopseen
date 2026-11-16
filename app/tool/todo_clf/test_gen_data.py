import os
import random
import unittest

import gen_data as g

HERE = os.path.dirname(os.path.abspath(__file__))


def build():
    return g.build_rows()


class GenDataTest(unittest.TestCase):
    def test_deterministic(self):
        self.assertEqual(build(), build())

    def test_class_balance_and_size(self):
        # none is the majority class, as in real chat (round 2 of data work)
        rows = build()
        self.assertTrue(15000 <= len(rows) <= 30000, len(rows))
        frac = [sum(1 for r in rows if r[2] == c) / len(rows) for c in range(3)]
        self.assertGreaterEqual(frac[2], 0.5, frac)
        self.assertGreaterEqual(frac[0], 0.15, frac)
        self.assertGreaterEqual(frac[1], 0.10, frac)

    def test_hard_negative_families(self):
        fam = g._hard_none()
        for k in ("ask", "order", "other", "regret", "wish", "soft", "react", "fact", "short",
                  "doneneg", "plan", "narr"):
            self.assertGreater(len(fam[k]), 10 if k not in ("short", "plan") else 5, k)
        base = {s: lab for _, s, lab in g.base_sentences()}
        hard = {s for v in fam.values() for s in v}
        inbase = [s for s in hard if s in base]
        self.assertGreater(len(inbase), 2000)
        # every hard negative that made it into the data is labelled none
        self.assertTrue(all(base[s] == 2 for s in inbase))

    def test_round1_still_available(self):
        old = g.ROUND
        try:
            g.ROUND = 1
            self.assertEqual(len(g.base_sentences()), 3100)
        finally:
            g.ROUND = old

    def test_split_by_base(self):
        tr, va, te = g.split(build())
        ids = [set(r[0] for r in part) for part in (tr, va, te)]
        self.assertFalse(ids[0] & ids[1])
        self.assertFalse(ids[0] & ids[2])
        self.assertFalse(ids[1] & ids[2])
        self.assertTrue(all(len(p) > 0 for p in (tr, va, te)))

    def test_score_rules_unseen(self):
        self.assertGreaterEqual(len(g.SCORE_RULES), 10)
        for _, text, _ in build():
            for _, to in g.SCORE_RULES:
                self.assertNotIn(to, text)

    def test_no_persona_access(self):
        for name in ("gen_data.py", "train.py"):
            with open(os.path.join(HERE, name), encoding="utf-8") as f:
                src = f.read()
            for bad in ("kakao" + "_todo", "dialog" + "_", "expected" + ".tsv"):
                self.assertNotIn(bad, src, name)

    def test_labels_examples(self):
        base = {s: lab for _, s, lab in g.base_sentences()}
        self.assertEqual(base["아직 안 샀어"], 2)
        self.assertEqual(base["이따 보낼게"], 0)
        self.assertEqual(base["샀어"], 1)

    def test_no_label_conflict(self):
        seen = {}
        for _, s, lab in build():
            self.assertEqual(seen.setdefault(s, lab), lab, s)

    def test_variants_change_text(self):
        rng = random.Random(1)
        vs = g.train_variants("우유 사야 돼", rng)
        self.assertTrue(vs)
        self.assertNotIn("우유 사야 돼", vs)


if __name__ == "__main__":
    unittest.main()
