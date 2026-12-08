extends Node2D
## The Practice stage, drawn once (cosmetic): graph paper, then the ground and the wall as brutalist board-formed concrete in ink
## and wash. The depth rule for every map: the terrain's drawn silhouette sits exactly on the collision lines; depth only shows on
## surfaces that recede behind the fighters (a top band around the walk line, the wall's inner face just past its collision line),
## and fighters are always drawn in front.

const Ink = preload("res://art/ink.gd")
const Stage = preload("res://stages/stage.gd")

const GW := 1280.0
const GH := 720.0
const VP := Vector2(640, 150)   # lines going back run toward this point
const D := 20.0                 # the floor's top band: this far above and below the walk line
const WD := 24.0                # the wall's inner face: this wide past its collision line
const PANEL := 205.0

var map_id := "practice"
var title_font: Font
var _vignette_tex: ImageTexture   # held here: a texture freed after _draw leaves the draw call pointing at nothing (drawn white)


func _ready() -> void:
	title_font = load("res://fonts/Gelasio-Italic.ttf")
	queue_redraw()


func _draw() -> void:
	var map := Stage.get_map(map_id)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	draw_rect(Rect2(-40, -40, GW + 80, GH + 80), Ink.PAPER_DEEP)
	for i in 6000:   # paper grain
		draw_rect(Rect2(rng.randf() * GW, rng.randf() * GH, 1.2, 1.2), Color8(90, 70, 45, 13))
	_grid(map)
	_vignette()
	_ground(map, rng)
	_title(map.name)


# graph paper: a fine blue-grey grid, bolder every fifth line, lined up with the floor and the wall
func _grid(map: Dictionary) -> void:
	var wall: float = map.wall
	var fy: float = map.floor[2]
	var x := fmod(wall, 20.0)
	while x <= GW:
		var major := int(roundf(x - wall)) % 100 == 0
		draw_rect(Rect2(x - (0.6 if major else 0.4), 0, 1.2 if major else 0.8, GH), Color(0.275, 0.39, 0.51, 0.2 if major else 0.09))
		x += 20.0
	var y := fmod(fy, 20.0)
	while y <= GH:
		var major := int(roundf(y - fy)) % 100 == 0
		draw_rect(Rect2(0, y - (0.6 if major else 0.4), GW, 1.2 if major else 0.8), Color(0.275, 0.39, 0.51, 0.2 if major else 0.09))
		y += 20.0


# a soft warm darkening toward the corners
func _vignette() -> void:
	if _vignette_tex == null:
		_vignette_tex = _make_vignette()
	draw_texture_rect(_vignette_tex, Rect2(0, 0, GW, GH), false)


static func _make_vignette() -> ImageTexture:
	var w := 256
	var h := 144
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var c := Vector2(0.5, 0.47)
	var reach := (Vector2(1.18, 1.05) - c).length()
	for y in h:
		for x in w:
			var t := (Vector2((x + 0.5) / w, (y + 0.5) / h) - c).length() / reach
			var k := clampf((t - 0.45) / 0.55, 0.0, 1.0)
			img.set_pixel(x, y, Color8(70, 52, 30, int(41.0 * k)))
	return ImageTexture.create_from_image(img)


func _poly(pts: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(Vector2(p[0], p[1]))
	return out


func _to_back_y(p: Vector2, by: float) -> Vector2:
	return Vector2(VP.x + (p.x - VP.x) * (by - VP.y) / (p.y - VP.y), by)


func _to_back_x(p: Vector2, bx: float) -> Vector2:
	return Vector2(bx, VP.y + (p.y - VP.y) * (bx - VP.x) / (p.x - VP.x))


func _brush(pts: Array, w: float, a := 0.1, b := 0.35, wob := 0.0, seed := 1) -> PackedVector2Array:
	return Ink.brush_path(_poly(pts), w, a, b, wob, seed)


## a concrete wash: flat grey, soft mottling, aggregate speckle and air pockets
func _concrete(face: PackedVector2Array, base: Color, seed: int, tint: Color) -> void:
	draw_colored_polygon(face, base)
	var q := RandomNumberGenerator.new()
	q.seed = seed
	var box := _bounds(face)
	for i in 120:
		var c := Vector2(box.position.x + q.randf() * box.size.x, box.position.y + q.randf() * box.size.y)
		var rx := 14.0 + q.randf() * 60.0
		var ry := 8.0 + q.randf() * 26.0
		var rot := q.randf() * 3.0
		var al := 0.03 + q.randf() * 0.04
		for layer in 3:   # three nested ellipses fake the soft edge of a blurred blot
			var k := 1.0 - layer * 0.28
			var e := PackedVector2Array()
			for j in 20:
				var a := TAU * j / 20.0
				e.append(c + Vector2(cos(a) * rx * k, sin(a) * ry * k).rotated(rot))
			for piece in Geometry2D.intersect_polygons(e, face):
				draw_colored_polygon(piece, Color(tint, al * 0.5))
	var n := int(box.size.x * box.size.y / 140.0)
	for i in n:
		var p := Vector2(box.position.x + q.randf() * box.size.x, box.position.y + q.randf() * box.size.y)
		var dark := q.randf() < 0.7
		var s := Vector2(0.6 + q.randf() * 1.1, 0.6 + q.randf() * 0.9)
		if Geometry2D.is_point_in_polygon(p, face):
			draw_rect(Rect2(p, s), Color8(40, 40, 44, 41) if dark else Color8(250, 248, 240, 89))
	for i in int(n / 20.0):
		var p := Vector2(box.position.x + q.randf() * box.size.x, box.position.y + q.randf() * box.size.y)
		if Geometry2D.is_point_in_polygon(p, face):
			draw_circle(p, 0.7 + q.randf() * 1.3, Color8(30, 30, 34, 77))


func _bounds(poly: PackedVector2Array) -> Rect2:
	var r := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		r = r.expand(p)
	return r


func _ground(map: Dictionary, r: RandomNumberGenerator) -> void:
	var y: float = map.floor[2]
	var LX: float = map.floor[0]
	var WB: float = map.wall
	var BY := y - D
	var FY := y + D
	var WF := WB + WD
	var front := _poly([[LX, FY], [WF, FY], [WF, -30], [GW + 30, -30], [GW + 30, GH + 30], [LX, GH + 30]])
	var top := _poly([[LX, FY], [WF, FY], [WB, BY], [LX, BY]])
	var side := _poly([[WF, FY], [WF, -30], [WB, -30], [WB, BY]])
	_concrete(front, Color8(167, 167, 161), 211, Color8(60, 60, 66))
	_concrete(side, Color8(189, 188, 181), 212, Color8(70, 70, 74))
	_concrete(top, Color8(201, 200, 192), 213, Color8(80, 80, 84))
	var ink := Ink.INK
	# ---- front faces: board marks, panel joints, tie holes, rain streaks, hatching in the shade under the lip
	var yy := FY + 14.0
	while yy < GH + 20.0:
		Ink.fill_clipped(self, _brush([[LX - 10, yy], [GW * 0.5, yy + (r.randf() - 0.5) * 1.6], [GW + 20, yy + (r.randf() - 0.5) * 1.6]], 1.1, 0.02, 0.02, 0.4, int(230 + yy)), front, Color8(30, 30, 34, int(255 * (0.1 + r.randf() * 0.07))))
		yy += 17.0
	yy = FY - 30.0
	while yy > -30.0:
		Ink.fill_clipped(self, _brush([[WF, yy], [GW + 20, yy + (r.randf() - 0.5) * 1.6]], 1.1, 0.02, 0.02, 0.4, int(330 + yy)), front, Color8(30, 30, 34, int(255 * (0.1 + r.randf() * 0.07))))
		yy -= 17.0
	var xx := LX + PANEL
	while xx < GW:
		Ink.fill_clipped(self, _brush([[xx, FY + 4], [xx + 0.6, (FY + GH) / 2.0], [xx, GH + 20]], 1.6, 0.02, 0.1, 0.3, int(400 + xx)), front, Color(ink, 0.45))
		xx += PANEL
	yy = 95.0
	while yy < FY:
		Ink.fill_clipped(self, _brush([[WF, yy], [GW + 20, yy]], 1.6, 0.02, 0.02, 0.3, int(450 + yy)), front, Color(ink, 0.45))
		yy += 120.0
	xx = LX + PANEL / 4.0
	while xx < GW:
		for ty in [FY + 46.0, FY + 128.0]:
			_tie(Vector2(xx, ty))
		xx += PANEL / 2.0
	yy = 50.0
	while yy < FY - 20.0:
		for tx in [WF + 26.0, WF + 76.0]:
			if tx < GW:
				_tie(Vector2(tx, yy))
		yy += 60.0
	for i in 40:   # rain streaks: thin darker washes run down from the top edges and fade out
		var on_wall := i < 10
		var sx := WF + 6.0 + r.randf() * 70.0 if on_wall else LX + 20.0 + r.randf() * (WF - LX - 40.0)
		var sy := -10.0 + r.randf() * 300.0 if on_wall else FY + 4.0
		var length := 50.0 + r.randf() * (260.0 if on_wall else 130.0)
		var w := 1.5 + r.randf() * 3.5
		var al := 0.05 + r.randf() * 0.07
		for k in 2:
			Ink.fill_clipped(self, _brush([[sx, sy], [sx + (r.randf() - 0.5) * 2, sy + length * 0.5], [sx + (r.randf() - 0.5) * 3, sy + length]], w * (1.0 + k * 0.8), 0.3, 0.9, 0.4, 500 + i), front, Color8(40, 40, 46, int(255 * al * 0.6)))
	var d := -GH
	while d < GW + 200.0:
		Ink.fill_clipped(self, _brush([[d, FY + 4], [d + 70, FY + 74]], 1.1, 0.05, 0.85, 0.2, int(800 + d)), front, Color(ink, 0.22))
		d += 9.0
	d = -60.0
	while d < 760.0:
		Ink.fill_clipped(self, _brush([[WF + 4, d], [WF + 50, d + 46]], 1.0, 0.05, 0.85, 0.2, int(900 + d)), front, Color(ink, 0.18))
		d += 9.0
	for wa in [[34.0, 0.08], [16.0, 0.11], [6.0, 0.16]]:   # the shade along the lip and the wall's front corner
		var band := PackedVector2Array([Vector2(LX - 20, FY), Vector2(WF, FY), Vector2(WF, -40)])
		_clipped_line(band, wa[0], Color(ink, wa[1]), front)
	for cs in [[LX + 330, FY + 4, 560], [WF + 40, 260, 561], [LX + 760, FY + 90, 562]]:   # a few cracks
		var q := RandomNumberGenerator.new()
		q.seed = cs[2]
		var p := Vector2(cs[0], cs[1])
		var pts := [[p.x, p.y]]
		for j in 6:
			p += Vector2((q.randf() - 0.4) * 14.0, 8.0 + q.randf() * 12.0)
			pts.append([p.x, p.y])
		Ink.fill_clipped(self, _brush(pts, 1.2, 0.05, 0.6, 0.2, cs[2]), front, Color(ink, 0.55))
	# ---- the top band: expansion joints running back toward the vanishing point, a shadow where it meets the wall
	xx = LX + PANEL
	while xx < WF:
		var b := _to_back_y(Vector2(xx, FY), BY)
		Ink.fill_clipped(self, _brush([[xx, FY], [b.x, b.y]], 1.3, 0.05, 0.05, 0.2, int(600 + xx)), top, Color(ink, 0.35))
		xx += PANEL
	Ink.fill_clipped(self, _brush([[LX, FY - 4], [WF, FY - 4]], 3.0, 0.1, 0.1, 0.4, 610), top, Color(ink, 0.18))
	for wa in [[22.0, 0.07], [9.0, 0.11]]:
		_clipped_line(PackedVector2Array([Vector2(WF, FY), Vector2(WB, BY)]), wa[0], Color(ink, wa[1]), top)
	# ---- the wall's inner face: board marks running back, shade and hatching toward the floor
	yy = FY - 17.0
	while yy > -30.0:
		var b := _to_back_x(Vector2(WF, yy), WB)
		Ink.fill_clipped(self, _brush([[WF, yy], [b.x, b.y]], 1.0, 0.02, 0.02, 0.2, int(700 + yy)), side, Color8(30, 30, 34, 33))
		yy -= 17.0
	for wa in [[30.0, 0.06], [12.0, 0.1]]:
		_clipped_line(PackedVector2Array([Vector2(WB, BY), Vector2(WB, -30)]), wa[0], Color(ink, wa[1]), side)
	yy = FY - 4.0
	while yy > FY - 150.0:
		var a2 := 0.2 * (1.0 - (FY - yy) / 150.0)
		Ink.fill_clipped(self, _brush([[WB, yy - 34], [WF, yy - 10]], 1.0, 0.05, 0.6, 0.2, int(950 + yy)), side, Color(ink, a2))
		yy -= 8.0
	# ---- ink edges: heaviest on the silhouette the fighters meet (the floor's front edge, the ledge down the cliff, the wall's
	# front corner), lighter on the lines going back. The ledge's corner is one clean join.
	Ink.fill(self, _brush([[LX, FY], [LX + 260, FY - 1], [(LX + WF) / 2.0, FY + 1], [WF - 200, FY - 1], [WF + 5, FY]], 9.0, 0.0, 0.01, 0.8, 7), ink)
	Ink.fill(self, _brush([[WF, FY + 4], [WF - 1, FY - 200], [WF + 1, FY - 420], [WF, -30]], 9.0, 0.01, 0.02, 0.8, 8), ink)
	Ink.fill(self, _brush([[LX, BY], [(LX + WB) / 2.0, BY + 0.5], [WB, BY]], 3.6, 0.0, 0.0, 0.4, 10), ink)
	Ink.fill(self, _brush([[WB, BY], [WB, -30]], 3.6, 0.0, 0.05, 0.4, 11), ink)
	Ink.fill(self, _brush([[WF, FY], [WB, BY]], 4.0, 0.05, 0.05, 0.3, 12), ink)
	Ink.fill(self, _brush([[LX, BY], [LX, FY], [LX, FY + 60], [LX + 0.4, FY + 120], [LX, GH + 8]], 9.0, 0.0, 0.7, 0.3, 9), ink)
	draw_circle(Vector2(LX, FY), 4.5, ink)
	draw_circle(Vector2(LX, BY), 2.4, ink)


func _tie(p: Vector2) -> void:
	draw_circle(p, 2.6, Color(Ink.INK, 0.6))
	draw_circle(p + Vector2(-0.7, -0.8), 1.0, Color8(250, 248, 240, 102))


## a wide soft line (a shade band) clipped to a face: the segments are joined into one shape first, so the corner isn't darker
func _clipped_line(pts: PackedVector2Array, w: float, col: Color, clip: PackedVector2Array) -> void:
	var shape := PackedVector2Array()
	for i in pts.size() - 1:
		var u := (pts[i + 1] - pts[i]).normalized()
		var a := pts[i] - u * w / 2.0
		var b := pts[i + 1] + u * w / 2.0
		var n := u.orthogonal() * w / 2.0
		var quad := PackedVector2Array([a + n, b + n, b - n, a - n])
		shape = quad if shape.is_empty() else Geometry2D.merge_polygons(shape, quad)[0]
	for piece in Geometry2D.intersect_polygons(shape, clip):
		draw_colored_polygon(piece, col)


## the stage's name, stencilled in the corner of the sheet, underlined with a short brush stroke
func _title(name: String) -> void:
	var size := 34
	draw_string(title_font, Vector2(40, 66), name, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Ink.INK)
	var tw := title_font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	Ink.fill(self, _brush([[38, 76], [40 + tw * 0.5, 77], [44 + tw, 75]], 4.0, 0.05, 0.55, 0.4, 31), Ink.INK)
