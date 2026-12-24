#!/usr/bin/env python3
"""Builds the app's What's New (AsBuilt/Resources/WhatsNew.json) from the release notes in docs/releases/, as SETSTRA does.

Each version from 0.1.0 on, newest first: its one-line summary and the top-level bullets of its "What's new", "Changed"
and "Fixed" sections. Other sections (the "## Engineering Archive" one) stay out, as does any bullet about Siris, Brad or
Xcode Cloud: What's New is for the people using As-Built.

The Markdown is the source; never edit the JSON by hand. `--check` fails when it's out of date (scripts/check.sh runs it).
A bullet ending in `<!-- art: name -->` has that picture above it (WhatsNewArt.swift).

Standard library only.
"""
from __future__ import annotations

import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "AsBuilt" / "Resources" / "WhatsNew.json"
FIRST = (0, 1, 0)
SECTIONS = {"what's new": "new", "changed": "changed", "fixed": "fixed"}
ROADMAP = re.compile(r"\s*\((?:roadmap|plan)[^)]*\)")
ART = re.compile(r"\s*<!--\s*art:\s*([\w-]+)\s*-->")
LEAVE_OUT = re.compile(r"siris|\bbrad\b|xcode cloud", re.I)


def key(v: str) -> tuple:
    return tuple(int(x) for x in v.split("."))


def parse(path: pathlib.Path) -> dict | None:
    version = path.stem
    if key(version) < FIRST:
        return None
    lines = path.read_text().splitlines()
    summary, section, items, current = "", None, [], None
    summary_done = False
    for line in lines[1:]:
        if line.startswith("## "):
            if current:
                items.append(current)
                current = None
            section = SECTIONS.get(line[3:].strip().lower())
            continue
        if section is None:
            # The summary: the whole first paragraph, however it's wrapped (0.46: it was only its first line).
            if summary_done or line.startswith("#"):
                continue
            if line.strip():
                summary = f"{summary} {line.strip()}".strip()
            elif summary:
                summary_done = True
            continue
        if line.startswith("- "):
            if current:
                items.append(current)
            current = {"kind": section, "text": line[2:].strip()}
        elif current and line.startswith("  ") and not line.strip().startswith("- "):
            current["text"] += " " + line.strip()
        elif line.strip().startswith("- "):
            # A sub-bullet: kept out to keep What's New short.
            if current:
                items.append(current)
            current = None
    if current:
        items.append(current)
    items = [i for i in items if not LEAVE_OUT.search(i["text"])]
    for i in items:
        art = ART.search(i["text"])
        i["text"] = ROADMAP.sub("", ART.sub("", i["text"])).strip()
        if art:
            i["art"] = art.group(1)
    summary = ROADMAP.sub("", summary)
    if LEAVE_OUT.search(summary):
        summary = ""
    if not items:
        return None
    return {"version": version, "summary": summary, "items": items}


def check_art(notes: list[dict]) -> None:
    """Every picture named in a note is drawn in WhatsNewArt.swift, or is a screenshot in the asset catalog."""
    drawn = set(re.findall(r'case "([\w-]+)":', (ROOT / "AsBuilt" / "Features" / "WhatsNewArt.swift").read_text()))
    shots = {p.name[len("whatsnew-"):-len(".imageset")] for p in (ROOT / "AsBuilt" / "Resources").rglob("whatsnew-*.imageset")}
    for n in notes:
        for i in n["items"]:
            if (art := i.get("art")) and art not in drawn | shots:
                sys.exit(f"docs/releases/{n['version']}.md: no picture called {art} (WhatsNewArt.swift, or a whatsnew-{art} image)")


def build() -> str:
    notes = [n for p in (ROOT / "docs" / "releases").glob("*.md") if (n := parse(p))]
    notes.sort(key=lambda n: key(n["version"]), reverse=True)
    check_art(notes)
    return json.dumps({"versions": notes}, indent=1, ensure_ascii=False) + "\n"


def main() -> int:
    text = build()
    if "--check" in sys.argv:
        if not OUT.exists() or OUT.read_text() != text:
            print("AsBuilt/Resources/WhatsNew.json is out of date: run scripts/build-whats-new.py")
            return 1
        return 0
    OUT.write_text(text)
    print(f"Wrote {OUT.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
