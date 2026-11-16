"""Writes the shared test vectors (format 2: jamo n-grams) Kotlin checks against featurize.py."""
import os
import unicodedata

from featurize import features

SENTENCES = [
    "",
    "우유 사야 돼",
    unicodedata.normalize("NFD", "우유 사야 돼"),
    "우유\u200b사야돼",
    "\ufeff샀어",
    "👨\u200d👩\u200d👧 ㅋㅋ",
    "샀어😀",
    "ABC def",
    "  이따   보낼게  ",
    "ㅇㅇ 해야겟숨",
    "가" * 100 + "끝",
    "사야됨",
    "샀슨",
    "\u00a0우유",
    "우유\t사야\n돼\r\n",
    "a\u0085b\u2007c\u202fd\u3000e",
    "\U000e0001tag\U000e0041",
    "Éa ÀB",
    "ㅋ",
    "a" * 6 + " " + "나" * 63,  # cut lands right before a space: must be kept, not re-trimmed
    # typo'd / non-standard forms (jamo features)
    "우유 삿어",
    "과제 헤야 돼",
    "이따 보낼꼐",
    "빨래 햇슴 ㅋㅋ",
    "택배 찻았으",
    "우유솨야뎀",
    "가힣꯿힤",  # first/last syllable and just outside the block
    "각 똠",  # conjoining jamo input (NFC composes to 각)
    "Hello 우유 2개 사야됨 👍🏻",
    "ok 샀슨~~ 😂😂",
]

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "android",
                   "app", "src", "test", "resources", "todo_clf", "vectors.tsv")


def main():
    path = os.path.normpath(OUT)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        for s in SENTENCES:
            f.write(s.encode("utf-8").hex() + "\t" +
                    " ".join(str(b) for b in features(s)) + "\t# " +
                    ascii(s) + "\n")
    print(path, len(SENTENCES))


if __name__ == "__main__":
    main()
