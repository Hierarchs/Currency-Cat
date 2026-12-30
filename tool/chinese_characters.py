"""Makes assets/chinese/characters.txt from OpenCC's tables (Apache 2.0).

Usage: python3 tool/chinese_characters.py path/to/opencc-data/data
Get the tables with `npm pack opencc-data`.

Each line is a kind, then pairs of "from=to":
  s  traditional to simplified
  t  simplified to traditional, as written in Hong Kong
Phrases are only kept where going character by character gets them wrong.
"""

import sys
from pathlib import Path

data = Path(sys.argv[1])


def table(name):
    rows = (l.split("\t") for l in (data / name).read_text("utf8").splitlines()
            if l and not l.startswith("#"))
    # The first choice is the usual one.
    return {a: b.split(" ")[0] for a, b in rows}


def convert(text, pairs, longest):
    out, i = "", 0
    while i < len(text):
        for n in range(min(longest, len(text) - i), 0, -1):
            if (found := pairs.get(text[i:i + n])) is not None:
                out, i = out + found, i + n
                break
        else:
            out, i = out + text[i], i + 1
    return out


def needed(chars, phrases):
    """Adds phrases, shortest first, that the ones before get wrong."""
    kept, longest = dict(chars), 1
    for a in sorted(phrases, key=lambda a: (len(a), a)):
        if convert(a, kept, longest) != phrases[a]:
            kept[a], longest = phrases[a], max(longest, len(a))
    return {a: b for a, b in kept.items() if a != b or len(a) > 1}


hong_kong = table("HKVariants.txt")
simplified = needed(
    {**{v: table("TSCharacters.txt").get(k, k) for k, v in hong_kong.items()},
     **table("TSCharacters.txt")},
    table("TSPhrases.txt"))
# The official forms of these are for textbooks. People type the other ones.
hong_kong = {**{a: b for a, b in hong_kong.items() if a not in "說閱脫稅銳悅蛻兌敘衛搵溫戶"},
             **dict(zip("啓羣牀峯户温豔釐悽譁", "啟群床峰戶溫艷厘淒嘩"))}
# And these are the likelier choice, where there's more than one.
likely = dict(zip("签铺赞冲岩伙温户", "簽舖讚沖岩伙溫戶"))
hk = lambda s: "".join(hong_kong.get(c, c) for c in s)
traditional = needed(
    {**{a: likely.get(a, hk(b)) for a, b in table("STCharacters.txt").items()},
     **{a: b for a, b in hong_kong.items() if a not in table("STCharacters.txt")}},
    {a: hk(b) for a, b in table("STPhrases.txt").items() if len(a) <= 4})

# A table, which cantonese.txt needs to tell from a stage.
del simplified["枱"]

out = Path(__file__).parent.parent / "assets/chinese/characters.txt"
out.parent.mkdir(exist_ok=True)
with out.open("w", encoding="utf8") as f:
    for kind, pairs in (("s", simplified), ("t", traditional)):
        f.write(kind + " " + " ".join(f"{a}={b}" for a, b in sorted(pairs.items())) + "\n")
print(len(simplified), len(traditional), out.stat().st_size)
