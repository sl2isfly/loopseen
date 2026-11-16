"""Hashed jamo (+ syllable) n-gram features. Kotlin must reproduce this byte-for-byte.

Steps: prep (NFC, drop Cf, lowercase A-Z, squeeze whitespace, last MAX_CPS code points),
then split each precomposed Hangul syllable (U+AC00..U+D7A3) into conjoining jamo
(U+1100.. choseong, U+1161.. jungseong, U+11A8.. jongseong) by arithmetic (not NFD),
so a typo that changes one jamo (샀어 -> 삿어) still shares most n-grams.
Each n-gram is hashed with FNV-1a 32 over a tag byte + its UTF-8 bytes; the tag says
which sequence (jamo/syllable), the order n, and whether it is a tail (end-of-message) copy.
"""
import unicodedata

BUCKETS = 1 << 16
MAX_CPS = 64
FORMAT_VERSION = 2  # 1 = syllable 2/3-grams (old), 2 = jamo n-grams

JAMO_ORDERS = (2, 3)
SYL_ORDERS = (2,)
JAMO_TAIL = 8   # n-grams starting in the last JAMO_TAIL positions (incl. end marker) get a tail copy
SYL_TAIL = 4

TAG_JAMO = 0x00
TAG_SYL = 0x40
TAG_TAIL = 0x80


def fnv1a32(data: bytes) -> int:
    h = 0x811C9DC5
    for b in data:
        h ^= b
        h = (h * 0x01000193) & 0xFFFFFFFF
    return h


def _is_ws(ch: str) -> bool:
    # Mirrors Kotlin: Character.isWhitespace(cp) || cp == 0xA0.
    # (Not str.isspace: that differs on U+0085, U+2007, U+202F.)
    cp = ord(ch)
    if cp in (0x20, 0xA0) or 0x09 <= cp <= 0x0D or 0x1C <= cp <= 0x1F:
        return True
    if cp in (0x2007, 0x202F):
        return False
    return unicodedata.category(ch) in ("Zs", "Zl", "Zp")


def prep(text: str) -> str:
    t = unicodedata.normalize("NFC", text)
    out = []
    pending_space = False
    for ch in t:
        if unicodedata.category(ch) == "Cf":
            continue
        if _is_ws(ch):
            pending_space = bool(out)  # drop leading spaces
            continue
        if pending_space:
            out.append(" ")
            pending_space = False
        out.append(ch.lower() if "A" <= ch <= "Z" else ch)
    return "".join(out)[-MAX_CPS:]


def jamo(cps: list[int]) -> list[int]:
    out = []
    for c in cps:
        o = c - 0xAC00
        if 0 <= o < 11172:
            out.append(0x1100 + o // 588)
            out.append(0x1161 + (o % 588) // 28)
            if o % 28:
                out.append(0x11A7 + o % 28)
        else:
            out.append(c)
    return out


def _grams(seq, orders, tail, tag, res):
    L = len(seq)
    for n in orders:
        for i in range(L - n + 1):
            g = "".join(chr(c) for c in seq[i:i + n]).encode("utf-8")
            res.append(fnv1a32(bytes([tag | n]) + g) & (BUCKETS - 1))
            if i >= L - tail:
                res.append(fnv1a32(bytes([tag | TAG_TAIL | n]) + g) & (BUCKETS - 1))


def features(text: str, jamo_orders=JAMO_ORDERS, syl_orders=SYL_ORDERS,
             jamo_tail=JAMO_TAIL, syl_tail=SYL_TAIL) -> list[int]:
    cps = [ord(c) for c in prep(text)]
    res = []
    _grams([0x02] + jamo(cps) + [0x03], jamo_orders, jamo_tail, TAG_JAMO, res)
    _grams([0x02] + cps + [0x03], syl_orders, syl_tail, TAG_SYL, res)
    return res
