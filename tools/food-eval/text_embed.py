"""Embed label lists with a model's text half; the phone would ship only the result.

build/conv/bin/python text_embed.py <name> <source>
Writes build/text/<name>-<list>.npy (float32, L2-normalised, one row per label) for
every list in label_lists(). The app would ship one of these as float16.
"""
import json
import sys
from pathlib import Path

import numpy as np
import torch

HERE = Path(__file__).parent
OUT = HERE / "build" / "text"
TEMPLATE = "a photo of {}, a type of food."


def aiy_labels():
    lines = (HERE / "../../app/src/main/assets/food/labels.txt").read_text().splitlines()
    return [l.lstrip('"') for l in lines if l != "__background__" and not l.startswith("/")]


def plain_labels():
    lines = (HERE / "labels_plain.txt").read_text().splitlines()
    return [l for l in lines if l and not l.startswith("#")]


def label_lists():
    """The lists accuracy is measured with, shortest first."""
    plain = plain_labels()
    classes = [k for k in json.loads((HERE / "keys.json").read_text()) if not k.startswith("_")]
    aiy = [l for l in aiy_labels() if l.lower() not in {p.lower() for p in plain}]
    rng = np.random.RandomState(0)
    some_aiy = [aiy[i] for i in sorted(rng.choice(len(aiy), 500, replace=False))]
    aiy_dedup = list(dict.fromkeys(aiy))
    return {
        "classes": classes,                 # only the 61 test classes: an optimistic bound
        "plain": plain,                     # 312 plain foods and everyday dishes
        "plain+500aiy": plain + some_aiy,   # plus a seeded sample of AIY's dish names
        "plain+aiy": plain + aiy_dedup,     # plus every AIY dish name
    }


def encoder(source):
    if source.startswith("hf:"):
        from transformers import CLIPModel, CLIPTokenizer

        model = CLIPModel.from_pretrained(source[3:]).eval()
        tok = CLIPTokenizer.from_pretrained(source[3:])
        # transformers 5 returns an output object whose pooler_output is the projected embedding
        return lambda texts: model.get_text_features(**tok(texts, padding=True, return_tensors="pt")).pooler_output
    import open_clip

    model = open_clip.create_model(source).eval()
    tok = open_clip.get_tokenizer(source)
    return lambda texts: model.encode_text(tok(texts))


def main():
    name, source = sys.argv[1], sys.argv[2]
    OUT.mkdir(parents=True, exist_ok=True)
    enc = encoder(source)
    for list_name, labels in label_lists().items():
        rows = []
        with torch.no_grad():
            for i in range(0, len(labels), 64):
                e = enc([TEMPLATE.format(l) for l in labels[i:i + 64]])
                rows.append(torch.nn.functional.normalize(e, dim=-1).numpy())
        np.save(OUT / f"{name}-{list_name}.npy", np.concatenate(rows).astype(np.float32))
        (OUT / f"{list_name}.txt").write_text("\n".join(labels) + "\n")
        print(name, list_name, len(labels))


if __name__ == "__main__":
    main()
