# Home screen: painted assets for Gemini

The home screen stays the same scene (misty mountains across a lake, a red-ochre sun with birds, reeds, the shore, the
title, the menu), only repainted cleaner. `current-home.png` is how it looks now. Every piece below has a template sheet to
attach (3840 x 2160, made by `python3 game/tests/home_sketch.py`) and a prompt to paste. Start every prompt with the
**style** block.

**Backgrounds:** a **green** sheet is flat pure #00FF00 so the game can cut the art out. A **black** sheet is pure #000000;
the game adds it on top as light (mist, foam, glints), so black doesn't show.

**The shore (new):** the sand no longer moves. It stays still, and the water runs up over it and slides back: a thin sheet
of water with a foam rim moves up the sand, then slides back, leaving lacy foam and a darker wet band that dries before the
next wave. So the shore is split into still sand, the wet band, and the moving water strips (foam rim, receding lace, water
sheet), each painted separately.

**Made by the game, no prompt needed:** the lake's reflection (the painted mountains flipped and shimmering), the ripples'
motion, the reeds' sway, the birds' flight, the menu words (the Gelasio font).

When an image comes back, check its size, that the art sits inside its boxes, a flat background (green or black), no
leftover dashed lines or words, and the same style as the rest.

**Style** (start of every prompt):

> Hand-painted 2D game art. Ink on paper: bold dry-brush ink strokes, watercolour washes with soft tide-line edges and paper
> grain showing through. A calm, misty East-Asian ink-wash landscape (sumi-e): soft blue-grey washes on warm off-white
> paper, one muted red-ochre accent. No digital glow, no lens flare, no airbrushed gradients, no flat vector shapes, no
> text, no signature.

---

## 1. The scene (sky, mountains, sun, lake)

- Attach `sketch-scene.png` and `current-home.png`. 3840 x 2160, opaque. The back layer.

> [style] Following the attached layout sketch exactly, 3840 x 2160: a calm misty lake landscape, the same scene as the
> attached screenshot but painted cleaner and with more care. A pale warm off-white paper sky with a few very faint
> washes. A muted red-ochre sun as a watercolour disc with a slightly uneven edge, exactly where the sketch puts it. Three
> or four layered ridges of soft rolling mountains above the horizon line, the far ones palest, each ridge fading into
> mist at its foot. Below the horizon a still lake in pale blue-grey, a little darker toward the bottom, plain water with
> no reflections and no ripples, running all the way to the bottom edge. Keep the sky inside the title box calm and pale,
> and the area behind the menu low in contrast. No birds, no reeds, no beach, no boats, no buildings, no lines or words
> from the sketch.

## 2. Mist banks (black)

- Attach `sheet-mist.png`. 3840 x 2160 on black. Slide sideways between the ridges.

> [style] Paint over this sheet exactly, on pure black (#000000), 3840 x 2160. Inside each of the three dashed boxes, a long
> soft bank of white mist, like wisps of watercolour: brightest through the middle of the box, fading to pure black
> toward its top and bottom edges, never touching the box's edges as a hard line. MIST 1 is wide and faint, MIST 3 thinner
> and more solid. Each bank must be seamless left to right (its right end continues into its left end). Keep everything
> outside the boxes pure black, and leave out the dashed lines and words.

## 3. Sand and wet sand (green)

- Attach `sheet-shore.png`. 3840 x 2160 on green. Both stay still along the bottom of the screen.

> [style] Paint over this sheet exactly, on flat pure green (#00FF00), 3840 x 2160. In the SAND box: a pale grey-beige sand
> beach seen straight on and slightly from above, filling the whole box, fine sand grain, scattered small dark pebbles as
> ink dabs (more and bigger toward the bottom), a few small round stones. Its top edge gently wavy, the water line. In the
> WET SAND box: the same sand but wet: darker, cooler, with a faint damp sheen and a few pebbles; its top edge crisp and
> gently wavy, its bottom edge broken and ragged with dry-brush texture (not blurred). Keep the green flat around both, and
> leave out the dashed lines and words.

## 4. The moving water (black)

- Attach `sheet-water.png`. 3840 x 2160 on black.

> [style] Paint over this sheet exactly, on pure black (#000000), 3840 x 2160, everything in white and pale grey as if it
> were light. FOAM EDGE: a lacy line of white sea foam with tiny bubbles running the full width along the middle of the
> box, uneven thickness, small scallops, the rim of a wave running up a beach. RECEDING LACE: a broken net of thin foam
> lines and bubble clusters with many holes, sparser toward the top. WATER SHEET: very faint pale horizontal streaks and a
> few sparkle dabs, mostly black: a thin film of water sliding over sand. FOAM EDGE, RECEDING LACE and WATER SHEET must each
> be seamless left to right. LAKE GLINTS: about 40 separate short horizontal pale brush dashes of different lengths, each
> with black space around it. Everything outside the boxes pure black; leave out the dashed lines and words.

## 5. Reeds and a bird (green)

- Attach `sheet-reeds-birds.png`. 3840 x 2160 on green. The game plants the reeds in the corners and sways each blade.

> [style] Paint over this sheet exactly, on flat pure green (#00FF00), 3840 x 2160. In each of the twelve tall boxes, ONE
> single reed blade in dark grey-black ink, its root on the red dashed line, standing up the middle of the box: thick at
> the root, tapering to a fine point, a slight natural curve, dry-brush texture along it. Vary them: heights from 60% to 95%
> of the box, some straighter, some curving left or right. Reeds 3, 6, 9 and 12 have a slender cattail seed head near the
> top. In each of the four small boxes, the same small distant bird flying right, as two quick ink brush strokes (a
> gull-like silhouette, centred): wings up, wings level, wings down, wings level. Keep the green flat; leave out the
> dashed lines, red lines and words.

## 6. The title (green)

- Attach `sheet-title.png`, `current-home.png` and `reference/line-styles-round1.jpg` (the brush stroke style: the dry
  brush with a bristle break).

> [style] The logo for "BRAWLWINISM", a 2D platform fighting game (a brawler about evolution: brawl plus Darwinism). Paint
> it inside the dashed box on the attached sheet, on flat pure green (#00FF00), 3840 x 2160. Spell it exactly
> B-R-A-W-L-W-I-N-I-S-M: eleven letters, one word, no other text. Hand-painted with a big loaded calligraphy brush in
> black sumi ink, in the stroke style of the attached reference: thick, heavy, aggressive strokes with sharp chisel-cut
> entries and dry-brush exits where the bristles split into hairlines. It must read as a fighting-game title: chunky bold
> capitals, a strong forward slant, letters packed tight and slightly overlapping, a little uneven in height for energy,
> the first B bigger and anchoring the word. One fast brush slash sweeps under the word from left to right like a speed
> line, its tail breaking into bristle streaks. Ink splatter and flung droplets burst off the strokes as if from a punch,
> more toward the right. One accent in muted vermilion red: a small square seal stamp after the last letter (blank, or a
> single abstract fist mark; no readable characters). Strong silhouette that still reads small, bold thick-thin contrast,
> crisp edges. No outline, no drop shadow, no bevel, no 3D, no metal, no glow, no gradient, no background scene.

Variants to try (swap the "chunky bold capitals" sentence):
- **Mixed case**, closer to now: "a big brush capital B, then heavy lowercase brush letters, much bolder and more
  aggressive than the attached screenshot's title."
- **Stacked**: "set in two lines, BRAWL big on top and WINISM smaller under it, shifted right."
- **Evolution twist** (add): "the dots of the two i's are ink drops being flung off."

If a letter is wrong (Gemini often drops or doubles a letter in long words), reply: "Wrong spelling. Redo it spelled
exactly B R A W L W I N I S M, nothing else changed."

**All in (2026-12-12):** every sheet came back and is in the game: originals in `gemini/`, cut by
`python3 game/tests/home_cut.py` into `game/ui/home/art/` (and `art_data.gd`: the glint boxes and the sand's top edge).
The painted birds were dropped (Ray: too choppy); the birds stay brushed live as bending V strokes; the green title is the same as the cut-out one. Ray's logo is in (`game/ui/home/title.png`, 1807 x 578, came back already cut out). It's brushed on
left to right with a ragged, slanted edge, then lands with a small punch. A sharper redo at about 3800 px wide would help
on 4K screens.

## 7. Menu marks (green)

- Attach `sheet-menu.png`. Under the picked row, and the pointer beside it.

> [style] Paint over this sheet exactly, on flat pure green (#00FF00), 3840 x 2160. In each UNDERLINE box: one horizontal
> brush stroke in black ink filling the box's length, loaded with a chisel-cut start on the left, thinning toward the
> right where it runs dry and splits into bristle hairlines, a very slight upward curve; each of the three a little
> different. In each TICK box: a small bold brush mark pointing right, like a chevron made of two quick strokes, each of
> the three a little different. Keep the green flat; leave out the dashed lines and words.
