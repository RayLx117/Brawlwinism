"""The Practice stage's surface sheet for painting (Gemini or by hand), and cutting the painted sheet back into pieces.

  python3 tests/stage_sheet.py make  [out_dir]                 the blank labelled template + a map of where each piece goes
  python3 tests/stage_sheet.py cut   painted.png  [out_dir]     the painted sheet (any size, same 16:9 layout) -> one PNG a piece

Every surface the fighters can touch is laid out "unfolded" at 2 sheet px per game px, in the stage's own left-to-right order:
each top sits right above its front (the fold is the front lip), each side face sits beside the front it turns away from. The
pieces cover the camera's hidden edge plus 40 px of bleed (stages/stage_view.gd EDGE), so no camera move ever shows past them.
Numbers come from stages/stage.gd (practice) and stages/ground_view.gd (D, PD, PT, SIDE_MAX, SIDE_K).
"""
import os
import sys
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
FONT = os.path.join(HERE, "..", "fonts", "Gelasio.ttf")
FONT_I = os.path.join(HERE, "..", "fonts", "Gelasio-Italic.ttf")

W, H = 3840, 2160           # the sheet: 16:9 (Gemini's 4K landscape)
S = 2                        # sheet px per game px
GX = lambda x: 80 + (x - 150) * S   # game x -> sheet x (the ground's left end at 80)

CAM = (-160, -90, 1280, 720)   # the hidden camera edge (stage.gd practice "camera")
BLEED = 40

# the pieces: id, label, kind (top / front / side), sheet box (x0, y0, x1, y1), game size (w x h), note.
# side faces are unfolded: their width is the face's full depth at its deepest (it narrows in game as the camera turns).
PIECES = [
	("wall_side", "WALL - SIDE", "side", (GX(1180) - 40 - 128, 80, GX(1180) - 40, 1460), (64, 690),
		"faces left; right edge meets the wall front, left edge is deep in the distance"),
	("wall_front", "WALL - FRONT", "front", (GX(1180), 80, GX(1320), 1460), (140, 690),
		"faces you; its bottom stands on the floor's front lip"),
	("ground_top", "FLOOR - TOP", "top", (GX(150), 1500, GX(1220), 1580), (1070, 40),
		"walked on; bottom edge = front lip, top edge = far back; feet stand on the dashed middle line"),
	("ground_front", "FLOOR - FRONT", "front", (GX(150), 1620, GX(1320), 2020), (1170, 200),
		"faces you; left edge is the open cliff, top edge the front lip"),
	("plat1_top", "PLATFORM 1 - TOP", "top", (GX(262), 900, GX(528), 944), (266, 22), "the left floating slab's top"),
	("plat1_front", "PLATFORM 1 - FRONT", "front", (GX(262), 984, GX(528), 1012), (266, 14), "its front edge (slab thickness)"),
	("plat1_side", "P1 - RIGHT SIDE", "side", (GX(528) + 40, 984, GX(528) + 40 + 72, 1012), (36, 14),
		"left edge meets the front, right edge is deep"),
	("plat2_top", "PLATFORM 2 - TOP", "top", (GX(772), 900, GX(1038), 944), (266, 22), "the right floating slab's top"),
	("plat2_front", "PLATFORM 2 - FRONT", "front", (GX(772), 984, GX(1038), 1012), (266, 14), "its front edge (slab thickness)"),
	("plat2_side", "P2 - LEFT SIDE", "side", (GX(772) - 40 - 72, 984, GX(772) - 40, 1012), (36, 14),
		"right edge meets the front, left edge is deep"),
]
# the current concrete colours (stage.gd PAINT) as the boxes' base, so the light reads: tops lit, sides mid, fronts shaded
TINT = {"top": (201, 200, 192), "side": (189, 188, 181), "front": (167, 167, 161)}
OUTSIDE = (96, 104, 112)
MARK = (210, 40, 40)


def font(size, italic=False):
	return ImageFont.truetype(FONT_I if italic else FONT, size)


def dashed(d, a, b, col, w=3, dash=18, gap=12):
	(x0, y0), (x1, y1) = a, b
	n = max(abs(x1 - x0), abs(y1 - y0))
	t = 0
	while t < n:
		u0, u1 = t / n, min(t + dash, n) / n
		d.line([(x0 + (x1 - x0) * u0, y0 + (y1 - y0) * u0), (x0 + (x1 - x0) * u1, y0 + (y1 - y0) * u1)], fill=col, width=w)
		t += dash + gap


def make(out):
	os.makedirs(out, exist_ok=True)
	im = Image.new("RGB", (W, H), OUTSIDE)
	d = ImageDraw.Draw(im)
	# registration crosses in the corners (so a painted sheet that drifted can be lined back up)
	for cx, cy in [(30, 30), (W - 30, 30), (30, H - 30), (W - 30, H - 30)]:
		d.line([(cx - 20, cy), (cx + 20, cy)], fill=(255, 255, 255), width=4)
		d.line([(cx, cy - 20), (cx, cy + 20)], fill=(255, 255, 255), width=4)
	for pid, label, kind, (x0, y0, x1, y1), (gw, gh), note in PIECES:
		d.rectangle([x0, y0, x1 - 1, y1 - 1], fill=TINT[kind])
		d.rectangle([x0 - 3, y0 - 3, x1 + 2, y1 + 2], outline=(20, 20, 24), width=3)
	# camera edge lines inside the big pieces: past them the camera never looks (bleed only)
	cx1 = GX(CAM[2])
	dashed(d, (cx1, 1620), (cx1, 2020), MARK)                  # floor front: right of x 1280
	dashed(d, (80, 1620 + (CAM[3] - 560) * S), (GX(1320), 1620 + (CAM[3] - 560) * S), MARK)   # floor front: below y 720
	dashed(d, (cx1, 80), (cx1, 1460), MARK)                    # wall front: right of x 1280
	wy = 80 + (CAM[1] + BLEED - (-130)) * 0 + (CAM[1] - (-130)) * S
	dashed(d, (GX(1180) - 168, wy), (GX(1320), wy), MARK)      # wall: above y -90
	# feet lines on the tops (the collision line, mid-depth)
	for pid, label, kind, (x0, y0, x1, y1), _, _ in PIECES:
		if kind == "top":
			dashed(d, (x0 + 6, (y0 + y1) / 2), (x1 - 6, (y0 + y1) / 2), (40, 90, 200), 2, 10, 10)
	# labels (outside the boxes, in the grey that gets cut away)
	f = font(30)
	fs = font(22, True)
	for pid, label, kind, (x0, y0, x1, y1), (gw, gh), note in PIECES:
		px = f"{x1 - x0} x {y1 - y0} px"
		if pid == "wall_side":
			d.text((x0 - 12, y0 + 10), label, font=f, fill=(255, 255, 255), anchor="ra")
			d.text((x0 - 12, y0 + 48), px, font=fs, fill=(230, 230, 230), anchor="ra")
		elif pid == "wall_front":
			d.text((x1 + 16, y0 + 10), label, font=f, fill=(255, 255, 255))
			d.text((x1 + 16, y0 + 48), px, font=fs, fill=(230, 230, 230))
		elif pid in ("ground_top", "plat1_top", "plat2_top"):
			d.text((x0, y0 - 10), f"{label}   {px}", font=f if pid == "ground_top" else fs, fill=(255, 255, 255), anchor="ld")
		elif pid == "ground_front":
			d.text((x0, y1 + 12), f"{label}   {px}", font=f, fill=(255, 255, 255), anchor="la")
		elif pid in ("plat1_front", "plat2_front"):
			d.text((x0, y1 + 10), f"{label}   {px}", font=fs, fill=(255, 255, 255), anchor="la")
		else:
			d.text(((x0 + x1) / 2, y1 + 44), label, font=font(18, True), fill=(255, 255, 255), anchor="ma")
	# the legend on the right
	lx = 2800
	y = 90
	d.text((lx, y), "PRACTICE STAGE - SURFACE SHEET", font=font(40), fill=(255, 255, 255))
	y += 80
	lines = [
		"Paint the stage's surfaces INSIDE the coloured boxes only.",
		"Keep every box exactly where it is and exactly its size.",
		"Leave the grey and this text as they are (they get cut away).",
		"",
		"Each piece is laid out unfolded, in the stage's own order:",
		"- a TOP sits right above its FRONT: the line between them is",
		"  the front lip, the near edge you see the fighters stand on",
		"- a SIDE sits beside the front it turns away from: the edge",
		"  touching the front is the near corner, the far edge is deep",
		"",
		"Box shades show the light: tops lightest, fronts darkest.",
		"Blue dashes: where feet stand (paint nothing there that",
		"  reads as a step or a gap).",
		"Red dashes: the camera never looks past them; paint past",
		"  them anyway, plainer (it covers a screen shake).",
		"",
		"Paint flat, straight-on: no perspective inside a box",
		"(the game folds and tilts the pieces itself).",
		"No shadows of fighters, no background, no sky.",
	]
	for s in lines:
		d.text((lx, y), s, font=font(23), fill=(240, 240, 240))
		y += 34
	ctx = context(980)
	im.paste(ctx, (lx, H - ctx.height - 70))
	d.text((lx, H - ctx.height - 80), "Where each piece goes (the whole camera area):", font=font(24, True), fill=(255, 255, 255), anchor="ld")
	im.save(os.path.join(out, "practice-surface-sheet.png"))
	ctx_big = context(1920)
	ctx_big.save(os.path.join(out, "practice-surface-map.png"))
	print("wrote", out)


def context(w):
	"""the stage as the camera sees it fully zoomed out, each surface filled and labelled (vanishing x in the middle)"""
	x0, y0, x1, y1 = CAM[0] - BLEED, CAM[1] - BLEED, CAM[2] + BLEED, CAM[3] + BLEED
	k = w / (x1 - x0)
	h = int((y1 - y0) * k)
	im = Image.new("RGB", (w, h), (236, 228, 211))
	d = ImageDraw.Draw(im)
	P = lambda x, y: ((x - x0) * k, (y - y0) * k)
	vx = (CAM[0] + CAM[2]) / 2
	dw = min(32, abs(vx - 1180) * 0.045)        # the wall's side half-depth
	polys = [
		("ground_top", "top", [(150, 560), (1180 + dw, 560), (1180 - dw, 520), (150, 520)]),
		("ground_front", "front", [(150, 560), (1320, 560), (1320, 760), (150, 760)]),
		("wall_side", "side", [(1180 + dw, -130), (1180 - dw, -170), (1180 - dw, 520), (1180 + dw, 560)]),
		("wall_front", "front", [(1180 + dw, -130), (1320, -130), (1320, 560), (1180 + dw, 560)]),
	]
	for i, (a, b) in enumerate([(280, 510), (790, 1020)]):
		pd = 11
		la = min(32, abs(vx - a) * 0.045) * 0.55 if vx < a else 0
		rb = min(32, abs(vx - b) * 0.045) * 0.55 if vx > b else 0
		polys.append((f"plat{i + 1}_top", "top", [(a - la, 411), (b + rb, 411), (b - rb, 389), (a + la, 389)]))
		polys.append((f"plat{i + 1}_front", "front", [(a - la, 411), (b + rb, 411), (b + rb, 425), (a - la, 425)]))
	for pid, kind, pts in polys:
		d.polygon([P(*p) for p in pts], fill=TINT[kind], outline=(20, 20, 24))
	# the camera edge
	d.rectangle([P(CAM[0], CAM[1]), P(CAM[2], CAM[3])], outline=MARK, width=max(2, int(3 * k)))
	f = font(max(12, int(22 * k)))
	tags = {"ground_top": (600, 540, "FLOOR - TOP"), "ground_front": (600, 650, "FLOOR - FRONT"),
		"wall_front": (1240, 200, "WALL\nFRONT"), "wall_side": (1180, 80, "WALL\nSIDE"),
		"plat1_top": (395, 370, "PLATFORM 1  (top + front)"), "plat2_top": (905, 370, "PLATFORM 2  (top + front)")}
	for pid, (x, y, s) in tags.items():
		d.multiline_text(P(x, y), s, font=f, fill=(20, 20, 24), anchor="ma" if "\n" not in s else "ma", align="center")
	d.text(P(CAM[0] + 10, CAM[1] + 10), "camera edge (red): the screen never shows past it", font=font(max(11, int(18 * k)), True), fill=MARK)
	return im


def box_size(pid):
	for p in PIECES:
		if p[0] == pid:
			x0, y0, x1, y1 = p[3]
			return (x1 - x0, y1 - y0)


def _lum(im, box):
	"""mean brightness of a strip"""
	g = im.crop(box).convert("L")
	h = g.histogram()
	n = sum(h)
	return sum(i * c for i, c in enumerate(h)) / max(1, n)


def trim(im, x0, y0, x1, y1, most=16):
	"""step each edge in past the dark outline a painter drew round the box (stops at the paint, or after `most` px)"""
	inner = _lum(im, (x0 + (x1 - x0) // 4, y0 + (y1 - y0) // 4, x1 - (x1 - x0) // 4, y1 - (y1 - y0) // 4))
	dark = inner * 0.8
	lim_x = min(most, (x1 - x0) // 5)
	lim_y = min(most, (y1 - y0) // 5)
	t = 0
	while t < lim_y and _lum(im, (x0, y0 + t, x1, y0 + t + 1)) < dark: t += 1
	ny0 = y0 + t + 1
	t = 0
	while t < lim_y and _lum(im, (x0, y1 - t - 1, x1, y1 - t)) < dark: t += 1
	ny1 = y1 - t - 1
	t = 0
	while t < lim_x and _lum(im, (x0 + t, ny0, x0 + t + 1, ny1)) < dark: t += 1
	nx0 = x0 + t + 1
	t = 0
	while t < lim_x and _lum(im, (x1 - t - 1, ny0, x1 - t, ny1)) < dark: t += 1
	nx1 = x1 - t - 1
	return nx0, ny0, nx1, ny1


def cut(src, out):
	os.makedirs(out, exist_ok=True)
	im = Image.open(src).convert("RGBA")
	if im.size != (W, H):
		im = im.resize((W, H), Image.LANCZOS)
	for pid, label, kind, (x0, y0, x1, y1), _, _ in PIECES:   # trimmed off the box's ink outline, back to full size
		x0, y0, x1, y1 = trim(im, x0, y0, x1, y1)
		im.crop((x0, y0, x1, y1)).resize(box_size(pid), Image.LANCZOS).save(os.path.join(out, pid + ".png"))
	print("cut", len(PIECES), "pieces into", out)


if __name__ == "__main__":
	cmd = sys.argv[1] if len(sys.argv) > 1 else "make"
	if cmd == "make":
		make(sys.argv[2] if len(sys.argv) > 2 else os.path.join(HERE, "..", "..", "docs", "stage-sheet"))
	elif cmd == "cut":
		cut(sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else os.path.join(HERE, "..", "stages", "art", "practice"))
