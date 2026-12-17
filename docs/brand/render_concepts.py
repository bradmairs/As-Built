# Renders As-Built logo concepts in the SirisOS / SETSTRA style: black field, a glowing orbit ring with cyan arcs,
# and a faceted, bevelled cyan glyph. Output: concept PNGs (1024) and a contact sheet.
import math, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageChops

S = 1024
CYAN = (95, 211, 255)
CYAN_D = (40, 140, 210)
CYAN_L = (200, 240, 255)
WHITE = (245, 252, 255)
RING_DIM = (22, 48, 62)
MINT = (52, 224, 156)

def base():
    img = Image.new("RGB", (S, S), (0, 0, 0))
    # faint radial light behind the glyph
    glow = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(glow)
    d.ellipse([212, 212, 812, 812], fill=46)
    glow = glow.filter(ImageFilter.GaussianBlur(160))
    img.paste(Image.new("RGB", (S, S), (10, 40, 58)), mask=glow)
    return img

def glow_layer(draw_fn, blur=26, strength=1.0):
    layer = Image.new("RGB", (S, S), (0, 0, 0))
    draw_fn(ImageDraw.Draw(layer))
    halo = layer.filter(ImageFilter.GaussianBlur(blur))
    if strength != 1.0:
        halo = Image.eval(halo, lambda v: min(255, int(v * strength)))
    return ImageChops.add(halo, layer)

def add(img, layer):
    return ImageChops.add(img, layer)

def ring(img, arcs=((-100, -20), (80, 160)), nodes=(), ticks=False, r=360):
    c = S // 2
    box = [c - r, c - r, c + r, c + r]
    d = ImageDraw.Draw(img)
    d.ellipse(box, outline=RING_DIM, width=10)
    def arcs_fn(dd):
        for a0, a1 in arcs:
            dd.arc(box, a0, a1, fill=CYAN, width=22)
        for ang in nodes:
            x = c + r * math.cos(math.radians(ang)); y = c + r * math.sin(math.radians(ang))
            dd.ellipse([x - 26, y - 26, x + 26, y + 26], fill=CYAN_L)
        if ticks:  # dimension-line ticks at the arc ends
            for a0, a1 in arcs:
                for ang in (a0, a1):
                    x = c + r * math.cos(math.radians(ang)); y = c + r * math.sin(math.radians(ang))
                    ux, uy = math.cos(math.radians(ang)), math.sin(math.radians(ang))
                    dd.line([x - ux * 44, y - uy * 44, x + ux * 44, y + uy * 44], fill=CYAN_L, width=12)
    return add(img, glow_layer(arcs_fn, blur=18))

def facet(dd, pts, light):
    """A bevelled polygon: light 0..1 picks a shade between deep cyan and near-white."""
    col = tuple(int(CYAN_D[i] + (WHITE[i] - CYAN_D[i]) * light) for i in range(3))
    dd.polygon(pts, fill=col)

def glyph(img, faces, blur=30, edge=None):
    def fn(dd):
        for pts, light in faces:
            facet(dd, pts, light)
        if edge:
            for a, b in edge:
                dd.line([a, b], fill=WHITE, width=5)
    return add(img, glow_layer(fn, blur=blur, strength=0.55))

def concept_a():
    """1 · Faceted A: a bevelled 'A' that is also a roof truss / drafting compass, Siris ring with two nodes."""
    img = ring(base(), arcs=((-120, -40), (60, 140)), nodes=(-40, 140))
    # outer A legs, each split into a light and a dark face like the Siris S
    L = [(512, 230), (300, 790), (390, 790), (512, 420)]
    Ld = [(512, 230), (512, 420), (440, 600), (380, 600)]
    R = [(512, 230), (724, 790), (634, 790), (512, 420)]
    Rd = [(512, 230), (512, 420), (584, 600), (644, 600)]
    bar = [(392, 610), (632, 610), (606, 680), (418, 680)]
    bar_top = [(392, 610), (632, 610), (622, 636), (402, 636)]
    return glyph(img, [(L, 0.35), (Ld, 0.85), (R, 0.15), (Rd, 0.6), (bar, 0.3), (bar_top, 0.95)],
                 edge=[((512, 230), (300, 790)), ((512, 230), (724, 790))])

def concept_b():
    """2 · Elevation: a faceted building elevation, the ring's arcs ending in dimension ticks (SETSTRA's plates → ticks)."""
    img = ring(base(), arcs=((-140, -60), (40, 120)), ticks=True)
    roof_l = [(512, 270), (300, 470), (340, 500), (512, 340)]
    roof_r = [(512, 270), (724, 470), (684, 500), (512, 340)]
    wall_l = [(330, 500), (380, 500), (380, 760), (330, 760)]
    wall_r = [(644, 500), (694, 500), (694, 760), (644, 760)]
    base_ = [(310, 760), (714, 760), (690, 800), (334, 800)]
    door = [(472, 600), (552, 600), (552, 760), (472, 760)]
    door_in = [(488, 616), (536, 616), (536, 760), (488, 760)]
    img = glyph(img, [(roof_l, 0.9), (roof_r, 0.4), (wall_l, 0.55), (wall_r, 0.2), (base_, 0.3), (door, 0.7)])
    d = ImageDraw.Draw(img); d.polygon(door_in, fill=(4, 20, 30))
    return img

def concept_c():
    """3 · Benchmark: the surveyor's benchmark (a quartered circle) as a faceted gem, a map-pin node on the ring."""
    img = ring(base(), arcs=((-90, 10), (100, 200)), nodes=(10, 200))
    c = 512; r = 210
    pts = lambda a0, a1: [(c, c)] + [(c + r * math.cos(math.radians(a)), c + r * math.sin(math.radians(a))) for a in range(a0, a1 + 1, 3)]
    faces = [(pts(-90, 0), 0.95), (pts(0, 90), 0.35), (pts(90, 180), 0.15), (pts(180, 270), 0.6)]
    img = glyph(img, faces)
    d = ImageDraw.Draw(img)
    d.line([(c - r, c), (c + r, c)], fill=(0, 0, 0), width=14)
    d.line([(c, c - r), (c, c + r)], fill=(0, 0, 0), width=14)
    d.ellipse([c - 34, c - 34, c + 34, c + 34], fill=(0, 0, 0))
    def dot(dd): dd.ellipse([c - 18, c - 18, c + 18, c + 18], fill=WHITE)
    return add(img, glow_layer(dot, blur=14))

def concept_d():
    """4 · Set square: a faceted 45° set square, the ring as a protractor with degree ticks."""
    img = base()
    c = 512; r = 360
    d = ImageDraw.Draw(img)
    d.ellipse([c - r, c - r, c + r, c + r], outline=RING_DIM, width=10)
    def ticks(dd):
        dd.arc([c - r, c - r, c + r, c + r], 150, 300, fill=CYAN, width=20)
        for a in range(150, 301, 15):
            ux, uy = math.cos(math.radians(a)), math.sin(math.radians(a))
            L = 46 if a % 45 == 0 else 26
            dd.line([c + ux * (r - 10), c + uy * (r - 10), c + ux * (r - 10 - L), c + uy * (r - 10 - L)], fill=CYAN_L, width=8)
    img = add(img, glow_layer(ticks, blur=16))
    outer = [(300, 300), (300, 740), (740, 740)]
    hole = [(370, 480), (370, 670), (560, 670)]
    top = [(300, 300), (300, 740), (340, 740), (340, 400)]
    img = glyph(img, [(outer, 0.3), (top, 0.9), ([(300, 740), (740, 740), (690, 710), (340, 710)], 0.55)],
                edge=[((300, 300), (740, 740))])
    d = ImageDraw.Draw(img); d.polygon(hole, fill=(3, 14, 22))
    return img

def concept_e():
    """5 · Siris S, built: the SirisOS bolt-S redrawn as a stepped section (an As-Built 'S' profile), plates as dimension marks."""
    img = ring(base(), arcs=((-110, -30), (70, 150)), ticks=True)
    top = [(330, 300), (700, 300), (660, 370), (400, 370)]
    upper = [(330, 300), (400, 370), (420, 520), (350, 520)]
    mid = [(350, 520), (680, 520), (660, 580), (420, 580)]
    lower = [(680, 520), (700, 740), (630, 690), (610, 580)]
    bottom = [(700, 740), (320, 740), (370, 690), (630, 690)]
    return glyph(img, [(top, 0.95), (upper, 0.5), (mid, 0.85), (lower, 0.25), (bottom, 0.45)])

def degree_ticks(img, r=360):
    """A protractor scale inside the ring: a tick every 6°, a longer, brighter one every 30°."""
    c = S // 2
    d = ImageDraw.Draw(img)
    for deg in range(0, 360, 6):
        long = deg % 30 == 0
        a = math.radians(deg)
        r0, r1 = r - 4, r - (42 if long else 22)
        d.line([c + r0 * math.cos(a), c + r0 * math.sin(a), c + r1 * math.cos(a), c + r1 * math.sin(a)],
               fill=(70, 140, 175) if long else (34, 74, 94), width=7 if long else 4)
    return img

def crosshair(img, p=(512, 230), r=34):
    """A surveyor's station mark: a ring and crosshair, glowing."""
    x, y = p
    def fn(dd):
        dd.ellipse([x - r, y - r, x + r, y + r], outline=CYAN_L, width=7)
        dd.line([x - r - 22, y, x + r + 22, y], fill=CYAN_L, width=5)
        dd.line([x, y - r - 22, x, y + r + 22], fill=CYAN_L, width=5)
    return add(img, glow_layer(fn, blur=14, strength=0.8))

A_FACES = [([(512, 230), (300, 790), (390, 790), (512, 420)], 0.35), ([(512, 230), (512, 420), (440, 600), (380, 600)], 0.85),
           ([(512, 230), (724, 790), (634, 790), (512, 420)], 0.15), ([(512, 230), (512, 420), (584, 600), (644, 600)], 0.6),
           ([(392, 610), (632, 610), (606, 680), (418, 680)], 0.3), ([(392, 610), (632, 610), (622, 636), (402, 636)], 0.95)]
A_EDGE = [((512, 230), (300, 790)), ((512, 230), (724, 790))]

def concept_f():
    """6 · Surveyed A (the app icon, chosen 2026-12): Faceted A on a protractor ring, a survey station mark at its apex."""
    img = ring(degree_ticks(base()), arcs=((-120, -40), (60, 140)), nodes=(-40, 140))
    img = glyph(img, A_FACES, edge=A_EDGE)
    return crosshair(img)

if __name__ == "__main__":
    concepts = [("1-faceted-a", "Faceted A", concept_a), ("2-elevation", "Elevation", concept_b),
                ("3-benchmark", "Benchmark", concept_c), ("4-set-square", "Set square", concept_d),
                ("5-built-s", "Built S", concept_e),
                ("6-surveyed-a", "Surveyed A", concept_f)]
    out = sys.argv[1]
    tiles = []
    for slug, title, fn in concepts:
        im = fn()
        im.save(f"{out}/{slug}.png")
        tiles.append((title, im))

    T = 360; pad = 30
    sheet = Image.new("RGB", (pad + len(tiles) * (T + pad), T + 2 * pad + 50), (12, 16, 20))
    d = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 26)
    except OSError:
        font = ImageFont.load_default()
    for i, (title, im) in enumerate(tiles):
        x = pad + i * (T + pad)
        m = Image.new("L", (T, T), 0); ImageDraw.Draw(m).rounded_rectangle([0, 0, T - 1, T - 1], radius=80, fill=255)
        sheet.paste(im.resize((T, T), Image.LANCZOS), (x, pad), m)
        w = d.textlength(f"{i+1} · {title}", font=font)
        d.text((x + (T - w) / 2, pad + T + 12), f"{i+1} · {title}", fill=(200, 230, 245), font=font)
    sheet.save(f"{out}/concepts.png")
