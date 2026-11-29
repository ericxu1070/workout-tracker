"""Download the public test photos.

  python3 fetch_testset.py candidates   search Openverse for every class, save candidates
  python3 fetch_testset.py fetch        download exactly the curated set in testset.json

Only licences that allow reuse anywhere (CC BY, CC BY-SA, CC0, public domain mark) are
searched, so any photo may appear in the PR grid with its credit. Images go to build/,
which git ignores.
"""
import json
import sys
import subprocess
import time
from concurrent.futures import ThreadPoolExecutor
import urllib.parse
from pathlib import Path

HERE = Path(__file__).parent
BUILD = HERE / "build"
UA = {"User-Agent": "food-eval-research/0.1 (offline model evaluation script)"}
LICENSES = "by,by-sa,cc0,pdm"

# class key -> Openverse queries. The two failure foods get more queries and more photos.
CLASSES = {
    "steak": ["ribeye steak", "rib eye steak", "entrecote steak", "grilled steak plate",
              "sirloin steak dinner", "t-bone steak", "new york strip steak", "steak dinner"],
    "purple yam": ["purple yam", "ube yam", "ube halaya", "purple sweet potato",
                   "okinawan sweet potato", "dioscorea alata", "ube root", "boiled purple yam"],
    "grilled chicken breast": ["grilled chicken breast"],
    "fried chicken": ["fried chicken"],
    "roast chicken": ["roast chicken"],
    "pork chop": ["pork chop"],
    "bacon": ["bacon strips"],
    "sausages": ["grilled sausages"],
    "hamburger": ["hamburger"],
    "salmon fillet": ["salmon fillet"],
    "sushi": ["sushi"],
    "shrimp": ["cooked shrimp"],
    "fish and chips": ["fish and chips"],
    "fried egg": ["fried egg"],
    "scrambled eggs": ["scrambled eggs"],
    "boiled egg": ["boiled eggs"],
    "omelette": ["omelette"],
    "white rice": ["bowl of white rice"],
    "fried rice": ["fried rice"],
    "bread": ["sliced bread loaf"],
    "toast": ["toast breakfast"],
    "oatmeal": ["oatmeal bowl"],
    "spaghetti": ["spaghetti"],
    "pancakes": ["pancakes"],
    "bagel": ["bagel"],
    "broccoli": ["broccoli"],
    "green salad": ["green salad"],
    "corn on the cob": ["corn on the cob"],
    "baked potato": ["baked potato"],
    "french fries": ["french fries"],
    "avocado": ["avocado"],
    "banana": ["banana"],
    "apple": ["apple fruit"],
    "orange": ["orange fruit"],
    "strawberries": ["strawberries"],
    "grapes": ["grapes"],
    "watermelon": ["watermelon slice"],
    "yogurt": ["yogurt bowl"],
    "cheese": ["cheese plate"],
    "milk": ["glass of milk"],
    "pizza": ["pizza"],
    "ramen": ["ramen"],
    "pho": ["pho"],
    "dumplings": ["dumplings"],
    "tacos": ["tacos"],
    "burrito": ["burrito"],
    "curry": ["chicken curry"],
    "pad thai": ["pad thai"],
    "bibimbap": ["bibimbap"],
    "lasagna": ["lasagna"],
    "falafel": ["falafel"],
    "biryani": ["biryani"],
    "coffee": ["cup of coffee"],
    "orange juice": ["orange juice glass"],
    "potato chips": ["potato chips"],
    "cookies": ["chocolate chip cookies"],
    "popcorn": ["popcorn"],
    "almonds": ["almonds"],
    "donut": ["donut"],
    "ice cream": ["ice cream"],
    "chocolate cake": ["chocolate cake slice"],
}
PER_QUERY = {"steak": 20, "purple yam": 20}


def get(url, tries=6):
    # curl, not urllib: Wikimedia's robot policy answers urllib with 429 for the same UA.
    r = subprocess.run(["curl", "-sSfL", "--max-time", "60", "--retry", str(tries - 1), "--retry-delay", "4",
                        "--retry-all-errors", "-A", UA["User-Agent"], url], capture_output=True)
    if r.returncode:
        raise OSError(r.stderr.decode().strip())
    return r.stdout


def image_url(r):
    """Wikimedia originals run to 10 MB; ask for its 1280 px rendering (a standard thumbnail step) instead."""
    url = r["url"].split("?")[0]
    pre = "https://upload.wikimedia.org/wikipedia/commons/"
    if url.startswith(pre) and (r.get("width") or 0) > 1280:
        path = url[len(pre):]
        url = f"{pre}thumb/{path}/1280px-{path.rsplit('/', 1)[1]}"
    return url


# Openverse finds few purple yam photos, so also take whole Commons categories for it.
COMMONS = {"purple yam": ["Dioscorea alata", "Ube in the Philippines", "Ube as food", "Ube halaya",
                          "Purple sweet potatoes"]}
FREE = ("cc by", "cc-by", "cc0", "public domain", "pd")


def commons(key):
    """Commons category files, one request at a time: its robot policy throttles bursts."""
    api = "https://commons.wikimedia.org/w/api.php?"
    found = []
    for cat in COMMONS.get(key, []):
        q = {"action": "query", "format": "json", "generator": "categorymembers", "gcmtitle": "Category:" + cat,
             "gcmtype": "file", "gcmlimit": 50, "prop": "imageinfo", "iiprop": "url|extmetadata",
             "iiurlwidth": 1280, "iilimit": 50}
        for page in json.loads(get(api + urllib.parse.urlencode(q)))["query"]["pages"].values():
            if "imageinfo" not in page:  # past the imageinfo batch limit; rare in these small categories
                continue
            info = page["imageinfo"][0]
            info["thumburl"] = info.get("thumburl", "").split("?")[0]
            meta = info.get("extmetadata", {})
            lic = meta.get("LicenseShortName", {}).get("value", "")
            if not lic.lower().startswith(FREE) or not info.get("thumburl", "").lower().endswith((".jpg", ".jpeg")):
                continue
            found.append({"id": str(page["pageid"]), "url": info["thumburl"], "license": lic, "license_version": "",
                          "creator": meta.get("Artist", {}).get("value", ""), "title": page["title"],
                          "foreign_landing_url": info["descriptionurl"], "source": "wikimedia", "query": cat})
        time.sleep(2)
    return found


def candidates():
    out = BUILD / "candidates"
    done = BUILD / "candidates.json"
    meta = json.loads(done.read_text()) if done.exists() else {}
    for key, queries in CLASSES.items():
        if key in meta:
            continue
        seen = []
        for q in queries:
            url = "https://api.openverse.org/v1/images/?" + urllib.parse.urlencode(
                {"q": q, "license": LICENSES, "page_size": PER_QUERY.get(key, 20), "mature": "false"})
            for r in json.loads(get(url))["results"]:
                if r["id"] in {s["id"] for s in seen} or min(r["width"] or 0, r["height"] or 0) < 300:
                    continue
                r["url"] = image_url(r)
                seen.append({k: r.get(k) for k in ("id", "url", "license", "license_version", "creator",
                                                    "title", "foreign_landing_url", "source")} | {"query": q})
            time.sleep(1)
        commons_start = len(seen)
        seen += [r for r in commons(key) if r["url"] not in {s["url"] for s in seen}]
        d = out / key
        d.mkdir(parents=True, exist_ok=True)
        for i in range(commons_start, len(seen)):  # serial and slow, see commons()
            f = d / f"{i:03d}.jpg"
            try:
                f.exists() or f.write_bytes(get(seen[i]["url"], tries=3))
                time.sleep(1.5)
            except Exception as e:
                print("skip", key, seen[i]["url"], e)
        def save(i):
            f = d / f"{i:03d}.jpg"
            if not f.exists():
                try:
                    f.write_bytes(get(seen[i]["url"], tries=2))
                except Exception as e:
                    print("skip", key, seen[i]["url"], e)
                    return
            seen[i]["file"] = str(f.relative_to(BUILD))

        with ThreadPoolExecutor(8) as pool:
            list(pool.map(save, range(len(seen))))
        meta[key] = [r for r in seen if "file" in r]
        print(key, len(meta[key]), flush=True)
        (BUILD / "candidates.json").write_text(json.dumps(meta, indent=1))


def fetch():
    test = json.loads((HERE / "testset.json").read_text())
    for item in test["images"]:
        f = BUILD / "images" / item["file"]
        if not f.exists():
            f.parent.mkdir(parents=True, exist_ok=True)
            f.write_bytes(get(item["url"]))
            time.sleep(1)  # Wikimedia throttles bursts
    print(len(test["images"]), "images in", BUILD / "images")


if __name__ == "__main__":
    {"candidates": candidates, "fetch": fetch}[sys.argv[1]]()
