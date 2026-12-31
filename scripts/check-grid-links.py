#!/usr/bin/env python3
"""No NavigationLink in a grid or strip inside a list (0.17).

A List or Form row that holds several links follows every one of them on a single tap: an asset's photos all opened on
top of each other, and Back had to be pressed once for each. Use `MediaGrid` with `.opensPhotos(_:)`, which are buttons.
"""
import pathlib
import re
import sys

LIST = re.compile(r"\b(GlassList|GlassForm|List|Form)\b\s*(\([^)]*\))?\s*\{")
GRID = re.compile(r"\b(LazyVGrid|LazyHGrid|LazyHStack|LazyVStack|ScrollView\(\.horizontal|Grid|FlowLayout)\b")


def block(text, start):
    """The braces that open after `start`, to where they close."""
    i = text.find("{", start)
    depth = 0
    for j in range(i, len(text)):
        depth += {"{": 1, "}": -1}.get(text[j], 0)
        if depth == 0:
            return text[i:j + 1]
    return text[i:]


def problems(name, text):
    out = []
    for l in LIST.finditer(text):
        inside = block(text, l.end() - 1)
        for g in GRID.finditer(inside):
            if "NavigationLink" in block(inside, g.end()):
                out.append(f"{name}:{text.count(chr(10), 0, l.end() - 1 + g.start()) + 1}")
    return sorted(set(out))


def main():
    # It must still know the mistake when it sees it.
    bad = "GlassList {\n Section {\n  LazyVGrid(columns: c) {\n   ForEach(m) { m in NavigationLink(value: m) { Card(m) } }\n  }\n }\n}"
    good = "ScrollView { LazyVGrid(columns: c) { NavigationLink(value: m) { Card(m) } } }\nGlassList { ForEach(m) { NavigationLink(value: $0) { Row($0) } } }"
    assert problems("bad", bad) == ["bad:3"] and problems("good", good) == [], "check-grid-links.py itself is broken"
    found = [p for f in sorted(pathlib.Path("AsBuilt").rglob("*.swift")) for p in problems(f, f.read_text())]
    if found:
        sys.exit("One tap would open every link in these rows (use MediaGrid): " + ", ".join(found))


main()
