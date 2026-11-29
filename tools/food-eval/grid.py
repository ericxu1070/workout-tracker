"""Draw one card per chosen test photo with each model's top three under it.

build/rt/bin/python -I grid.py <run>=<caption> ... -- <file> ...
Writes build/review/card-NN.png (600 px wide) and build/review/credits.md.
"""
import json
import re
import sys
import textwrap
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, ImageOps

HERE = Path(__file__).parent
RES = HERE / "build" / "results"
OUT = HERE / "build" / "review"
FONT = "/usr/share/fonts/noto/NotoSans-Regular.ttf"
BOLD = "/usr/share/fonts/noto/NotoSans-Bold.ttf"
W, PAD = 600, 18


def runs():
    out = {}
    for f in ("wo8", "dq8", "f32"):
        if (RES / f"{f}.json").exists():
            out |= json.loads((RES / f"{f}.json").read_text())
    if (RES / "haiku.json").exists():
        out["haiku"] = json.loads((RES / "haiku.json").read_text())
    return out


def card(item, models, preds, keys, n):
    f, fb = ImageFont.truetype(FONT, 21), ImageFont.truetype(BOLD, 21)
    photo = Image.open(HERE / "build" / "images" / item["file"]).convert("RGB")
    photo = ImageOps.fit(photo, (W, 400))  # same-size cards: centre crop to 3:2
    ok = {item["class"]} | {l.lower() for l in keys[item["class"]]["plain"] + keys[item["class"]]["aiy"]}
    lines = [(f"{n}. {item['class']}", fb, "#111")]
    for run, caption in models:
        got = preds[run].get(item["file"])
        txt = ", ".join(l.lstrip('"') for l, _ in got[:3]) if got else "(not in its sample)"
        hit = got and any(l.lstrip('"').lower() in ok for l, _ in got[:3])
        for i, part in enumerate(textwrap.wrap(f"{caption}: {txt}", 50)):
            lines.append(((" " * 4 if i else "") + part, f, "#1a7f37" if hit else "#b42318"))
    h = photo.height + PAD + 30 * len(lines) + PAD
    im = Image.new("RGB", (W, h), "white")
    im.paste(photo, (0, 0))
    d = ImageDraw.Draw(im)
    y = photo.height + PAD
    for text, font, colour in lines:
        d.text((PAD, y), text, font=font, fill=colour)
        y += 30
    return im


def main():
    args = sys.argv[1:]
    cut = args.index("--")
    models = [a.split("=", 1) for a in args[:cut]]
    files = args[cut + 1:]
    preds = runs()
    keys = json.loads((HERE / "keys.json").read_text())
    test = {i["file"]: i for i in json.loads((HERE / "testset.json").read_text())["images"]}
    OUT.mkdir(parents=True, exist_ok=True)
    credits = []
    for n, f in enumerate(files, 1):
        item = test[f]
        card(item, models, preds, keys, n).save(OUT / f"card-{n:02d}.png")
        lic = f"{item['license'].upper()} {item['license_version']}".strip()
        credits.append(f"{n}. [{item['title'] or f}]({item['landing']}) by {re.sub(r'<[^>]+>', '', item['creator']).strip() or 'unknown'}, {lic}")
    (OUT / "credits.md").write_text("\n".join(credits) + "\n")
    print("\n".join(credits))


if __name__ == "__main__":
    main()
