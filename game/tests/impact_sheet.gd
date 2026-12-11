extends SceneTree
## Impact effect samples (preview only, never shipped): a few candidate styles for the hit effect, each as a strip of frames
## for a light hit and a KO hit, so Ray can pick one. Hits go left to right; the grey ring is the struck hurtbox's edge.
##   xvfb-run -a -s "-screen 0 1920x1200x24" godot --path game --rendering-driver opengl3 --audio-driver Dummy \
##     --script res://tests/impact_sheet.gd -- out=/tmp/impacts.png

const Ink = preload("res://art/ink.gd")
const Type = preload("res://ui/type.gd")

const W := 1920
const H := 1200
const TOP := 90.0
const ROW := 182.0
const LABEL_W := 330.0
const CELL_L := 150.0   # light hit frames
const CELL_K := 190.0   # KO frames
const LIGHT_U := [0.1, 0.3, 0.55, 0.8]
const KO_U := [0.06, 0.2, 0.38, 0.58, 0.8]
const STYLES := [
	["A. Ink ring", "a thin brush ring pops out and breaks\ninto arcs; KO: two rings + speed lines"],
	["B. Brush slash", "a dry-brush stroke across the hit,\ndrying off; KO: a crossed X of strokes"],
	["C. Action lines", "manga focus lines round the contact;\nKO: more and longer, paper flash in the middle"],
	["D. Hollow star", "classic hit spark: paper-white star with\nan ink rim; KO: bigger, a star inside"],
	["E. Splatter stamp", "an ink spatter stamped along the hit,\nfading; KO: bigger with long streaks"],
	["F. Paper crack", "the page cracks white at the contact;\nKO: a big crack, chips flying off"],
]

var sheet: Node2D
var frame := 0
var args := {}
var rng := RandomNumberGenerator.new()


class Sheet extends Node2D:
	var host
	func _draw() -> void:
		host.paint(self)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	DisplayServer.window_set_size(Vector2i(W, H))
	root.size = Vector2i(W, H)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	sheet = Sheet.new()
	sheet.host = self
	root.add_child(sheet)


func _process(_d: float) -> bool:
	frame += 1
	if frame == 6:
		var img := root.get_texture().get_image()
		img.save_png(args.get("out", "/tmp/impacts.png"))
		return true
	return false


func paint(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(0, 0, W, H), Ink.PAPER)
	var f := Type.roman(600)
	var fi := Type.italic(400)
	ci.draw_string(f, Vector2(30, 44), "Impact samples", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Ink.INK)
	var lx := LABEL_W
	var kx := LABEL_W + CELL_L * LIGHT_U.size() + 40.0
	ci.draw_string(fi, Vector2(lx, 80), "light hit  (~0.12 s, frames left to right)", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Ink.INK)
	ci.draw_string(fi, Vector2(kx, 80), "KO hit  (~0.25 s)", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Ink.INK)
	for r in STYLES.size():
		var y0 := TOP + r * ROW
		ci.draw_line(Vector2(20, y0), Vector2(W - 20, y0), Color(Ink.INK, 0.15), 1.0)
		ci.draw_string(f, Vector2(30, y0 + 40), STYLES[r][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Ink.INK)
		var lines: PackedStringArray = STYLES[r][1].split("\n")
		for i in lines.size():
			ci.draw_string(fi, Vector2(30, y0 + 68 + i * 20), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(Ink.INK, 0.75))
		for i in LIGHT_U.size():
			var c := Vector2(lx + CELL_L * (i + 0.5), y0 + ROW * 0.5)
			_cell(ci, c, 26.0)
			_style(ci, r, c, LIGHT_U[i], false)
		for i in KO_U.size():
			var c := Vector2(kx + CELL_K * (i + 0.5), y0 + ROW * 0.5)
			_cell(ci, c, 34.0)
			_style(ci, r, c, KO_U[i], true)


## the struck hurtbox's edge (faint) and where the hit comes from
func _cell(ci: CanvasItem, c: Vector2, rr: float) -> void:
	ci.draw_arc(c + Vector2(rr, 0), rr, PI * 0.55, PI * 1.45, 24, Color(Ink.INK, 0.18), 1.5, true)
	ci.draw_line(c + Vector2(-rr * 2.2, 0), c + Vector2(-rr * 1.5, 0), Color(Ink.INK, 0.2), 1.5, true)


func _style(ci: CanvasItem, s: int, c: Vector2, u: float, ko: bool) -> void:
	rng.seed = 11 + s * 7 + (100 if ko else 0)   # the same shapes in every frame of a strip
	match s:
		0: _ring(ci, c, u, ko)
		1: _slash(ci, c, u, ko)
		2: _lines(ci, c, u, ko)
		3: _star(ci, c, u, ko)
		4: _splatter(ci, c, u, ko)
		5: _crack(ci, c, u, ko)


func _ease_out(u: float) -> float:
	return 1.0 - pow(1.0 - clampf(u, 0.0, 1.0), 3.0)


# A: a ring that expands and breaks into arcs
func _ring(ci: CanvasItem, c: Vector2, u: float, ko: bool) -> void:
	for k in (2 if ko else 1):
		var uu := clampf((u - 0.15 * k) / (1.0 - 0.15 * k), 0.0, 1.0)
		if uu <= 0.0:
			continue
		var r := lerpf(5.0, 46.0 if ko else 24.0, _ease_out(uu)) * (1.0 - 0.3 * k)
		var w := (5.0 if ko else 3.2) * (1.0 - uu) + 0.6
		var gaps := 5
		for g in gaps:
			var a0 := TAU * g / gaps + rng.randf_range(-0.2, 0.2)
			var span := TAU / gaps * (1.0 - 0.75 * uu)
			ci.draw_arc(c, r, a0, a0 + span, 12, Color(Ink.INK, 1.0 - uu * 0.6), w, true)
	if ko:
		for i in 8:
			var a := TAU * i / 8.0 + rng.randf_range(-0.2, 0.2)
			var d := Vector2.from_angle(a)
			var r0 := lerpf(30.0, 62.0, _ease_out(u))
			var l := 16.0 * (1.0 - u)
			if l > 1.0:
				ci.draw_line(c + d * r0, c + d * (r0 + l), Color(Ink.INK, 0.9), 1.6, true)


# B: dry-brush strokes across the hit
func _slash(ci: CanvasItem, c: Vector2, u: float, ko: bool) -> void:
	var strokes := [[deg_to_rad(-70.0), 1.0]]
	if ko:
		strokes = [[deg_to_rad(-60.0), 1.0], [deg_to_rad(55.0), 0.85]]
	for k in strokes.size():
		var a: float = strokes[k][0]
		var d := Vector2.from_angle(a)
		var len: float = (92.0 if ko else 54.0) * strokes[k][1]
		var grow := _ease_out(u / 0.3)
		var dry := smoothstep(0.35, 1.0, u)   # the tail end dries off
		var p0 := c - d * len * 0.5 + d * len * dry
		var p1 := c - d * len * 0.5 + d * len * grow
		if p0.distance_to(p1) < 2.0:
			continue
		var mid := (p0 + p1) * 0.5 + Vector2(-d.y, d.x) * 7.0
		Ink.dry_stroke(ci, PackedVector2Array([p0, mid, p1]), (9.0 if ko else 5.5) * (1.0 - 0.5 * dry), 3 + k + (9 if ko else 0),
			{ "col": Color(Ink.INK, 1.0 - 0.5 * dry) })
	if ko:
		for i in 6:
			var a := rng.randf_range(-0.8, 0.8)
			var p := c + Vector2.from_angle(a) * lerpf(20.0, 56.0, _ease_out(u)) * rng.randf_range(0.7, 1.1)
			var r := rng.randf_range(1.5, 3.0) * (1.0 - u)
			if r > 0.4:
				ci.draw_circle(p, r, Ink.INK, true, -1.0, true)


# C: focus lines round the contact
func _lines(ci: CanvasItem, c: Vector2, u: float, ko: bool) -> void:
	var n := 18 if ko else 10
	if ko and u < 0.5:   # a paper-white flash ringed in ink
		var fr := lerpf(10.0, 24.0, _ease_out(u / 0.5)) * (1.0 - smoothstep(0.3, 0.5, u))
		if fr > 1.0:
			ci.draw_circle(c, fr + 1.6, Ink.INK, true, -1.0, true)
			ci.draw_circle(c, fr, Color.WHITE, true, -1.0, true)
	for i in n:
		var a := TAU * (i + rng.randf_range(-0.3, 0.3)) / n
		var d := Vector2.from_angle(a)
		var front := maxf(0.0, d.x)   # longer along the hit
		var r0 := lerpf(10.0, 30.0 if ko else 18.0, _ease_out(u)) + rng.randf_range(0.0, 4.0)
		var l := ((30.0 if ko else 15.0) * (0.6 + 0.6 * front) * rng.randf_range(0.7, 1.1)) * (1.0 - u)
		if l < 1.0:
			continue
		var w := (2.4 if ko else 1.6) * (1.0 - 0.5 * u)
		var p0 := c + d * r0
		var p1 := c + d * (r0 + l)
		var nrm := Vector2(-d.y, d.x) * w * 0.5
		ci.draw_colored_polygon(PackedVector2Array([p0 - nrm, p0 + nrm, p1]), Ink.INK)


# D: a paper-white star with an ink rim
func _star(ci: CanvasItem, c: Vector2, u: float, ko: bool) -> void:
	var pop := _ease_out(u / 0.25) * (1.0 - smoothstep(0.4, 1.0, u))
	var layers := [[1.0, 8 if ko else 6]]
	if ko:
		layers.append([0.5, 6])
	for L in layers:
		var r: float = (40.0 if ko else 20.0) * L[0] * pop
		if r < 2.0:
			continue
		var n: int = L[1]
		var pts := PackedVector2Array()
		var rot := rng.randf() * TAU
		for i in n * 2:
			var a := rot + TAU * i / (n * 2)
			var q := Vector2.from_angle(a)
			var rr := r * (1.0 + 0.4 * maxf(0.0, q.x)) if i % 2 == 0 else r * 0.45
			pts.append(c + q * rr * (rng.randf_range(0.85, 1.1) if i % 2 == 0 else 1.0))
		ci.draw_colored_polygon(pts, Color.WHITE)
		var closed := pts.duplicate()
		closed.append(pts[0])
		ci.draw_polyline(closed, Ink.INK, 2.2 if ko else 1.6, true)


# E: an ink spatter stamped along the hit
func _splatter(ci: CanvasItem, c: Vector2, u: float, ko: bool) -> void:
	var n := 26 if ko else 12
	var grow := _ease_out(u / 0.3)
	var al := 1.0 - smoothstep(0.45, 1.0, u)
	ci.draw_circle(c, (6.0 if ko else 3.5) * grow, Color(Ink.INK, al), true, -1.0, true)
	for i in n:
		var a := rng.randf_range(-0.9, 0.9) + (PI if rng.randf() < 0.15 else 0.0)
		var dist := rng.randf_range(4.0, 50.0 if ko else 26.0) * grow
		var r := rng.randf_range(0.8, 3.2 if ko else 2.2) * (1.2 - dist / (60.0 if ko else 32.0))
		var p := c + Vector2.from_angle(a) * dist
		if r > 0.3:
			ci.draw_circle(p, r, Color(Ink.INK, al), true, -1.0, true)
		if ko and i % 5 == 0:   # long streaks
			var q := c + Vector2.from_angle(a) * dist * 1.4
			var nrm := Vector2.from_angle(a + PI / 2) * 1.4
			ci.draw_colored_polygon(PackedVector2Array([p - nrm, p + nrm, q]), Color(Ink.INK, al))


# F: the page cracks white at the contact
func _crack(ci: CanvasItem, c: Vector2, u: float, ko: bool) -> void:
	var grow := _ease_out(u / 0.2)
	var shut := 1.0 - smoothstep(0.4, 1.0, u)
	var n := 7 if ko else 5
	var R := (34.0 if ko else 16.0) * grow
	var hole := PackedVector2Array()
	for i in n * 2:
		var a := TAU * i / (n * 2) + rng.randf_range(-0.15, 0.15)
		var rr := R * (rng.randf_range(0.8, 1.2) if i % 2 == 0 else rng.randf_range(0.3, 0.5)) * shut
		hole.append(c + Vector2.from_angle(a) * rr)
	if R * shut > 1.5:
		ci.draw_colored_polygon(hole, Color.WHITE)
		var closed := hole.duplicate()
		closed.append(hole[0])
		ci.draw_polyline(closed, Ink.INK, 1.8 if ko else 1.3, true)
	# hairline cracks running on from the hole's points
	for i in n:
		var a := TAU * (2 * i) / (n * 2)
		var d := Vector2.from_angle(a)
		var p := c + d * R * 1.0 * shut
		var pts := PackedVector2Array([p])
		var l := (26.0 if ko else 12.0) * grow * shut
		for j in 3:
			p += Vector2.from_angle(a + rng.randf_range(-0.5, 0.5)) * l / 3.0
			pts.append(p)
		if l > 1.0:
			ci.draw_polyline(pts, Color(Ink.INK, 0.9), 1.0, true)
	if ko:   # chips flying off
		for i in 7:
			var a := rng.randf_range(-1.0, 1.0)
			var p := c + Vector2.from_angle(a) * (20.0 + 60.0 * _ease_out(u))
			var s := rng.randf_range(2.5, 5.0) * (1.0 - u)
			if s > 0.5:
				var rot := rng.randf() * TAU + u * 6.0
				var tri := PackedVector2Array()
				for k in 3:
					tri.append(p + Vector2.from_angle(rot + TAU * k / 3.0) * s)
				ci.draw_colored_polygon(tri, Color.WHITE)
				tri.append(tri[0])
				ci.draw_polyline(tri, Ink.INK, 1.0, true)
