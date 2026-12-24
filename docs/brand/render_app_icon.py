# Writes the app icon set from the chosen concept: AsBuilt/Resources/Assets.xcassets/AppIcon.appiconset (iOS 1024 and
# every Mac size). The chosen concept is 6 · Surveyed A. Run from anywhere: python3 docs/brand/render_app_icon.py
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from PIL import Image
import render_concepts as rc

CHOSEN = rc.concept_f
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "AsBuilt", "Resources", "Assets.xcassets", "AppIcon.appiconset")
icon = CHOSEN()
icon.save(os.path.join(out, "icon-1024.png"))
for pt in (16, 32, 128, 256, 512):
    for scale in (1, 2):
        icon.resize((pt * scale, pt * scale), Image.LANCZOS).save(os.path.join(out, f"mac-{pt}@{scale}x.png"))
print("Wrote the app icon set from", CHOSEN.__doc__.split(":")[0].strip())

# The logo shown inside the app: the same mark cropped closer, so it reads at small sizes. LogoMark (Theme.swift)
# rounds its corners.
margin = icon.width // 10
logo = icon.crop((margin, margin, icon.width - margin, icon.width - margin))
logo_set = os.path.join(out, "..", "Logo.imageset")
os.makedirs(logo_set, exist_ok=True)
logo.resize((384, 384), Image.LANCZOS).save(os.path.join(logo_set, "logo.png"), optimize=True)
with open(os.path.join(logo_set, "Contents.json"), "w") as f:
    f.write('{\n  "images": [{ "filename": "logo.png", "idiom": "universal" }],\n  "info": { "author": "xcode", "version": 1 }\n}\n')
print("Wrote Logo.imageset")

# The Engineering Archive's web app uses the same logo: render_app_icon.py --web <its frontend/public>
if "--web" in sys.argv:
    web = sys.argv[sys.argv.index("--web") + 1]
    for name, image, px in (("icon-192", icon, 192), ("icon-512", icon, 512), ("apple-touch-icon", icon, 180),
                            ("favicon", logo, 64), ("logo", logo, 192)):
        image.convert("RGB").resize((px, px), Image.LANCZOS).save(os.path.join(web, name + ".png"), optimize=True)
    print("Wrote the web app's icons to", web)
