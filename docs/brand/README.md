# As-Built logo concepts

As-Built belongs to the Siris family, so its mark uses the same language as **SirisOS** and **SETSTRA**: a black field,
a thin dark orbit ring lit by glowing cyan arcs (`#5FD3FF`, SETSTRA's `Brand.accent`), and a faceted, bevelled glyph in
light and dark cyan faces. SirisOS has two nodes on its ring and SETSTRA has weight plates. Here engineering marks take
their place: nodes, dimension ticks and protractor degrees.

![Concepts](concepts.png)

| # | Concept | Idea | Notes |
|---|---|---|---|
| 1 | **Faceted A** (in use) | The "A" of As-Built cut like the Siris S, read as a roof truss or drafting compass. Two ring nodes, as in SirisOS. | Closest sibling of the SirisOS mark; reads at 16 px. |
| 2 | **Elevation** | A building elevation in faceted cyan; the ring's arcs end in dimension-line ticks. | Says "as-built drawing" most literally; busier small. |
| 3 | **Benchmark** | The surveyor's benchmark (quartered circle) as a cut gem, with survey-point nodes. | Abstract and ownable; the least obvious meaning. |
| 4 | **Set square** | A 45° set square with the ring as a protractor scale. | Clearly engineering; less clearly a Siris app. |
| 5 | **Built S** | The SirisOS bolt-S rebuilt as a stepped section profile, with dimension ticks. | Strongest family tie; could be mistaken for SirisOS itself. |

All five are drawn by `render_concepts.py` (`python3 render_concepts.py .`, needs Pillow), so they can be adjusted and re-rendered. Concept 1 is the app icon for now
(`AsBuilt/Resources/Assets.xcassets/AppIcon.appiconset`). To change it, replace `icon-1024.png` and the `mac-*` sizes
with another concept. A final icon should be redrawn as vectors by hand (Icon Composer or Figma), with the Liquid Glass
layers iOS 26 uses.

**Liquid Glass layers (0.4):** `render_icon_layers.py icon-layers` splits Faceted A into `icon-layers/1-background.png`,
`2-ring.png` and `3-glyph.png` (the ring and glyph on transparency, glow kept). To make the final icon, drag them into a
new Icon Composer document in that order, give the glyph its glass, and save it as `AsBuilt/Resources/AppIcon.icon`
(then point `ASSETCATALOG_COMPILER_APPICON_NAME` at it). Pick the concept first: the same script works for another one.

