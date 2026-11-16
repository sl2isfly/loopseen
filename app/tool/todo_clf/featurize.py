"""Hashed char n-gram features. Kotlin must reproduce this byte-for-byte."""
import unicodedata

BUCKETS = 1 << 16
MAX_CPS = 64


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


def features(text: str) -> list[int]:
    cps = [0x02] + [ord(c) for c in prep(text)] + [0x03]
    n_cp = len(cps)
    res = []
    for n in (2, 3):
        for i in range(n_cp - n + 1):
            g = "".join(chr(c) for c in cps[i:i + n]).encode("utf-8")
            res.append(fnv1a32(b"\x00" + g) & 0xFFFF)
            if i >= n_cp - 4:
                res.append(fnv1a32(b"\x01" + g) & 0xFFFF)
    return res
