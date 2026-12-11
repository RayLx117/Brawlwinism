# Drowned Tower: painted assets for Gemini

Every piece the stage needs as painted art. Each one has an image to attach (a template sheet or a rough layout sketch) and
a prompt to paste. Start every prompt with the **style** block. Ask for the exact size; a smaller image with the same
proportions still works (Practice's came back at 1600 x 900), but full size looks sharper.

Images: `docs/stage-sheet/drowned-surface-sheet.png` (make it with `python3 game/tests/stage_sheet_drowned.py make`) and
`docs/stage-art/drowned/sketch-*.png` (`python3 game/tests/stage_sketch_drowned.py`). Every background sketch uses one
canvas, 3840 x 2298: the whole area the camera can show. The red dashed line is the tower's roof line (no building above
it), and the dashed box is where the fighting tower stands in front.

When an image comes back, check: its size and proportions, that it lines up with its sketch or boxes, a flat background
(green or black), no leftover guide lines or text, and the same style as the rest of the game.

**Style** (start of every prompt):

> Hand-painted 2D game art for a platform fighter. Ink on paper: bold dry-brush ink strokes, watercolour stain fills with
> soft tide-line edges and paper texture showing through. Night, in a rainstorm. Dark blue-grey ink washes; light painted
> as warm amber watercolour blooms. No digital glow, no lens flare, no airbrushed gradients, no flat vector shapes, no text,
> no signature.

**Backgrounds:** a **green** image is flat pure #00FF00 so the game can cut the art out. A **black** image is pure
#000000; the game adds it on top as light or mist, so its black parts don't show.

---

## 1. The fighting tower and its beacon (template sheet)

- Attach `docs/stage-sheet/drowned-surface-sheet.png` (3840 x 2160).
- Becomes: the roof the fighters stand on, the front wall, the two side walls that turn into view, and the beacon mast
  (lamp off and lamp on; the game switches between them to blink).
- Cut it back into pieces with `python3 game/tests/stage_sheet_drowned.py cut <painted.png>`.

> [style] Paint over this template sheet exactly. Keep every box where it is and exactly its size; paint only inside the
> boxes; leave the grey and the text untouched. The grey boxes are the faces of a tall brutalist concrete tower, unfolded
> flat: the long thin box at the top is its flat ROOF seen from above (weathered wet concrete, puddles, a drain or two, a
> low parapet line along its bottom edge); the big box is its FRONT wall (board-formed concrete, rain streaks and stains,
> three rows of large tall window recesses, evenly spaced, every window dark); the two narrow boxes are its LEFT and RIGHT
> SIDE walls (the same concrete, more in shadow, no windows). Lit softly from below by warm city light: the bottom of the
> walls a little warmer. In each of the two GREEN boxes paint the same thin black ink lattice radio mast standing on the
> box's bottom edge along the dashed line (two legs narrowing upward, zig-zag cross braces, a base plate), about 80% of the
> box's height, with a small round aviation lamp on top: in the left box the lamp is off (dull dark red), in the right box
> it is on (bright red). Keep the green flat around the masts. Paint flat and straight-on, no perspective inside a box, no
> sky, no people.

(The game lights one or two of the windows itself, so ask for all of them dark.)

## 2. Sky

- Attach `sketch-sky.png`. 3840 x 2298, opaque. The furthest layer.

> [style] Following the attached layout sketch, 3840 x 2298: a night sky over a city in a rainstorm. Heavy layered storm
> clouds in deep blue-grey ink washes, darkest at the top. Below the red line, the sky glows with warm amber city light
> reflected off low cloud and rain haze. The clouds' undersides catch faint warm light. No buildings, no moon, no stars, no
> lightning.

## 3. Distant city lights (black)

- Attach `sketch-city-lights.png`. 3840 x 2298 on black. Just in front of the sky.

> [style] Following the attached layout sketch, on pure black (#000000), 3840 x 2298: a distant city almost lost in thick
> fog and rain, painted only as light. Very faint pale outlines of building edges, and soft warm amber (and a few cool
> white) window lights blooming through the fog in loose horizontal bands, as soft watercolour dabs. A few tiny red lights
> on far masts. Everything stays below the red line; above it is pure black.

## 4. Far city (green)

- Attach `sketch-city-far.png`. 3840 x 2298 on green.

> [style] Following the attached layout sketch, on flat pure green (#00FF00), 3840 x 2298: seven simple, abstract building
> shapes where the sketch puts them, widely spaced, flat-topped, every roof below the red line. Soft-edged blue-grey washes
> half lost in fog, fading paler toward the bottom. A few loose bands of soft warm window light. No details: no antennas,
> no signs, no window grids. Bottoms run off the bottom edge.

## 5. Near city (green)

- Attach `sketch-city-near.png`. 3840 x 2298 on green.

> [style] Following the attached layout sketch, on flat pure green (#00FF00), 3840 x 2298: six abstract dark buildings
> where the sketch puts them (deep blue-black ink washes, crisp dry-brush edges), widely spaced, flat-topped, every roof
> below the red line; a thin line of warm light along each roof. Loose bands of soft lit windows, mostly dark. An
> impression, not detail. Bottoms run off the bottom edge.

## 6. Low buildings beside the tower (green)

- Attach `sketch-lowrise.png`. 3840 x 2298 on green. These only show when the camera nears the tower's edges.

> [style] Following the attached layout sketch, on flat pure green (#00FF00), 3840 x 2298: low dark brutalist buildings
> only where the sketch puts them, left and right, stepping down away from the middle; the middle stays flat green. Flat wet
> roofs with parapet edges catching thin warm light, a few warm lit windows in loose rows, most dark. Bottoms run off the
> bottom edge.

## 7. Fog (black, two layers)

- Attach `sketch-fog-far.png`, then `sketch-fog-near.png`. Each 3840 x 2298 on black. The game adds them in front of the
  far city and the near city, so the mist layers up with distance.

> [style] Following the attached layout sketch, on pure black (#000000), 3840 x 2298: low-lying rain mist painted as pale
> grey-blue watercolour washes, very soft and translucent, in long drifting horizontal banks where the sketch puts them,
> thickest near the bottom and fading out upward. Faint warm tint where it is lowest. Nothing else; the rest stays black.

(For the near layer add: "thinner and patchier than a far mist layer, with gaps".)

## 8. Light (black)

- City uplight: attach `sketch-light-city.png`, 3840 x 2298 on black.
- Beacon bloom: attach `sketch-light-beacon.png`, 512 x 512 on black.

> [style] Following the attached sketch, on pure black (#000000), 3840 x 2298: warm amber city light rising from the bottom
> edge, painted as soft, uneven watercolour washes (blotchy, with tide lines, never a smooth gradient), strongest at the
> bottom and gone by the red line.

> [style] On pure black (#000000), 512 x 512: a small red aviation-light bloom in the centre: a bright red point inside a
> soft, uneven red watercolour bloom fading to black well before the edges. Nothing else.

## 9. Lightning (black, six bolts)

- Attach `sketch-lightning.png`. 3840 x 2160 on black: six columns, one bolt each. Each strike picks a different bolt than
  the last one, so no two strikes in a row look the same.

> [style] Following the attached sketch, on pure black (#000000), 3840 x 2160: six different forked lightning bolts, one in
> each of the six columns, each running from the top edge down to about 70% of the height, never crossing into the next
> column. Each has a bright white core with a thin pale blue ink edge and two or three thinner side forks, painted with a
> brush: jagged, uneven, the line breaking in places. Each bolt's shape is clearly different. No divider lines in the
> result.

---

## In the game (2026-12-11)

Gemini's images are in `docs/stage-art/drowned/gemini/`; `python3 game/tests/stage_art_drowned.py` turns them into
`game/stages/art/drowned/`: the sheet cut into the tower's faces and the mast, the sky and tower darkened into the night (its
`DIM` table), green keyed out of the buildings, black turned to transparency in the lights, fog and lightning, the lightning
cut into six bolts. Re-run it after replacing any image.

- Both beacon frames came back the same (the lamp too small to tell), so the game keeps one mast and draws the lamp's blink.
- The lit windows are two of the painted panes with warm light added (stage.gd `tower.lit`).
