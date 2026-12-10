"""Builds the fighter skins (game/characters/skins/<colour>/<part>.png) from Ray's painted parts.
Tooling only, never shipped.
  python3 game/tests/skins_import.py <png_root> <sheet_dir>
png_root: Ray's folders of separate transparent PNGs (01_slate_blue/head.png ...).
sheet_dir: the labelled part sheets (one per colour, 2000x1125, transparent). Parts missing from png_root are cut from the
sheets: the part is found on the sheet, scaled to the slate blue PNG's size and kept to its own alpha.
Every part gets alpha bleeding (the colour of see-through pixels copied out from the paint), so no pale fringe shows when the
game scales it down."""
import os, sys
import numpy as np
from PIL import Image, ImageFilter

PARTS = ["head", "chest", "abdomen", "hips",
	"front_upper_arm", "front_forearm", "front_hand", "front_upper_leg", "front_lower_leg", "front_foot",
	"back_upper_arm", "back_forearm", "back_hand", "back_upper_leg", "back_lower_leg", "back_foot"]
COLOURS = ["slate_blue", "terracotta_rose", "moss_green", "ochre_gold", "dusty_violet", "seafoam_teal", "crimson_rust", "warm_ash"]
SHEETS = {"slate_blue": "8", "terracotta_rose": "9", "moss_green": "10", "ochre_gold": "11", "dusty_violet": "12",
	"seafoam_teal": "13", "crimson_rust": "14", "warm_ash": "15"}
# where each part sits on a sheet: [x0, y0, x1, y1] search windows (between the labels)
CORE = [(60, 320), (400, 600), (720, 890), (1030, 1190)]
LIMB_X = [(70, 230), (300, 440), (520, 670), (740, 900), (970, 1110), (1190, 1340)]
WIN = {}
for i, p in enumerate(PARTS[:4]):
	WIN[p] = (CORE[i][0], 128, CORE[i][1], 368)
for i, p in enumerate(PARTS[4:10]):
	WIN[p] = (LIMB_X[i][0], 460, LIMB_X[i][1], 690)
for i, p in enumerate(PARTS[10:]):
	WIN[p] = (LIMB_X[i][0], 780, LIMB_X[i][1], 1015)


def png_folder(root, colour):
	for d in os.listdir(root):
		if d.endswith(colour):
			return os.path.join(root, d)
	return None


def bbox(a, thr=24):
	ys, xs = np.nonzero(a > thr)
	return xs.min(), ys.min(), xs.max() + 1, ys.max() + 1


def from_sheet(sheet, part, size):
	x0, y0, x1, y1 = WIN[part]
	win = sheet.crop((x0, y0, x1, y1))
	bx = bbox(np.asarray(win)[..., 3])
	return win.crop(bx).resize(size, Image.LANCZOS)


def bleed(im):
	"""see-through pixels take the colour of the nearest paint (repeated 1-px growth), alpha untouched"""
	a = np.asarray(im).astype(np.float32)
	alpha = a[..., 3].copy()
	rgb = a[..., :3] * (alpha[..., None] > 200)
	known = (alpha > 200).astype(np.float32)
	for _ in range(24):
		if known.min() > 0:
			break
		s_rgb = np.zeros_like(rgb)
		s_k = np.zeros_like(known)
		for dy in (-1, 0, 1):
			for dx in (-1, 0, 1):
				s_rgb += np.roll(np.roll(rgb * known[..., None], dy, 0), dx, 1)
				s_k += np.roll(np.roll(known, dy, 0), dx, 1)
		grow = (known == 0) & (s_k > 0)
		rgb[grow] = s_rgb[grow] / s_k[grow][:, None]
		known[grow] = 1
	out = np.dstack([rgb, alpha]).clip(0, 255).astype(np.uint8)
	return Image.fromarray(out, "RGBA")


def main(png_root, sheet_dir, out_dir):
	sheets = {c: Image.open(os.path.join(sheet_dir, SHEETS[c] + ".webp")).convert("RGBA") for c in COLOURS}
	ref = png_folder(png_root, "slate_blue")
	for c in COLOURS:
		os.makedirs(os.path.join(out_dir, c), exist_ok=True)
		folder = png_folder(png_root, c)
		for p in PARTS:
			src = os.path.join(folder, p + ".png") if folder else ""
			if src and os.path.exists(src):
				im = Image.open(src).convert("RGBA")
				how = "png"
			else:
				size = Image.open(os.path.join(ref, p + ".png")).size
				im = from_sheet(sheets[c], p, size)
				how = "sheet"
			bleed(im).save(os.path.join(out_dir, c, p + ".png"), optimize=True)
			if how == "sheet":
				print(c, p, "cut from the sheet")


if __name__ == "__main__":
	main(sys.argv[1], sys.argv[2], os.path.join(os.path.dirname(__file__), "..", "characters", "skins"))
