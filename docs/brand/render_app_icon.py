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
