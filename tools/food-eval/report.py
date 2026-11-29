"""Turn build/results/*.json into the numbers in the PR: build/results/report.md.

python3 -I report.py      (numpy only; run with build/rt/bin/python)

A guess is right when it is one of the class's accepted labels in keys.json: "plain" for the
text-scored lists and Haiku, "aiy" for today's model ("aiy_lenient" adds named steak dishes
such as London broil). Intervals are 95% Wilson intervals.
"""
import json
import math
from pathlib import Path

import numpy as np

HERE = Path(__file__).parent
RES = HERE / "build" / "results"
FAIL = ("steak", "purple yam")


def wilson(k, n, z=1.96):
    if not n:
        return (0.0, 0.0)
    p = k / n
    d = 1 + z * z / n
    c = (p + z * z / (2 * n)) / d
    h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / d
    return (max(0.0, c - h), min(1.0, c + h))


def group(label):
    # same as evaluate.group, kept here so this script needs no cv2
    l = label.lstrip('"').lower()
    if l in {"london broil", "churrasco", "delmonico steak", "steak diane", "steak de burgo"}:
        return "steak"
    head = l.split()[-1]
    if head.endswith("burger"):
        return "burger"
    return head[:-1] if head.endswith("s") and not head.endswith("ss") else head


def accepted(keys, cls, run, lenient):
    k = keys[cls]
    aiy = [l.lstrip('"').lower() for l in k["aiy"] + (k["aiy_lenient"] if lenient else [])]
    if run.startswith("aiy") and run.endswith("grouped"):
        return {group(l) for l in aiy}
    if run.startswith("aiy"):
        return set(aiy)
    ok = {cls} | {l.lower() for l in k["plain"]}
    if run.endswith("@plain+aiy") or run.endswith("@plain+500aiy"):
        ok |= set(aiy)  # the long lists also hold AIY's dish names
    return ok


def score(run, preds, images, keys, lenient=False):
    """{subset: (top1 hits, top3 hits, n)} for one run over the photos it scored."""
    subsets = {"all": [], "broad": [], "steak": [], "ribeye": [], "purple yam": []}
    for it in images:
        p = preds.get(it["file"])
        if p is None:
            continue
        ok = accepted(keys, it["class"], run, lenient)
        got = [l.lstrip('"').lower() for l, _ in p[:3]]
        hit = (got[:1] and got[0] in ok, any(g in ok for g in got))
        subsets["all"].append(hit)
        if it["class"] in FAIL:
            subsets[it["class"]].append(hit)
            if it.get("ribeye"):
                subsets["ribeye"].append(hit)
        else:
            subsets["broad"].append(hit)
    return {s: (sum(h[0] for h in v), sum(h[1] for h in v), len(v)) for s, v in subsets.items()}


def pct(k, n):
    return f"{100 * k / n:.0f}%" if n else "-"


def ci(k, n):
    lo, hi = wilson(k, n)
    return f"{100 * k / n:.0f}% ({100 * lo:.0f}-{100 * hi:.0f}), {k}/{n}" if n else "-"


def main():
    test = json.loads((HERE / "testset.json").read_text())
    images = test["images"]
    keys = json.loads((HERE / "keys.json").read_text())
    runs = {}
    for f in ("wo8", "dq8", "f32"):
        p = RES / f"{f}.json"
        if p.exists():
            runs |= json.loads(p.read_text())
    if (RES / "haiku.json").exists():
        h = json.loads((RES / "haiku.json").read_text())
        runs["haiku-cli@plain"] = {k: v for k, v in h.items() if not k.startswith("_")}

    out = ["# food-eval report", "", f"{len(images)} photos, {len({i['class'] for i in images})} classes.", ""]
    covered = [i for i in images if keys[i["class"]]["aiy"]]
    out += [f"Today's model has an accepted label for {len({i['class'] for i in covered})} of "
            f"{len(keys) - 1} classes ({len(covered)} of {len(images)} photos); "
            "its broad accuracy below counts the rest as misses.", ""]

    rows = ["| run | top-1 all | top-3 all | top-3 broad | steak top-3 | ribeye top-3 | purple yam top-3 |",
            "|---|---|---|---|---|---|---|"]
    table = {}
    for run, preds in sorted(runs.items()):
        s = score(run, preds, images, keys)
        table[run] = s
        a, b, st, rb, y = s["all"], s["broad"], s["steak"], s["ribeye"], s["purple yam"]
        rows.append(f"| {run} | {pct(a[0], a[2])} | {pct(a[1], a[2])} | {pct(b[1], b[2])} | {ci(st[1], st[2])} "
                    f"| {pct(rb[1], rb[2])} | {ci(y[1], y[2])} |")
        if run.startswith("aiy") and not run.endswith("grouped"):
            sl = score(run, preds, images, keys, lenient=True)["steak"]
            rows.append(f"| {run} (steak dishes allowed) | | | | {ci(sl[1], sl[2])} | | |")
    out += rows + [""]

    # Fairer views: only the photos today's model has a label for, and only Haiku's 100-photo sample.
    haiku = set(runs.get("haiku-cli@plain", {}))
    for title, subset in (("Photos today's model has a label for", covered),
                          ("Haiku's 100-photo sample", [i for i in images if i["file"] in haiku])):
        out += [f"## {title} ({len(subset)} photos)", "", "| run | top-1 | top-3 |", "|---|---|---|"]
        for run in ("aiy-squash", "aiy-crop", "haiku-cli@plain") + tuple(r for r in sorted(runs) if r.endswith("-dq8@plain")):
            if run in runs:
                a = score(run, runs[run], subset, keys)["all"]
                out.append(f"| {run} | {ci(a[0], a[2])} | {ci(a[1], a[2])} |")
        out.append("")

    # quantisation: does the top-1 label change between float, weight-only int8 and dynamic int8?
    out += ["## Quantisation agreement (top-1 label, plain list)", ""]
    for name in sorted({r.split("-wo8@")[0] for r in runs if "-wo8@" in r}):
        a = runs.get(f"{name}-wo8@plain", {})
        for other in ("f32", "dq8"):
            b = runs.get(f"{name}-{other}@plain")
            if b:
                same = sum(a[k][0][0] == b[k][0][0] for k in a if k in b)
                out.append(f"- {name}: wo8 vs {other} agree on {same}/{len(a)}")
    out.append("")

    # Is ribeye steak ranked above London broil once AIY's dish names are in the list?
    out += ["## Steak photos, long list: rank of 'ribeye steak' vs 'London broil'", ""]
    steak = [i["file"] for i in images if i["class"] == "steak"]
    order = sorted(i["file"] for i in images)
    for name in sorted({r.split("-wo8@")[0] for r in runs if "-wo8@" in r}):
        emb_path = RES / f"emb-{name}-wo8.npy"
        txt = HERE / "build" / "text" / f"{name}-plain+aiy.npy"
        if not emb_path.exists() or not txt.exists():
            continue
        emb, table_t = np.load(emb_path), np.load(txt)
        labels = (HERE / "build" / "text" / "plain+aiy.txt").read_text().splitlines()
        r, lb = labels.index("ribeye steak"), labels.index("London broil")
        sims = emb[[order.index(f) for f in steak]] @ table_t.T
        wins = int((sims[:, r] > sims[:, lb]).sum())
        out.append(f"- {name}: ribeye above London broil on {wins}/{len(steak)} steak photos")
    out.append("")

    (RES / "report.md").write_text("\n".join(out) + "\n")
    (RES / "scores.json").write_text(json.dumps(table, indent=1))
    print("\n".join(out))


if __name__ == "__main__":
    # self-check: Wilson interval of 0/10 and 10/10 stays inside [0, 1]
    assert abs(wilson(0, 10)[0]) < 1e-12 and abs(wilson(10, 10)[1] - 1) < 1e-9
    main()
