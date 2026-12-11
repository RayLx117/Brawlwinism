"""Rough layout sketches for Drowned Tower's painted background, fog, light and lightning (to attach to the Gemini prompts in
docs/stage-art/drowned.md). Every background image shares one canvas: the area a painted layer covers in the game (the camera
edge + stage_view.EDGE + 60 px, 2440 x 1460 game px) at 3840 x 2298, so the roof line and the tower land in the same place.

  python3 tests/stage_sketch_drowned.py [out_dir]
"""
import os
import random
import sys
from PIL import Image, ImageDraw, ImageFilter
import stage_sheet as base

HERE = os.path.dirname(os.path.abspath(__file__))
AX, AY, AW, AH = -580, -410, 2440, 1460   # the area in game px (stages/stage.gd "drowned" camera, grown 100)
W = 3840
K = W / AW
H = round(AH * K)                         # 2298
P = lambda x, y: ((x - AX) * K, (y - AY) * K)
ROOF = 540
TOWER = (40, 520, 1240, 1050)
GREEN, BLACK = (0, 255, 0), (0, 0, 0)
RED = (230, 40, 40)
LIGHT = (255, 196, 120)


def guides(d, col=RED, tower=True):
	"""the roof line (nothing above it but sky) and where the tower stands at rest"""
	y = P(0, ROOF)[1]
	base.dashed(d, (0, y), (W, y), col, 4, 30, 20)
	d.text((30, y - 12), "ROOF LINE: no building above this", font=base.font(34), fill=col, anchor="ld")
	if tower:
		x0, y0 = P(TOWER[0], TOWER[1])
		x1, y1 = P(TOWER[2], TOWER[3])
		base.dashed(d, (x0, y0), (x0, y1), col, 3)
		base.dashed(d, (x1, y0), (x1, y1), col, 3)
		d.text(((x0 + x1) / 2, y0 + 60), "the fighting tower stands in front of this part", font=base.font(34, True), fill=col, anchor="ma")


def note(d, s, col=(255, 255, 255)):
	d.text((30, 30), s, font=base.font(40), fill=col)
	d.text((30, 84), "ROUGH LAYOUT SKETCH: follow the placement and sizes; paint it in the game's style; no lines or text in the result",
		font=base.font(28, True), fill=col)


def blocks(d, seed, tops, n, wmin, wmax, fill, lights=0.0, only=None):
	"""n buildings spread across, tops (game y) in the range; lights: share of floors lit (yellow dabs)"""
	r = random.Random(seed)
	x = AX + r.random() * 200
	out = []
	while x < AX + AW and len(out) < n * 3:
		w = r.uniform(wmin, wmax)
		top = r.uniform(*tops)
		if only is None or only(x, x + w):
			out.append((x, top, w))
		x += w + r.uniform(140, 360)
	for x, top, w in out[:n] if only is None else out:
		d.rectangle([P(x, top), P(x + w, AY + AH)], fill=fill)
		y = top + 20
		while y < AY + AH:
			if r.random() < lights:
				x0 = x + r.random() * w * 0.4
				for k in range(r.randint(2, 6)):
					cx, cy = P(x0 + 10 + k * 24, y)
					if cx < P(x + w, 0)[0] - 10:
						d.ellipse([cx - 9, cy - 12, cx + 9, cy + 12], fill=LIGHT)
			y += 34


def sky(out):
	im = Image.new("RGB", (W, H), (30, 35, 47))
	d = ImageDraw.Draw(im)
	hy = P(0, ROOF + 140)[1]
	for i in range(12):   # lighter and warmer toward the horizon
		u = i / 11
		y = P(0, AY)[1] + (hy - P(0, AY)[1]) * u
		c = tuple(int(a + (b - a) * u) for a, b in zip((30, 35, 47), (92, 74, 66)))
		d.rectangle([0, y, W, H], fill=c)
	for i, y in enumerate([300, 620, 900, 1150]):   # cloud banks (rough)
		d.line([(x, y + 60 * ((x // 400 + i) % 2)) for x in range(0, W + 400, 400)], fill=(70, 76, 92), width=6)
	guides(d, (255, 120, 90), False)
	note(d, "SKY  (opaque, 3840 x 2298): storm clouds, darkest at the top; warm city haze low at the horizon")
	im.save(os.path.join(out, "sketch-sky.png"))


def city_lights(out):
	im = Image.new("RGB", (W, H), BLACK)
	d = ImageDraw.Draw(im)
	blocks(d, 3, (ROOF - 20, ROOF + 200), 12, 90, 200, (28, 28, 34), 0.35)
	guides(d)
	note(d, "DISTANT CITY LIGHTS  (on black, 3840 x 2298): only faint outlines and window light through thick fog")
	im.save(os.path.join(out, "sketch-city-lights.png"))


def city_far(out):
	im = Image.new("RGB", (W, H), GREEN)
	d = ImageDraw.Draw(im)
	blocks(d, 5, (ROOF + 10, ROOF + 260), 7, 110, 260, (96, 104, 120), 0.25)
	guides(d)
	note(d, "FAR CITY  (on flat green, 3840 x 2298): 7 soft, fogged, abstract buildings, widely spaced", (20, 20, 20))
	im.save(os.path.join(out, "sketch-city-far.png"))


def city_near(out):
	im = Image.new("RGB", (W, H), GREEN)
	d = ImageDraw.Draw(im)
	blocks(d, 9, (ROOF + 50, ROOF + 300), 6, 150, 300, (40, 44, 56), 0.2)
	guides(d)
	note(d, "NEAR CITY  (on flat green, 3840 x 2298): 6 dark abstract buildings, crisper, widely spaced", (20, 20, 20))
	im.save(os.path.join(out, "sketch-city-near.png"))


def lowrise(out):
	im = Image.new("RGB", (W, H), GREEN)
	d = ImageDraw.Draw(im)
	r = random.Random(13)
	for side in (-1, 1):   # from just behind each end of the tower outward, stepping down
		x = TOWER[0] + 120 if side < 0 else TOWER[2] - 120
		top = ROOF + 110
		while AX < x < AX + AW:
			w = r.uniform(170, 300)
			x0 = x - w if side < 0 else x
			d.rectangle([P(x0, top), P(x0 + w, AY + AH)], fill=(26, 28, 36))
			for k in range(int((AY + AH - top) / 50)):
				if r.random() < 0.3:
					for j in range(r.randint(2, 4)):
						cx, cy = P(x0 + 30 + j * 34, top + 30 + k * 50)
						d.ellipse([cx - 10, cy - 14, cx + 10, cy + 14], fill=LIGHT)
			x += (w + r.uniform(30, 90)) * side
			top += r.uniform(10, 60)
	guides(d)
	note(d, "LOW BUILDINGS BESIDE THE TOWER  (on flat green, 3840 x 2298): only left and right of it; middle stays green", (20, 20, 20))
	im.save(os.path.join(out, "sketch-lowrise.png"))


def fog(out, name, seed, top, n, title):
	im = Image.new("RGB", (W, H), BLACK)
	d = ImageDraw.Draw(im)
	r = random.Random(seed)
	for i in range(n):
		cx, cy = P(AX + r.random() * AW, top + r.random() * r.random() * 520)
		w, h = r.uniform(500, 1000), r.uniform(100, 260)
		v = r.randint(60, 130)
		d.ellipse([cx - w, cy - h, cx + w, cy + h], fill=(v, v, v + 6))
	im = im.filter(ImageFilter.GaussianBlur(60))
	d = ImageDraw.Draw(im)
	guides(d)
	note(d, title)
	im.save(os.path.join(out, name))


def light_city(out):
	im = Image.new("RGB", (W, H), BLACK)
	d = ImageDraw.Draw(im)
	for i in range(30):   # rising from the bottom, fading up past the roof line
		y = H - i * 40
		c = int(150 * (1 - i / 30) ** 2)
		d.rectangle([0, y - 40, W, y], fill=(c, int(c * 0.62), int(c * 0.36)))
	im = im.filter(ImageFilter.GaussianBlur(30))
	d = ImageDraw.Draw(im)
	guides(d)
	note(d, "CITY UPLIGHT  (on black, 3840 x 2298): warm light rising from below, gone by the roof line")
	im.save(os.path.join(out, "sketch-light-city.png"))


def light_beacon(out):
	im = Image.new("RGB", (512, 512), BLACK)
	d = ImageDraw.Draw(im)
	for rr, c in [(220, 40), (140, 90), (60, 170), (16, 255)]:
		d.ellipse([256 - rr, 256 - rr, 256 + rr, 256 + rr], fill=(c, int(c * 0.16), int(c * 0.1)))
	im = im.filter(ImageFilter.GaussianBlur(18))
	d = ImageDraw.Draw(im)
	d.text((12, 12), "BEACON BLOOM (on black, 512 x 512)", font=base.font(22), fill=(255, 255, 255))
	im.save(os.path.join(out, "sketch-light-beacon.png"))


def lightning(out):
	w, h = 3840, 2160
	im = Image.new("RGB", (w, h), BLACK)
	d = ImageDraw.Draw(im)
	r = random.Random(21)
	cw = w // 6
	for c in range(6):
		if c:
			d.line([(c * cw, 0), (c * cw, h)], fill=(70, 70, 70), width=3)
		x, y = c * cw + cw / 2, 0
		pts = [(x, y)]
		while y < h * 0.7:
			y += r.uniform(60, 140)
			x = min(c * cw + cw - 60, max(c * cw + 60, x + r.uniform(-90, 90)))
			pts.append((x, y))
		d.line(pts, fill=(230, 235, 255), width=10)
		for k in range(r.randint(1, 3)):
			a = pts[r.randint(3, len(pts) - 3)]
			d.line([a, (a[0] + r.uniform(-140, 140), a[1] + r.uniform(160, 320))], fill=(180, 190, 230), width=5)
		d.text((c * cw + 20, h - 60), f"bolt {c + 1}", font=base.font(30), fill=(140, 140, 140))
	im.save(os.path.join(out, "sketch-lightning.png"))


if __name__ == "__main__":
	out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "..", "..", "docs", "stage-art", "drowned")
	os.makedirs(out, exist_ok=True)
	sky(out)
	city_lights(out)
	city_far(out)
	city_near(out)
	lowrise(out)
	fog(out, "sketch-fog-far.png", 31, ROOF - 60, 26, "FAR FOG  (on black, 3840 x 2298): pale watercolour mist low down, in front of the far city")
	fog(out, "sketch-fog-near.png", 37, ROOF + 40, 18, "NEAR FOG  (on black, 3840 x 2298): thinner drifts, lower, in front of the near city")
	light_city(out)
	light_beacon(out)
	lightning(out)
	print("wrote", out)
