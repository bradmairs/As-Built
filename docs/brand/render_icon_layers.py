# Splits concept 1 (Faceted A, the icon in use) into the layers Icon Composer takes for a Liquid Glass icon:
# a background, the ring and the glyph, each a 1024 PNG (the ring and glyph on transparency). Drag them into a new
# Icon Composer document (background, then ring, then glyph), set the glyph's glass, and save AppIcon.icon.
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
transparent(rc.ring(black(), arcs=((-120, -40), (60, 140)), nodes=(-40, 140))).save(f"{out}/2-ring.png")
# The glyph alone: concept_a's faces drawn on black.
L = [(512, 230), (300, 790), (390, 790), (512, 420)]
Ld = [(512, 230), (512, 420), (440, 600), (380, 600)]
R = [(512, 230), (724, 790), (634, 790), (512, 420)]
Rd = [(512, 230), (512, 420), (584, 600), (644, 600)]
bar = [(392, 610), (632, 610), (606, 680), (418, 680)]
bar_top = [(392, 610), (632, 610), (622, 636), (402, 636)]
glyph = rc.glyph(black(), [(L, 0.35), (Ld, 0.85), (R, 0.15), (Rd, 0.6), (bar, 0.3), (bar_top, 0.95)],
                 edge=[((512, 230), (300, 790)), ((512, 230), (724, 790))])
transparent(glyph).save(f"{out}/3-glyph.png")
print(f"Wrote {out}/1-background.png, 2-ring.png, 3-glyph.png")
