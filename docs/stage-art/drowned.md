# Drowned Tower: painted assets for Gemini

Every piece the stage needs as painted art, with its size and a prompt ready to paste. Paste the **style** block at the
start of each prompt. Ask for the exact size; if Gemini returns a smaller image (it did for Practice: 1600 x 900), that's
fine as long as the proportions match, but full size looks sharper.

When an image comes back, check: size and proportions, the boxes or edges lined up, the background colour flat (for keyed
images), no text or signatures, and the style matching the rest of the game.

**Style** (start of every prompt):

> Hand-painted 2D game art for a platform fighter. Ink on paper: bold dry-brush ink strokes, watercolour stain fills with
> soft tide-line edges and paper texture showing through. Night, in a rainstorm. Dark blue-grey ink washes; light painted
> as warm amber watercolour blooms (city light) and one red point (a beacon). No digital glow, no lens flare, no airbrushed
> gradients, no flat vector shapes, no text, no signature.

Backgrounds marked **green** must be one flat colour, pure #00FF00, so the game can cut the art out. Backgrounds marked
**black** are pure #000000: the game adds those images as light.

---

## 1. Tower surfaces (the fighting building): template sheet

- File: `docs/stage-sheet/drowned-surface-sheet.png` (3840 x 2160). Attach it and ask Gemini to paint over it.
- Becomes: the roof (where fighters stand), the front wall with its windows, and the two side walls that turn into view.
- Cut back into pieces with `python3 game/tests/stage_sheet_drowned.py cut <painted.png>`.

> [style] Paint over this template sheet exactly. Keep every grey box where it is and exactly its size; paint only inside
> the boxes; leave the grey and the text untouched. The boxes are the faces of a tall brutalist concrete tower, unfolded
> flat: the long thin box on top is its flat ROOF seen from above (weathered wet concrete, puddles, a few drains, a low
> parapet line along its bottom edge); under it the big box is its FRONT wall (board-formed concrete, rain streaks,
> stains, three rows of tall narrow dark window recesses, evenly spaced, every window dark); the two narrow boxes are its
> LEFT and RIGHT SIDE walls (the same concrete, more shadowed, no windows). Lit softly from below by warm city light: the
> bottom of the walls a little warmer. Paint flat and straight-on, no perspective inside a box, no sky, no people.

(The game lights one or two windows itself; ask for all of them dark.)

## 2. Sky (furthest layer)

- 3840 x 2300, opaque. Laid behind everything, moves the least.

> [style] A wide night sky over a city in a rainstorm, 3840 x 2300. Heavy layered storm clouds in deep blue-grey ink washes,
> darkest at the top. The lower fifth glows with warm amber city light reflected off low cloud and rain haze, as if a huge
> city lies just below the bottom edge. Clouds' undersides catch faint warm light. No buildings, no moon, no stars,
> no lightning.

## 3. Distant city lights in fog (black, added as light)

- 3840 x 2300 on pure black. Sits just in front of the sky.

> [style] On a pure black background (#000000), 3840 x 2300: a distant city skyline almost entirely swallowed by thick fog
> and rain, painted only as light. Faint pale outlines of building edges, and many soft warm amber and a few cool white
> window lights blooming through the fog in loose horizontal bands, as soft watercolour dabs. A few tiny red lights on far
> masts. Everything in the bottom 40% of the image; the top 60% stays pure black. The skyline is low and flat: no building
> rises above 45% from the bottom.

## 4. Far city (green)

- 3840 x 1400 on pure #00FF00. Building bottoms run off the bottom edge.

> [style] On a flat pure green background (#00FF00), 3840 x 1400: a far city skyline seen through rain fog. Six to eight
> simple, abstract building silhouettes, widely spaced with big gaps between them, low and flat-topped (none taller than
> 60% of the image height), soft-edged blue-grey washes fading into fog toward the bottom. A few bands of soft warm window
> light. No details: no antennas, no signs, no readable windows grids. The bottoms of the buildings run off the bottom edge.

## 5. Near city (green)

- 3840 x 1200 on pure #00FF00.

> [style] On a flat pure green background (#00FF00), 3840 x 1200: a nearer city skyline in the rain. Five or six abstract
> dark building blocks (deep blue-black ink washes, crisp dry-brush edges), widely spaced, flat-topped, none taller than
> 55% of the image height; their tops catch a thin line of warm light. Loose bands of soft lit windows (warm amber, a few
> cool white), mostly dark. Painted loosely: an impression, not detail. Bottoms run off the bottom edge.

## 6. Low buildings beside the tower (green, two images)

- Two images, each 1400 x 1000 on pure #00FF00: one for the left of the tower, one for the right. They show only when the
  camera nears the tower's edges.

> [style] On a flat pure green background (#00FF00), 1400 x 1000: two or three low dark brutalist buildings side by side,
> their flat roofs at different heights between 30% and 55% down from the top, parapet edges catching thin warm light,
> rooftops wet. A few warm lit windows in loose rows, most dark. Their bottoms run off the bottom edge. Nothing in the top
> 30% of the image.

(Ask twice: once "for the left side, the tallest roof at the right end", once "for the right side, the tallest roof at the
left end", so both step down away from the tower.)

## 7. The beacon (green, two frames)

- 1024 x 512 on pure #00FF00: two cells side by side, 512 x 512 each, the same mast in both.

> [style] On a flat pure green background (#00FF00), 1024 x 512, two square cells side by side showing the same object
> twice: a thin black ink lattice radio mast (two legs narrowing upward, zig-zag cross braces, a small base plate), about
> 360 px tall, standing upright and centred in each cell, with a small round aviation lamp on top. Left cell: the lamp off,
> dull dark red. Right cell: the lamp on, bright red with a small soft red watercolour bloom around it. Nothing else.

## 8. Lightning (black, added as light), optional

- Three images, each 1024 x 2048 on pure #000000.

> [style] On a pure black background (#000000), 1024 x 2048: one forked lightning bolt from the top edge downward, a bright
> white core with a thin pale blue ink edge, two or three side forks, ending around 70% down. Painted with a brush, jagged
> and uneven. Nothing else.

---

## What the game needs once the art is in

- Pieces 1 and 2 drop in the way Practice's did (the map's `surfaces` and `image:` backdrop layers).
- Pieces 3 and 8 need an "added as light" image layer, and 4 to 7 need the green cut out (a small script, like the
  sheet cutter). The beacon's two frames replace the code-drawn mast. Small code steps, done when the images arrive.
