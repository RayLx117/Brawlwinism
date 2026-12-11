"""Drowned Tower: Gemini's painted images (docs/stage-art/drowned/gemini/) -> the game's art (stages/art/drowned/).

  python3 tests/stage_art_drowned.py [gemini_dir] [out_dir]

- surface-sheet: cut into the tower's faces and the beacon mast (stage_sheet_drowned.py), its green keyed out
- sky, buildings and tower: softened and faded toward one fog colour (FADE), so the fighters stand out; the sky stays opaque
- green images (city-far, city-near, lowrise): the green keyed out to transparency, green spill taken off the edges
- black images (city-lights, fog-far, fog-near, light-city, light-beacon): black turned to transparency (how bright a pixel
  is becomes how opaque it is), so they lay over what's behind like light or mist
- lightning: cut into its six columns, one bolt each (bolt_0..5), black keyed out
"""
import os
import sys
import numpy as np
from PIL import Image, ImageFilter
import stage_sheet_drowned as sheet

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "..", "docs", "stage-art", "drowned", "gemini")
OUT = os.path.join(HERE, "..", "stages", "art", "drowned")


def find(src, name):
	for ext in (".png", ".webp", ".jpg"):
		p = os.path.join(src, name + ext)
		if os.path.exists(p):
			return p
	raise FileNotFoundError(name)


def key_green(im):
	a = np.asarray(im.convert("RGB")).astype(np.float32)
	r, g, b = a[..., 0], a[..., 1], a[..., 2]
	spill = g - np.maximum(r, b)                       # how much greener than the paint could be
	alpha = 1.0 - np.clip((spill - 40.0) / 90.0, 0.0, 1.0)
	g = np.minimum(g, np.maximum(r, b) + 8.0)          # take the green spill off the soft edges
	out = np.dstack([r, g, b, alpha * 255.0]).clip(0, 255).astype(np.uint8)
	return Image.fromarray(out, "RGBA")


def key_black(im, floor=6.0):
	a = np.asarray(im.convert("RGB")).astype(np.float32)
	m = a.max(axis=2)
	alpha = np.clip((m - floor) / (255.0 - floor), 0.0, 1.0)
	rgb = np.where(m[..., None] > 0.0, a * (255.0 / np.maximum(m, 1.0))[..., None], 0.0)   # un-mixed from the black
	out = np.dstack([rgb, alpha * 255.0]).clip(0, 255).astype(np.uint8)
	return Image.fromarray(out, "RGBA")


# Gemini paints too dark and too busy behind the fighters: each image is softened (a blur, px at its own size) and faded
# toward one flat fog colour (amount 0..1), so the whole backdrop reads as a light, misty night the fighters stand out on
FOG = (118, 126, 140)
FADE = {"sky": (0.62, 4.0), "city_far": (0.6, 3.0), "city_near": (0.45, 2.0), "lowrise": (0.4, 1.5), "tower": (0.3, 1.0)}


def fade(im, key):
	amt, blur = FADE[key]
	im = im.filter(ImageFilter.GaussianBlur(blur))
	a = np.asarray(im).astype(np.float32)
	a[..., :3] = a[..., :3] * (1.0 - amt) + np.array(FOG, np.float32) * amt
	return Image.fromarray(a.clip(0, 255).astype(np.uint8), im.mode)


def main(src, out):
	os.makedirs(out, exist_ok=True)
	sheet.cut(find(src, "surface-sheet"), out)
	# the beacon mast: Gemini painted both frames the same (the lamp too small to tell), so one frame is kept and the game
	# draws the lamp's blink itself
	key_green(Image.open(os.path.join(out, "beacon_off.png"))).save(os.path.join(out, "beacon.png"))
	for pid in ("beacon_off", "beacon_on"):
		os.remove(os.path.join(out, pid + ".png"))
	for pid in ("roof_top", "tower_front", "tower_side_l", "tower_side_r"):
		p = os.path.join(out, pid + ".png")
		fade(Image.open(p).convert("RGBA"), "tower").save(p)
	fade(Image.open(find(src, "sky")).convert("RGB"), "sky").save(os.path.join(out, "sky.webp"), quality=90)
	for name in ("city-far", "city-near", "lowrise"):
		fade(key_green(Image.open(find(src, name))), name.replace("-", "_")).save(os.path.join(out, name.replace("-", "_") + ".webp"), quality=90)
	for name in ("city-lights", "fog-far", "fog-near", "light-city", "light-beacon"):
		key_black(Image.open(find(src, name))).save(os.path.join(out, name.replace("-", "_") + ".webp"), quality=90)
	bolts = key_black(Image.open(find(src, "lightning")), 14.0)
	w = bolts.width / 6.0
	for i in range(6):
		col = bolts.crop((round(i * w), 0, round((i + 1) * w), bolts.height))
		box = col.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox()
		col.crop((box[0], 0, box[2], box[3])).save(os.path.join(out, "bolt_%d.png" % i))   # its top stays on the top edge
	print("wrote", out)


if __name__ == "__main__":
	main(sys.argv[1] if len(sys.argv) > 1 else SRC, sys.argv[2] if len(sys.argv) > 2 else OUT)
