"""Drowned Tower's surface sheet for painting (Gemini or by hand), and cutting the painted sheet back into pieces.

  python3 tests/stage_sheet_drowned.py make  [out_dir]               the blank labelled template
  python3 tests/stage_sheet_drowned.py cut   painted.png  [out_dir]   the painted sheet (any size, same layout) -> one PNG a piece

The tower's four faces unfolded (and its beacon mast twice, lamp off and on, on flat green) at 2 sheet px per game px: the roof (top) right above the front wall (the fold is the front
lip), each side face beside the front corner it turns away from. Sizes cover the camera's hidden edge plus 40 px of bleed.
Numbers from stages/stage.gd ("drowned": block 40..1240, roof 540, camera bottom 950) and stages/ground_view.gd (D 20,
SIDE_MAX 32). Shares its drawing and cutting helpers with stage_sheet.py (Practice).
"""
import os
import sys
from PIL import Image, ImageDraw
import stage_sheet as base

HERE = os.path.dirname(os.path.abspath(__file__))
W, H = base.W, base.H
S = 2
X0, X1, ROOF, BOTTOM = 40, 1240, 540, 990   # the block's ends, its roof, the art's bottom (camera edge 950 + 40)
D, SIDE_MAX = 20, 32
FX = 248                                     # the front's left edge on the sheet
SX = lambda x: FX + (x - X0) * S

# id, label, kind, sheet box, game size, note
PIECES = [
	("roof_top", "ROOF - TOP", "top", (SX(X0 - SIDE_MAX), 90, SX(X1 + SIDE_MAX), 90 + 2 * D * S), (X1 - X0 + 2 * SIDE_MAX, 2 * D),
		"walked on; bottom edge = front lip, top edge = far back"),
	("tower_front", "TOWER - FRONT", "front", (SX(X0), 220, SX(X1), 220 + (BOTTOM - ROOF - D) * S), (X1 - X0, BOTTOM - ROOF - D),
		"faces you; windows go here"),
	("tower_side_l", "LEFT SIDE", "side", (SX(X0) - 40 - 2 * SIDE_MAX * S, 220, SX(X0) - 40, 220 + (BOTTOM - ROOF - D) * S), (2 * SIDE_MAX, BOTTOM - ROOF - D),
		"right edge = the near corner"),
	("tower_side_r", "RIGHT SIDE", "side", (SX(X1) + 40, 220, SX(X1) + 40 + 2 * SIDE_MAX * S, 220 + (BOTTOM - ROOF - D) * S), (2 * SIDE_MAX, BOTTOM - ROOF - D),
		"left edge = the near corner"),
	("beacon_off", "BEACON - OFF", "sprite", (SX(X0), 1240, SX(X0) + 400, 1640), (100, 100), "the mast, its lamp dark"),
	("beacon_on", "BEACON - ON", "sprite", (SX(X0) + 460, 1240, SX(X0) + 860, 1640), (100, 100), "the same mast, its lamp lit red"),
]
TINT = {"top": (96, 101, 110), "side": (58, 63, 72), "front": (74, 79, 88), "sprite": (0, 255, 0)}


def make(out):
	os.makedirs(out, exist_ok=True)
	im = Image.new("RGB", (W, H), base.OUTSIDE)
	d = ImageDraw.Draw(im)
	for cx, cy in [(30, 30), (W - 30, 30), (30, H - 30), (W - 30, H - 30)]:
		d.line([(cx - 20, cy), (cx + 20, cy)], fill=(255, 255, 255), width=4)
		d.line([(cx, cy - 20), (cx, cy + 20)], fill=(255, 255, 255), width=4)
	for pid, label, kind, (x0, y0, x1, y1), _, _ in PIECES:
		d.rectangle([x0, y0, x1 - 1, y1 - 1], fill=TINT[kind])
		d.rectangle([x0 - 3, y0 - 3, x1 + 2, y1 + 2], outline=(20, 20, 24), width=3)
	for pid in ("beacon_off", "beacon_on"):   # a faint guide: where the mast stands (its foot on the bottom middle)
		x0, y0, x1, y1 = [p for p in PIECES if p[0] == pid][0][3]
		base.dashed(d, ((x0 + x1) / 2, y1 - 20), ((x0 + x1) / 2, y0 + 40), (0, 150, 0), 2, 10, 10)
	t = PIECES[0][3]
	base.dashed(d, (t[0] + 6, (t[1] + t[3]) / 2), (t[2] - 6, (t[1] + t[3]) / 2), (40, 90, 200), 2, 10, 10)   # where feet stand
	f = base.font(30)
	fs = base.font(22, True)
	for pid, label, kind, (x0, y0, x1, y1), (gw, gh), note in PIECES:
		px = f"{x1 - x0} x {y1 - y0} px"
		if kind == "sprite":
			d.text((x0, y1 + 14), label, font=fs, fill=(255, 255, 255), anchor="la")
		elif kind == "side":
			d.text(((x0 + x1) / 2, y1 + 14), label, font=fs, fill=(255, 255, 255), anchor="ma")
			d.text(((x0 + x1) / 2, y1 + 44), px, font=fs, fill=(230, 230, 230), anchor="ma")
		elif kind == "top":
			d.text((x0, y0 - 8), f"{label}   {px}", font=f, fill=(255, 255, 255), anchor="ld")
		else:
			d.text((x0, y1 + 14), f"{label}   {px}", font=f, fill=(255, 255, 255), anchor="la")
	lx, y = 120, 1860
	for s in ["DROWNED TOWER - SURFACE SHEET.  Paint inside the boxes only; keep every box where it is and its size; the grey and this",
			"text get cut away.  The ROOF sits right above the FRONT (their touching edges are the front lip).  Each SIDE sits beside the",
			"front corner it turns away from.  Paint flat and straight-on, no perspective, no sky, no fighters.  Blue dashes: where feet stand.",
			"The two GREEN boxes: the roof's beacon mast, the same mast twice (lamp off, lamp on), standing on the box's bottom; keep their green flat."]:
		d.text((lx, y), s, font=base.font(26), fill=(240, 240, 240))
		y += 40
	im.save(os.path.join(out, "drowned-surface-sheet.png"))
	print("wrote", out)


def cut(src, out):
	os.makedirs(out, exist_ok=True)
	im = Image.open(src).convert("RGBA")
	if im.size != (W, H):
		im = im.resize((W, H), Image.LANCZOS)
	for pid, label, kind, (x0, y0, x1, y1), _, _ in PIECES:
		x0, y0, x1, y1 = base.trim(im, x0, y0, x1, y1)
		b = [p for p in PIECES if p[0] == pid][0][3]
		im.crop((x0, y0, x1, y1)).resize((b[2] - b[0], b[3] - b[1]), Image.LANCZOS).save(os.path.join(out, pid + ".png"))
	print("cut", len(PIECES), "pieces into", out)


if __name__ == "__main__":
	cmd = sys.argv[1] if len(sys.argv) > 1 else "make"
	if cmd == "make":
		make(sys.argv[2] if len(sys.argv) > 2 else os.path.join(HERE, "..", "..", "docs", "stage-sheet"))
	elif cmd == "cut":
		cut(sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else os.path.join(HERE, "..", "stages", "art", "drowned"))
