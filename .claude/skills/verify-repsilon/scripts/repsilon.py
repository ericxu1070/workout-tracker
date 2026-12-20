#!/usr/bin/env python3
"""Drive the Repsilon debug app on a device over adb and keep the evidence of each step.

Run `repsilon.py --help` for the commands. Every command that writes evidence needs RUN, the run's folder.
"""
import argparse
import collections
import datetime
import json
import os
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET
from pathlib import Path

PKG = "dev.gzclp.tracker.debug"
ACTIVITY = f"{PKG}/dev.gzclp.tracker.MainActivity"
LOG = "files/gzclp-log.jsonl"
REMOTE_XML = "/sdcard/verify-repsilon.xml"
ABSENT = "__no_log__"
PRE_RESET = "pre-reset-log"


def adb(*args, text=True, check=True):
    r = subprocess.run(["adb", *args], capture_output=True, text=text)
    if check and r.returncode != 0:
        sys.exit(f"adb {' '.join(args)} failed: {(r.stderr or r.stdout)!s}".strip())
    return r.stdout


def run_dir():
    d = os.environ.get("RUN")
    if not d:
        sys.exit("Set RUN to the run's evidence folder: eval \"$(repsilon.py start)\"")
    Path(d).mkdir(parents=True, exist_ok=True)
    return Path(d)


def step_path(name, ext):
    p = run_dir() / f"{name}.{ext}"
    p.parent.mkdir(parents=True, exist_ok=True)
    return p


def read_log():
    r = subprocess.run(["adb", "exec-out", "run-as", PKG, "sh", "-c", f"cat {LOG} 2>/dev/null || echo {ABSENT}"], capture_output=True)
    out = r.stdout.decode()
    if r.returncode != 0 or out.startswith("run-as:"):
        sys.exit(f"Could not read {PKG}'s log: {(r.stderr.decode() + out).strip()}")
    return None if out.strip() == ABSENT else out


def nodes(xml_text):
    out = []
    for n in ET.fromstring(xml_text).iter("node"):
        m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.get("bounds", ""))
        if not m:
            continue
        x1, y1, x2, y2 = map(int, m.groups())
        out.append({
            "text": n.get("text", ""), "desc": n.get("content-desc", ""),
            "rid": n.get("resource-id", ""), "clickable": n.get("clickable") == "true",
            "pkg": n.get("package", ""), "cls": n.get("class", ""), "x": (x1 + x2) // 2, "y": (y1 + y2) // 2, "bounds": n.get("bounds"),
        })
    return out


def dump_xml():
    adb("shell", "input", "keyevent", "KEYCODE_WAKEUP")
    for _ in range(10):
        r = subprocess.run(["adb", "shell", "uiautomator", "dump", REMOTE_XML], capture_output=True, text=True)
        if "dumped to" in r.stdout:
            return adb("exec-out", "cat", REMOTE_XML)
        time.sleep(1)
    sys.exit(f"uiautomator dump failed: {r.stdout}{r.stderr}")


def matches(node, handle):
    if handle.startswith("@"):
        return node["cls"].endswith("." + handle[1:]) and node["clickable"]
    names = (node["text"], node["desc"], node["rid"])
    if handle.startswith("~"):
        rx = re.compile(handle[1:])
        return any(rx.fullmatch(name) for name in names)
    return handle in names


def find(xml_text, handle, index, any_app=False):
    hits = [n for n in nodes(xml_text) if matches(n, handle) and (any_app or n["pkg"] == PKG)]
    return hits[index] if len(hits) > index else None


def describe(n):
    rid = f" resource-id={n['rid']!r}" if n["rid"] else ""
    return f"text={n['text']!r} desc={n['desc']!r}{rid} at {n['x']},{n['y']}"


def summary(xml_text):
    lines = []
    for n in nodes(xml_text):
        if n["text"] or n["desc"] or n["rid"]:
            mark = "*" if n["clickable"] else " "
            lines.append(f"{mark} {describe(n)}")
    return "\n".join(lines)


def screen_size():
    m = re.search(r"(\d+)x(\d+)", adb("shell", "wm", "size").splitlines()[-1])
    return int(m.group(1)), int(m.group(2))


def cmd_start(a):
    stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    root = Path(a.root or Path.home() / ".cache/verify-repsilon").expanduser().resolve()
    d = root / stamp
    d.mkdir(parents=True, exist_ok=True)
    (d / ".gitignore").write_text(f"{PRE_RESET}.jsonl\n.mark\n")
    print(f"export RUN={d}")


def cmd_doctor(a):
    ok = True
    devices = [l.split() for l in adb("devices", "-l").splitlines()[1:] if l.strip()]
    serial = os.environ.get("ANDROID_SERIAL")
    ready = [d for d in devices if d[1] == "device" and (serial is None or d[0] == serial)]
    print(f"devices: {[' '.join(d) for d in devices] or 'none'}")
    if len(ready) != 1:
        print("FAIL: need exactly one ready device; set ANDROID_SERIAL when several are attached")
        sys.exit(1)
    emulator = ready[0][0].startswith("emulator-") or adb("shell", "getprop", "ro.kernel.qemu").strip() == "1"
    device = f"{ready[0][0]} {adb('shell', 'getprop', 'ro.product.model').strip()} Android {adb('shell', 'getprop', 'ro.build.version.release').strip()} {'emulator' if emulator else 'real phone'}"
    print(f"device: {device}")
    if os.environ.get("RUN"):
        (run_dir() / "device.txt").write_text(device + "\n" + adb("devices", "-l"))
    if serial is None:
        print(f"WARN: export ANDROID_SERIAL={ready[0][0]} before any command that changes the device")
    if a.phone and emulator:
        print("FAIL: --phone needs a real phone, and this is an emulator")
        ok = False
    pkg = adb("shell", "dumpsys", "package", PKG)
    version = re.search(r"versionName=(\S+)", pkg)
    if not version:
        print(f"FAIL: {PKG} is not installed: follow Launch step 3 in verify-repsilon/SKILL.md")
        ok = False
    else:
        stamp = re.search(r"lastUpdateTime=(.+)", pkg)
        print(f"debug app: {PKG} {version.group(1)}, installed {stamp.group(1).strip() if stamp else '?'}")
    power = adb("shell", "dumpsys", "power")
    awake = "mWakefulness=Awake" in power
    locked = re.search(r"mShowingLockscreen=true|isKeyguardShowing=true|mDreamingLockscreen=true", adb("shell", "dumpsys", "window") + power)
    print(f"screen: {'awake' if awake else 'asleep'}, {'locked' if locked else 'unlocked'}")
    if not awake or locked:
        print("FAIL: wake and unlock the phone (adb shell input keyevent KEYCODE_WAKEUP, then unlock by hand)")
        ok = False
    focus = re.search(r"mCurrentFocus=.*\{[^}]*\s(\S+)\}", adb("shell", "dumpsys", "window"))
    print(f"focused window: {focus.group(1) if focus else '?'}")
    if version:
        log = read_log()
        print(f"debug log: {'absent' if log is None else str(len(log.splitlines())) + ' lines'}")
    sys.exit(0 if ok else 1)


def save_log(name):
    log = read_log()
    p = step_path(name, "jsonl")
    p.write_text(log or "")
    print(f"saved {p} ({'no log on device' if log is None else str(len(log.splitlines())) + ' lines'})")
    return log


def real_phone():
    serial = os.environ.get("ANDROID_SERIAL")
    if not serial:
        sys.exit("Set ANDROID_SERIAL to the phone's serial from `adb devices` first")
    return not serial.startswith("emulator-") and adb("shell", "getprop", "ro.kernel.qemu").strip() != "1"


def cmd_reset(a):
    real_phone()
    if (run_dir() / f"{PRE_RESET}.jsonl").exists():
        sys.exit(f"{run_dir()}/{PRE_RESET}.jsonl exists: this RUN already reset once, and a second reset would replace that copy. Run `eval \"$(repsilon.py start)\"` for a fresh RUN.")
    pkg = adb("shell", "pm", "list", "packages", PKG)
    if f"package:{PKG}\n" in pkg + "\n":
        save_log(PRE_RESET)
        out = adb("shell", "pm", "clear", PKG).strip()
        if out != "Success":
            sys.exit(f"pm clear {PKG}: {out}")
        print(f"cleared {PKG}")
    else:
        sys.exit(f"{PKG} is not installed: follow Launch step 3 in verify-repsilon/SKILL.md")
    (run_dir() / ".mark").write_text("0")
    cmd_launch(a)


def cmd_launch(a):
    adb("shell", "input", "keyevent", "KEYCODE_WAKEUP")
    print(adb("shell", "am", "start", "-W", "-n", ACTIVITY).strip().splitlines()[-1])


def cmd_dump(a):
    xml = dump_xml()
    if a.step:
        step_path(a.step, "xml").write_text(xml)
    print(summary(xml))


def cmd_shot(a):
    r = subprocess.run(["adb", "exec-out", "screencap", "-p"], capture_output=True)
    if r.returncode != 0 or not r.stdout.startswith(b"\x89PNG"):
        sys.exit(f"screencap failed (exit {r.returncode}, {len(r.stdout)} bytes): {r.stderr.decode().strip()}")
    p = step_path(a.step, "png")
    p.write_bytes(r.stdout)
    print(f"saved {p}")


def locate(a):
    w, h = screen_size()
    deadline = time.time() + a.wait
    swipes = 0
    while True:
        xml = dump_xml()
        hit = find(xml, a.handle, a.index, a.any_app)
        if hit or (time.time() > deadline and swipes >= a.scroll):
            break
        if swipes < a.scroll:
            adb("shell", "input", "swipe", str(w // 2), str(h * 7 // 10), str(w // 2), str(h * 3 // 10), "300")
            swipes += 1
        time.sleep(0.7)
    if a.step:
        step_path(a.step, "xml").write_text(xml)
    if not hit and getattr(a, "optional", False):
        print(f"not shown, skipped: {a.handle!r}")
        return None
    if not hit:
        print(summary(xml))
        sys.exit(f"FAIL: no {'' if a.any_app else PKG + ' '}node with text, content-desc or resource-id {a.handle!r} (index {a.index})")
    return hit


def cmd_tap(a):
    hit = locate(a)
    if not hit:
        return
    adb("shell", "input", "tap", str(hit["x"]), str(hit["y"]))
    print(f"tapped {describe(hit)}")
    time.sleep(a.settle)


def cmd_see(a):
    hit = locate(a)
    print(f"seen {describe(hit)}")


def cmd_type(a):
    adb("shell", "input", "text", a.text.replace(" ", "%s"))
    time.sleep(0.4)


def cmd_swipe(a):
    w, h = screen_size()
    adb("shell", "input", "swipe", str(w // 2), str(h * 7 // 10), str(w // 2), str(h * 3 // 10), "300")
    time.sleep(1)


def cmd_key(a):
    adb("shell", "input", "keyevent", a.key)
    time.sleep(0.4)


def cmd_log_since(a):
    mark_file = run_dir() / ".mark"
    start = int(mark_file.read_text()) if mark_file.exists() else 0
    log = read_log() or ""
    lines = [l for l in log.splitlines() if l.strip()]
    new = lines[start:]
    p = step_path(a.name, "jsonl")
    p.write_text("".join(l + "\n" for l in new))
    mark_file.write_text(str(len(lines)))
    types = [json.loads(l).get("type") for l in new]
    print(f"saved {p}: {len(new)} new lines, types {dict(collections.Counter(types))}")
    missing = [t for t in a.expect if t not in types]
    if missing:
        sys.exit(f"FAIL: no new {missing} line")


def cmd_mark(a):
    log = read_log() or ""
    n = len([l for l in log.splitlines() if l.strip()])
    (run_dir() / ".mark").write_text(str(n))
    print(f"mark at line {n}")


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    sub = ap.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("start", help="make a run folder; prints `export RUN=...` for eval")
    s.add_argument("--root", help="parent folder, default ~/.cache/verify-repsilon")
    s.set_defaults(f=cmd_start)
    s = sub.add_parser("doctor", help="read-only: one device, debug app installed, screen awake and unlocked")
    s.add_argument("--phone", action="store_true", help="fail unless the device is a real phone, not an emulator")
    s.set_defaults(f=cmd_doctor)
    sub.add_parser("reset", help="copy the debug log into RUN, then pm clear the debug app, then launch it").set_defaults(f=cmd_reset)
    sub.add_parser("launch", help="wake the screen and start the debug app").set_defaults(f=cmd_launch)
    s = sub.add_parser("dump", help="print the screen's text, content-desc and resource-id nodes; with a step, save the XML")
    s.add_argument("step", nargs="?")
    s.set_defaults(f=cmd_dump)
    s = sub.add_parser("shot", help="save a screenshot as RUN/<step>.png")
    s.add_argument("step")
    s.set_defaults(f=cmd_shot)
    for name, f, h in (("tap", cmd_tap, "tap the node whose text, content-desc or resource-id is HANDLE"), ("see", cmd_see, "require a node whose text, content-desc or resource-id is HANDLE")):
        s = sub.add_parser(name, help=f"{h}; a leading ~ makes HANDLE a regex; saves the XML it read as RUN/<step>.xml")
        s.add_argument("step")
        s.add_argument("handle")
        s.add_argument("--index", type=int, default=0, help="which match, from the top")
        s.add_argument("--wait", type=float, default=6, help="seconds to keep looking")
        s.add_argument("--scroll", type=int, default=0, help="swipe up at most this many times while looking")
        s.add_argument("--settle", type=float, default=1.0, help="seconds to wait after the tap")
        s.add_argument("--any-app", action="store_true", help="also match nodes outside the debug app, such as a permission dialog")
        if name == "tap":
            s.add_argument("--optional", action="store_true", help="succeed without tapping when HANDLE does not show within --wait")
        s.set_defaults(f=f)
    s = sub.add_parser("type", help="type into the focused field")
    s.add_argument("text")
    s.set_defaults(f=cmd_type)
    sub.add_parser("swipe", help="swipe the page up once, like a user scrolling").set_defaults(f=cmd_swipe)
    s = sub.add_parser("key", help="send a key event, such as KEYCODE_ENTER")
    s.add_argument("key")
    s.set_defaults(f=cmd_key)
    sub.add_parser("mark", help="remember the log's current length").set_defaults(f=cmd_mark)
    s = sub.add_parser("log-since", help="save the log lines added since the mark as RUN/<name>.jsonl, then move the mark")
    s.add_argument("name")
    s.add_argument("--expect", action="append", default=[], help="fail unless a new line has this type")
    s.set_defaults(f=cmd_log_since)
    a = ap.parse_args()
    if a.cmd not in ("start", "doctor"):
        one_device()
    a.f(a)


def one_device():
    attached = [l.split()[0] for l in adb("devices").splitlines()[1:] if l.strip().endswith("device")]
    serial = os.environ.get("ANDROID_SERIAL")
    if serial and serial not in attached:
        sys.exit(f"ANDROID_SERIAL={serial} is not attached and ready: {attached}")
    if not serial and len(attached) != 1:
        sys.exit(f"{len(attached)} devices ready {attached}: export ANDROID_SERIAL to choose one")


if __name__ == "__main__":
    main()
