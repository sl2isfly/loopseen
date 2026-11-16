import os
import struct
import tempfile
import unittest
import zlib

import numpy as np

import train as t
from featurize import BUCKETS, features


class TrainTest(unittest.TestCase):
    def test_bin_roundtrip(self):
        rng = np.random.default_rng(0)
        W = rng.normal(size=(3, BUCKETS)).astype(np.float32)
        b = np.array([0.1, -0.2, 0.3], dtype=np.float32)
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "m.bin")
            t.write_bin(p, W, b)
            with open(p, "rb") as f:
                data = f.read()
        self.assertEqual(len(data), 786468)
        self.assertEqual(data[:4], b"TDC1")
        self.assertEqual(struct.unpack("<4I", data[4:20]), (2, 65536, 3, 64))
        self.assertEqual(struct.unpack("<I", data[-4:])[0], zlib.crc32(data[:-4]) & 0xFFFFFFFF)
        self.assertEqual(struct.unpack_from("<f", data, 20)[0], float(W[0, 0]))
        c, j = 2, BUCKETS - 1
        self.assertEqual(struct.unpack_from("<f", data, 20 + 4 * (c * BUCKETS + j))[0], float(W[2, -1]))
        self.assertEqual(struct.unpack_from("<3f", data, 20 + 4 * 3 * BUCKETS), tuple(float(x) for x in b))

    def test_bin_size_limit(self):
        self.assertLessEqual(786468, 5 * 1024 * 1024)

    def test_fit_tiny(self):
        todo = ["우유 사야 돼", "과제 내야 함", "이따 보낼게", "약 먹어야겠다", "우산 챙겨야 해",
                "택배 찾아야 돼", "서류 내야겠다", "나중에 할게", "충전기 챙겨야 함", "빨래 해야 돼"]
        done = ["우유 샀어", "과제 냈어", "보냈음", "약 먹었어", "우산 챙겼어",
                "택배 찾았어", "서류 냈으", "다 했어", "충전기 챙겼음", "빨래 했어"]
        none = ["우유 샀어?", "과제 뭐야?", "아직 안 샀어", "배고파", "ㅋㅋㅋㅋ",
                "뭐해?", "오늘 날씨 좋다", "알겠어", "밥 먹었어?", "그래 ㅇㅇ"]
        X = [features(s) for s in todo + done + none]
        y = np.array([0] * 10 + [1] * 10 + [2] * 10)
        W, b = t.fit(X, y, BUCKETS)
        P = t.predict(W, b, X)
        self.assertGreaterEqual(float((P.argmax(1) == y).mean()), 0.9)

    def test_thresholds_order(self):
        rng = np.random.default_rng(3)
        y = rng.integers(0, 3, 600)
        P = rng.dirichlet([1, 1, 1], 600)
        P[np.arange(600), y] += 1.0
        P /= P.sum(1, keepdims=True)
        th = t.pick_thresholds(P, y)
        top = max(th["ADD_TODO"], th["ADD_DONE"]) + 0.05
        self.assertTrue(th["CANCEL_NONE"] >= top - 1e-9 or th["CANCEL_NONE"] == 0.99, th)


if __name__ == "__main__":
    unittest.main()
