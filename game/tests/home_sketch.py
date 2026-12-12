"""Template sheets for the home screen's painted assets (to attach to the Gemini prompts in docs/home-art/README.md).
Every sheet is 3840 x 2160 (16:9). Boxes are where to paint; labels and dashed lines sit outside them. The screen is 1280 x 720
game px; full-width strips are 3700 sheet px wide, so 1 game px = K sheet px.

  python3 tests/home_sketch.py [out_dir]
"""
import os
import sys
from PIL import Image, ImageDraw
import stage_sheet as base

HERE = os.path.dirname(os.path.abspath(__file__))
W, H = 3840, 2160
X0, SW = 70, 3700                  # a full-width strip
K = SW / 1280.0
GREEN, BLACK = (0, 255, 0), (0, 0, 0)
RED = (230, 40, 40)
GREY = (90, 90, 90)
LIGHT = (150, 150, 150)
PAPER = (232, 230, 223)


def label(d, xy, s, col, size=40, anchor="ld", bold=False):
	d.text(xy, s, font=base.font(size, bold), fill=col, anchor=anchor)


def box(d, x0, y0, x1, y1, col, fill=None):
	if fill:
		d.rectangle([x0, y0, x1, y1], fill=fill)
	for a, b in [((x0, y0), (x1, y0)), ((x1, y0), (x1, y1)), ((x1, y1), (x0, y1)), ((x0, y1), (x0, y0))]:
		base.dashed(d, (a[0], a[1]), (b[0], b[1]), col, 4, 24, 14)


def strip(d, y, h, name, note, col, fill=None):
	"""a full-width strip box with its name above; returns its bottom"""
	box(d, X0, y, X0 + SW, y + h, col, fill)
	label(d, (X0, y - 12), name, col, 42, bold=True)
	label(d, (X0 + SW, y - 12), note, col, 34, anchor="rd")
	return y + h


def scene(out):
	"""1. the whole screen as a layout: sky, mountains, sun, lake; where the title, menu, shore and reeds go (painted apart)"""
	S = W / 1280.0
	im = Image.new("RGB", (W, H), PAPER)
	d = ImageDraw.Draw(im)
	hz = 478 * S
	# rough mountain bands above the horizon, and the lake below
	import math
	for i, (top, col) in enumerate([(320, (204, 208, 212)), (355, (180, 188, 196)), (395, (156, 166, 178))]):
		pts = [(0, hz)]
		for j in range(0, 161):   # soft rolling ridges, not peaks
			x = j * W / 160
			u = x / W
			y = (top + 26 * math.sin(u * 7.0 + i * 2.1) + 14 * math.sin(u * 17.0 + i * 1.3)) * S
			pts.append((x, y))
		pts.append((W, hz))
		d.polygon(pts, fill=col)
	d.rectangle([0, hz, W, H], fill=(205, 210, 214))
	d.ellipse([975 * S - 64 * S, 200 * S - 64 * S, 975 * S + 64 * S, 200 * S + 64 * S], fill=(214, 170, 152))
	base.dashed(d, (0, hz), (W, hz), RED, 5, 30, 20)
	label(d, (30, hz + 14), "HORIZON: far shore. Misty mountains above, still lake below", RED, 36, "la")
	t = (270 * S, 70 * S, 1010 * S, 320 * S)
	box(d, *t, RED)
	label(d, ((t[0] + t[2]) / 2, (t[1] + t[3]) / 2), "TITLE (painted separately): keep this sky calm and pale", RED, 48, "mm", True)
	m = (430 * S, 395 * S, 850 * S, 510 * S)
	box(d, *m, RED)
	label(d, ((m[0] + m[2]) / 2, (m[1] + m[3]) / 2), "MENU TEXT: soft, low contrast here", RED, 44, "mm", True)
	label(d, (975 * S, 290 * S), "SUN", RED, 40, "mm", True)
	sy = 640 * S
	base.dashed(d, (0, sy), (W, sy), GREY, 4, 24, 16)
	label(d, (W / 2, sy + 20), "SHORE AND WATER EDGE (painted separately): just keep the lake going down to here and past it", GREY, 40, "ma")
	for x0, x1 in [(0, 230 * S), (1080 * S, W)]:
		box(d, x0 + 6, 520 * S, x1 - 6, H - 6, GREY)
	label(d, (115 * S, 560 * S), "REEDS", GREY, 40, "mm", True)
	label(d, (1180 * S, 560 * S), "REEDS", GREY, 40, "mm", True)
	label(d, (30, 30), "LAYOUT SKETCH, 3840 x 2160: paint the scene, not these lines or words", RED, 44, "la", True)
	im.save(os.path.join(out, "sketch-scene.png"))


def mist(out):
	"""2. three mist banks on black (the game adds them as light and slides them sideways, so each wraps left to right)"""
	im = Image.new("RGB", (W, H), BLACK)
	d = ImageDraw.Draw(im)
	y = 220
	for i, (h, note) in enumerate([(126, "far bank: widest, faintest"), (108, "middle bank"), (84, "near bank: thinnest, most solid")]):
		y = strip(d, y, round(h * K), "MIST %d" % (i + 1), note + "; seamless left/right", LIGHT) + 190
	label(d, (30, 30), "MIST SHEET, 3840 x 2160, on pure black: paint only inside the boxes", LIGHT, 44, "la", True)
	im.save(os.path.join(out, "sheet-mist.png"))


def shore(out):
	"""3. the still beach: dry sand, and the darker wet band the waves leave (both on green)"""
	im = Image.new("RGB", (W, H), GREEN)
	d = ImageDraw.Draw(im)
	y = 260
	b = strip(d, y, round(110 * K), "SAND", "fills the whole box; the top edge is the water line at low tide", GREY)
	y = b + 260
	b = strip(d, y, round(40 * K), "WET SAND", "darker damp sand; top edge sharp, bottom edge soft and ragged", GREY)
	y = b + 260
	label(d, (X0, y), "The game keeps the sand still. Waves run up over it and back (the foam sheet), and the wet band", GREY, 40, "la")
	label(d, (X0, y + 60), "shows where the water has just been, drying out after each wave.", GREY, 40, "la")
	label(d, (30, 30), "SHORE SHEET, 3840 x 2160, on flat green: paint only inside the boxes", GREY, 44, "la", True)
	im.save(os.path.join(out, "sheet-shore.png"))


def foam(out):
	"""4. the moving water, painted as light on black: the wave's foam rim, the lace it leaves going back, glints"""
	im = Image.new("RGB", (W, H), BLACK)
	d = ImageDraw.Draw(im)
	y = 220
	for name, h, note in [
		("FOAM EDGE", 40, "the rim of a wave running up the sand; seamless left/right"),
		("RECEDING LACE", 60, "broken foam net and bubbles left as it slides back; seamless"),
		("WATER SHEET", 60, "thin water over sand: faint pale streaks and glints; seamless"),
		("LAKE GLINTS", 60, "small separate horizontal light dashes, about 40 of them, spread out"),
	]:
		y = strip(d, y, round(h * K), name, note, LIGHT) + 150
	label(d, (30, 30), "WATER SHEET, 3840 x 2160, on pure black: paint only inside the boxes", LIGHT, 44, "la", True)
	im.save(os.path.join(out, "sheet-water.png"))


def reeds(out):
	"""5. single reed blades (the game plants and sways each one) and a bird's wing beat"""
	im = Image.new("RGB", (W, H), GREEN)
	d = ImageDraw.Draw(im)
	n, bw, gap, y0, y1 = 12, 220, 66, 200, 1450
	x = (W - (n * bw + (n - 1) * gap)) / 2
	for i in range(n):
		box(d, x, y0, x + bw, y1, GREY)
		label(d, (x + bw / 2, y0 - 12), str(i + 1), GREY, 40, "md", True)
		base.dashed(d, (x, y1 - 30), (x + bw, y1 - 30), RED, 3, 12, 8)
		x += bw + gap
	label(d, (W / 2, y1 + 20), "REEDS: one blade per box, its root on the red line, standing up the middle; 4 of them with a seed head", GREY, 38, "ma")
	bx = (W - (4 * 420 + 3 * 120)) / 2
	for i, s in enumerate(["wings up", "wings level", "wings down", "wings level"]):
		box(d, bx, 1650, bx + 420, 1950, GREY)
		label(d, (bx + 210, 1980), "BIRD %d: %s" % (i + 1, s), GREY, 34, "ma")
		bx += 540
	label(d, (30, 30), "REEDS AND BIRD SHEET, 3840 x 2160, on flat green: paint only inside the boxes", GREY, 44, "la", True)
	im.save(os.path.join(out, "sheet-reeds-birds.png"))


def title(out):
	"""6. the title, on green"""
	im = Image.new("RGB", (W, H), GREEN)
	d = ImageDraw.Draw(im)
	box(d, 160, 360, W - 160, 1800, GREY)
	label(d, (160, 340), "TITLE: the whole logo and its splatter inside this box", GREY, 44, bold=True)
	label(d, (30, 30), "TITLE SHEET, 3840 x 2160, on flat green", GREY, 44, "la", True)
	im.save(os.path.join(out, "sheet-title.png"))


def menu(out):
	"""7. the menu's brush marks: the selected row's underline and the pointer tick"""
	im = Image.new("RGB", (W, H), GREEN)
	d = ImageDraw.Draw(im)
	for i in range(3):
		y = 300 + i * 320
		box(d, 200, y, 200 + 1800, y + 170, GREY)
		label(d, (200, y - 12), "UNDERLINE %d" % (i + 1), GREY, 40, bold=True)
	for i in range(3):
		x = 2400 + i * 440
		box(d, x, 300, x + 300, 600, GREY)
		label(d, (x, 288), "TICK %d" % (i + 1), GREY, 40, bold=True)
	label(d, (30, 30), "MENU MARKS SHEET, 3840 x 2160, on flat green: paint only inside the boxes", GREY, 44, "la", True)
	im.save(os.path.join(out, "sheet-menu.png"))


if __name__ == "__main__":
	out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "..", "..", "docs", "home-art")
	os.makedirs(out, exist_ok=True)
	for f in (scene, mist, shore, foam, reeds, title, menu):
		f(out)
	print("written to", os.path.abspath(out))
