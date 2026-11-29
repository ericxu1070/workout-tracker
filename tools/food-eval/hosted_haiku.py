"""Score a hosted model (Claude Haiku, through the local `claude` CLI) on a seeded sample.

python3 -I hosted_haiku.py

Sample: every steak and purple yam photo plus a seeded draw of the rest, 100 in all.
Each call sends 8 photos (downscaled to 768 px on the long side) and the plain label
list, and asks for the top three labels per photo as strict JSON. It stops at the first
usage-limit message. Ran through the CLI, not the API, so there is no per-call bill to
report; pricing.py prices the API route.
"""
import json
import random
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).parent
BUILD = HERE / "build"
OUT = BUILD / "results" / "haiku.json"
BATCH = 8
SAMPLE = 100

SYSTEM = ("You label food photos for a calorie log. Answer with JSON only, no prose, "
          "no code fence.")


def sample(images):
    fail = [i for i in images if i["class"] in ("steak", "purple yam")]
    rest = sorted((i for i in images if i not in fail), key=lambda i: i["file"])
    random.Random(0).shuffle(rest)
    return fail + rest[: SAMPLE - len(fail)]


def small(file):
    """Write a 768 px copy of build/images/<file> so a photo costs about 600 image tokens."""
    src = BUILD / "images" / file
    dst = BUILD / "haiku-in" / file.replace("/", "_")  # class in the name: every class has a 001.jpg
    if not dst.exists():
        dst.parent.mkdir(parents=True, exist_ok=True)
        subprocess.run(["magick", str(src), "-resize", "768x768>", "-quality", "85", str(dst)], check=True)
    return dst


def main():
    test = json.loads((HERE / "testset.json").read_text())
    labels = [l for l in (HERE / "labels_plain.txt").read_text().splitlines() if l and not l.startswith("#")]
    done = json.loads(OUT.read_text()) if OUT.exists() else {}
    todo = [i for i in sample(test["images"]) if i["file"] not in done]
    for b in range(0, len(todo), BATCH):
        batch = todo[b:b + BATCH]
        paths = [small(i["file"]) for i in batch]
        prompt = (
            "Read each image file below with the Read tool, then for each one pick the three labels "
            "from LABELS that best name the food in it, best first. Reply with one JSON object "
            "mapping the file number to a list of three labels copied exactly from LABELS.\n\n"
            + "\n".join(f"{n}: {p.resolve()}" for n, p in enumerate(paths, 1))
            + "\n\nLABELS:\n" + "\n".join(labels)
        )
        r = subprocess.run(
            ["claude", "-p", prompt, "--model", "haiku", "--system-prompt", SYSTEM,
             "--tools", "Read", "--allowedTools", "Read", "--disable-slash-commands",
             "--no-session-persistence", "--strict-mcp-config", "--setting-sources", "",
             "--output-format", "json"],
            capture_output=True, text=True, cwd=BUILD, timeout=600)
        text = r.stdout + r.stderr
        if "limit" in text.lower() and ("usage" in text.lower() or "rate" in text.lower()) and r.returncode:
            print("usage limit hit, stopping:", text[-300:])
            break
        try:
            meta = json.loads(r.stdout)
            body = meta["result"].strip().removeprefix("```json").removesuffix("```").strip()
            answer = json.loads(body[body.index("{"): body.rindex("}") + 1])
        except Exception as e:
            print("bad reply, skipping batch:", e, text[-400:])
            continue
        for n, item in enumerate(batch, 1):
            done[item["file"]] = [[l, 0.0] for l in answer.get(str(n), [])][:3]
        done.setdefault("_usage", []).append({k: meta.get(k) for k in ("total_cost_usd", "usage", "num_turns", "duration_ms")})
        OUT.write_text(json.dumps(done, indent=1))
        print(len(done) - 1, "photos scored", flush=True)


if __name__ == "__main__":
    sys.exit(main())
