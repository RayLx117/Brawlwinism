"""Cut Ray's painted home screen sheets (docs/home-art/gemini/, from the prompts in docs/home-art/README.md) into the game's
images in game/ui/home/art/. Green sheets are keyed out (the green unmixed from the edges); black sheets become light (white
paint with the brightness as alpha). Strips that slide sideways are made seamless; the lake's reflection is made from the
scene's mountains, flipped.

  python3 tests/home_cut.py
"""
import os
import numpy as np
from PIL import Image, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "..", "docs", "home-art", "gemini")
OUT = os.path.join(HERE, "..", "ui", "home", "art")
HZ = 745          # the scene's horizon (image rows; the sheets come back 2000 x 1125)


def load(name):
	return np.asarray(Image.open(os.path.join(SRC, name)).convert("RGB")).astype(np.float32)


def save(a, name):
	Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, name))


def key_green(rgb):
	"""unmix the flat green: alpha from how much greener than red/blue a pixel is, then the green taken back out"""
	spill = rgb[..., 1] - np.maximum(rgb[..., 0], rgb[..., 2])
	a = np.clip(1.0 - spill / 230.0, 0.0, 1.0)
	fg = rgb.copy()
	fg[..., 1] = (rgb[..., 1] - (1.0 - a) * 255.0) / np.maximum(a, 1e-3)
	fg = np.clip(fg, 0, 255)
	edge = a < 0.95   # along the edges green can't be more than the red-blue average (no olive fringe)
	fg[..., 1] = np.where(edge, np.minimum(fg[..., 1], (fg[..., 0] + fg[..., 2]) * 0.5 + 8), fg[..., 1])
	a = np.clip((a - 0.12) / 0.88, 0.0, 1.0)   # choke the edge a little
	return np.dstack([fg, a * 255.0])


FOAM = (246.0, 248.0, 250.0)
MIST = (236.0, 240.0, 244.0)


def key_light(rgb, floor=8.0, col=FOAM):
	"""black sheet -> light: the brightness is the alpha, painted in one pale colour (no speckle from dim pixels)"""
	m = rgb.mean(axis=2)
	a = np.clip((m - floor) / (255.0 - floor), 0.0, 1.0)
	fg = np.broadcast_to(np.array(col, np.float32), rgb.shape)
	return np.dstack([fg, a * 255.0])


def feather_v(a, top, bottom):
	"""fade the alpha out over the top and bottom fractions (the strips were cut off flat at their boxes)"""
	h = a.shape[0]
	y = (np.arange(h) + 0.5) / h
	f = np.clip(np.minimum(y / max(top, 1e-6), (1.0 - y) / max(bottom, 1e-6)), 0.0, 1.0)
	f = f * f * (3.0 - 2.0 * f)
	a = a.copy()
	a[..., 3] *= f[:, None]
	return a


def seamless(a, frac=0.12):
	"""cross-fade the right end into the left so the strip wraps; the overlap is dropped"""
	w = a.shape[1]
	n = int(w * frac)
	out = a[:, : w - n].copy()
	t = (np.arange(n) / n)[None, :, None]
	out[:, :n] = a[:, w - n:] * (1.0 - t) + a[:, :n] * t
	return out


def strip(img, y0, y1, x0=36, x1=1964):
	return img[y0:y1 + 1, x0:x1 + 1]


def label(mask):
	"""connected parts of a mask (8-way) -> their boxes"""
	h, w = mask.shape
	seen = np.zeros_like(mask, dtype=bool)
	boxes = []
	ys, xs = np.nonzero(mask)
	for sy, sx in zip(ys, xs):
		if seen[sy, sx]:
			continue
		stack = [(sy, sx)]
		seen[sy, sx] = True
		bx0 = bx1 = sx
		by0 = by1 = sy
		while stack:
			y, x = stack.pop()
			bx0, bx1, by0, by1 = min(bx0, x), max(bx1, x), min(by0, y), max(by1, y)
			for dy in (-1, 0, 1):
				for dx in (-1, 0, 1):
					ny, nx = y + dy, x + dx
					if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not seen[ny, nx]:
						seen[ny, nx] = True
						stack.append((ny, nx))
		boxes.append((bx0, by0, bx1, by1))
	return boxes


def crop_alpha(a, pad=4):
	ys, xs = np.nonzero(a[..., 3] > 8)
	y0, y1, x0, x1 = max(ys.min() - pad, 0), ys.max() + pad, max(xs.min() - pad, 0), xs.max() + pad
	return a[y0:y1 + 1, x0:x1 + 1], (x0, y0)


def scene():
	img = load("scene.webp")
	Image.fromarray(img.astype(np.uint8)).save(os.path.join(OUT, "sky.png"))
	# the reflection: the mountains flipped about the horizon, only where they are darker than the paper, fading with depth
	h = img.shape[0]
	rows = np.arange(HZ, h)
	src = np.clip(2 * HZ - rows, 0, h - 1)
	m = img[src]
	lum = m @ np.array([0.299, 0.587, 0.114], np.float32)
	paper = 232.0
	d = (rows - HZ) / float(h - HZ)
	a = np.clip((paper - lum) / 70.0, 0.0, 1.0) * 0.55 * np.clip(1.0 - d * 1.4, 0.0, 1.0)[:, None] ** 1.3
	lake = np.array([186.0, 197.0, 203.0])
	col = m * 0.75 + lake * 0.25
	refl = np.dstack([col, a * 255.0])
	refl = np.asarray(Image.fromarray(refl.astype(np.uint8), "RGBA").filter(ImageFilter.GaussianBlur(1.2))).astype(np.float32)
	save(refl, "refl.png")


def mist():
	img = load("mist.webp")
	for i, (y0, y1) in enumerate([(106, 299), (401, 563), (668, 782)]):
		a = key_light(strip(img, y0, y1), col=MIST)
		a = feather_v(a, 0.3, 0.3)
		save(seamless(a), "mist%d.png" % i)


def shore():
	img = load("shore.webp")
	sand = key_green(strip(img, 128, 302, 37, 1962))
	sand[-3:, :, 3] = 255.0   # the box's flat bottom runs off the screen
	save(sand, "sand.png")
	global SAND_TOP
	SAND_TOP = []
	for i in range(65):   # its painted top edge (fraction of its height) at 65 points across
		x = min(int(i / 64.0 * (sand.shape[1] - 1)), sand.shape[1] - 1)
		col = sand[:, max(x - 3, 0):x + 4, 3].max(axis=1)
		SAND_TOP.append(float(np.argmax(col > 128)) / sand.shape[0])
	wet = key_green(strip(img, 420, 520, 37, 1962))
	save(wet, "wet.png")


def water():
	img = load("water.webp")
	save(seamless(feather_v(key_light(strip(img, 90, 176)), 0.08, 0.08)), "foam.png")
	save(seamless(feather_v(key_light(strip(img, 250, 346)), 0.08, 0.08)), "lace.png")
	save(seamless(feather_v(key_light(strip(img, 418, 512), 4.0), 0.2, 0.2)), "sheet.png")
	# the glints: each one cut apart, packed in a row, their boxes written for the game
	band = img[585:685]
	mask = band.max(axis=2) > 45
	boxes = [b for b in label(mask) if (b[2] - b[0]) >= 8]
	boxes.sort(key=lambda b: b[0])
	light = key_light(band)
	parts, rects, x = [], [], 0
	for (x0, y0, x1, y1) in boxes:
		p = light[max(y0 - 3, 0):y1 + 4, max(x0 - 3, 0):x1 + 4]
		parts.append(p)
		rects.append((x, 0, p.shape[1], p.shape[0]))
		x += p.shape[1] + 2
	hh = max(p.shape[0] for p in parts)
	atlas = np.zeros((hh, x, 4), np.float32)
	for p, r in zip(parts, rects):
		atlas[:p.shape[0], r[0]:r[0] + p.shape[1]] = p
	save(atlas, "glints.png")
	return rects


def reeds_birds():
	img = load("reeds-birds.webp")
	k = img.shape[1] / 3840.0
	reeds = []
	edges = [237 + i * 286 - 33 for i in range(13)]   # the gaps between the twelve boxes (sheet px)
	for i in range(12):
		x0, x1 = int(edges[i] * k), int(edges[i + 1] * k)
		a = key_green(img[60:790, x0:x1])
		a, (cx, cy) = crop_alpha(a)
		save(a, "reed%02d.png" % i)
		reeds.append(a.shape[1])
	for i in range(4):
		x0 = int((900 - 60 + i * 540) * k)
		x1 = int((900 + 480 + i * 540) * k)
		a, _ = crop_alpha(key_green(img[820:1060, x0:x1]))
		save(a, "bird%d.png" % i)


def menu():
	img = load("menu.webp")
	for i, (y0, y1) in enumerate([(160, 245), (325, 410), (480, 590)]):
		a, _ = crop_alpha(key_green(img[y0:y1, 90:1050]))
		save(a, "under%d.png" % i)
	for i, (x0, x1) in enumerate([(1260, 1400), (1490, 1630), (1715, 1860)]):
		a, _ = crop_alpha(key_green(img[150:320, x0:x1]))
		save(a, "tick%d.png" % i)


SAND_TOP = []


def write_data(rects):
	with open(os.path.join(HERE, "..", "ui", "home", "art_data.gd"), "w") as f:
		f.write("extends RefCounted\n## Measured from Ray's painted home screen sheets (written by tests/home_cut.py, don't edit)\n\n")
		f.write("## each lake glint's box in art/glints.png\nconst GLINTS := [\n")
		for r in rects:
			f.write("\tRect2(%d, %d, %d, %d),\n" % r)
		f.write("]\n## the sand's painted top edge at 65 points across (a fraction of its height down from its top)\nconst SAND_TOP := [")
		f.write(", ".join("%.3f" % v for v in SAND_TOP))
		f.write("]\n")


if __name__ == "__main__":
	os.makedirs(OUT, exist_ok=True)
	scene()
	mist()
	shore()
	write_data(water())
	reeds_birds()
	menu()
	print("written to", os.path.abspath(OUT))
