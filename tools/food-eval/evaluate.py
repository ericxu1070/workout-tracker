"""Score every model on the same test photos and write build/results/<run>.json.

build/rt/bin/python evaluate.py           TFLite 2.14 (the app's runtime): AIY and *-wo8
build/rtnew/bin/python evaluate.py dq8    LiteRT: the *-dq8 files, to check they agree

Each run records, per image, the top 5 labels with scores, so report.py can recompute
any metric without running a model again.
"""
import json
import sys
from pathlib import Path

import cv2
import numpy as np

try:
    from tflite_runtime.interpreter import Interpreter
except ImportError:
    from ai_edge_litert.interpreter import Interpreter

HERE = Path(__file__).parent
BUILD = HERE / "build"
ASSETS = HERE / "../../app/src/main/assets/food"

# name -> (file under build/models, input size). Every text-scored model is scored
# against every label list in build/text.
TEXT_MODELS = {
    "pe-t16-384": 384,
    "pe-t16-224": 224,
    "pe-s16-384": 384,
    "pe-s16-224": 224,
    "tinyclip-8m": 224,
    "pe-b16-224": 224,
}


def load_rgb(path):
    # BitmapFactory.decodeFile ignores EXIF orientation, and so does cv2 with this flag.
    bgr = cv2.imread(str(path), cv2.IMREAD_COLOR | cv2.IMREAD_IGNORE_ORIENTATION)
    return cv2.cvtColor(bgr, cv2.COLOR_BGR2RGB)


def squash(rgb, size, interp=cv2.INTER_LINEAR):
    """What Classifier.kt does: Bitmap.createScaledBitmap(bmp, 192, 192, true), no crop."""
    return cv2.resize(rgb, (size, size), interpolation=interp)


def centre_crop(rgb, size, interp=cv2.INTER_AREA):
    """Keep the photo's shape: crop the centre square, then scale it down."""
    h, w = rgb.shape[:2]
    s = min(h, w)
    y, x = (h - s) // 2, (w - s) // 2
    return cv2.resize(rgb[y:y + s, x:x + s], (size, size), interpolation=interp)


class Model:
    def __init__(self, path, threads=4):
        self.it = Interpreter(model_path=str(path), num_threads=threads)
        self.it.allocate_tensors()
        self.inp = self.it.get_input_details()[0]
        self.out = self.it.get_output_details()[0]

    def __call__(self, x):
        self.it.set_tensor(self.inp["index"], x[None].astype(self.inp["dtype"]))
        self.it.invoke()
        return self.it.get_tensor(self.out["index"])[0]


def aiy_labels():
    return (ASSETS / "labels.txt").read_text().splitlines()


def aiy_top(scores, labels, k=5):
    """Classifier.kt's ranking: skip background and /g/ ids, stable sort by uint8 score."""
    keep = [i for i, l in enumerate(labels) if l != "__background__" and not l.startswith("/")]
    order = sorted(keep, key=lambda i: -int(scores[i]))[:k]
    return [[labels[i], int(scores[i]) / 255.0] for i in order]


# Named steak dishes that are a plain grilled or broiled steak on the plate.
STEAK_DISHES = {"london broil", "churrasco", "delmonico steak", "steak diane", "steak de burgo"}


def group(label):
    """Coarse group of an AIY label: its head noun, so 'Neapolitan pizza' becomes 'pizza'."""
    l = label.lstrip('"').lower()
    if l in STEAK_DISHES:
        return "steak"
    head = l.split()[-1]
    if head.endswith("burger"):
        return "burger"
    return head[:-1] if head.endswith("s") and not head.endswith("ss") else head


def aiy_grouped(scores, labels, k=5):
    """Sum the probability of every label in a group and rank the groups."""
    sums = {}
    for i, l in enumerate(labels):
        if l != "__background__" and not l.startswith("/"):
            sums[group(l)] = sums.get(group(l), 0) + int(scores[i]) / 255.0
    return [[g, v] for g, v in sorted(sums.items(), key=lambda kv: -kv[1])[:k]]


def run(images, variant):
    results = {}
    if variant == "wo8":
        labels = aiy_labels()
        aiy = Model(ASSETS / "model.tflite")
        prep = {
            "aiy-squash": lambda im: squash(im, 192),
            "aiy-crop-linear": lambda im: centre_crop(im, 192, cv2.INTER_LINEAR),
            "aiy-crop": lambda im: centre_crop(im, 192),
            "aiy-squash-rot90": lambda im: squash(np.ascontiguousarray(np.rot90(im)), 192),
        }
        for name, fn in prep.items():
            scores = {k: aiy(fn(im)) for k, im in images.items()}
            results[name] = {k: aiy_top(s, labels) for k, s in scores.items()}
            if name in ("aiy-squash", "aiy-crop"):
                results[name + "-grouped"] = {k: aiy_grouped(s, labels) for k, s in scores.items()}
            print(name, flush=True)
    lists = {p.stem: p.read_text().splitlines() for p in (BUILD / "text").glob("*.txt")}
    for name, size in TEXT_MODELS.items():
        path = BUILD / "models" / f"{name}-{variant}.tflite"
        if not path.exists():
            print("missing", path)
            continue
        cache = BUILD / "results" / f"emb-{name}-{variant}.npy"
        if cache.exists() and len(np.load(cache)) == len(images):  # rerun after a crash: reuse
            emb = dict(zip(sorted(images), np.load(cache)))
        else:
            model = Model(path)
            emb = {k: model(centre_crop(im, size).astype(np.float32)) for k, im in images.items()}
        for list_name, labels in lists.items():
            table = np.load(BUILD / "text" / f"{name}-{list_name}.npy")
            run_name = f"{name}-{variant}@{list_name}"
            results[run_name] = {}
            for k, e in emb.items():
                sims = table @ e
                top = np.argsort(-sims, kind="stable")[:5]
                results[run_name][k] = [[labels[i], float(sims[i])] for i in top]
        np.save(cache, np.stack([emb[k] for k in sorted(emb)]))
        print(name, flush=True)
    return results


def main():
    variant = sys.argv[1] if len(sys.argv) > 1 else "wo8"
    test = json.loads((HERE / "testset.json").read_text())
    images = {it["file"]: load_rgb(BUILD / "images" / it["file"]) for it in test["images"]}
    (BUILD / "results").mkdir(exist_ok=True)
    out = BUILD / "results" / f"{variant}.json"
    out.write_text(json.dumps(run(images, variant)))
    print("wrote", out)


if __name__ == "__main__":
    main()
