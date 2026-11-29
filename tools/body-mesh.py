"""Builds the form viewer's full-body mesh, app/src/test/resources/dev/gzclp/tracker/form/body.bin.

The source is MakeHuman's hm08 base mesh and default rig, both CC0 1.0 (see NOTICE), fetched at a pinned commit. The
script keeps the body (no eyes, teeth or helpers), folds the rig's 163 bones into the figure's 19 (`Bone` in Rig.kt),
bakes a closed-fist variant of each hand with the rig's own finger bones, subdivides the mesh once, cuts its head away
at the neck, decimates the rest (keeping a subset of the subdivided vertices, so weights and fist positions carry over
exactly), closes the neck with a plain head that has no face (HEAD below: a ball, an egg, or the ball under a cap of
hair), and writes each of the 19 bones' frame in the mesh's space. FigureBake (a unit test) fits each body onto the
Poser's skeleton and writes the app's figure-<body>.bin from it: rebake after running this (BAKE=1 ./gradlew
testDebugUnitTest --tests 'dev.gzclp.tracker.form.FigureBake').

Each body in BODIES is the same mesh (same vertices, triangles and weights) morphed by MakeHuman's own CC0 targets, so every
body bends the same way: body.bin holds the man, shapes.bin the others' positions, frames and fists, and the app's hair.bin
each body's hair when the head wears any.

Run: [HEAD=ball|egg|capped] uv run --python 3.12 --with numpy --with scipy --with pymeshlab python tools/body-mesh.py [faces]
(13314 triangles below the neck unless given, the count the shipped bodies have there.)
"""
import functools
import json
import os
import pathlib
import struct
import sys
import urllib.request

import numpy as np
import pymeshlab
import scipy.sparse
from scipy.spatial import cKDTree

SHA = "a8bc2d54ff0ac92e78ff71431b1023eda42bf482"
URL = f"https://raw.githubusercontent.com/makehumancommunity/makehuman/{SHA}/makehuman/data/"
FILES = {"base.obj": "3dobjs/base.obj", "default.mhskel": "rigs/default.mhskel", "default_weights.mhw": "rigs/default_weights.mhw"}
ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "app/src/test/resources/dev/gzclp/tracker/form/body.bin"
CACHE = pathlib.Path.home() / ".cache/plateline-body" / SHA

# MakeHuman's figure is 1.67 m in decimetres; this makes it the 1.75 m of Build.
SCALE = 0.1 * 1.05

BONES = ["PELVIS", "WAIST", "CHEST", "NECK", "HEAD", "ARM_L", "FOREARM_L", "HAND_L", "ARM_R", "FOREARM_R", "HAND_R",
         "THIGH_L", "SHIN_L", "FOOT_L", "TOES_L", "THIGH_R", "SHIN_R", "FOOT_R", "TOES_R"]
B = {b: i for i, b in enumerate(BONES)}

# Build's spine, in metres: the waist and chest joints sit this far up from the hips, of the hips-to-neck length.
WAIST_AT, CHEST_AT, NECK_AT = 0.10, 0.28, 0.56
SPINE_BLEND = 0.05
CROTCH_DROP, CROTCH_SPLIT, CROTCH_WIDTH = 0.06, 0.03, 0.06  # how far below the hip joints the crotch lets go of the pelvis, the blend across the middle, and how far out to the sides it reaches
HIP_BAND, HIP_ROUNDS = 0.12, 20  # how far up and down from the hip joints the weights spread, and how many rings
SHOULDER_BAND, SHOULDER_ROUNDS = 0.08, 3  # the same around each shoulder joint, less far: spread wider, a shoulder turned far thins

# Each hand's contact points in Poser: a flat palm rests 0.022 m out from the wrist's axis; a sole 0.075 m below the
# ankle, the toes' 0.02 m below their joint.
PALM, ANKLE, TOE = 0.022, 0.075, 0.02
# Poser's shoulder joint in its chest frame (out, up of Build's chest length, forward), and the way a relaxed arm hangs
# from it (Poser.finish: raised 4 degrees in the plane 20 degrees forward of the side).
SHOULDER, SHOULDER_UP, CHEST_LONG, SHOULDER_FWD = 0.18, 0.23, 0.28, 0.02
# How much of the way from the rig's shoulder joint to Poser's the arm's flesh moves bodily (shoulders a little raised
# and squared in every pose); round what is left, the flesh swings as the arm turns (right when the arm hangs, and
# shrugged the higher it lifts: all of it, and the shoulders reach the ears with the arms overhead).
SHOULDER_MOVED = 0.55
HANG = np.array([np.sin(np.radians(4)) * np.cos(np.radians(20)), -np.cos(np.radians(4)), np.sin(np.radians(4)) * np.sin(np.radians(20))])


SHAPES = OUT.with_name("shapes.bin")
# Hair, when the head wears any, is drawn as it is, so it ships in the app; the bodies are baked first (FigureBake).
HAIRS = ROOT / "app/src/main/resources/dev/gzclp/tracker/form/hair.bin"

# Each body as MakeHuman targets (under data/targets) and how much of each the base mesh takes: MakeHuman's young adult (the
# three ethnic targets at a third each, as its default human) made athletic. Its muscle and weight sliders mix the universal
# targets as MakeHuman does, the man's at muscle 1 and weight 0.2 of 0 to 1, the woman's at 0.8 and 0.35; then a few
# measures: the man's back wider and his hips narrower, the woman's waist smaller, her hips and glutes a little fuller and
# her chest a little fuller and rounder, without the point at its front.
RACES = ("caucasian", "african", "asian")
MUSCLE = "macrodetails/universal-{}-young-{}muscle-{}weight"
BODIES = {
    "male": {**{f"macrodetails/{r}-male-young": 1 / 3 for r in RACES},
             MUSCLE.format("male", "max", "average"): 0.4, MUSCLE.format("male", "max", "min"): 0.6,
             "torso/torso-vshape-incr": 0.6, "torso/torso-muscle-dorsi-incr": 0.4, "torso/torso-muscle-pectoral-incr": 0.8,
             **{f"armslegs/{s}-{part}-muscle-incr": x for s in "lr" for part, x in
                (("upperarm", 1.0), ("lowerarm", 0.7), ("upperarm-shoulder", 0.4), ("upperleg", 0.8), ("lowerleg", 0.6))},
             **{f"armslegs/{s}-{part}-scale-{d}-incr": 0.3 for s in "lr" for part in ("upperarm", "lowerarm") for d in ("horiz", "depth")},
             "hip/hip-scale-horiz-decr": 0.3, "measure/measure-waist-circ-decr": 0.3},
    "female": {**{f"macrodetails/{r}-female-young": 1 / 3 for r in RACES},
               MUSCLE.format("female", "max", "average"): 0.42, MUSCLE.format("female", "max", "min"): 0.18,
               MUSCLE.format("female", "average", "min"): 0.12,
               "measure/measure-shoulder-dist-decr": 0.6, "armslegs/l-upperarm-shoulder-muscle-decr": 0.5,
               "armslegs/r-upperarm-shoulder-muscle-decr": 0.5, "measure/measure-waist-circ-decr": 0.35,
               **{f"armslegs/{s}-{part}-muscle-incr": 0.3 for s in "lr" for part in ("upperarm", "upperleg")}, "measure/measure-hips-circ-incr": 0.15, "buttocks/buttocks-volume-incr": 0.1,
               "breast/female-young-averagemuscle-averageweight-maxcup-maxfirmness": 0.4, "breast/breast-trans-up": 0.3, "breast/breast-point-decr": 1.0,
               "breast/nipple-point-decr": 1.0, "breast/nipple-size-decr": 1.0, "neck/neck-scale-horiz-decr": 0.25},
}

# The other builds of each, Athletic above: a bodybuilder (more muscle and size, broader) and a normal build (MakeHuman's
# average muscle and weight, with only the woman's shape), each a name's targets with some replaced or added.
def build(base, sex, muscle, more=None, drop=()):
    out = {k: x for k, x in base.items() if not k.startswith(f"macrodetails/universal-{sex}") and not any(d in k for d in drop)}
    out.update({MUSCLE.format(sex, *m): x for m, x in muscle.items()})
    out.update(more or {})
    return out


BODIES["male-bodybuilder"] = build(BODIES["male"], "male", {("max", "average"): 0.85, ("max", "max"): 0.15}, {
    "torso/torso-vshape-incr": 1.0, "torso/torso-muscle-dorsi-incr": 0.8, "torso/torso-muscle-pectoral-incr": 1.0,
    "neck/neck-scale-horiz-incr": 0.4,
    **{f"armslegs/{s}-{part}-muscle-incr": 1.0 for s in "lr" for part in ("upperarm", "lowerarm", "upperarm-shoulder", "upperleg", "lowerleg")},
    **{f"armslegs/{s}-{part}-scale-{d}-incr": 0.55 for s in "lr" for part in ("upperarm", "lowerarm") for d in ("horiz", "depth")},
    **{f"armslegs/{s}-upperleg-scale-{d}-incr": 0.2 for s in "lr" for d in ("horiz", "depth")}})
BODIES["male-normal"] = build(BODIES["male"], "male", {("average", "average"): 1.0}, {"buttocks/buttocks-volume-incr": 0.3},
                              drop=("torso/", "armslegs/", "hip/", "measure/"))
BODIES["female-bodybuilder"] = build(BODIES["female"], "female", {("max", "average"): 0.8, ("max", "min"): 0.2}, {
    "armslegs/l-upperarm-shoulder-muscle-decr": 0.1, "armslegs/r-upperarm-shoulder-muscle-decr": 0.1,
    "torso/torso-muscle-dorsi-incr": 0.4, "torso/torso-vshape-incr": 0.3,
    **{f"armslegs/{s}-{part}-muscle-incr": 0.8 for s in "lr" for part in ("upperarm", "lowerarm", "upperleg", "lowerleg")}})
BODIES["female-normal"] = build(BODIES["female"], "female", {("average", "average"): 1.0},
                                drop=("armslegs/", "measure/measure-shoulder", "buttocks/"))


def fetch(name):
    path = CACHE / name
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        urllib.request.urlretrieve(URL + FILES.get(name, name), path)
    return path


@functools.lru_cache(None)
def target(name, n):
    """A MakeHuman target as an offset per vertex of the base mesh's [n]."""
    d = np.zeros((n, 3))
    for line in open(fetch(f"targets/{name}.target")):
        if line.strip() and not line.startswith("#"):
            i, x, y, z = line.split()
            d[int(i)] = [float(x), float(y), float(z)]
    return d


def unit(v):
    return v / np.linalg.norm(v)


def rotation(axis, deg):
    a = unit(axis)
    c, s = np.cos(np.radians(deg)), np.sin(np.radians(deg))
    k = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]])
    return np.eye(3) * c + s * k + (1 - c) * np.outer(a, a)


# Where a woman's targets lose their fine detail, keeping only their broad change: between her legs, so nothing bulges at
# the front or shows between the glutes from behind at the bottom of a squat. Out from the middle, and up from the hip
# joints, the detail is gone to the first and back by the second; CALM_ROUNDS of smoothing take it away.
CALM_OUT, CALM_UP, CALM_ROUNDS = (0.05, 0.08), (0.03, 0.07), 150


def calm(pos, hip):
    """Each vertex's share of the smoothed targets (in metres, about the hip joints at [hip])."""
    return smooth((CALM_OUT[1] - np.abs(pos[:, 0])) / (CALM_OUT[1] - CALM_OUT[0])) * smooth((hip[1] + CALM_UP[1] - pos[:, 1]) / (CALM_UP[1] - CALM_UP[0]))


def load(targets=None, calmed=False):
    """The body (morphed by [targets], scaled to the man's height; [calmed] for a woman) and the rig's joints, bones and
    weights on it."""
    pos, tris, group = [], [], None
    for line in open(fetch("base.obj")):
        if line.startswith("v "):
            pos.append([float(x) for x in line.split()[1:4]])
        elif line.startswith("g "):
            group = line.split()[1]
        elif line.startswith("f ") and group == "body":
            f = [int(t.split("/")[0]) - 1 for t in line.split()[1:]]
            tris += [(f[0], f[1], f[2]), (f[0], f[2], f[3])]
    pos = np.array(pos)
    tris = np.array(tris)
    n = tris.max() + 1  # the body's vertices come first
    skel = json.load(open(fetch("default.mhskel")))
    tall = lambda p: np.ptp(p[:n, 1])
    offset = sum(target(k, len(pos)) * x for k, x in (targets or {}).items())
    if calmed:
        hip = np.mean([pos[skel["joints"][skel["bones"][f"upperleg01.{s}"]["head"]]].mean(0) for s in "LR"], 0)
        near, count = neighbours(tris, n)
        broad = offset[:n]
        for _ in range(CALM_ROUNDS):
            broad = near @ broad / count
        share = calm(pos[:n] * SCALE, hip * SCALE)[:, None]
        offset = offset.copy()
        offset[:n] = offset[:n] * (1 - share) + broad * share
    morphed = pos + offset
    pos = morphed * SCALE * tall(pos) / tall(morphed)
    joint = {k: pos[v].mean(0) for k, v in skel["joints"].items()}
    head = {b: joint[d["head"]] for b, d in skel["bones"].items()}
    tail = {b: joint[d["tail"]] for b, d in skel["bones"].items()}
    raw = json.load(open(fetch("default_weights.mhw")))["weights"]
    w = {b: np.zeros(n) for b in skel["bones"]}
    for b, pairs in raw.items():
        for i, x in pairs:
            if i < n:
                w[b][i] = x
    return pos[:n], tris, head, tail, w, {b: d["parent"] for b, d in skel["bones"].items()}


def group(bone):
    """The figure's bone that a MakeHuman bone folds into; None for the trunk, which is split by height instead."""
    side = "_L" if bone.endswith(".L") else "_R" if bone.endswith(".R") else ""
    name = bone.split(".")[0]
    if name in ("root", "pelvis", "breast", "clavicle", "shoulder01") or name.startswith("spine"):
        return None
    if name.startswith("neck"):
        return "NECK"
    if name.startswith("upperarm"):
        return "ARM" + side
    if name.startswith("lowerarm"):
        return "FOREARM" + side
    if name in ("wrist",) or name.startswith(("metacarpal", "finger")):
        return "HAND" + side
    if name.startswith("upperleg"):
        return "THIGH" + side
    if name.startswith("lowerleg"):
        return "SHIN" + side
    if name == "foot":
        return "FOOT" + side
    if name.startswith("toe"):
        return "TOES" + side
    return "HEAD"  # the head and every face bone


def smooth(t):
    t = np.clip(t, 0, 1)
    return t * t * (3 - 2 * t)


def spine(head):
    """The heights of Build's waist and chest joints on this body."""
    hip = (head["upperleg01.L"][1] + head["upperleg01.R"][1]) / 2
    neck = head["neck01"][1]
    return hip + (neck - hip) * WAIST_AT / NECK_AT, hip + (neck - hip) * CHEST_AT / NECK_AT


def fold(pos, head, w):
    """Each vertex's weight on the 19 bones. The trunk's share is split by height at Build's waist and chest joints."""
    out = np.zeros((len(pos), len(BONES)))
    trunk = np.zeros(len(pos))
    for b, x in w.items():
        g = group(b)
        if g is None:
            trunk += x
        else:
            out[:, B[g]] += x
    hip = (head["upperleg01.L"][1] + head["upperleg01.R"][1]) / 2
    waist, chest = spine(head)
    up1 = smooth((pos[:, 1] - waist + SPINE_BLEND) / (2 * SPINE_BLEND))
    up2 = smooth((pos[:, 1] - chest + SPINE_BLEND) / (2 * SPINE_BLEND))
    out[:, B["PELVIS"]] += trunk * (1 - up1)
    out[:, B["WAIST"]] += trunk * (up1 - up2)
    out[:, B["CHEST"]] += trunk * up2
    # Below the hip joints the pelvis hands the crotch to the thighs, each side to its own and half and half across the
    # middle. Left on the pelvis, the crotch hangs out from between the thighs and glutes once they bend (a bump seen
    # from behind at the bottom of a squat). The glutes out to the sides stay on the pelvis, which sits on them.
    below = smooth((hip - pos[:, 1]) / CROTCH_DROP) * smooth((CROTCH_WIDTH - np.abs(pos[:, 0])) / CROTCH_SPLIT)
    left = smooth((pos[:, 0] + CROTCH_SPLIT) / (2 * CROTCH_SPLIT))
    moved = out[:, B["PELVIS"]] * below
    out[:, B["PELVIS"]] -= moved
    out[:, B["THIGH_L"]] += moved * left
    out[:, B["THIGH_R"]] += moved * (1 - left)
    return out / out.sum(1, keepdims=True), waist, chest


def neighbours(tris, n):
    """Each vertex's neighbours along the triangles' edges, as a 0/1 matrix, and how many each has."""
    a, b = np.concatenate([tris, np.roll(tris, 1, 1)]).reshape(-1), np.concatenate([np.roll(tris, 1, 1), tris]).reshape(-1)
    near = scipy.sparse.csr_matrix((np.ones(len(a)), (a, b)), shape=(n, n))
    near.data[:] = 1
    return near, near.sum(1).A


def soften(weights, pos, tris, head):
    """The weights around the hip and shoulder joints spread over a band of neighbouring vertices. Where they change sharply
    the thigh folds through the pelvis as it bends, and the upper arm through the chest and back as it hangs, and the
    viewer's painter's sort draws that fold as a sawtooth."""
    near, count = neighbours(tris, len(pos))
    hip = (head["upperleg01.L"][1] + head["upperleg01.R"][1]) / 2
    legs = weights[:, [B["PELVIS"], B["THIGH_L"], B["THIGH_R"]]].sum(1) > 0
    arms = weights[:, [B["CHEST"], B["ARM_L"], B["ARM_R"]]].sum(1) > 0
    shoulder = cKDTree([head["upperarm01.L"], head["upperarm01.R"]]).query(pos)[0]
    for band, rounds in ((smooth(1 - np.abs(pos[:, 1] - hip) / HIP_BAND) * legs, HIP_ROUNDS),
                         (smooth(1 - shoulder / SHOULDER_BAND) * arms, SHOULDER_ROUNDS)):
        for _ in range(rounds):
            weights = weights + band[:, None] * (near @ weights / count - weights)
    return weights / weights.sum(1, keepdims=True)


# The cleft between the glutes: how much of its depth is filled, the height of its middle and how far it reaches up and
# down from there (from the hip joints), and how far behind the hip joints it starts.
CLEFT_FILL, CLEFT_AT, CLEFT_REACH, CLEFT_BEHIND = 0.95, -0.03, 0.10, 0.015
# Bodies whose glutes sit close together get less fill, so the crotch stays tucked between them in a squat.
CLEFT_FILLS = {"male-normal": 0.0, "female-bodybuilder": 0.85}


def glutes(pos, hip):
    """Level by level up the hips, the heights, and where the glutes stand furthest back: how far out and how far back."""
    ys, out, back = [], [], []
    for y in np.arange(hip[1] - 0.16, hip[1] + 0.14, 0.01):
        # A band twice the mesh's spacing up the hips, so no level comes up empty.
        level = (np.abs(pos[:, 1] - y) < 0.012) & (pos[:, 2] < hip[2]) & (np.abs(pos[:, 0]) > 0.03) & (np.abs(pos[:, 0]) < 0.11)
        if level.any():
            i = np.argmin(np.where(level, pos[:, 2], np.inf))
            ys.append(y)
            out.append(abs(pos[i, 0]))
            back.append(pos[i, 2])
    out, back = np.array(out), np.array(back)
    # Each level's furthest point jumps from one level to the next; evened out up the hips, so the fill leaves no steps.
    for _ in range(3):
        for a in (out, back):
            a[1:-1] = (a[:-2] + 2 * a[1:-1] + a[2:]) / 4
    return np.array(ys), out, back


def cleft(pos, head, fill=CLEFT_FILL):
    """The body with the cleft between its glutes made shallow: at each level, what lies between the glutes and in front of
    them moves [fill] of the way back to them."""
    hip = (head["upperleg01.L"] + head["upperleg01.R"]) / 2
    ys, out, back = glutes(pos, hip)
    x, y, z = pos.T
    between = np.abs(x) < np.interp(y, ys, out)
    share = (fill * between * smooth(1 - np.abs(y - hip[1] - CLEFT_AT) / CLEFT_REACH)
             * smooth((hip[2] - CLEFT_BEHIND - z) / CLEFT_BEHIND))
    pos = pos.copy()
    pos[:, 2] += share * np.minimum(0, np.interp(y, ys, back) - z)
    return pos


def crease(pos, head):
    """How deep the cleft between the glutes is at its middle: how far its deepest point there sits in front of the glutes."""
    hip = (head["upperleg01.L"] + head["upperleg01.R"]) / 2
    ys, _, back = glutes(pos, hip)
    mid = (np.abs(pos[:, 0]) < 0.01) & (np.abs(pos[:, 1] - hip[1] - CLEFT_AT) < 0.03) & (pos[:, 2] < hip[2] - CLEFT_BEHIND)
    return (pos[mid, 2] - np.interp(pos[mid, 1], ys, back)).max()


def frame(o, y, front):
    """A Poser-style frame: y along the part, z its front made square to y, x = y × z."""
    y = unit(y)
    z = unit(front - y * (front @ y))
    return o, np.cross(y, z), y, z


def palm_normal(head, tail, s):
    wrist, mid = head[f"wrist.{s}"], head[f"finger3-1.{s}"]
    n = unit(np.cross(head[f"finger2-1.{s}"] - head[f"finger5-1.{s}"], mid - wrist))
    return n if (tail[f"finger3-3.{s}"] - mid) @ n > 0 else -n


def between(a, b):
    """The shortest turn that takes the direction [a] to [b]."""
    a, b = unit(a), unit(b)
    axis = np.cross(a, b)
    return rotation(axis, np.degrees(np.arctan2(np.linalg.norm(axis), a @ b))) if np.linalg.norm(axis) > 1e-9 else np.eye(3)


def shoulder(joint, elbow, at, hang):
    """Where the upper arm's frame starts in the mesh's space. Poser turns the arm about [at], a point of the chest about
    5 cm above the rig's shoulder [joint] (and nearer the middle on a broad body, further out on a narrow one). An arm
    moved bodily up onto it shrugs and squares the shoulders. Instead it moves SHOULDER_MOVED of the way, and for the
    rest its flesh stays where the rig has it once the arm hangs along [hang] at rest: the frame starts where [at] lies
    in that hanging arm, turned back up with it."""
    d = (at - joint) * (1 - SHOULDER_MOVED)
    b, c = hang @ d, d @ d - (elbow - joint) @ (elbow - joint)
    down = between(elbow - joint, d + (-b + np.sqrt(b * b - c)) * hang)  # the arm turned about its joint until its elbow hangs under [at]
    return joint + down.T @ d


def frames(pos, head, tail, waist, chest):
    """Each of the 19 bones' frame in the mesh's space and its length there (0 for an end bone, which keeps its size)."""
    fwd = np.array([0.0, 0.0, 1.0])
    up = np.array([0.0, 1.0, 0.0])
    sole = pos[:, 1].min()
    hip = (head["upperleg01.L"] + head["upperleg01.R"]) / 2
    spine = lambda y: np.array([0.0, y, hip[2] - 0.01])
    f = {
        "PELVIS": (frame(hip, up, fwd), waist - hip[1]),
        "WAIST": (frame(spine(waist), up, fwd), chest - waist),
        "CHEST": (frame(spine(chest), up, fwd), head["neck01"][1] - chest),
        "NECK": (frame(head["neck01"], head["head"] - head["neck01"], fwd), np.linalg.norm(head["head"] - head["neck01"])),
        "HEAD": (frame(head["head"], tail["head"] - head["head"], fwd), 0.0),
    }
    for s, side, x in (("L", "_L", 1), ("R", "_R", -1)):
        el, wr = head[f"lowerarm01.{s}"], head[f"wrist.{s}"]
        at = spine(chest) + [x * SHOULDER, SHOULDER_UP * (head["neck01"][1] - chest) / CHEST_LONG, SHOULDER_FWD]
        sh = shoulder(head[f"upperarm01.{s}"], el, at, HANG * [x, 1, 1])
        n = palm_normal(head, tail, s)
        f["ARM" + side] = (frame(sh, el - sh, wr - el), np.linalg.norm(el - sh))
        f["FOREARM" + side] = (frame(el, wr - el, n), np.linalg.norm(wr - el))
        o, x, y, z = frame(wr, head[f"finger3-1.{s}"] - wr, n)
        rel = pos - wr
        palm = ((rel @ y > 0.03) & (rel @ y < 0.07) & (np.abs(rel @ x) < 0.02) & (np.abs(rel @ z) < 0.05))
        # Moved out along the palm so the palm's surface lies where Poser lays a flat hand.
        f["HAND" + side] = ((o + z * ((rel[palm] @ z).max() - PALM), x, y, z), 0.0)
        hp, kn, an = head[f"upperleg01.{s}"], head[f"lowerleg01.{s}"], head[f"foot.{s}"]
        f["THIGH" + side] = (frame(hp, kn - hp, fwd), np.linalg.norm(kn - hp))
        f["SHIN" + side] = (frame(kn, an - kn, fwd), np.linalg.norm(an - kn))
        ball = np.mean([head[f"toe{i}-1.{s}"] for i in range(1, 6)], 0)
        ahead = ball - an
        ahead[1] = 0
        # Lifted or lowered so the sole lies where Poser stands a foot.
        f["FOOT" + side] = (frame(np.array([an[0], sole + ANKLE, an[2]]), ahead, up), 0.0)
        f["TOES" + side] = (frame(np.array([ball[0], sole + TOE, ball[2]]), ahead, up), 0.0)
    return [f[b] for b in BONES]


def bend(pos, w, parent, turn):
    """[pos] with each bone in [turn] (a rotation and the point it turns about) posed by linear blend skinning, a bone's
    children carried along by it."""
    def world(b):
        r, h = turn[b]
        p = parent[b]
        if p not in turn:
            return r, h - r @ h
        pr, pt = world(p)
        return pr @ r, pr @ (h - r @ h) + pt

    everything = sum(w.values())
    moved = np.zeros_like(pos)
    total = np.zeros(len(pos))
    for b in turn:
        r, t = world(b)
        moved += w[b][:, None] * (pos @ r.T + t)
        total += w[b]
    out = pos.copy()
    m = total > 0
    out[m] = (moved[m] + pos[m] * (everything[m, None] - total[m, None])) / everything[m, None]
    return out


def flat(pos, head, tail, w, parent):
    """The mesh with each thumb and finger turned back at its knuckle into the palm's plane: MakeHuman's rest thumb hangs
    below the palm and its fingers curl a little below it, so a hand laid flat would push them through the floor."""
    for s in ("L", "R"):
        n = palm_normal(head, tail, s)
        wr = head[f"wrist.{s}"]
        o, x, y, z = frame(wr, head[f"finger3-1.{s}"] - wr, n)
        rel = pos - wr
        palm = (rel @ y > 0.03) & (rel @ y < 0.07) & (np.abs(rel @ x) < 0.02) & (np.abs(rel @ z) < 0.05)
        level = (rel[palm] @ z).max()
        for f in range(1, 6):
            bones = [f"finger{f}-{j}.{s}" for j in (1, 2, 3)]
            digit = sum(w[b] for b in bones) > 0.5
            b = bones[0]
            axis = np.cross(tail[b] - head[b], n)
            turn = lambda deg: {b: (rotation(axis, -deg), head[b]), **{c: (np.eye(3), head[c]) for c in bones[1:]}}
            lo, hi = 0.0, 90.0
            for _ in range(20):
                mid = (lo + hi) / 2
                if ((bend(pos, w, parent, turn(mid))[digit] - wr) @ z).max() > level:
                    lo = mid
                else:
                    hi = mid
            pos = bend(pos, w, parent, turn(hi))
    return pos


# How far each joint of a closed hand bends, in degrees: the knuckle, the middle joint and the last, for the four fingers.
CURL = (80.0, 95.0, 55.0)
# The thumb's three joints each turn it toward a point in front of the palm, THUMB_OUT from it and THUMB_BACK toward the
# wrist from the index and middle knuckles, so it closes over the fingers. (Bent across its own bones alone it stood out
# from the fist like a hitchhiker's.)
THUMB, THUMB_OUT, THUMB_BACK = (40.0, 25.0, 35.0), 0.035, 0.01
WRIST = -20.0  # a gripping wrist tips back a little, which lays the bar across the palm


def fist(pos, head, tail, w, parent):
    """The mesh with both hands closed: the rig's own finger and wrist bones posed by linear blend skinning."""
    turn = {}
    for s, side in (("L", 1), ("R", -1)):
        n = palm_normal(head, tail, s)
        along = unit(head[f"finger3-1.{s}"] - head[f"wrist.{s}"])
        turn[f"wrist.{s}"] = (rotation(np.cross(along, n), WRIST), head[f"wrist.{s}"])
        over = (head[f"finger2-1.{s}"] + head[f"finger3-1.{s}"]) / 2 - along * THUMB_BACK + n * THUMB_OUT
        for b in [b for b in w if b.endswith("." + s) and (b.startswith("finger") or b.startswith("metacarpal"))]:
            k = b.split(".")[0]
            if k.startswith("metacarpal"):
                turn[b] = (np.eye(3), head[b])
                continue
            finger, joint = int(k[6]), int(k[8]) - 1
            d = tail[b] - head[b]
            axis = np.cross(d, n) if finger > 1 else np.cross(d, over - head[b])
            turn[b] = (rotation(axis, (THUMB if finger == 1 else CURL)[joint]), head[b])
    return bend(pos, w, parent, turn)


def loop(tris, n):
    """One round of Loop subdivision: each vertex of the finer mesh as its weights over the [n] old ones (a sparse matrix,
    the old vertices first and then one per edge) and the finer triangles. The base mesh is a cage made to be subdivided:
    decimated as it is, its own corners show along every outline."""
    ends = np.sort(np.concatenate([tris[:, [0, 1]], tris[:, [1, 2]], tris[:, [2, 0]]]), 1)
    across = np.concatenate([tris[:, 2], tris[:, 0], tris[:, 1]])
    edge, of = np.unique(ends[:, 0] * n + ends[:, 1], return_inverse=True)
    assert (np.bincount(of) == 2).all(), "an open edge, or one more than two triangles share"
    m = len(edge)
    near, count = neighbours(tris, n)
    count = count[:, 0]
    beta = np.where(count > 3, 3 / (8 * count), 3 / 16)
    old = scipy.sparse.diags(1 - count * beta) + scipy.sparse.diags(beta) @ near
    k = np.arange(m)
    mid = scipy.sparse.csr_matrix((np.concatenate([np.full(2 * m, 3 / 8), np.full(len(of), 1 / 8)]),
                                   (np.concatenate([k, k, of]), np.concatenate([edge // n, edge % n, across]))), shape=(m, n))
    m01, m12, m20 = (n + of).reshape(3, -1)
    t0, t1, t2 = tris.T
    fine = np.concatenate([np.stack(t, 1) for t in ((t0, m01, m20), (t1, m12, m01), (t2, m20, m12), (m01, m12, m20))])
    return scipy.sparse.vstack([old, mid]).tocsr(), fine


# Where the decimated mesh spends its vertices. Edge collapse alone spends them on curvature: the fingers and toes, a few
# pixels each on a phone, took a third, and the limbs and the joints that fold (straight at rest, so flat to it) were
# left with triangles 3 cm across, the size of the teeth where a bent knee's two sides cross. So each part's vertices
# count for this much against the limbs' 1 (the trunk's more, for the chest and belly a body's build shows on), and those
# within JOINT_REACH of a joint that folds for up to that joint's FOLDS times as much. The strip between the legs that
# the two thighs share counts for up to BETWEEN times as much: as the legs part, each row of triangles across it takes
# its share of the stretch, and too few rows stretch into long slivers.
SPEND = {"PELVIS": 2.0, "WAIST": 2.5, "CHEST": 2.5, "HAND": 0.2, "FOOT": 0.3, "TOES": 0.04}
FOLDS = {"upperarm01": 10.0, "lowerarm01": 10.0, "wrist": 3.0, "upperleg01": 10.0, "lowerleg01": 10.0, "foot": 4.0}
JOINT_REACH, BETWEEN = 0.10, 10.0


def spend(pos, weights, head):
    """Each vertex's importance to [decimate]."""
    keep = 1 + 4 * (1 - weights.max(1))  # vertices shared between bones bend, so they count for more
    keep *= 1 + (BETWEEN - 1) * 4 * weights[:, B["THIGH_L"]] * weights[:, B["THIGH_R"]]
    keep *= 1 + np.max([(x - 1) * smooth(1 - np.linalg.norm(pos - head[f"{b}.{s}"], axis=1) / JOINT_REACH) for b, x in FOLDS.items() for s in "LR"], 0)
    for part, x in SPEND.items():
        keep *= 1 + (x - 1) * weights[:, [i for b, i in B.items() if b.startswith(part)]].sum(1)
    return keep


def decimate(pos, tris, faces, keep):
    """The triangles [tris] of the mesh cut to [faces] of them by edge collapse that keeps each surviving vertex where it
    was; [keep] is each vertex's importance. Gives the vertices kept and the triangles over them."""
    used = np.unique(tris)
    ms = pymeshlab.MeshSet()
    ms.add_mesh(pymeshlab.Mesh(vertex_matrix=pos[used], face_matrix=np.searchsorted(used, tris), v_scalar_array=keep[used]))
    ms.meshing_decimation_quadric_edge_collapse(targetfacenum=faces, optimalplacement=False, preservetopology=True,
                                                 preservenormal=True, planarquadric=True, qualityweight=True, qualitythr=0.3)
    m = ms.current_mesh()
    d, idx = cKDTree(pos).query(m.vertex_matrix())
    assert d.max() < 1e-9, d.max()
    left = np.unique(m.face_matrix())
    return idx[left], np.searchsorted(left, m.face_matrix())


# How far from the front of each breast the chest is smoothed, and how many rounds, for a plain chest without the nipples'
# detail (the mesh's single vertex there reads as a point).
CHEST_REACH, CHEST_ROUNDS = 0.05, 100


def fronts(pos, tail):
    """Each breast's front: its point furthest forward right in front of the breast bone's tip."""
    out = []
    for s in "LR":
        t = tail[f"breast.{s}"]
        near = (np.abs(pos[:, 0] - t[0]) < 0.025) & (np.abs(pos[:, 1] - t[1]) < 0.04) & (pos[:, 2] > t[2] - 0.05)
        out.append(int(np.argmax(np.where(near, pos[:, 2], -np.inf))))
    return out


def plain(pos, tris, tail):
    """The chest smoothed around the front of each breast."""
    near, count = neighbours(tris, len(pos))
    share = sum(smooth(1 - np.linalg.norm(pos - pos[f], axis=1) / CHEST_REACH) for f in fronts(pos, tail))
    for _ in range(CHEST_ROUNDS):
        pos = pos + share[:, None] * (near @ pos / count - pos)
    return pos


# The abs: the belly smoothed flat of the targets' own uneven detail (ABS_CALM rounds), then cut back as shallow grooves:
# the line down the middle, the lines across it at ABS_ROWS of the way up from the hip joints to the neck, and a line down
# each side at ABS_SIDE out from the middle. Each body's depth in metres; the grooves are ABS_SOFT wide (as the sigma of
# their profile). Deeper than this they break up into blotches: the grooves are narrower than the triangles that carry them.
ABS = {"male": 0.010, "female": 0.007, "male-bodybuilder": 0.014, "female-bodybuilder": 0.010, "male-normal": 0.004, "female-normal": 0.003}
ABS_ROWS, ABS_SIDE, ABS_SOFT, ABS_CALM = (0.25, 0.36, 0.47), 0.07, 0.012, 30
ABS_FROM, ABS_TO = 0.14, 0.57  # where the abs start and end, of the way from the hip joints to the neck


def belly(pos, head):
    """Each vertex's share of the abs region and its height up it, as a share of the hip-to-neck length."""
    hip = (head["upperleg01.L"] + head["upperleg01.R"]) / 2
    up = (pos[:, 1] - hip[1]) / (head["neck01"][1] - hip[1])
    share = (smooth((up - ABS_FROM) / 0.06) * smooth((ABS_TO - up) / 0.06) * smooth((pos[:, 2] - hip[2]) / 0.03)
             * smooth((ABS_SIDE + 0.03 - np.abs(pos[:, 0])) / 0.02))
    return share, up, (head["neck01"][1] - hip[1])


def abs_cut(pos, tris, head, depth):
    """The body with its abs cut into the belly, [depth] deep (straight back, so the grooves stay clean)."""
    share, up, length = belly(pos, head)
    near, count = neighbours(tris, len(pos))
    for _ in range(ABS_CALM):
        pos = pos + share[:, None] * (near @ pos / count - pos)
    g = lambda d: np.exp(-0.5 * (d / ABS_SOFT) ** 2)
    x = pos[:, 0]
    across = sum(g((up - r) * length) for r in ABS_ROWS) * smooth((ABS_SIDE - np.abs(x)) / 0.015)
    lines = np.clip(g(x) + across + g(np.abs(x) - ABS_SIDE) * 0.7, 0, 1)
    pos = pos.copy()
    pos[:, 2] -= depth * share * lines
    return pos


def normals(pos, tris):
    """Each vertex's unit normal from the faces around it, weighted by their area."""
    across = np.cross(pos[tris[:, 1]] - pos[tris[:, 0]], pos[tris[:, 2]] - pos[tris[:, 0]])
    n = np.zeros_like(pos)
    for k in range(3):
        np.add.at(n, tris[:, k], across)
    return n / np.linalg.norm(n, axis=1, keepdims=True)


def outward(pos, tris, inside):
    """[tris] wound so each faces away from its point of [inside] (an array, one per triangle)."""
    n = np.cross(pos[tris[:, 1]] - pos[tris[:, 0]], pos[tris[:, 2]] - pos[tris[:, 0]])
    flip = np.einsum("ij,ij->i", n, pos[tris].mean(1) - inside) < 0
    tris = tris.copy()
    tris[flip] = tris[flip][:, ::-1]
    return tris


def direction(polar, heading):
    polar, heading = np.broadcast_arrays(polar, heading)
    return np.stack([np.sin(polar) * np.sin(heading), np.cos(polar), np.sin(polar) * np.cos(heading)], -1)


# The head: a plain solid with no face, the same on every body. MakeHuman's own head, jaw and all, is cut away NECK_CUT
# below the head joint (on the base mesh, so every body loses the same triangles), and the neck's open rim is closed by
# a surface of HEAD_SIDES points round and rings up: HEAD_NECK rings that carry the neck up into the head, each line up
# it leaving the rim the way the neck's skin runs and meeting the head the way the head's does, so neither end shows a
# crease; then HEAD_RINGS up the head to its crown. A HEADS shape is given in the head's frame (x to its left, y up, z
# forward, from the head joint at the top of the neck): its middle, its half-width, half-height and half-depth, how
# far down from its crown (degrees) the neck comes in, how much narrower its lower end is and how far forward that end
# leans (an egg's chin), and whether it wears HAIR. To switch: HEAD=egg (or capped) in the environment of this script,
# then rebake. A ball cannot show which way it is turned, and an egg barely: the hair of "capped" shows where it faces.
HEADS = {
    "ball": dict(at=(0.0, 0.055, 0.001), size=(0.096, 0.096, 0.096), neck=138.0, taper=0.0, chin=0.0, hair=False),
    "egg": dict(at=(0.0, 0.046, 0.000), size=(0.080, 0.105, 0.092), neck=128.0, taper=0.22, chin=0.014, hair=False),
    "capped": dict(at=(0.0, 0.055, 0.001), size=(0.096, 0.096, 0.096), neck=138.0, taper=0.0, chin=0.0, hair=True),
}
HEAD = os.environ.get("HEAD", "ball")
NECK_CUT = 0.095
HEAD_SIDES, HEAD_NECK, HEAD_RINGS = 32, 5, 11


def skull(polar, heading, lift=0.0):
    """The head's surface in its frame, [polar] down from its crown and [heading] round from its front; [lift] off it."""
    shape = HEADS[HEAD]
    d = direction(polar, heading)
    low = np.clip(-d[..., 1:2], 0, 1) ** 2  # how far toward the lower end, where an egg narrows and leans
    out = d / shape["size"]
    out = out / np.linalg.norm(out, axis=-1, keepdims=True)
    narrow = 1 - shape["taper"] * low
    return (shape["at"] + d * shape["size"] * np.concatenate([narrow, np.ones_like(low), narrow], -1)
            + shape["chin"] * low * [0, 0, 1] + out * (np.zeros(d.shape[:-1]) + lift)[..., None])


# Hair, for a HEADS shape that wears it: a plain cap HAIR[sex]'s thickness over the crown, in the head's frame. Its edge
# is HAIR_FRONT down from the crown at the front and the sex's own way down behind (degrees). Over the last HAIR_THIN of
# the way to its edge the cap thins to nothing and then tucks TUCK under the skin, which hides the edge's own outline
# behind the skin (the viewer draws the hair a little nearer than it is, so the cap still covers the head under it). A
# woman's is tied in a bun where BUN_AT leaves the head (degrees down from the crown, behind): a flattened ball, which
# sits right whichever way the head turns or lies, as hair that should hang cannot while it moves with the head as one
# piece.
HAIR = {"male": dict(thick=0.005, back=100.0, bun=False), "female": dict(thick=0.009, back=118.0, bun=True)}
HAIR_FRONT, HAIR_THIN, TUCK, HAIR_SIDES, HAIR_RINGS = 50.0, 0.12, 0.005, 48, 12
BUN_AT, BUN, BUN_OUT, BUN_RINGS, BUN_SIDES = 62.0, 0.036, 0.028, 5, 12


def hair(sex):
    """One sex's hair: positions in the head's frame, and triangles."""
    style = HAIR[sex]
    heading = np.arange(HAIR_SIDES) * 2 * np.pi / HAIR_SIDES
    edge = np.radians(HAIR_FRONT + (style["back"] - HAIR_FRONT) * (0.5 - 0.5 * np.cos(heading)))
    t = np.arange(1, HAIR_RINGS + 1)[:, None] / HAIR_RINGS
    rings = skull(t * edge, heading + 0 * t, style["thick"] * smooth((1 - t) / HAIR_THIN) - TUCK * smooth((t - 0.9) / 0.1) + 0 * edge)
    pos = np.vstack([skull(0.0, 0.0, style["thick"])[None]] + list(rings))
    n = HAIR_SIDES
    tris = [(0, 1 + j, 1 + (j + 1) % n) for j in range(n)]
    for k in range(HAIR_RINGS - 1):
        for j in range(n):
            a, b = 1 + k * n + j, 1 + k * n + (j + 1) % n
            tris += [(a, a + n, b), (b, a + n, b + n)]
    tris = np.array(tris)
    if not style["bun"]:
        return pos, tris
    out = direction(np.radians(BUN_AT), np.pi)
    middle = skull(np.radians(BUN_AT), np.pi, style["thick"] + BUN_OUT * 0.5)
    e1 = unit(np.cross(out, [1.0, 0, 0]))
    e2 = np.cross(out, e1)
    psi = np.arange(BUN_SIDES) * 2 * np.pi / BUN_SIDES
    around = np.cos(psi)[:, None] * e1 + np.sin(psi)[:, None] * e2
    polar = np.arange(1, BUN_RINGS + 1) * np.pi / (BUN_RINGS + 1)
    knot = np.vstack([middle + out * BUN_OUT] + [middle + out * BUN_OUT * np.cos(a) + around * BUN * np.sin(a) for a in polar]
                     + [middle - out * BUN_OUT])
    last = len(knot) - 1
    ties = [(0, 1 + j, 1 + (j + 1) % BUN_SIDES) for j in range(BUN_SIDES)]
    for i in range(BUN_RINGS - 1):
        for j in range(BUN_SIDES):
            a, b = 1 + i * BUN_SIDES + j, 1 + i * BUN_SIDES + (j + 1) % BUN_SIDES
            ties += [(a, a + BUN_SIDES, b), (b, a + BUN_SIDES, b + BUN_SIDES)]
    ties += [(last - BUN_SIDES + j, last, last - BUN_SIDES + (j + 1) % BUN_SIDES) for j in range(BUN_SIDES)]
    ties = outward(knot, np.array(ties), np.repeat(middle[None], len(ties), 0))
    return np.vstack([pos, knot]), np.vstack([tris, ties + len(pos)])


def rim(faces, pos):
    """The mesh's one open edge as its vertices in order round it, from the front toward the body's left, and how far
    round each is (0 to 1, by length)."""
    edges = np.concatenate([faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]])
    paired = set(map(tuple, edges[:, ::-1]))
    after = {a: b for a, b in map(tuple, edges) if (a, b) not in paired}
    ring = [next(iter(after))]
    while after[ring[-1]] != ring[0]:
        ring.append(after[ring[-1]])
    assert len(ring) == len(after), "more than one open edge"
    ring = np.array(ring)
    p = pos[ring] - pos[ring].mean(0)
    turn = np.arctan2(p[:, 0], p[:, 2])
    if np.sum((np.diff(np.append(turn, turn[0])) + np.pi) % (2 * np.pi) - np.pi) < 0:
        ring, turn = ring[::-1], turn[::-1]
    ring = np.roll(ring, -np.argmin(np.abs(turn)))
    step = np.linalg.norm(np.diff(pos[np.append(ring, ring[0])], axis=0), axis=1)
    return ring, np.concatenate([[0], np.cumsum(step)[:-1]]) / step.sum()


def round_the(u, values, at):
    """[values] given at the places [u] round a loop (0 to 1), read off at the places [at]."""
    return np.stack([np.interp(at % 1, np.concatenate([u - 1, u, u + 1]), np.tile(v, 3)) for v in values.T], -1)


def crown_faces(ring, u, base):
    """The head's triangles, all wound one way: from the neck's rim (the vertices [ring], at [u] round it) up the rings
    of HEAD_SIDES vertices (from [base] on) to the crown, the last vertex."""
    n, rings = HEAD_SIDES, HEAD_NECK + HEAD_RINGS - 1
    tris, i, j = [], 0, 0
    while i < len(u) or j < n:  # the rim's own spacing to the first ring's: whichever comes next round the loop
        a, b = ring[i % len(u)], base + j % n
        if j == n or (i < len(u) and (np.append(u, 1.0)[i + 1], i) <= ((j + 1) / n, j)):
            tris.append((a, ring[(i + 1) % len(u)], b)); i += 1
        else:
            tris.append((a, base + (j + 1) % n, b)); j += 1
    for k in range(rings - 1):
        for j in range(n):
            a, b = base + k * n + j, base + k * n + (j + 1) % n
            tris += [(a, b, a + n), (b, b + n, a + n)]
    top = base + rings * n
    tris += [(top - n + j, top - n + (j + 1) % n, top) for j in range(n)]
    return np.array(tris)


def crown(pos, faces, ring, u, f):
    """The head's vertices on one body ([pos] its vertices and [f] its frames), ring by ring up from the neck's rim, in
    the mesh's space."""
    (o, x, y, z), _ = f[B["HEAD"]]
    axes = np.array([x, y, z])
    rim_at = (pos[ring] - o) @ axes.T
    up = unit(o - f[B["NECK"]][0][0]) @ axes.T
    out = normals(pos, faces)[ring] @ axes.T
    along = up - out * (out @ up)[:, None]  # up the neck's skin: up the neck, in the skin's own plane
    along /= np.linalg.norm(along, axis=1, keepdims=True)
    at = np.arange(HEAD_SIDES) / HEAD_SIDES
    heading = 2 * np.pi * at
    start, leave = round_the(u, rim_at, at), round_the(u, along, at)
    polar = np.radians(HEADS[HEAD]["neck"])
    end = skull(polar, heading)
    meet = skull(polar - 0.01, heading) - end
    meet /= np.linalg.norm(meet, axis=1, keepdims=True)
    reach = np.linalg.norm(end - start, axis=1, keepdims=True)
    rings = []
    for k in range(1, HEAD_NECK + 1):  # a cubic from the rim to the head, leaving along the one and arriving along the other
        t = k / HEAD_NECK
        rings.append((2 * t ** 3 - 3 * t ** 2 + 1) * start + (t ** 3 - 2 * t ** 2 + t) * reach * leave
                     + (3 * t ** 2 - 2 * t ** 3) * end + (t ** 3 - t ** 2) * reach * meet)
    rings += [skull(polar * (1 - k / HEAD_RINGS), heading) for k in range(1, HEAD_RINGS)]
    return o + np.vstack(rings + [skull(0.0, 0.0)[None]]) @ axes


def sealed(faces):
    """Whether every edge has a triangle each side, wound opposite ways: a closed skin with no open edge to draw as a line."""
    edges = np.concatenate([faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]])
    return len(set(map(tuple, edges))) == len(edges) and set(map(tuple, edges)) == set(map(tuple, edges[:, ::-1]))


def body(name, tris, w, parent, finer):
    """One body of BODIES before it is subdivided ([finer]) and decimated: its positions with flat hands, its fists, and its
    bones' frames."""
    woman = name.startswith("female")
    pos, _, head, tail, _, _ = load(BODIES[name], calmed=woman)
    pos = abs_cut(plain(pos, tris, tail), tris, head, ABS[name])
    deep = crease(pos, head)
    pos = cleft(pos, head, CLEFT_FILLS.get(name, CLEFT_FILL))
    print(f"{name}: glute cleft {deep * 1000:.0f} mm deep, {crease(pos, head) * 1000:.0f} mm once filled")
    closed = fist(pos, head, tail, w, parent)
    pos = flat(pos, head, tail, w, parent)
    return pos, closed, frames(finer @ pos, head, tail, *spine(head)), head


# How many triangles the body keeps below the neck: what it had there with MakeHuman's head on it.
FACES = 13314


def main():
    faces = int(sys.argv[1]) if len(sys.argv) > 1 else FACES
    raw, tris, head, tail, w, parent = load()
    weights, _, _ = fold(raw, head, w)
    weights = soften(weights, raw, tris, head)
    finer, fine = loop(tris, len(raw))
    bodies = {name: body(name, tris, w, parent, finer) for name in BODIES}
    # Decimated on the plain mesh the weights were made on: a body's targets press the thighs together, and decimated
    # there the steps in weight between the legs collapse into single edges that tear as the legs part.
    plain = finer @ flat(raw, head, tail, w, parent)
    weights = finer @ weights
    below = fine[(plain[fine][:, :, 1] < head["head"][1] - NECK_CUT).any(1)]
    idx, faces = decimate(plain, below, faces, spend(plain, weights, head))
    weights = weights[idx]
    hands = (weights[:, B["HAND_L"]] + weights[:, B["HAND_R"]]) > 0
    # The head, on each body's neck: its vertices follow the rim's own bones where they leave it and the head alone from
    # where they meet it.
    ring, u = rim(faces, plain[idx])
    tops = {name: crown((finer @ p)[idx], faces, ring, u, fr) for name, (p, c, fr, _) in bodies.items()}
    count = len(idx)
    cap = crown_faces(ring, u, count)
    held = np.eye(len(BONES))[B["HEAD"]]
    share = smooth(np.repeat(np.arange(1, HEAD_NECK + 1) / HEAD_NECK, HEAD_SIDES))[:, None]
    neck = np.tile(round_the(u, weights[ring], np.arange(HEAD_SIDES) / HEAD_SIDES), (HEAD_NECK, 1)) * (1 - share) + held * share
    weights = np.vstack([weights, neck, np.tile(held, (len(tops["male"]) - len(neck), 1))])
    hands = np.append(hands, np.zeros(len(weights) - count, bool))
    shaped = {}
    for name, (p, c, fr, _) in bodies.items():
        shaped[name] = (np.vstack([(finer @ p)[idx], tops[name]]), np.vstack([(finer @ c)[idx], tops[name]]), fr)
    faces = np.vstack([faces, cap if sealed(np.vstack([faces, cap])) else cap[:, ::-1]])  # wound as the body is
    assert sealed(faces), "the head leaves the skin open"
    pos, closed, f = shaped["male"]
    top = np.argsort(-weights, 1)[:, :4]
    w4 = np.take_along_axis(weights, top, 1)
    w4 /= w4.sum(1, keepdims=True)
    q = np.round(w4 * 255).astype(int)
    q[:, 0] += 255 - q.sum(1)
    hand = np.nonzero(hands)[0]
    out = bytearray()
    out += struct.pack("<4i", 1, len(pos), len(faces), len(hand))
    for (o, x, y, z), length in f:
        out += struct.pack("<13f", *o, *x, *y, *z, length)
    out += pos.astype("<f4").tobytes()
    out += np.where(q > 0, top, 0).astype("u1").tobytes() + q.astype("u1").tobytes()
    out += faces.astype("<u2").tobytes()
    out += hand.astype("<u2").tobytes() + closed[hand].astype("<f4").tobytes()
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_bytes(out)
    print(f"{OUT.relative_to(ROOT)}: {len(pos)} vertices, {len(faces)} triangles, {len(hand)} hand vertices, {len(out)} bytes")
    # shapes.bin: each other body's name, frames, positions and fists.
    out = bytearray(struct.pack("<2i", 1, len(shaped) - 1))
    for name, (p, c, fr) in shaped.items():
        if name == "male":
            continue
        out += struct.pack("<B", len(name)) + name.encode()
        for (o, x, y, z), length in fr:
            out += struct.pack("<13f", *o, *x, *y, *z, length)
        out += p.astype("<f4").tobytes() + c[hand].astype("<f4").tobytes()
    SHAPES.write_bytes(out)
    print(f"{SHAPES.relative_to(ROOT)}: {len(shaped) - 1} more bodies, {len(out)} bytes")
    # hair.bin: each body's hair in its head's frame, its name, then its positions and triangles; none for a bare head.
    HAIRS.unlink(missing_ok=True)
    if HEADS[HEAD]["hair"]:
        out = bytearray(struct.pack("<2i", 1, len(shaped)))
        for name in shaped:
            hp, ht = hair(name.split("-")[0])
            out += struct.pack("<B", len(name)) + name.encode() + struct.pack("<2i", len(hp), len(ht))
            out += hp.astype("<f4").tobytes() + ht.astype("<u2").tobytes()
        HAIRS.write_bytes(out)
        print(f"{HAIRS.relative_to(ROOT)}: {len(hp)} vertices and {len(ht)} triangles on the last, {len(out)} bytes")


if __name__ == "__main__":
    main()
