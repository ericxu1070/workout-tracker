#!/usr/bin/env -S uv run -q --with tree-sitter-language-pack<2 python
"""Count, baseline, and ratchet code comments in a git repo.

  comments.py count    [PATH...]                 per-file comments and shed-able lines
  comments.py list     [PATH...]                 every non-exempt comment as file:line: text
  comments.py baseline [PATH...] [-o FILE]       write {file: comment_count} (default .comment-baseline.json)
  comments.py check    [PATH...] [-b FILE] [--update]
      fail if any file has more comments than its baseline (new files: 0);
      --update lowers the baseline to the current counts (never raises it).

Files come from `git ls-files` under PATH, so ignored and untracked files are skipped.
Shebangs, tool directives (lint/type suppressions, build tags, pragmas), license
headers, and doc comments (/** */, ///, //!) are exempt: they are code or published docs.
"""
import argparse, json, os, re, shutil, subprocess, sys
try:
    import tree_sitter_language_pack as tslp
except ModuleNotFoundError:
    if shutil.which("uv") and "COMMENTS_PY_UV" not in os.environ:
        os.execvpe("uv", ["uv", "run", "-q", "--with", "tree-sitter-language-pack<2", "python", __file__, *sys.argv[1:]], {**os.environ, "COMMENTS_PY_UV": "1"})
    sys.exit("comments.py needs tree-sitter-language-pack: run scripts/comments.py (its shebang uses uv), or install uv")
detect, get_parser = tslp.detect_language_from_path, tslp.get_parser

EXEMPT = re.compile(
    r"^#!|eslint-|@ts-|noqa|type:\s*ignore|pyright:|mypy:|ruff:|pylint:|nolint|NOLINT|"
    r"go:(build|generate|embed|linkname)|\+build|prettier-ignore|biome-ignore|istanbul ignore|"
    r"c8 ignore|v8 ignore|coding[:=]|SPDX-|[Cc]opyright|[Ll]icen[cs]e|rubocop:|shellcheck|"
    r"fmt: *(on|off|skip)|isort:|NOSONAR|webpack[A-Z]|@generated|@jsx|@flow|#\s*pragma|"
    r"swiftlint:|ktlint|@Suppress|clang-format|-\*-"
)
DOC = re.compile(r"^(/\*\*|///|//!)")


def files(paths):
    out = subprocess.run(["git", "ls-files", "-z", "--", *paths], capture_output=True, check=True).stdout
    return [f for f in out.decode().split("\0") if f]


def comments(path):
    """Yield (row, text, own_line) for each non-exempt comment, plus shed-able line count."""
    try:
        lang = detect(path)
        if not lang:
            return [], 0
        src = open(path, "rb").read()
        tree = get_parser(lang).parse(src)
    except Exception:
        return [], 0
    found, mask = [], bytearray(src)
    stack = [tree.root_node]
    while stack:
        n = stack.pop()
        if "comment" not in n.type:
            stack.extend(n.children)
            continue
        text = src[n.start_byte:n.end_byte].decode(errors="replace")
        if EXEMPT.search(text) or DOC.match(text):
            continue
        mask[n.start_byte:n.end_byte] = b" " * (n.end_byte - n.start_byte)
        found.append((n.start_point[0] + 1, text.splitlines()[0] if text else ""))
    shed = sum(1 for a, b in zip(src.split(b"\n"), bytes(mask).split(b"\n")) if a.strip() and not b.strip())
    return sorted(found), shed


def counts(paths):
    return {f: comments(f) for f in files(paths)}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("cmd", choices=["count", "list", "baseline", "check"])
    ap.add_argument("paths", nargs="*", default=["."])
    ap.add_argument("-b", "-o", dest="file", default=".comment-baseline.json")
    ap.add_argument("--update", action="store_true")
    a = ap.parse_args()
    data = counts(a.paths)

    if a.cmd == "count":
        rows = sorted(((len(c), s, f) for f, (c, s) in data.items() if c), reverse=True)
        for n, s, f in rows:
            print(f"{n:6} {s:6}  {f}")
        total_lines = sum(sum(1 for _ in open(f, "rb")) for f in data if data[f][0])
        print(f"{sum(r[0] for r in rows)} comments, {sum(r[1] for r in rows)} comment-only lines "
              f"would be shed, across {len(rows)} files ({total_lines} lines in those files)")
    elif a.cmd == "list":
        for f, (c, _) in data.items():
            for row, text in c:
                print(f"{f}:{row}: {text}")
    elif a.cmd == "baseline":
        json.dump({f: len(c) for f, (c, _) in sorted(data.items()) if c}, open(a.file, "w"), indent=1)
        print(f"wrote {a.file}")
    else:
        base = json.load(open(a.file))
        over = [(f, len(c), base.get(f, 0)) for f, (c, _) in data.items() if len(c) > base.get(f, 0)]
        for f, n, b in over:
            print(f"{f}: {n} comments, baseline {b}. Delete comments; record decisions in an ADR.")
            for row, text in data[f][0]:
                print(f"{f}:{row}: {text}")
        if a.update and not over:
            new = {f: min(n, len(data[f][0])) for f, n in base.items() if f in data and data[f][0]}
            json.dump(dict(sorted(new.items())), open(a.file, "w"), indent=1)
            print(f"ratcheted {a.file}: {sum(base.values())} -> {sum(new.values())}")
        sys.exit(1 if over else 0)


if __name__ == "__main__":
    main()
