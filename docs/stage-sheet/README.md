# Practice stage: surface sheet for Gemini

- `practice-surface-sheet.png` (3840 x 2160): the blank template. Every surface fighters touch, unfolded at 2 sheet px per
  game px, covering the camera's hidden edge plus 40 px of bleed. Upload it to Gemini as the image to EDIT, not as a reference.
- `practice-surface-map.png`: where each piece sits in the stage (also shown small on the sheet).
- Made by `game/tests/stage_sheet.py make`; a painted sheet is cut back into one PNG a piece by
  `python3 game/tests/stage_sheet.py cut painted.png` (any size, as long as it keeps the 16:9 layout).

Prompt to give Gemini with the sheet (add the design you already like as a second image):

> Edit this template. Paint the stage surfaces from my design (second image) inside each light-grey box only, filling each
> box edge to edge. Do not move, resize or add any box. Keep the dark grey background, the labels, the text and the corner
> crosses unchanged. Paint every box flat and straight-on, with no perspective (the game folds the pieces into 3D itself):
> tops are lit from above, fronts are in shade, sides are in between. A TOP box sits directly above its FRONT box: their
> shared edge is the same front corner, so the pattern should line up across it. A SIDE box touches the front it turns away
> from: that edge is the near corner. Keep the inked, dry-brush, watercolour look. No characters, sky or background. Output
> at 3840 x 2160 (4K, 16:9).
