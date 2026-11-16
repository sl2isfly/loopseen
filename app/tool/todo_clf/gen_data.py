"""Synthetic training data for the todo/done/none classifier. No real chat text."""
import os
import random

LABELS = ("todo", "done", "none")
SEED = 7

HERE = os.path.dirname(os.path.abspath(__file__))
SCORE_OUT = os.path.join(HERE, "..", "..", "android", "app", "src", "test", "resources",
                         "todo_clf", "score_variants.tsv")

# verb key -> (base, need, past, promise, imperative)
VERBS = {
    "buy": ("사", "사야", "샀", "살게", "사와"),
    "send": ("보내", "보내야", "보냈", "보낼게", "보내"),
    "submit": ("내", "내야", "냈", "낼게", "내"),
    "pick": ("찾", "찾아야", "찾았", "찾을게", "찾아와"),
    "eat": ("먹", "먹어야", "먹었", "먹을게", "먹어"),
    "pack": ("챙기", "챙겨야", "챙겼", "챙길게", "챙겨"),
    "do": ("하", "해야", "했", "할게", "해"),
    "bring": ("가져오", "가져와야", "가져왔", "가져올게", "가져와"),
    "check": ("확인하", "확인해야", "확인했", "확인할게", "확인해"),
}
PAIRS = [
    ("우유", "buy"), ("휴지", "buy"), ("계란", "buy"), ("라면", "buy"), ("물", "buy"),
    ("빵", "buy"), ("쌀", "buy"), ("샴푸", "buy"), ("건전지", "buy"), ("선물", "buy"),
    ("서류", "send"), ("파일", "send"), ("사진", "send"), ("자료", "send"), ("링크", "send"),
    ("과제", "submit"), ("보고서", "submit"), ("신청서", "submit"), ("레포트", "submit"),
    ("서류", "submit"), ("회비", "submit"),
    ("택배", "pick"), ("세탁물", "pick"), ("안경", "pick"), ("신분증", "pick"),
    ("약", "eat"), ("비타민", "eat"), ("영양제", "eat"),
    ("우산", "pack"), ("충전기", "pack"), ("지갑", "pack"), ("노트북", "pack"),
    ("이어폰", "pack"), ("도시락", "pack"),
    ("빨래", "do"), ("설거지", "do"), ("청소", "do"), ("예약", "do"), ("공부", "do"),
    ("책", "bring"), ("교재", "bring"), ("노트", "bring"),
    ("공지", "check"), ("메일", "check"), ("일정", "check"), ("시간표", "check"),
]
TIMES = ["", "이따 ", "내일 ", "나중에 ", "오늘 ", "집 가서 ", "수업 끝나고 ", "퇴근하고 "]
PAST_PRE = ["", "", "방금 ", "아까 ", "이미 ", "다 "]

FIXED_TODO = [
    "이따 보낼게", "이따 자야겠다", "좀 이따 자야겠다", "이따 씻어야겠다", "나중에 쉬어야겠다",
    "이따 연락할게", "이따 전화할게", "이따 얘기할게", "이따 말해줄게", "내일 얘기해야겠다",
    "이따 밥 먹어야겠다", "이따 해야겠다", "나중에 할게", "내일 해야 돼", "집 가서 해야지 않겠다",
    "이따 보내야 돼", "이따 알려줄게", "이따 답장할게", "좀 있다 보낼게", "곧 보낼게",
]
FIXED_DONE = ["샀어", "보냈음", "다 했으", "했어", "보냈어", "냈어", "다 했어", "끝냈어", "먹었어",
              "찾았어", "챙겼어", "확인했어", "다 샀어", "보냈당", "했음", "샀음"]
FIXED_NONE = [
    "아직 안 샀어", "아직 안 했어", "아직 안 보냈어", "안 했어", "못 했어", "살빼야지", "운동해야지",
    "ㅋㅋㅋㅋ", "ㅇㅇ", "ㅎㅎ", "그래", "알겠어", "뭐해?", "배고파", "밥 먹었어?", "오늘 날씨 좋다",
    "어디야?", "언제 와?", "진짜?", "헐", "대박", "ㅠㅠ", "고마워", "미안해", "잘 자", "좋아",
    "그러게", "나도", "아니야", "맞아", "뭐 먹지", "심심해", "졸려", "수업 언제야?",
    "다음에 보자", "잘 지내?", "그건 좀 아닌듯", "그런가", "어제 뭐했어?", "집에 가는 중",
    "지금 가는 중이야", "도착했어", "나 지금 밥 먹는 중", "영화 봤어?", "재밌더라",
    "너 어디 갔어?", "아 맞다", "몰라", "괜찮아", "ㅇㅋ", "굿", "ㅋㅋㅋ 웃겨", "와 대박이다",
    "그 사람 누구야?", "내일 비 온대", "오늘 너무 추워", "집 가고 싶다", "배불러", "커피 마실래?",
]
CHAT_TAIL = ["", " ㅋㅋ", " ㅎㅎ", "?", "!", " ㅠㅠ"]

# Scoring-only rules (from, to). `to` must never occur in generated data.
SCORE_RULES = [
    ("야 돼", "야뎀"), ("샀어", "삿어"), ("보낼게", "보낼꼐"), ("했어", "햇슴"), ("해야", "헤야"),
    ("먹었", "먹엇"), ("냈어", "냇어"), ("찾았", "찻았"), ("할게", "할깨"), ("사야", "솨야"),
    ("보냈", "보넷"), ("챙겼", "챙겻"), ("가져", "가저"), ("야겠다", "야겟다"),
]


def _todo():
    out = []
    for n, vk in PAIRS:
        base, need, past, prom, imp = VERBS[vk]
        for t in TIMES:
            out += [f"{t}{n} {need} 돼", f"{t}{n} {need}해", f"{t}{n} {need}겠다",
                    f"{t}{n} {prom}", f"{t}{n} {need} 되는데", f"{t}{n} {need} 함",
                    f"{t}{n} {need}함", f"{t}{n} {need} 하는데 까먹겠다"]
    for vk, (base, need, past, prom, imp) in VERBS.items():
        for t in TIMES:
            out += [f"{t}{prom}", f"{t}{need}겠다", f"{t}{need} 돼"]
    return out


def _done():
    out = []
    for n, vk in PAIRS:
        base, need, past, prom, imp = VERBS[vk]
        for p in PAST_PRE:
            out += [f"{p}{n} {past}어", f"{p}{n} {past}음", f"{p}{n} {past}으",
                    f"{p}{n} {past}다", f"{p}{n} {past}어요", f"{p}{n} {past}어 ㅇㅇ"]
    for vk, (base, need, past, prom, imp) in VERBS.items():
        for p in PAST_PRE:
            out += [f"{p}{past}어", f"{p}{past}음", f"{p}{past}으", f"{p}{past}어요"]
    return out


def _none():
    out = []
    for n, vk in PAIRS:
        base, need, past, prom, imp = VERBS[vk]
        out += [
            f"{n} {past}어?", f"{n} {need} 돼?", f"{n} {need}해?", f"{n} {prom}?",
            f"{n} 어디 있어?", f"{n} 언제 {past}어?", f"{n} 뭐야?",
            f"{n} {need} 했는데", f"{n} {need}했는데 까먹었다", f"{n} {past}어야 했는데",
            f"{n} 안 {base}도 돼", f"{n} {base}지 마", f"{n} {base}는 거 취소",
            f"{n} 안 {base}기로 했어", f"{n} {imp}", f"{n} {imp} 좀", f"{n} 너가 {imp}",
            f"{n} {imp}라고", f"{n} 빨리 {imp}", f"{n} {need}지", f"{n} {need}지 ㅋㅋ",
            f"아직 {n} 안 {past}어", f"{n} 아직 안 {past}어", f"{n} 못 {past}어",
            f"{n} 안 {past}음", f"{n} 아직 안 {past}음", f"{n} {past}어야 하는데 안 했어",
            f"{n} 샀어? 안 샀어?", f"{n} 있어?", f"{n} 좋아", f"{n} 어때?",
        ]
    for vk, (base, need, past, prom, imp) in VERBS.items():
        out += [f"아직 안 {past}어", f"안 {past}어", f"못 {past}어", f"{past}어?", f"{need} 돼?",
                f"{need}지", f"{imp}", f"{imp} 좀", f"{prom}?", f"{need} 했는데"]
    for s in FIXED_NONE:
        for tail in CHAT_TAIL:
            out.append(s + tail)
    return out


def _dedupe_keep(seq):
    seen, out = set(), []
    for s in seq:
        if s not in seen:
            seen.add(s)
            out.append(s)
    return out


def base_sentences():
    """(base_id, sentence, label). Deterministic. Same text never has two labels."""
    rng = random.Random(SEED)
    must = {0: FIXED_TODO, 1: FIXED_DONE, 2: FIXED_NONE}
    target = {0: 1000, 1: 1000, 2: 1100}
    pools = {0: _todo(), 1: _done(), 2: _none()}
    chosen = {}
    for c in (0, 1, 2):
        pool = [s for s in _dedupe_keep(pools[c]) if s not in must[c]]
        rng.shuffle(pool)
        chosen[c] = _dedupe_keep(list(must[c]) + pool[:max(0, target[c] - len(must[c]))])
    count = {}
    for c in (0, 1, 2):
        for s in chosen[c]:
            count.setdefault(s, set()).add(c)
    out = []
    for c in (0, 1, 2):
        for s in chosen[c]:
            if len(count[s]) == 1:
                out.append((len(out), s, c))
    return out


# ---------- variants (training noise) ----------
_L = list("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ")
_V = list("ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ")
_T = [""] + list("ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ")
_ROWS = ["ㅂㅈㄷㄱㅅㅛㅕㅑㅐㅔ", "ㅁㄴㅇㄹㅎㅗㅓㅏㅣ", "ㅋㅌㅊㅍㅠㅜㅡ"]


def _neighbors(j):
    res = []
    for ri, row in enumerate(_ROWS):
        if j in row:
            i = row.index(j)
            for d in (-1, 1):
                if 0 <= i + d < len(row):
                    res.append(row[i + d])
            for rj in (ri - 1, ri + 1):
                if 0 <= rj < len(_ROWS) and i < len(_ROWS[rj]):
                    res.append(_ROWS[rj][i])
    return res


def _dec(ch):
    o = ord(ch) - 0xAC00
    if not 0 <= o < 11172:
        return None
    return o // 588, (o % 588) // 28, o % 28


def _com(l, v, t):
    return chr(0xAC00 + (l * 21 + v) * 28 + t)


def _hangul_idx(s):
    return [i for i, c in enumerate(s) if _dec(c)]


def _op_liaison(s, rng):
    cands = [i for i in range(len(s) - 1)
             if _dec(s[i]) and _dec(s[i + 1]) and _dec(s[i])[2] and _L[_dec(s[i + 1])[0]] == "ㅇ"
             and _T[_dec(s[i])[2]] in _L]
    if not cands:
        return s
    i = rng.choice(cands)
    l, v, t = _dec(s[i])
    l2, v2, t2 = _dec(s[i + 1])
    return s[:i] + _com(l, v, 0) + _com(_L.index(_T[t]), v2, t2) + s[i + 2:]


def _op_batchim(s, rng):
    idx = _hangul_idx(s)
    if not idx:
        return s
    i = rng.choice(idx)
    l, v, t = _dec(s[i])
    if t and rng.random() < 0.6:
        t = 0
    else:
        t = rng.choice([_T.index(x) for x in ("ㅅ", "ㅆ", "ㄴ", "ㅁ", "ㄱ")]) if not t else 0
    return s[:i] + _com(l, v, t) + s[i + 1:]


def _op_vowel(s, rng):
    swaps = {"ㅐ": "ㅔ", "ㅔ": "ㅐ"}
    idx = [i for i in _hangul_idx(s) if _V[_dec(s[i])[1]] in swaps]
    if "돼" in s and rng.random() < 0.7:
        return s.replace("돼", rng.choice(["대", "되", "됌"]), 1)
    if not idx:
        return s
    i = rng.choice(idx)
    l, v, t = _dec(s[i])
    return s[:i] + _com(l, _V.index(swaps[_V[v]]), t) + s[i + 1:]


def _op_ending(s, rng):
    if s and s[-1] in "어음으다":
        return s[:-1] + rng.choice(["슨", "당", "숨", "용", "여", "으", "어", "음"])
    if s and s[-1] in "돼함게야":
        return s + rng.choice(["용", "당", "여"])
    return s


def _op_space(s, rng):
    r = rng.random()
    if r < 0.5:
        return s.replace(" ", "")
    if r < 0.75 and " " in s:
        pos = [i for i, c in enumerate(s) if c == " "]
        i = rng.choice(pos)
        return s[:i] + s[i + 1:]
    if len(s) > 2:
        i = rng.randrange(1, len(s))
        if s[i - 1] != " " and s[i] != " ":
            return s[:i] + " " + s[i:]
    return s


def _op_tail(s, rng):
    return s + rng.choice([" ㅋㅋ", "ㅋㅋ", "ㅋㅋㅋ", " ㅎㅎ", "!!", "..", " 😂", " 🙏", "ㅠㅠ", " ㅇㅇ"])


def _op_typo(s, rng):
    idx = _hangul_idx(s)
    if not idx:
        return s
    i = rng.choice(idx)
    l, v, t = _dec(s[i])
    part = rng.choice(["l", "v", "t"] if t else ["l", "v"])
    if part == "l":
        nb = [x for x in _neighbors(_L[l]) if x in _L]
        if nb:
            l = _L.index(rng.choice(nb))
    elif part == "v":
        nb = [x for x in _neighbors(_V[v]) if x in _V]
        if nb:
            v = _V.index(rng.choice(nb))
    else:
        nb = [x for x in _neighbors(_T[t]) if x in _T]
        if nb:
            t = _T.index(rng.choice(nb))
    return s[:i] + _com(l, v, t) + s[i + 1:]


_OPS = [_op_liaison, _op_batchim, _op_vowel, _op_ending, _op_space, _op_tail, _op_typo]


def train_variants(s, rng):
    """Up to 2 noisy variants of s; never contains a SCORE_RULES `to`."""
    out = []
    for _ in range(12):
        if len(out) >= 2:
            break
        t = s
        for op in rng.sample(_OPS, rng.choice([1, 1, 2])):
            t = op(t, rng)
        if t == s or t in out or not t.strip():
            continue
        if any(to in t for _, to in SCORE_RULES):
            continue
        out.append(t)
    return out


def build_rows():
    """All rows (base_id, text, label): each base plus its variants."""
    rng = random.Random(SEED + 1)
    rows = []
    for bid, s, lab in base_sentences():
        rows.append((bid, s, lab))
        for v in train_variants(s, rng):
            rows.append((bid, v, lab))
    # drop texts that appear with conflicting labels
    labs = {}
    for _, s, lab in rows:
        labs.setdefault(s, set()).add(lab)
    return [r for r in rows if len(labs[r[1]]) == 1]


def split(rows):
    ids = sorted({r[0] for r in rows})
    random.Random(SEED).shuffle(ids)
    n = len(ids)
    a, b = int(n * 0.70), int(n * 0.85)
    sets = (set(ids[:a]), set(ids[a:b]), set(ids[b:]))
    return tuple([r for r in rows if r[0] in s] for s in sets)


def _write_tsv(path, rows):
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        for bid, s, lab in rows:
            f.write(f"{bid}\t{lab}\t{s}\n")


def main():
    rows = build_rows()
    tr, va, te = split(rows)
    os.makedirs(os.path.join(HERE, "data"), exist_ok=True)
    for name, part in (("train", tr), ("val", va), ("test", te)):
        _write_tsv(os.path.join(HERE, "data", name + ".tsv"), part)
    os.makedirs(os.path.dirname(SCORE_OUT), exist_ok=True)
    with open(SCORE_OUT, "w", encoding="utf-8", newline="\n") as f:
        for a, b in SCORE_RULES:
            f.write(f"{a.encode('utf-8').hex()}\t{b.encode('utf-8').hex()}\t# {a} -> {b}\n")
    print(len(rows), len(tr), len(va), len(te))


if __name__ == "__main__":
    main()
