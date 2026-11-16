"""Train the hashed jamo n-gram logistic regression on synthetic data."""
import os
import struct
import time
import zlib

import numpy as np

from featurize import (BUCKETS, FORMAT_VERSION, JAMO_ORDERS, JAMO_TAIL, MAX_CPS, SYL_ORDERS,
                       SYL_TAIL, features)
from gen_data import HERE, LABELS, SCORE_RULES, SEED

BIN_OUT = os.path.join(HERE, "..", "..", "android", "app", "src", "main", "assets", "todo_clf.bin")

BATCH, EPOCHS, LR, L2 = 256, 100, 1.0, 1e-6


def _sparse(feats_list):
    """Return (idx, val, rowid, n): L2-normalised bucket counts."""
    idx, val, rid = [], [], []
    for r, f in enumerate(feats_list):
        u, c = np.unique(np.asarray(f, dtype=np.int64), return_counts=True)
        c = c.astype(np.float32)
        c /= np.sqrt((c * c).sum()) or 1.0
        idx.append(u)
        val.append(c)
        rid.append(np.full(len(u), r, dtype=np.int64))
    if not idx:
        return np.zeros(0, np.int64), np.zeros(0, np.float32), np.zeros(0, np.int64), 0
    return np.concatenate(idx), np.concatenate(val), np.concatenate(rid), len(feats_list)


def _logits(W, b, idx, val, rid, n):
    out = np.empty((n, W.shape[0]), dtype=np.float32)
    for c in range(W.shape[0]):
        out[:, c] = np.bincount(rid, weights=W[c][idx] * val, minlength=n) + b[c]
    return out


def _softmax(z):
    z = z - z.max(1, keepdims=True)
    e = np.exp(z)
    return e / e.sum(1, keepdims=True)


def fit(X, y, buckets, epochs=EPOCHS, lr=LR, l2=L2, batch=BATCH, seed=SEED):
    y = np.asarray(y)
    rows = [_sparse([f]) for f in X]  # per-row (idx, val)
    n = len(rows)
    W = np.zeros((3, buckets), dtype=np.float32)
    b = np.zeros(3, dtype=np.float32)
    rng = np.random.default_rng(seed)
    for _ in range(epochs):
        order = rng.permutation(n)
        for s in range(0, n, batch):
            sel = order[s:s + batch]
            m = len(sel)
            idx = np.concatenate([rows[i][0] for i in sel])
            val = np.concatenate([rows[i][1] for i in sel])
            rid = np.concatenate([np.full(len(rows[i][0]), k, dtype=np.int64) for k, i in enumerate(sel)])
            P = _softmax(_logits(W, b, idx, val, rid, m))
            G = P.copy()
            G[np.arange(m), y[sel]] -= 1.0
            G /= m
            for c in range(3):
                g = np.bincount(idx, weights=G[rid, c] * val, minlength=buckets).astype(np.float32)
                W[c] -= lr * (g + l2 * W[c])
            b -= lr * G.sum(0).astype(np.float32)
    return W, b


def predict(W, b, feats_list):
    idx, val, rid, n = _sparse(feats_list)
    if n == 0:
        return np.zeros((0, 3), dtype=np.float32)
    return _softmax(_logits(W, b, idx, val, rid, n))


def write_bin(path, W, b, version=FORMAT_VERSION):
    C, B = W.shape
    body = (b"TDC1" + struct.pack("<4I", version, B, C, MAX_CPS)
            + np.ascontiguousarray(W, dtype="<f4").tobytes()
            + np.ascontiguousarray(b, dtype="<f4").tobytes())
    data = body + struct.pack("<I", zlib.crc32(body) & 0xFFFFFFFF)
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    with open(path, "wb") as f:
        f.write(data)


def _smallest(P, y, cls, prec, grid):
    for t in grid:
        sel = (P.argmax(1) == cls) & (P[:, cls] >= t)
        if sel.sum() > 0 and (y[sel] == cls).mean() >= prec:
            return round(float(t), 2)
    return None


def pick_thresholds(P_val, y_val):
    P, y = np.asarray(P_val), np.asarray(y_val)
    grid = [round(0.50 + 0.01 * i, 2) for i in range(50)]
    todo = _smallest(P, y, 0, 0.97, grid) or 0.99
    done = _smallest(P, y, 1, 0.97, grid) or 0.99
    floor = max(todo, done) + 0.05
    cancel = None
    for t in grid:
        if t < floor - 1e-9 or t > 0.99:
            continue
        sel = (P.argmax(1) == 2) & (P[:, 2] >= t)
        if sel.sum() > 0 and (y[sel] == 2).mean() >= 0.995:
            cancel = t
            break
    if cancel is None:
        cancel = 0.99
    return {"ADD_TODO": todo, "ADD_DONE": done, "CANCEL_NONE": cancel}


def _load(name):
    rows = []
    with open(os.path.join(HERE, "data", name + ".tsv"), encoding="utf-8") as f:
        for line in f:
            bid, lab, text = line.rstrip("\n").split("\t", 2)
            rows.append((int(bid), text, int(lab)))
    return rows


def _prf(P, y):
    pred = P.argmax(1)
    lines = []
    for c, name in enumerate(LABELS):
        tp = int(((pred == c) & (y == c)).sum())
        p = tp / max(1, int((pred == c).sum()))
        r = tp / max(1, int((y == c).sum()))
        lines.append(f"| {name} | {p:.3f} | {r:.3f} | {int((y == c).sum())} |")
    return "\n".join(lines)


def main():
    tr, va, te = _load("train"), _load("val"), _load("test")
    Xtr, ytr = [features(s) for _, s, _ in tr], np.array([l for _, _, l in tr])
    Xva, yva = [features(s) for _, s, _ in va], np.array([l for _, _, l in va])
    Xte, yte = [features(s) for _, s, _ in te], np.array([l for _, _, l in te])
    t0 = time.time()
    W, b = fit(Xtr, ytr, BUCKETS)
    secs = time.time() - t0
    Pva, Pte = predict(W, b, Xva), predict(W, b, Xte)
    acc_va, acc_te = float((Pva.argmax(1) == yva).mean()), float((Pte.argmax(1) == yte).mean())
    th = pick_thresholds(Pva, yva)
    write_bin(BIN_OUT, W, b)

    # robustness: apply scoring-only rules (never trained on) to test sentences
    rule_rows = []
    for _, s, l in te:
        for a, to in SCORE_RULES:
            if a in s:
                rule_rows.append((s.replace(a, to), l))
                break
    if rule_rows:
        Pr = predict(W, b, [features(s) for s, _ in rule_rows])
        acc_rule = float((Pr.argmax(1) == np.array([l for _, l in rule_rows])).mean())
    else:
        acc_rule = float("nan")

    def cnt(rows, c):
        return sum(1 for r in rows if r[2] == c)
    total = len(tr) + len(va) + len(te)
    rep = f"""# 말해 놓은 일 분류 모델 학습 결과 (합성 데이터)

- 문장 수: 전체 {total} (train {len(tr)}, val {len(va)}, test {len(te)})
- 클래스별(train/val/test): {', '.join(f'{n} {cnt(tr, c)}/{cnt(va, c)}/{cnt(te, c)}' for c, n in enumerate(LABELS))}
- 정확도: val {acc_va:.4f}, test {acc_te:.4f}
- 채점 전용 규칙(SCORE_RULES, 학습에 없던 오타)을 test 문장에 적용한 정확도: {acc_rule:.4f} (n={len(rule_rows)})

## test 클래스별 정밀도/재현율
| 클래스 | 정밀도 | 재현율 | 개수 |
|---|---|---|---|
{_prf(Pte, yte)}

## val 클래스별 정밀도/재현율
| 클래스 | 정밀도 | 재현율 | 개수 |
|---|---|---|---|
{_prf(Pva, yva)}

## 고른 기준값 (val로만)
- ADD_TODO = {th['ADD_TODO']}
- ADD_DONE = {th['ADD_DONE']}
- CANCEL_NONE = {th['CANCEL_NONE']}

## 학습 설정
- 특징: featurize.py 형식 {FORMAT_VERSION}(자모 {'/'.join(map(str, JAMO_ORDERS))}-gram + 음절 {'/'.join(map(str, SYL_ORDERS))}-gram, 끝 조각 자모 {JAMO_TAIL}·음절 {SYL_TAIL}칸, 버킷 {BUCKETS}), 개수 세기 후 L2 정규화
- 미니배치 SGD, 배치 {BATCH}, 에폭 {EPOCHS}, lr {LR}, L2 {L2}, seed {SEED}
- 학습 시간 {secs:.1f}초
- 가중치 파일: todo_clf.bin ({os.path.getsize(BIN_OUT)} 바이트)
"""
    with open(os.path.join(HERE, "report.md"), "w", encoding="utf-8", newline="\n") as f:
        f.write(rep)
    print(rep)


if __name__ == "__main__":
    main()
