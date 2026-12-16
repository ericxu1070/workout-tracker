#!/usr/bin/env -S uv run -q --with fonttools --with uharfbuzz python
"""Write proofs/RepsilonProofs/Font/Data.lean: Roboto's advances and pair kerns
per weight (read from HarfBuzz at the variable font's wght instance, checked
against fontTools' instancer) and every string the app must fit, with the box
it is set in. Each string's total is cross-checked against a HarfBuzz shaping
of the whole string, so a ligature or other substitution fails loudly."""
import itertools, io, sys
from fractions import Fraction as F
from pathlib import Path
import uharfbuzz as hb
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

ROOT = Path(__file__).resolve().parents[2]
FONT = ROOT / "flutter/assets/fonts/Roboto.ttf"
OUT = ROOT / "proofs/RepsilonProofs/Font/Data.lean"
WEIGHTS = (400, 500, 600, 700)
UPEM, SCALE = 2048, 64
SCALES = (F(1), F(13, 10), F(2))

STYLES = {
    "largeTitle": (34, 700, F(-22, 1000), False),
    "title1": (28, 700, F(-19, 1000), True),
    "title2": (22, 700, F(-15, 1000), False),
    "title3": (20, 600, F(-1, 100), False),
    "headline": (17, 600, F(-5, 1000), False),
    "body": (17, 400, F(0), False),
    "subhead": (15, 400, F(0), False),
    "footnote": (13, 400, F(0), False),
    "caption": (12, 400, F(1, 100), False),
    "display": (64, 600, F(-2, 100), True),
    "tabLabel": (10, 400, F(1, 100), False),
}

ITEMS = []
LABELS = []


def label(site, text, src):
    row = (site, text, src.split(":")[0])
    if row not in LABELS:
        LABELS.append(row)


def item(site, kind, text, style, wt, scale, m, c, src):
    row = (site, kind, text, style, wt, F(scale), F(m), F(c), src)
    if row not in ITEMS:
        ITEMS.append(row)


def words(label):
    return label.split(" ")


def cells(site, labels, style, m, c, src):
    for l in labels:
        label(site, l, src)
        item(site, "cell", l, style, 600, 1, m, c, src)


def seg(site, labels, inset, src, glyph=False, wraps={}):
    n = len(labels)
    if glyph:
        for l in labels:
            label(site, l, src)
            item(site, "glyph", l, "subhead", 600, 1, F(1, n), F(-inset - 8, n) - 24 - 22, src)
        return
    c = F(-inset - 8, n) - 8
    for l in labels:
        label(site, l, src)
        if l in wraps:
            item(site, "oneline", l, "subhead", 600, 1, F(1, n), c, src)
            item(site, "wrap", wraps[l], "subhead", 600, 1, F(1, n), c, src)
        else:
            item(site, "cell", l, "subhead", 600, 1, F(1, n), c, src)


seg("seg.lift", ["Weight", "Per body weight", "Percentile"], 32, "exercises/lift_screen.dart:601", wraps={"Per body weight": "Per body|weight"})
seg("seg.lift2", ["Weight", "Per body weight"], 32, "exercises/lift_screen.dart:601")
seg("seg.span", ["Day", "Week", "Month"], 32, "exercises/exercises_screen.dart:646")
seg("seg.year", ["Lifting", "Stretch", "Cardio", "All"], 64, "home/year_chart.dart:65")
seg("seg.muscles", ["Sets", "Recovery", "Untrained"], 64, "home/muscles_card.dart:188")
seg("seg.gender", ["Male", "Female"], 32, "onboarding/onboarding_screen.dart:207")
seg("seg.build", ["Athletic", "Bodybuilder", "Normal"], 32, "onboarding/onboarding_screen.dart:213")
seg("seg.history", ["Week", "Month", "All"], 32, "history/history_screen.dart:361")
seg("seg.theme", ["Light", "Dark", "System"], 32, "settings_ui/settings_screen.dart:893", glyph=True)
cells("tab.bar", ["Home", "Progress", "Exercises", "Account"], "tabLabel", F(1, 5), F(-16), "ui/components.dart:1844")

TRACK_ROOM = F(88, 360)
for site, labels, src in (
    ("track.main", ["Cardio", "Stretch", "Workout", "Food", "Weight"], "app/track_menu.dart:124"),
    ("track.sub", ["Quick set", "Program", "Top sets"], "app/track_menu.dart:262"),
):
    for l in labels:
        label(site, l, src)
        for s in SCALES:
            item(site, "track", l, "footnote", 500, s, TRACK_ROOM, -8, src)

PILLS = [
    ("pill.photos", "Choose photo", "Take photo", False, "account/progress_photos.dart:465", 40, 12),
    ("pill.weighin", "Delete weigh-in", "Save 1000.0 lb", False, "exercises/weigh_in.dart:208", 40, 12),
    ("pill.cardio", "Cancel", "Delete session", False, "cardio/cardio_screen.dart:271", 40, 12),
    ("pill.cardio2", "Cancel", "Discard session", False, "cardio/cardio_screen.dart:271", 40, 12),
    ("pill.lift", "Add to program", "Quick log", True, "exercises/lift_screen.dart:211", 32, 8),
    ("pill.meal", "Delete meal", "Save meal", False, "food_ui/meal_sheet.dart:577", 40, 12),
    ("pill.mealsheet", "Cancel", "Save", False, "food_ui/meal_sheet.dart:726", 40, 12),
    ("pill.mealdel", "Cancel", "Delete meal", False, "food_ui/food_screen.dart:530", 40, 12),
    ("pill.photodel", "Cancel", "Remove photo", False, "food_ui/food_screen.dart:544", 40, 12),
    ("pill.camera", "Discard", "Keep 99 photos", False, "food_ui/food_camera.dart:226", 40, 12),
    ("pill.camera1", "Discard", "Keep photo", False, "food_ui/food_camera.dart:226", 40, 12),
    ("pill.scan", "Cancel", "Scan barcode", False, "food_ui/scan_sheet.dart:142", 40, 12),
    ("pill.scan2", "Take photo", "Scan again", False, "food_ui/scan_sheet.dart:175", 40, 12),
    ("pill.scanrm", "Cancel", "Remove food", False, "food_ui/scan_sheet.dart:219", 40, 12),
    ("pill.scanrm2", "Remove food", "Done", False, "food_ui/scan_sheet.dart:244", 40, 12),
    ("pill.start", "Cancel", "Start", False, "home/hold_timer.dart:213", 40, 12),
    ("pill.stop", "Cancel", "Next side", False, "home/hold_timer.dart:215", 40, 12),
    ("pill.stop2", "Cancel", "Stop", False, "home/hold_timer.dart:215", 40, 12),
    ("pill.send", "Cancel", "Send request", False, "social/social_sheets.dart:58", 40, 12),
    ("pill.sending", "Cancel", "Accepting…", False, "social/social_sheets.dart:58", 40, 12),
    ("pill.savename", "Cancel", "Save name", False, "social/social_sheets.dart:82", 40, 12),
    ("pill.accept", "Cancel", "Accept", False, "social/social_sheets.dart:98", 40, 12),
    ("pill.rmfriend", "Cancel", "Remove friend", False, "social/social_sheets.dart:106", 40, 12),
    ("pill.decline", "Cancel", "Decline", False, "social/social_sheets.dart:119", 40, 12),
    ("pill.routine", "Cancel", "Delete routine", False, "stretch_ui/routine_screen.dart:308", 40, 12),
    ("pill.create", "Cancel", "Create", False, "workout/pickers.dart:108", 40, 12),
    ("pill.resume", "Resume workout", "End workout", False, "workout/flow.dart:488", 40, 12),
    ("pill.restore", "Cancel", "Restore backup", False, "account/account_rows.dart:294", 40, 12),
    ("pill.replace", "Cancel", "Replace backup", False, "account/account_rows.dart:294", 40, 12),
    ("pill.delbackup", "Cancel", "Delete backup", False, "account/account_rows.dart:294", 40, 12),
    ("pill.delaccount", "Cancel", "Delete account", False, "account/account_rows.dart:294", 40, 12),
    ("pill.delworkout", "Cancel", "Delete workout", False, "history/deletes.dart:127", 40, 12),
    ("pill.delexercise", "Cancel", "Delete exercise", False, "history/deletes.dart:127", 40, 12),
    ("pill.delweighin", "Cancel", "Delete weigh-in", False, "history/deletes.dart:127", 40, 12),
    ("pill.delprogram", "Cancel", "Delete program", False, "settings_ui/program_screens.dart:754", 40, 12),
    ("pill.addday", "Cancel", "Add day", False, "settings_ui/program_screens.dart:754", 40, 12),
    ("pill.delday", "Cancel", "Delete day", False, "settings_ui/program_screens.dart:754", 40, 12),
]
for site, a, b, glyph, src, inset, gap in PILLS:
    g = 26 if glyph else 0
    label(site, a, src)
    label(site, b, src)
    for s in SCALES:
        for lab, gl in ((a, g), (b, 0)):
            item(site, "line", lab, "headline", 600, s, F(1, 2), F(-inset - gap, 2) - 40 - gl, src)
            for ws in words(lab):
                item(site, "word", ws, "headline", 600, s, 1, -inset - 40 - gl, src)

BARS = [
    ("bar.addphoto", ["Add photo+", "Compare"], "account/progress_photos.dart:547"),
    ("bar.pick", ["Cancel", "Compare"], "account/progress_photos.dart:547"),
    ("bar.viewer1", ["Delete+"], "account/progress_photos.dart:744"),
    ("bar.cardio", ["Back to workout"], "cardio/cardio_screen.dart:332"),
    ("bar.cardio2", ["Start cardio"], "cardio/cardio_screen.dart:332"),
    ("bar.stop", ["Discard cardio", "Stop cardio"], "cardio/cardio_screen.dart:537"),
    ("bar.camera", ["Take photo+", "Done"], "food_ui/food_camera.dart:198"),
    ("bar.food", ["Take photo+", "Choose photo+"], "food_ui/food_screen.dart:691"),
    ("bar.setup", ["Restore log", "Start program"], "settings_ui/setup_screen.dart:58"),
    ("bar.skip", ["Skip", "Save 1000.0 lb"], "onboarding/onboarding_screen.dart:563"),
    ("bar.skip2", ["Skip", "Continue"], "onboarding/onboarding_screen.dart:298"),
    ("bar.finish", ["Finish setup"], "onboarding/onboarding_screen.dart:272"),
    ("bar.gym", ["Save pass"], "account/gym_pass_ui.dart:378"),
    ("bar.routine", ["Start routine"], "stretch_ui/routine_screen.dart:84"),
    ("bar.player", ["Log routine"], "stretch_ui/player_screen.dart:140"),
    ("bar.topsets", ["Cancel"], "workout/top_sets.dart:153"),
    ("bar.end", ["End workout"], "workout/session.dart:185"),
]
for site, labs, src in BARS:
    for lab in labs:
        g = 26 if lab.endswith("+") else 0
        lab = lab.rstrip("+")
        label(site, lab, src)
        for ws in words(lab):
            if len(labs) == 2:
                for s in SCALES[:2]:
                    item(site, "half", ws, "headline", 600, s, F(1, 2), F(-44, 2) - 40 - g, src)
                item(site, "word", ws, "headline", 600, F(2), 1, -32 - 40 - g, src)
            else:
                for s in SCALES:
                    item(site, "word", ws, "headline", 600, s, 1, -32 - 40 - g, src)

BESIDE = [
    ("beside.body", "Body weight", "headline", "exercises/exercises_screen.dart:486"),
    ("beside.body", "7-day average 1000.0 lb", "footnote", "exercises/exercises_screen.dart:486"),
    ("beside.body", "No weigh-ins yet", "footnote", "exercises/exercises_screen.dart:486"),
    ("beside.strength", "Strength", "headline", "exercises/exercises_screen.dart:532"),
    ("beside.strength", "Total 99999 lb among lifters like you", "footnote", "exercises/exercises_screen.dart:532"),
    ("beside.strength", "Your lifts among lifters like you", "footnote", "exercises/exercises_screen.dart:532"),
    ("beside.duration", "Duration", "body", "history/history_screen.dart:908"),
    ("beside.after", "After the last set", "body", "history/history_screen.dart:939"),
]
BESIDE += [
    ("beside.pagerow", t, "body", "settings_ui/rows.dart:121")
    for t in ("Account", "Program", "Lifting", "Goals", "Stretching", "Reminders", "Appearance", "Advanced", "Exercises per workout")
]
for site, text, style, src in BESIDE:
    label(site, text, src)
    for ws in words(text):
        for s in SCALES:
            item(site, "word", ws, style, 400, s, 1, -100, src)

for s in SCALES:
    item("fixed.you", "fixed", "You", "footnote", 400, s, 0, 56, "social/friend_screen.dart:247")
    item("fixed.lead", "fixed", "Lead", "footnote", 400, s, 0, 64, "social/friend_screen.dart:268")
    item("fixed.value", "fixed", "50", "body", 400, s, 0, 56, "settings_ui/program_screens.dart:671")
    item("fixed.value", "fixed", "10", "body", 400, s, 0, 56, "settings_ui/program_screens.dart:671")
for t in ("80.0", "400.0", "1000.0"):
    item("fixed.display", "fit", t, "display", 600, 1, 1, -120, "onboarding/onboarding_screen.dart:593")


def chars_of(texts):
    cs = set("0123456789 .-…")
    for t in texts:
        cs |= set(t)
    return sorted(cs)


def pairs_of(texts):
    ps = {(a, b) for t in texts for a, b in zip(t, t[1:])}
    ps |= set(itertools.product("0123456789.", repeat=2))
    return sorted(ps)


class Shaper:
    def __init__(self):
        self.font = hb.Font(hb.Face(hb.Blob.from_file_path(str(FONT))))
        self.font.scale = (UPEM * SCALE, UPEM * SCALE)

    def run(self, wt, text, **feat):
        self.font.set_variations({"wght": wt, "wdth": 100})
        b = hb.Buffer()
        b.add_str(text)
        b.guess_segment_properties()
        hb.shape(self.font, b, feat)
        return [(i.codepoint, p.x_advance) for i, p in zip(b.glyph_infos, b.glyph_positions)]


def parts(kind, text):
    return text.split("|") if kind == "wrap" else [text]


def build():
    texts = sorted({t for i in ITEMS for t in parts(i[1], i[2])})
    cs, ps = chars_of(texts), pairs_of(texts)
    sh = Shaper()
    adv, kern = {}, {}
    font = TTFont(str(FONT))
    for wt in WEIGHTS:
        inst = instancer.instantiateVariableFont(TTFont(str(FONT)), {"wght": wt, "wdth": 100})
        cmap, hmtx = inst.getBestCmap(), inst["hmtx"]
        adv[wt] = {}
        for c in cs:
            run = sh.run(wt, c, liga=False, kern=False)
            assert len(run) == 1, (wt, c)
            a = run[0][1]
            assert abs(a / SCALE - hmtx[cmap[ord(c)]][0]) <= 1, ("instancer advance differs", wt, c, a / SCALE, hmtx[cmap[ord(c)]][0])
            adv[wt][c] = a
        kern[wt] = {}
        for a, b in ps:
            pair = a + b
            with_k = sh.run(wt, pair, liga=False, kern=True)
            without = sh.run(wt, pair, liga=False, kern=False)
            assert len(with_k) == 2
            kern[wt][(a, b)] = with_k[0][1] - without[0][1]
            assert with_k[1][1] == without[1][1] == adv[wt][b], (wt, pair)
    for wt in WEIGHTS:
        for p in itertools.product("0123456789", repeat=2):
            assert kern[wt][p] == 0, ("digit pair kerns", wt, p)
    return adv, kern


def model(adv, kern, wt, text):
    return sum(adv[wt][c] for c in text) + sum(kern[wt][(a, b)] for a, b in zip(text, text[1:]))


def crosscheck(adv, kern):
    sh = Shaper()
    seen = set()
    worst = 0
    for site, kind, whole, style, wt, scale, m, c, src in ITEMS:
        size, _, em, tnum = STYLES[style]
        for text in parts(kind, whole):
            key = (text, wt, em == 0, tnum)
            if key in seen:
                continue
            seen.add(key)
            run = sh.run(wt, text, liga=em == 0, tnum=tnum)
            total = sum(a for _, a in run)
            assert total == model(adv, kern, wt, text), ("HarfBuzz disagrees with the table model", site, text, style, wt, total, model(adv, kern, wt, text), run)
    return len(seen)


def width(adv, kern, text, style, wt, scale, d=0):
    size, _, em, _ = STYLES[style]
    u = sum(adv[wt][c] + d for c in text) + sum(kern[wt][(a, b)] + d for a, b in zip(text, text[1:]))
    return F(u, SCALE) * (size * scale + F(d, 64)) / UPEM + len(text) * em * size


def verdicts(adv, kern):
    findings, stacked, borderline, fallbacks, bars = [], set(), set(), [], set()
    for site, kind, text, style, wt, scale, m, c, src in ITEMS:
        box = m * 320 + c
        for t in text.split(" ") if kind == "track" else parts(kind, text):
            hi, lo = (width(adv, kern, t, style, wt, scale, d) for d in (1, -1))
            if kind == "oneline":
                assert lo > box, ("a wrapped label fits one line", site, t)
                continue
            if kind in ("glyph", "half"):
                assert (hi <= box) == (lo <= box), ("the verdict depends on the 1/64 slack", site, t)
                if hi > box:
                    (fallbacks.append((site, text, scale)) if kind == "glyph" else bars.add((site, scale)))
                continue
            if kind == "line":
                if lo > box:
                    stacked.add((site, scale))
                elif hi > box:
                    borderline.add((site, scale))
                continue
            if kind != "track":
                assert (hi <= box) == (lo <= box), ("the verdict depends on the 1/64 slack", site, t, float(lo), float(hi), float(box))
            if kind in ("cell", "word", "fixed", "wrap", "fit") and hi > box:
                findings.append((site, text, scale))
            elif kind == "track":
                wrap = max(box, max(width(adv, kern, x, style, wt, scale, 1) for x in text.split(" ")))
                assert hi <= wrap
    return findings, sorted(stacked), sorted(borderline - stacked), fallbacks, sorted(bars)


def lean_char(c):
    if c.isalnum() and c.isascii() or c in " .-…":
        return f"'{c}'"
    raise SystemExit(f"no Lean literal for {c!r}")


def lean_str(s):
    if '"' in s or "\\" in s:
        raise SystemExit(f"cannot quote {s!r}")
    return f'"{s}"'


def q(x):
    x = F(x)
    return f"({x.numerator} : ℚ) / {x.denominator}"


def emit(adv, kern):
    o = io.StringIO()
    w = o.write
    w("-- @generated by proofs/tools/font_data.py\n")
    w("import RepsilonProofs.Font.Model\n\nnamespace Repsilon.Font\n\n")
    w("def advances : List (ℕ × List (Char × ℤ)) := [\n")
    for wt in WEIGHTS:
        w(f"  ({wt}, [\n")
        for c, a in adv[wt].items():
            w(f"    ({lean_char(c)}, {a}),\n")
        w("  ]),\n")
    w("]\n\n")
    w("def kerns : List (ℕ × List ((Char × Char) × ℤ)) := [\n")
    for wt in WEIGHTS:
        w(f"  ({wt}, [\n")
        for (a, b), k in kern[wt].items():
            w(f"    (({lean_char(a)}, {lean_char(b)}), {k}),\n")
        w("  ]),\n")
    w("]\n\n")
    w("def styles : List Style := [\n")
    for n, (size, wt, em, tnum) in STYLES.items():
        w(f'  {{ name := "{n}", size := {q(size)}, wt := {wt}, em := {q(em)}, tnum := {str(tnum).lower()} }},\n')
    w("]\n\n")
    w("def items : List Item := [\n")
    for site, kind, text, style, wt, scale, m, c, src in ITEMS:
        w(
            f'  {{ site := "{site}", kind := "{kind}", text := {lean_str(text)}, style := "{style}", wt := {wt}, '
            f"scale := {q(scale)}, m := {q(m)}, c := {q(c)} }},\n"
        )
    w("]\n\n")
    findings, stacked, borderline, fallbacks, bars = verdicts(adv, kern)
    w("def findings : List (String \u00d7 String \u00d7 \u211a) := [\n")
    for site, text, scale in findings:
        w(f"  ({lean_str(site)}, {lean_str(text)}, {q(scale)}),\n")
    w("]\n\ndef stacked : List (String \u00d7 \u211a) := [\n")
    for site, scale in stacked:
        w(f"  ({lean_str(site)}, {q(scale)}),\n")
    w("]\n\ndef borderline : List (String \u00d7 \u211a) := [\n")
    for site, scale in borderline:
        w(f"  ({lean_str(site)}, {q(scale)}),\n")
    w("]\n\ndef fallbacks : List (String \u00d7 String \u00d7 \u211a) := [\n")
    for site, text, scale in fallbacks:
        w(f"  ({lean_str(site)}, {lean_str(text)}, {q(scale)}),\n")
    w("]\n\ndef barStacks : List (String \u00d7 \u211a) := [\n")
    for site, scale in bars:
        w(f"  ({lean_str(site)}, {q(scale)}),\n")
    w("]\n\ndef labels : List (String \u00d7 String \u00d7 String) := [\n")
    for site, text, src in LABELS:
        w(f"  ({lean_str(site)}, {lean_str(text)}, {lean_str(src)}),\n")
    w("]\n\nend Repsilon.Font\n")
    return o.getvalue()


def main():
    adv, kern = build()
    n = crosscheck(adv, kern)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(emit(adv, kern))
    print(f"wrote {OUT.relative_to(ROOT)}: {len(ITEMS)} items, {n} strings cross-checked against HarfBuzz")


if __name__ == "__main__":
    main()
