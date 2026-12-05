"""Measure the app's food memory: guesses that put first the food the user confirmed for similar photos.

  build/rtnew/bin/python -I memory.py   (after fetch_testset.py fetch; LiteRT, for the int8 model the app ships)
  build/rtnew/bin/python -I memory.py --cached    only the photos embedded so far

Simulates a user who logs the test set's foods: for each class, a seeded shuffle confirms the first
half of its photos with the class's own label, and the rest are new photos to guess. Every rule in
the grid (similarity threshold, neighbours, how many must agree) is scored on top-1 and top-3 with
the memory off and on, and on how often it pushes out a classifier top-1 that was right. Twenty
shuffles; the numbers are their mean. Writes build/results/memory.md.

Embeddings come from the app's own model and text table (app/src/main/assets/food), preprocessed as
Classifier.kt does: upright, short side to 384, centre square.
"""
import json
import random
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageOps
from ai_edge_litert.interpreter import Interpreter

HERE = Path(__file__).parent
ASSETS = HERE.parents[1] / "app" / "src" / "main" / "assets" / "food"
BUILD = HERE / "build"
SIZE = 384


def square(path):
    im = ImageOps.exif_transpose(Image.open(path)).convert("RGB")
    s = SIZE / min(im.size)
    im = im.resize((max(SIZE, round(im.width * s)), max(SIZE, round(im.height * s))), Image.BILINEAR)
    x, y = (im.width - SIZE) // 2, (im.height - SIZE) // 2
    return np.asarray(im.crop((x, y, x + SIZE, y + SIZE)), dtype=np.float32)


def embed(images):
    """Every photo's embedding, cached in build/results/memory-emb.npz as it goes, so a stopped run resumes; foods in turn, so a run stopped early still has every food."""
    cache = BUILD / "results" / "memory-emb.npz"
    cache.parent.mkdir(parents=True, exist_ok=True)
    done = {}
    if cache.exists():
        z = np.load(cache)
        done = dict(zip(z["files"], z["emb"]))
    rank = {}
    for i in images:
        rank[i["file"]] = sum(1 for j in images[:images.index(i)] if j["class"] == i["class"])
    todo = sorted((i for i in images if i["file"] not in done), key=lambda i: rank[i["file"]])
    if todo:
        it = Interpreter(model_path=str(ASSETS / "model.tflite"), num_threads=1)
        it.allocate_tensors()
        inp, out = it.get_input_details()[0], it.get_output_details()[0]
        for n, i in enumerate(todo):
            it.set_tensor(inp["index"], square(BUILD / "images" / i["file"])[None])
            it.invoke()
            e = it.get_tensor(out["index"])[0].astype(np.float64)
            done[i["file"]] = e / np.linalg.norm(e)
            print(f"embedded {n + 1}/{len(todo)}", file=sys.stderr, flush=True)
            if (n + 1) % 20 == 0 or n + 1 == len(todo):
                np.savez(cache, files=list(done), emb=np.array(list(done.values())))
    return np.array([done[i["file"]] for i in images if i["file"] in done])


def guess(labels, sims, order, threshold, k, agree):
    """The label most of the k nearest stored photos at or above threshold share, if at least agree do."""
    votes = {}
    for i in order[:k]:
        if sims[i] >= threshold:
            votes[labels[i]] = votes.get(labels[i], 0) + 1
    if not votes:
        return None
    best = max(votes, key=votes.get)
    return best if votes[best] >= agree else None


def main():
    images = [i for i in json.loads((HERE / "testset.json").read_text())["images"] if (BUILD / "images" / i["file"]).exists()]
    if "--cached" in sys.argv:
        z = np.load(BUILD / "results" / "memory-emb.npz")
        have = set(z["files"])
        images = [i for i in images if i["file"] in have]
    keys = json.loads((HERE / "keys.json").read_text())
    labels = (ASSETS / "labels.txt").read_text().splitlines()
    lower = [l.lower() for l in labels]
    text = np.frombuffer((ASSETS / "text.bin").read_bytes(), dtype="<f2").astype(np.float64).reshape(len(labels), -1)
    emb = embed(images)
    top3 = [[lower[j] for j in np.argsort(-(text @ e))[:3]] for e in emb]

    def ok(cls):
        return {cls} | {l.lower() for l in keys[cls]["plain"]}

    def own(cls):
        """What the user confirms for the class: its first accepted label the classifier offers, else the class name typed."""
        return next((l for l in [cls] + [p.lower() for p in keys[cls]["plain"]] if l in lower), cls)

    by_class = {}
    for n, i in enumerate(images):
        by_class.setdefault(i["class"], []).append(n)

    grid = [(t, k, a) for t in (0.6, 0.65, 0.7, 0.75, 0.8, 0.85) for k in (3, 5, 7) for a in (1, 2, 3) if a <= k]
    seeds = range(20)
    tally = {g: np.zeros(5) for g in grid}
    base = np.zeros(3)
    for seed in seeds:
        rnd = random.Random(seed)
        stored, tests = [], []
        for cls, rows in by_class.items():
            rows = rows[:]
            rnd.shuffle(rows)
            half = len(rows) // 2
            stored += [(r, own(cls)) for r in rows[:half]]
            tests += [(r, cls) for r in rows[half:]]
        mem_labels = [l for _, l in stored]
        sims_all = emb[[r for r, _ in tests]] @ emb[[r for r, _ in stored]].T
        orders = np.argsort(-sims_all, axis=1)[:, :7]
        for (r, cls), sims, order in zip(tests, sims_all, orders):
            good = ok(cls)
            c = top3[r]
            base += [c[0] in good, any(x in good for x in c), 1]
            for g in grid:
                m = guess(mem_labels, sims, order, *g)
                shown = ([m] + [x for x in c if x != m])[:3] if m else c
                tally[g] += [shown[0] in good, any(x in good for x in shown), m is not None,
                             c[0] in good and shown[0] not in good, c[0] not in good and shown[0] in good]
    n = base[2]
    lines = [f"Memory on {len(images)} photos of {len(by_class)} foods: half of each food's photos confirmed, the other half guessed, "
             f"{len(seeds)} shuffles, {int(n / len(seeds))} guesses each.", "",
             f"Memory off: top-1 {base[0] / n:.1%}, top-3 {base[1] / n:.1%}.", "",
             "| threshold | neighbours | agree | top-1 | top-3 | memory leads | breaks a right top-1 | fixes a wrong top-1 |",
             "|---|---|---|---|---|---|---|---|"]
    for g in sorted(grid, key=lambda g: -(tally[g][0] - 2 * tally[g][3])):
        t = tally[g]
        lines.append(f"| {g[0]} | {g[1]} | {g[2]} | {t[0] / n:.1%} | {t[1] / n:.1%} | {t[2] / n:.1%} | {t[3] / n:.1%} | {t[4] / n:.1%} |")
    out = BUILD / "results" / "memory.md"
    out.write_text("\n".join(lines) + "\n")
    print("\n".join(lines[:30]))


if __name__ == "__main__":
    main()
