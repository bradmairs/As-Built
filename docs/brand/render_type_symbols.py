#!/usr/bin/env python3
"""Draw the asset types' own symbols (dams, reservoirs, valves, hydrants…), the ones SF Symbols doesn't have.

Writes one custom symbol per glyph to AsBuilt/Resources/TypeSymbols.xcassets, so they size and colour like SF Symbols:

    pip install shapely pillow
    python3 docs/brand/render_type_symbols.py [--preview sheet.png]

Each glyph is drawn on a 100 x 100 canvas (y down) from solid shapes; strokes are turned into outlines, because a
custom symbol can't hold strokes. Which type gets which symbol is decided in AsBuiltCore's TypeSymbol.swift.
"""
import json
import math
import pathlib
import shutil
import sys

from shapely.geometry import LineString, MultiPolygon, Point, Polygon, box
from shapely.geometry.polygon import orient
from shapely.ops import unary_union

OUT = pathlib.Path(__file__).resolve().parents[2] / "AsBuilt/Resources/TypeSymbols.xcassets"
# As-Built's own marks, which aren't asset types.
BRAND = OUT.with_name("BrandSymbols.xcassets")
W = 8  # the usual stroke


def line(*pts, w=W, flat=False):
    return LineString(pts).buffer(w / 2, cap_style="flat" if flat else "round", join_style="round")


def rect(x0, y0, x1, y1, r=3):
    r = min(r, (x1 - x0) / 2 - 0.01, (y1 - y0) / 2 - 0.01)
    return box(x0 + r, y0 + r, x1 - r, y1 - r).buffer(r)


def disc(x, y, r):
    return Point(x, y).buffer(r, 48)


def ring(x, y, r, w=W):
    return disc(x, y, r).difference(disc(x, y, r - w))


def poly(*pts, r=2):
    return Polygon(pts).buffer(-r).buffer(r) if r else Polygon(pts)


def wave(x0, x1, y, amp=4, n=2, w=W):
    steps = 60
    return line(*[(x0 + (x1 - x0) * i / steps, y - amp * math.sin(2 * math.pi * n * i / steps)) for i in range(steps + 1)], w=w)


def drop(x, y, h):
    """A water drop h tall with its point at (x, y)."""
    r = h * 0.33
    cy = y + h - r
    a = math.acos(r / (cy - y))
    tip = [(x + r * math.sin(a), cy - r * math.cos(a)), (x, y), (x - r * math.sin(a), cy - r * math.cos(a))]
    return unary_union([disc(x, cy, r), Polygon(tip)]).buffer(-0.6).buffer(0.6)


def bowtie(x, y, w, h):
    return unary_union([poly((x - w, y - h), (x + 2, y), (x - w, y + h)), poly((x + w, y - h), (x - 2, y), (x + w, y + h)), disc(x, y, 4)])


def arrow(x0, y0, x1, y1, head=11, w=W):
    a = math.atan2(y1 - y0, x1 - x0)
    wing = [(x1 - head * 1.25 * math.cos(a + s * 0.75), y1 - head * 1.25 * math.sin(a + s * 0.75)) for s in (1, -1)]
    return unary_union([line((x0, y0), (x1, y1), w=w), line(wing[0], (x1, y1), wing[1], w=w)])


def join(*shapes):
    return unary_union(shapes)


def pump(x, y, r):
    """A centrifugal pump: the round casing, its outlet going up and its foot."""
    body = join(disc(x, y, r), rect(x + r * 0.35, y - r * 1.55, x + r, y, 1), rect(x + r * 0.2, y - r * 1.75, x + r * 1.15, y - r * 1.4, 2),
                poly((x - r * 0.55, y + r * 0.6), (x + r * 0.55, y + r * 0.6), (x + r * 0.9, y + r * 1.35), (x - r * 0.9, y + r * 1.35)))
    return body.difference(disc(x, y, r * 0.56)).union(disc(x, y, r * 0.24))


def glyphs():
    g = {}
    # A ground tank cut through: a low roof with its vent, the walls, and water standing in it.
    water = box(21, 50, 79, 81).difference(join(wave(14, 86, 50, 4, 2, 8), box(0, 0, 100, 48)))
    g["reservoir"] = join(rect(43, 12, 57, 24, 2), poly((50, 17), (96, 34), (96, 40), (4, 40), (4, 34)), line((13, 38), (13, 90), (87, 90), (87, 38)), water)
    legs = join(line((29, 58), (22, 92)), line((71, 58), (78, 92)), line((50, 58), (50, 92)), line((26, 75), (74, 75), w=6))
    g["watertower"] = join(poly((50, 5), (84, 25), (16, 25)), rect(18, 29, 82, 50, 2), poly((20, 50), (80, 50), (66, 61), (34, 61)), legs)
    g["dam"] = join(poly((49, 12), (64, 12), (67, 34), (93, 90), (49, 90)), wave(7, 40, 32, 3.5, 1), wave(7, 40, 52, 3.5, 1), wave(7, 40, 72, 3.5, 1))
    g["weir"] = join(poly((6, 28), (30, 28), (50, 58), (70, 28), (94, 28), (94, 68), (6, 68)), wave(10, 90, 84, 3.5, 3), line((38, 27), (62, 27), w=7))
    g["pipeline"] = join(rect(4, 30, 39, 70, 1), rect(33, 16, 47, 84), rect(53, 16, 67, 84), rect(61, 30, 96, 70, 1))
    g["valve"] = join(bowtie(50, 66, 42, 22), line((50, 64), (50, 25)), line((28, 21), (72, 21), w=10))
    g["valvechamber"] = join(line((10, 26), (10, 90), (90, 90), (90, 26)), rect(4, 10, 40, 20), rect(60, 10, 96, 20),
                             bowtie(50, 64, 27, 14), line((50, 62), (50, 38), w=7), line((38, 36), (62, 36), w=7))
    ticks = [line((50 + 25 * math.cos(a), 42 + 25 * math.sin(a)), (50 + 19 * math.cos(a), 42 + 19 * math.sin(a)), w=5) for a in (math.pi, 1.25 * math.pi, 1.5 * math.pi, 0)]
    g["meter"] = join(ring(50, 42, 36), *ticks, line((50, 44), (63, 29), w=6), disc(50, 44, 6), rect(4, 80, 96, 94), rect(42, 74, 58, 84, 1))
    cover = disc(50, 50, 31)
    for y in (32, 44, 56, 68):
        for x in (26, 42, 58, 74):
            cover = cover.difference(rect(x - 5.5, y - 3.2, x + 5.5, y + 3.2, 2))
    g["manhole"] = join(ring(50, 50, 45, 8), cover)
    arches = join(*[join(disc(x, 72, 15), box(x - 15, 72, x + 15, 100)) for x in (29, 71)])
    g["bridge"] = join(rect(3, 28, 97, 38, 2), rect(8, 42, 92, 88, 1).difference(arches), *[line((x, 18), (x, 30), w=6) for x in (14, 38, 62, 86)], line((10, 17), (90, 17), w=6))
    g["treatment"] = join(drop(50, 4, 42), line((8, 46), (8, 90), (92, 90), (92, 46)), wave(20, 80, 62, 3.5, 2, 7), wave(20, 80, 76, 3.5, 2, 7))
    # A clarifier from above: the round tank, its bridge and the scraper's hub.
    g["clarifier"] = join(ring(50, 50, 45), ring(50, 50, 29, 5).difference(line((14, 74), (86, 26), w=17)), line((13, 74), (87, 26), w=8), disc(50, 50, 11))
    g["pump"] = pump(46, 58, 27).union(join(rect(2, 52, 24, 66, 1).difference(disc(46, 58, 27))))
    small = pump(34, 64, 21)
    g["booster"] = join(small, line((68, 40), (81, 27), (94, 40)), line((68, 62), (81, 49), (94, 62)), line((68, 84), (81, 71), (94, 84)))
    # A wet well with its submersible pump and rising main.
    g["sewerpump"] = join(line((12, 24), (12, 92), (74, 92), (74, 46)), rect(4, 12, 32, 21), rect(30, 58, 56, 82, 4), line((43, 62), (43, 30), (92, 30)), rect(88, 20, 97, 40, 2), line((22, 50), (32, 50), w=6), line((54, 50), (64, 50), w=6))
    g["bore"] = join(rect(35, 6, 65, 17), rect(40, 14, 60, 30, 1), line((6, 34), (94, 34)), rect(43, 30, 57, 72, 1), wave(8, 32, 60, 3, 1, 6), wave(68, 92, 60, 3, 1, 6), wave(8, 32, 76, 3, 1, 6), wave(68, 92, 76, 3, 1, 6), drop(50, 75, 21))
    g["intake"] = join(*[line((x, 14), (x, 86), w=7) for x in (58, 71, 84)], line((52, 14), (90, 14)), line((52, 86), (90, 86)), arrow(8, 50, 44, 50), wave(6, 40, 26, 3.5, 1, 7), wave(6, 40, 74, 3.5, 1, 7))
    dome = join(disc(50, 46, 18), box(32, 46, 68, 64)).difference(box(0, 0, 100, 28))
    g["airvalve"] = join(rect(4, 74, 96, 92), rect(41, 60, 59, 76, 1), dome, rect(26, 60, 74, 68, 2), disc(50, 14, 7), disc(29, 20, 5), disc(71, 20, 5))
    g["scour"] = join(rect(4, 12, 96, 34), rect(38, 32, 62, 50, 1), rect(30, 48, 70, 57, 2), drop(50, 64, 28), drop(27, 66, 19), drop(73, 66, 19))
    g["hydrant"] = join(disc(50, 14, 7), disc(50, 34, 21).difference(box(0, 34, 100, 100)), rect(24, 32, 76, 41), rect(31, 45, 69, 82, 1).difference(disc(50, 60, 10)), disc(50, 60, 5),
                        rect(17, 51, 32, 69), rect(68, 51, 83, 69), rect(22, 84, 78, 94))
    g["backflow"] = join(line((5, 50), (28, 50)), poly((26, 22), (68, 50), (26, 78)), line((74, 22), (74, 78), w=10), line((74, 50), (95, 50)))
    flask = Polygon([(38, 12), (62, 12), (62, 40), (88, 84), (84, 92), (16, 92), (12, 84), (38, 40)]).buffer(-3).buffer(3)
    inner = flask.buffer(-7.5)
    g["dosing"] = join(flask.difference(inner), inner.intersection(box(0, 64, 100, 100)).buffer(0.1).difference(join(disc(40, 77, 4.5), disc(58, 74, 5.5))), line((32, 10), (68, 10)))
    g["screen"] = join(line((8, 12), (92, 12)), *[line((x, 14), (x, 72), w=7) for x in (17, 33.5, 50, 66.5, 83)], *[disc(x, y, 5) for x, y in ((25, 90), (42, 88), (58, 91), (75, 88))])
    g["sludge"] = join(rect(12, 8, 88, 18), poly((16, 22), (84, 22), (84, 52), (58, 76), (42, 76), (16, 52)).difference(wave(10, 90, 36, 3.5, 2, 6)), rect(43, 80, 57, 94, 1))
    g["basin"] = join(line((4, 44), (16, 44), (32, 86), (68, 86), (84, 44), (96, 44)), wave(30, 70, 58, 3, 2, 7), line((40, 72), (60, 72), w=6), drop(30, 8, 22), drop(50, 14, 22), drop(70, 8, 22))
    g["outlet"] = join(rect(6, 10, 94, 66).difference(disc(50, 42, 21)), wave(28, 72, 46, 3, 1, 7).intersection(disc(50, 42, 17)), rect(37, 58, 63, 76, 1), wave(8, 92, 86, 3.5, 3))
    return g


def fit(shape, size=96):
    """Centred on the canvas, its longer side `size`."""
    from shapely import affinity
    x0, y0, x1, y1 = shape.bounds
    k = size / max(x1 - x0, y1 - y0)
    shape = affinity.translate(shape, 50 - (x0 + x1) / 2, 50 - (y0 + y1) / 2)
    return affinity.scale(shape, k, k, origin=(50, 50)).simplify(0.04)


def polygons(shape):
    parts = shape.geoms if isinstance(shape, MultiPolygon) else [shape]
    return [orient(p) for p in parts if p.area > 0.5]


def path(shape, dx, dy, k):
    def loop(ring_):
        return "M" + "L".join(f"{x * k + dx:.2f} {y * k + dy:.2f}" for x, y in list(ring_.coords)[:-1]) + "Z"
    return "".join(loop(r) for p in polygons(shape) for r in [p.exterior, *p.interiors])


# Apple's symbol template, with the one weight and scale the rest are made from.
TEMPLATE = """<?xml version="1.0" encoding="UTF-8"?>
<svg version="1.1" xmlns="http://www.w3.org/2000/svg" width="3300" height="2200">
 <g id="Notes"><rect id="artboard" x="0" y="0" width="3300" height="2200" style="fill:white;opacity:1"/>
  <text id="template-version" x="3036" y="1933" style="stroke:none;fill:black;font-size:13;text-anchor:end">Template v.3.0</text></g>
 <g id="Guides">
  <line id="Baseline-S" x1="263" x2="3036" y1="696" y2="696" style="fill:none;stroke:#27AAE1;stroke-width:0.5"/>
  <line id="Capline-S" x1="263" x2="3036" y1="625.541" y2="625.541" style="fill:none;stroke:#27AAE1;stroke-width:0.5"/>
  <line id="Baseline-M" x1="263" x2="3036" y1="1126" y2="1126" style="fill:none;stroke:#27AAE1;stroke-width:0.5"/>
  <line id="Capline-M" x1="263" x2="3036" y1="1055.54" y2="1055.54" style="fill:none;stroke:#27AAE1;stroke-width:0.5"/>
  <line id="Baseline-L" x1="263" x2="3036" y1="1556" y2="1556" style="fill:none;stroke:#27AAE1;stroke-width:0.5"/>
  <line id="Capline-L" x1="263" x2="3036" y1="1485.54" y2="1485.54" style="fill:none;stroke:#27AAE1;stroke-width:0.5"/>
  <line id="left-margin-Regular-M" x1="{left:.2f}" x2="{left:.2f}" y1="1030.79" y2="1150.12" style="fill:none;stroke:#00AEEF;stroke-width:0.5"/>
  <line id="right-margin-Regular-M" x1="{right:.2f}" x2="{right:.2f}" y1="1030.79" y2="1150.12" style="fill:none;stroke:#00AEEF;stroke-width:0.5"/>
 </g>
 <g id="Symbols"><g id="Regular-M"><path d="{d}"/></g></g>
</svg>
"""


def arc(r, a0, a1, w=W):
    steps = [math.radians(a0 + (a1 - a0) * i / 60) for i in range(61)]
    return line(*[(50 + r * math.cos(a), 50 + r * math.sin(a)) for a in steps], w=w)


def marks():
    """The As-Built Assistant: the logo's surveyed ring and roof, with a light on inside."""
    return {"assistant": join(arc(42, -215, -65), arc(42, -35, 115), line((29, 56), (50, 33), (71, 56), w=9), disc(50, 66, 7.5))}


def write(out, prefix, shapes):
    shutil.rmtree(out, ignore_errors=True)
    out.mkdir(parents=True)
    info = {"author": "xcode", "version": 1}
    (out / "Contents.json").write_text(json.dumps({"info": info}, indent=2) + "\n")
    k, x, mid = 1.14, 1400, (1126 + 1055.54) / 2
    for n, s in shapes.items():
        folder = out / f"{prefix}.{n}.symbolset"
        folder.mkdir()
        (folder / "Contents.json").write_text(json.dumps({"info": info, "symbols": [{"filename": f"{prefix}.{n}.svg", "idiom": "universal"}]}, indent=2) + "\n")
        x0, _, x1, _ = s.bounds
        (folder / f"{prefix}.{n}.svg").write_text(TEMPLATE.format(d=path(s, x, mid - 50 * k, k), left=x + x0 * k - 5, right=x + x1 * k + 5))
    print(f"{len(shapes)} symbols in {out.name}: " + " ".join(sorted(shapes)))


def main():
    shapes = {n: fit(s) for n, s in glyphs().items()}
    if "--preview" in sys.argv:
        from PIL import Image, ImageDraw
        cols, cell = 7, 200
        rows = -(-len(shapes) // cols)
        sheet = Image.new("RGB", (cols * cell, rows * cell), "white")
        d = ImageDraw.Draw(sheet)
        for i, (n, s) in enumerate(shapes.items()):
            ox, oy = i % cols * cell, i // cols * cell
            d.rounded_rectangle([ox + 10, oy + 6, ox + 170, oy + 166], 44, fill="#1d4ed8")
            for p in sorted(polygons(s), key=lambda p: -Polygon(p.exterior).area):
                at = lambda r: [(ox + 45 + x * 0.9, oy + 41 + y * 0.9) for x, y in r.coords]
                d.polygon(at(p.exterior), fill="white")
                for h in p.interiors:
                    d.polygon(at(h), fill="#1d4ed8")
            d.text((ox + 20, oy + 172), n, fill="black", font_size=18)
        sheet.save(sys.argv[sys.argv.index("--preview") + 1])
    write(OUT, "asset", shapes)
    write(BRAND, "asbuilt", {n: fit(s) for n, s in marks().items()})


if __name__ == "__main__":
    main()
