"""Builds the word-by-word data for the "Ayah translation" trainer.

Usage: python3 tool/build_wbw.py [cache_dir]

Source: github.com/HsnSaboor/quran-api-toon, wbw_translations/{ru,en}.json,
the word-by-word glosses of quranwbw.com. Each ayah there is a list of
glosses, one per word of the Uthmani text.

The glosses are matched against the Arabic already bundled in
assets/quran/s/*.json (run build_content.py first), split on spaces. Where a
gloss covers two Arabic words, or two glosses one word, the groups below say
so; the script refuses to build if any ayah is left unmatched.

Output: assets/quran/wbw/{ru,en}.json, a list of 114 surahs, each a list of
ayahs. An ayah is 0 when it has nothing to match (an ayah of only the
disjoined letters, like الٓمٓ), otherwise a list of slots in reading order:
a string is the gloss of one Arabic word, [n, gloss] the gloss of n words.
"""
import json
import os
import re
import sys
import urllib.request

RAW = "https://raw.githubusercontent.com/HsnSaboor/quran-api-toon/main/wbw_translations/{}.json"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LANGS = ("ru", "en")

# Arabic words (by index from 0) that share one gloss: {index: count}.
AR_GROUPS = {
    "ru": {
        "2:109": {5: 2}, "2:181": {2: 2}, "7:130": {6: 2}, "8:6": {3: 2},
        "13:37": {7: 2}, "34:5": {8: 2}, "34:9": {2: 2}, "35:44": {9: 2},
        "36:40": {4: 2}, "36:66": {3: 2}, "36:82": {5: 2}, "37:79": {1: 2},
        "37:109": {1: 2}, "37:114": {2: 2}, "37:120": {1: 2},
        "37:130": {1: 3}, "39:4": {3: 2}, "39:5": {6: 2, 10: 2},
        "39:11": {3: 2}, "39:16": {1: 2}, "40:35": {18: 2}, "40:44": {6: 2},
        "42:25": {7: 2}, "42:30": {8: 2}, "42:34": {5: 2}, "42:45": {7: 2},
        "44:33": {5: 2}, "55:15": {4: 2}, "55:33": {5: 2},
    },
    "en": {
        "2:181": {2: 2}, "8:6": {3: 2}, "13:37": {7: 2}, "37:130": {2: 2},
        "44:33": {5: 2},
    },
}

# Glosses (by index from 0) that together translate one Arabic word.
TR_GROUPS = {
    "ru": {"15:7": {0: 2}, "27:20": {3: 2}, "36:22": {0: 2}},
    "en": {"15:7": {0: 2}, "36:22": {0: 2}},
}

# A gloss the source leaves empty; its Arabic word joins the slot before it.
NO_GLOSS = "*"


def no_gloss(gloss):
    return gloss.strip() == NO_GLOSS or not clean(gloss)

DISJOINED = {
    "الٓمٓ", "الٓمٓصٓ", "كٓهيعٓصٓ", "طه", "طسٓمٓ", "يسٓ", "حمٓ", "عٓسٓقٓ",
    "طسٓ", "صٓ", "قٓ", "نٓ", "الٓر", "الٓمٓر",
}


def fetch(cache, lang):
    path = os.path.join(cache, f"wbw-{lang}.json")
    if not os.path.exists(path):
        with urllib.request.urlopen(RAW.format(lang)) as r:
            data = r.read()
        with open(path, "wb") as f:
            f.write(data)
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def group(items, spec, join):
    out, i = [], 0
    while i < len(items):
        n = spec.get(i, 1)
        out.append(join(items[i:i + n]))
        i += n
    return out


def clean(gloss):
    g = re.sub(r"\s+", " ", gloss).strip()
    g = re.sub(r"^[«\"„“]+", "", g)
    g = re.sub(r"[\s,.;:!?»\"“”]+$", "", g)
    g = re.sub(r"\s*[–—-]+$", "", g)
    g = re.sub(r"[\s,.;:!?»\"“”]+$", "", g)
    return g.strip()


def bare(word):
    return re.sub(r"[^ء-يٱ]", "", word)


def letters_only(words):
    letters = {bare(d) for d in DISJOINED}
    return len(words) <= 2 and all(bare(w) in letters for w in words)


def build(cache, lang, arabic):
    src = fetch(cache, lang)
    out, skipped = [], []
    for s, ayahs in enumerate(arabic, 1):
        surah = []
        for a, text in enumerate(ayahs, 1):
            key = f"{s}:{a}"
            words = text.split()
            if letters_only(words):
                surah.append(0)
                skipped.append(key)
                continue
            glosses = list(src[str(s)][str(a)][0])
            if lang == "en" and len(glosses) != len(words):
                # The English sometimes repeats a gloss for the next word.
                glosses = [g for i, g in enumerate(glosses)
                           if i == 0 or g != glosses[i - 1]]
            sizes = group([1] * len(words), AR_GROUPS[lang].get(key, {}), sum)
            glosses = group(
                glosses, TR_GROUPS[lang].get(key, {}),
                lambda gs: " ".join(
                    g for g in gs if not no_gloss(g)) or NO_GLOSS,
            )
            if len(sizes) != len(glosses):
                raise SystemExit(
                    f"{lang} {key}: {len(sizes)} Arabic slots, "
                    f"{len(glosses)} glosses")
            slots = []
            for n, g in zip(sizes, glosses):
                if no_gloss(g) and slots:
                    slots[-1][0] += n
                elif no_gloss(g):
                    slots.append([n, None])
                elif slots and slots[-1][1] is None:
                    slots[-1] = [slots[-1][0] + n, clean(g)]
                else:
                    slots.append([n, clean(g)])
            for n, g in slots:
                if not g:
                    raise SystemExit(f"{lang} {key}: empty gloss")
            surah.append([g if n == 1 else [n, g] for n, g in slots])
        out.append(surah)
    return out, skipped


def main():
    cache = sys.argv[1] if len(sys.argv) > 1 else "/tmp/myfaith-content"
    os.makedirs(cache, exist_ok=True)
    arabic = []
    for s in range(1, 115):
        path = os.path.join(ROOT, "assets", "quran", "s", f"{s:03d}.json")
        with open(path, encoding="utf-8") as f:
            arabic.append(json.load(f)["ar"])
    if sum(len(a) for a in arabic) != 6236:
        raise SystemExit("expected 6236 ayahs")
    target = os.path.join(ROOT, "assets", "quran", "wbw")
    os.makedirs(target, exist_ok=True)
    for lang in LANGS:
        data, skipped = build(cache, lang, arabic)
        with open(os.path.join(target, f"{lang}.json"), "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
        print(lang, "letters only:", " ".join(skipped))


if __name__ == "__main__":
    main()
