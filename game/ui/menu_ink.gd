extends RefCounted
## Drawing shared by every menu (cosmetic): ink-bordered paper sheets, titles with a brush underline, the picked row's
## underline and margin tick, the brushed on / off switch, and text placed by its left, centre or right.

const Ink = preload("res://art/ink.gd")
const Type = preload("res://ui/type.gd")

const DIM := Color(0.082, 0.071, 0.059, 0.62)   # an unpicked row's ink


## text with its baseline at at.y; align -1 left, 0 centre, 1 right (from at.x). Returns its width.
static func text(ci: CanvasItem, font: Font, s: String, at: Vector2, size: int, col: Color, align := -1, halo := 0, halo_col := Ink.PAPER) -> float:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := at.x - (w * 0.5 if align == 0 else (w if align == 1 else 0.0))
	if halo > 0:
		ci.draw_string_outline(font, Vector2(x, at.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, halo, halo_col)
	ci.draw_string(font, Vector2(x, at.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
	return w


## an ink-bordered sheet of paper: its shadow on the desk, laid-paper lines, four dry-brush strokes overshooting at the corners
static func card(ci: CanvasItem, r: Rect2, seed: int, a := 1.0) -> void:
	var x0 := r.position.x
	var y0 := r.position.y
	var x1 := r.end.x
	var y1 := r.end.y
	ci.draw_rect(Rect2(r.position + Vector2(6, 8), r.size), Color(40.0 / 255, 30.0 / 255, 20.0 / 255, 0.18 * a))
	ci.draw_rect(r, Color(Ink.PAPER, a))
	var lines := PackedVector2Array()
	var x := x0
	while x < x1:
		lines.append(Vector2(x + 0.5, y0))
		lines.append(Vector2(x + 0.5, y1))
		x += 3.0
	ci.draw_multiline(lines, Color(90.0 / 255, 70.0 / 255, 45.0 / 255, 0.05 * a), 1.0)
	var ink := Color(Ink.INK, a)
	var mx := (x0 + x1) * 0.5
	var my := (y0 + y1) * 0.5
	Ink.fill_stroke(ci, Ink.brush_path(PackedVector2Array([Vector2(x0 - 8, y0 + 1), Vector2(mx, y0 - 1), Vector2(x1 + 4, y0)]), 6, 0.04, 0.35, 0.6, seed), ink)
	Ink.fill_stroke(ci, Ink.brush_path(PackedVector2Array([Vector2(x1, y0 - 6), Vector2(x1 + 1, my), Vector2(x1, y1 + 8)]), 5, 0.04, 0.4, 0.6, seed + 1), ink)
	Ink.fill_stroke(ci, Ink.brush_path(PackedVector2Array([Vector2(x1 + 8, y1), Vector2(mx, y1 + 1), Vector2(x0 - 4, y1 - 1)]), 6, 0.04, 0.35, 0.6, seed + 2), ink)
	Ink.fill_stroke(ci, Ink.brush_path(PackedVector2Array([Vector2(x0, y1 + 6), Vector2(x0 - 1, my), Vector2(x0, y0 - 8)]), 5, 0.04, 0.4, 0.6, seed + 3), ink)


## a title in bold italic with a brush stroke under it
static func title(ci: CanvasItem, s: String, at: Vector2, size: int, seed: int, align := 0, col := Ink.INK) -> void:
	var w := text(ci, Type.italic(700), s, at, size, col, align)
	var l := at.x - (w * 0.5 if align == 0 else (w if align == 1 else 0.0))
	Ink.fill_stroke(ci, Ink.brush_path(PackedVector2Array([Vector2(l - 2, at.y + 10), Vector2(l + w * 0.5, at.y + 11), Vector2(l + w + 4, at.y + 9)]), 4, 0.05, 0.55, 0.4, seed), col)


## the picked row's underline, swept in from the left as g goes 0 to 1 (l = the label's left, w its width, y the row's middle)
static func underline(ci: CanvasItem, l: float, w: float, y: float, g: float, seed: int, col := Ink.INK) -> void:
	if g <= 0.01:
		return
	Ink.fill_stroke(ci, Ink.brush_path(PackedVector2Array([Vector2(l - 4, y + 16), Vector2(l + w * 0.5 * g, y + 17), Vector2(l + (w + 6) * g, y + 15)]), 3.5, 0.05, 0.55, 0.3, seed), col)


## the ink tick in the margin pointing at the picked row
static func tick(ci: CanvasItem, x: float, y: float, seed: int, col := Ink.INK) -> void:
	Ink.fill_stroke(ci, Ink.brush_path(PackedVector2Array([Vector2(x, y - 6), Vector2(x + 12, y), Vector2(x, y + 6)]), 5, 0.1, 0.4, 0.2, seed), col)


## on / off switch: a brushed ink capsule, washed in the player's colour as it turns on, an ink knob that slides across, and
## "on" or "off" beside it. k: 0 off ... 1 on (eased by the caller)
static func switch(ci: CanvasItem, x: float, y: float, k: float, seed: int, wash: Color, a := 1.0) -> void:
	Ink.fill_stroke(ci, Ink.brush_path(PackedVector2Array([Vector2(x - 24, y), Vector2(x, y + 0.5), Vector2(x + 24, y)]), 26, 0.32, 0.32, 0.5, seed), Color(Ink.INK, a))
	var inner := Ink.brush_path(PackedVector2Array([Vector2(x - 20, y), Vector2(x, y), Vector2(x + 20, y)]), 18, 0.3, 0.3, 0.0, seed + 1)
	Ink.fill_stroke(ci, inner, Color(Ink.PAPER, a))
	if k > 0.02:
		Ink.fill_stroke(ci, inner, Color(wash, 0.75 * k * a))
	var kx := x - 11.0 + 22.0 * k
	ci.draw_circle(Vector2(kx, y), 8.5, Color(Ink.INK, a), true, -1.0, true)
	text(ci, Type.italic(600), "on" if k > 0.5 else "off", Vector2(x + 34, y + 6), 18, Color(Ink.INK, 0.7 * a))


## an ease that overshoots a touch, then settles (0..1 -> 0..1)
static func pop(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return 1.0 + 2.2 * pow(u - 1.0, 3.0) + 1.2 * pow(u - 1.0, 2.0)


## words wrapped to lines no wider than max_w
static func wrap(font: Font, s: String, size: int, max_w: float) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	for word in s.split(" "):
		var t := word if line == "" else line + " " + word
		if font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > max_w and line != "":
			out.append(line)
			line = word
		else:
			line = t
	if line != "":
		out.append(line)
	return out
