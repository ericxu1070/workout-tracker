#!/usr/bin/env -S uv run --script
"""Render the stretch coach's phrases in its recorded ElevenLabs voices (ADR 69).

Usage, from the repo root with Flutter's Dart on PATH (eval "$(mise env -s bash)"):
    uv run tools/render_coach_voice.py --dry-run
    set -a; . ~/.config/elevenlabs/repsilon.env; set +a; uv run tools/render_coach_voice.py

The phrases come from flutter/lib/stretch/coach_lines.dart, through flutter/tool/coach_lines.dart.
Each clip is trimmed of silence at both ends and written as Ogg Opus, mono, at --bitrate, to
flutter/assets/voice/<voice>/<slug>.ogg. flutter/assets/voice/manifest.json keeps a hash of each
clip's voice, model, settings and text, so a re-run renders only what changed. The raw API audio is
kept in $XDG_CACHE_HOME/repsilon-voice, so --reencode (after a bitrate change) spends nothing.
The key is read only from ELEVENLABS_API_KEY. A run that would spend more than --limit characters
stops before calling the API.
"""
import argparse
import hashlib
import json
import os
import subprocess
import sys
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FLUTTER = ROOT / "flutter"
ASSETS = FLUTTER / "assets" / "voice"
MANIFEST = ASSETS / "manifest.json"
CACHE = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "repsilon-voice"

VOICES = {"brian": "nPczCjzI2devNBz1zQrb", "lily": "pFZP5JQG7iQjIQuC4Bku"}
MODEL = "eleven_multilingual_v2"
SETTINGS = {"stability": 0.6, "similarity_boost": 0.8, "style": 0.1}
TRIM = (
    "silenceremove=start_periods=1:start_threshold=-50dB:start_silence=0.02,"
    "areverse,silenceremove=start_periods=1:start_threshold=-50dB:start_silence=0.06,areverse"
)


def lines():
    out = subprocess.run(
        ["dart", "run", "tool/coach_lines.dart"], cwd=FLUTTER, capture_output=True, text=True, check=True
    ).stdout
    data = json.loads(out)
    missing = set(data["voices"]) ^ set(VOICES)
    if missing:
        sys.exit(f"The app's voices and this tool's differ: {sorted(missing)}")
    return data["lines"]


def clip_hash(voice, say):
    key = json.dumps([VOICES[voice], MODEL, SETTINGS, say], sort_keys=True)
    return hashlib.sha256(key.encode()).hexdigest()


def speak(voice, say, key):
    req = urllib.request.Request(
        f"https://api.elevenlabs.io/v1/text-to-speech/{VOICES[voice]}?output_format=mp3_44100_128",
        data=json.dumps({"text": say, "model_id": MODEL, "voice_settings": SETTINGS}).encode(),
        headers={"xi-api-key": key, "Content-Type": "application/json", "Accept": "audio/mpeg"},
    )
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return r.read()
    except urllib.error.HTTPError as e:
        sys.exit(f"ElevenLabs refused {voice} {say!r}: HTTP {e.code} {e.read()[:300].decode(errors='replace')}")


def encode(raw, ogg, bitrate):
    ogg.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        ["ffmpeg", "-v", "error", "-y", "-i", str(raw), "-af", TRIM, "-ac", "1",
         "-c:a", "libopus", "-b:a", bitrate, "-application", "voip", str(ogg)],
        check=True,
    )


def seconds(ogg):
    out = subprocess.run(
        ["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(ogg)],
        capture_output=True, text=True, check=True,
    ).stdout
    return float(out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true", help="print what a run would spend, and stop")
    ap.add_argument("--reencode", action="store_true", help="encode every clip again from the raw cache")
    ap.add_argument("--bitrate", default="32k")
    ap.add_argument("--limit", type=int, default=3000, help="the most characters one run may spend")
    a = ap.parse_args()

    manifest = json.loads(MANIFEST.read_text()) if MANIFEST.exists() else {}
    todo = []
    phrases = lines()
    for voice in VOICES:
        done = manifest.get(voice, {})
        for line in phrases:
            h = clip_hash(voice, line["say"])
            ogg = ASSETS / voice / f"{line['slug']}.ogg"
            if a.reencode or done.get(line["slug"], {}).get("hash") != h or not ogg.exists():
                todo.append((voice, line, h, ogg))
    spend = [t for t in todo if not (CACHE / f"{t[2]}.mp3").exists()]
    chars = sum(len(t[1]["say"]) for t in spend)
    print(f"{len(todo)} clips to write, {len(spend)} to render: {chars} characters to spend.")
    if chars > a.limit:
        sys.exit(f"Stopped: {chars} characters is over the limit of {a.limit}.")
    if a.dry_run or not todo:
        return
    key = os.environ.get("ELEVENLABS_API_KEY") if spend else ""
    if key is None:
        sys.exit("ELEVENLABS_API_KEY is not set.")

    CACHE.mkdir(parents=True, exist_ok=True)
    for voice, line, h, ogg in todo:
        raw = CACHE / f"{h}.mp3"
        if not raw.exists():
            raw.write_bytes(speak(voice, line["say"], key))
        encode(raw, ogg, a.bitrate)
        manifest.setdefault(voice, {})[line["slug"]] = {"words": line["words"], "say": line["say"], "hash": h}
        MANIFEST.write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n")
        print(f"{voice}/{ogg.name}  {seconds(ogg):.2f} s")

    total = sum(f.stat().st_size for f in ASSETS.glob("*/*.ogg"))
    print(f"Assets: {total / 1024:.0f} KiB for {len(list(ASSETS.glob('*/*.ogg')))} clips.")


if __name__ == "__main__":
    main()
