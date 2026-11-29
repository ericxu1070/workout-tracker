"""Write the app's food assets from this evaluation's build outputs.

build/rt/bin/python -I ship.py   (after convert.py pe-t16-384, text_embed.py and evaluate.py dq8)

app/src/main/assets/food/
  model.tflite    PE-Core-T16-384 image half, int8 dynamic range (build/models/pe-t16-384-dq8.tflite)
  labels.txt      the 312 plain labels as the app shows them, one per row of text.bin
  text.bin        their text embeddings: float16 little-endian, 312 rows of 512, L2-normalised
  calories.json   the old table (so old meals' labels still resolve) plus every plain label's range

Checks before writing: float16 rounding keeps every test photo's top guess and its set of three,
and every shipped label has a calorie range.
"""
import json
import shutil
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))  # -I drops the script's folder
import calories_plain  # noqa: E402

HERE = Path(__file__).parent
BUILD = HERE / "build"
ASSETS = HERE / "../../app/src/main/assets/food"
NAME = "pe-t16-384"

# Proper nouns the first-letter rule would lower, cased as today's model cases them where it has the label.
CASE = {
    "new york strip steak": "New York strip steak", "t-bone steak": "T-bone steak",
    "caesar salad": "Caesar salad", "greek salad": "Greek salad", "greek yogurt": "Greek yogurt",
    "english muffin": "English muffin", "french toast": "French toast", "french fries": "French fries",
    "brussels sprouts": "Brussels sprouts", "korean barbecue": "Korean barbecue",
    "eggs benedict": "Eggs Benedict", "kung pao chicken": "Kung Pao chicken",
}


def display(plain):
    return CASE.get(plain) or plain[0].upper() + plain[1:]


def main():
    plain = (BUILD / "text" / "plain.txt").read_text().splitlines()  # the row order of the .npy
    table = np.load(BUILD / "text" / f"{NAME}-plain.npy").astype(np.float32)
    assert table.shape == (len(plain), 512), table.shape
    half = table.astype("<f2")

    # float16 must keep every test photo's top guess and its set of three (embeddings cached by
    # evaluate.py dq8); near-ties of about 1e-5 may swap second and third
    emb = np.load(BUILD / "results" / f"emb-{NAME}-dq8.npy")
    a, b = (np.argsort(-(emb @ t.T), axis=1, kind="stable")[:, :3] for t in (table, half.astype(np.float32)))
    assert (a[:, 0] == b[:, 0]).all() and (np.sort(a, axis=1) == np.sort(b, axis=1)).all()
    same = int((a == b).all(axis=1).sum())

    shown = [display(p) for p in plain]
    assert len(set(shown)) == len(shown)

    kcal = calories_plain.mapping()
    assert set(kcal) == set(plain), set(kcal) ^ set(plain)
    cal = json.loads((ASSETS / "calories.json").read_text())
    changed = [s for p, s in zip(plain, shown) if s in cal and cal[s] != kcal[p]]
    cal.update({s: kcal[p] for p, s in zip(plain, shown)})

    shutil.copyfile(BUILD / "models" / f"{NAME}-dq8.tflite", ASSETS / "model.tflite")
    (ASSETS / "labels.txt").write_text("\n".join(shown) + "\n")
    (ASSETS / "text.bin").write_bytes(half.tobytes())
    rows = ",\n".join(f"{json.dumps(k)}: [{lo}, {hi}]" for k, (lo, hi) in cal.items())  # the file's own layout
    (ASSETS / "calories.json").write_text("{\n" + rows + "\n}\n")
    print(f"float16 keeps the top three in order on {same}/{len(emb)} photos, as a set on all; {len(cal)} calorie keys;",
          f"{len(changed)} old keys take the new range: {', '.join(changed)}")


if __name__ == "__main__":
    main()
