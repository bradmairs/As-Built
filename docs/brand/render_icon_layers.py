# Splits the app icon (6 · Surveyed A) into the layers Icon Composer takes for a Liquid Glass icon: a background, the
# ring (protractor scale, arcs and nodes) and the glyph (the faceted A and its survey mark), each a 1024 PNG, the ring
# and glyph on transparency. Drag them into a new Icon Composer document (background, then ring, then glyph), set the
# glyph's glass, and save AppIcon.icon.
# Run: python3 render_icon_layers.py icon-layers   (needs Pillow)
import os, sys
from PIL import Image
import render_concepts as rc

def transparent(additive):
    """An additive layer drawn on black, as RGBA: brightness becomes opacity, so its glow survives without the black."""
    rgba = Image.new("RGBA", additive.size)
    px = []
    pixels = getattr(additive, "get_flattened_data", additive.getdata)()
    for r, g, b in pixels:
        a = max(r, g, b)
        px.append((0, 0, 0, 0) if a == 0 else (min(255, r * 255 // a), min(255, g * 255 // a), min(255, b * 255 // a), a))
    rgba.putdata(px)
    return rgba

def black():
    return Image.new("RGB", (rc.S, rc.S), (0, 0, 0))

out = sys.argv[1] if len(sys.argv) > 1 else "icon-layers"
os.makedirs(out, exist_ok=True)
rc.base().save(f"{out}/1-background.png")
ring = rc.ring(rc.degree_ticks(black()), arcs=((-120, -40), (60, 140)), nodes=(-40, 140))
transparent(ring).save(f"{out}/2-ring.png")
glyph = rc.crosshair(rc.glyph(black(), rc.A_FACES, edge=rc.A_EDGE))
transparent(glyph).save(f"{out}/3-glyph.png")
print(f"Wrote {out}/1-background.png, 2-ring.png, 3-glyph.png")
