extends Node2D
## A map's ground, drawn as pseudo-3D board-formed concrete in ink and wash, like a Brawlhalla stage: flat 2D fighters on ground
## with depth (cosmetic only, never touches the sim). Every block and drop-through platform of stages/stage.gd is drawn this way.
##
## THE DEPTH RULE (every map):
##  - the collision shapes are the walk plane; fighters are always drawn in front of the ground
##  - a top surface runs from its front lip, D below the floor line, back to D above it: feet stand on a line set into it
##  - a side face that looks toward the vanishing x (vx) shows, from its front edge (pushed away from vx) to its back edge
##    (pulled toward it), with the wall's collision line down its middle: a hand on a wall rests on its face
##  - a side that looks away from vx shows no depth: its drawn edge IS the collision line, so a foot at an open edge or a hand
##    on a cliff meets the ink exactly, and nothing pokes into the space the fighters move in
##  - undersides never show (we look down on the stage); a block standing on another meets that one's top surface
##  - vx follows the camera (look()), so the blocks turn a little as the camera moves (a map's `turn` makes it run ahead)
## The concrete is painted once into three textures in world space (front, top and side faces); the faces are filled from them
## and redrawn only when vx moves.

const Ink = preload("res://art/ink.gd")
const Stage = preload("res://stages/stage.gd")
const Shadow = preload("res://stages/shadow_view.gd")

const D := 20.0          # a top surface reaches this far in front of and behind the floor line
const SIDE_K := 0.045    # a visible side face's half-depth per px between it and vx...
const SIDE_MAX := 32.0   # ...up to this
const PD := 11.0         # platforms: the top reaches this far in front and behind
const PT := 14.0         # platforms: the slab's thickness under its front lip
const PANEL := 205.0     # formwork panel width (joints on the faces and across the tops)
const LIP := 9.0         # ink: the front lip and the silhouette edges the fighters meet
const BACK := 3.6        # ink: lines going back


var map_id := "practice"
var area := Rect2()        # what to cover (set by stage_view before this is added)
var vx := 640.0            # the vanishing x
var _drawn_vx := INF
var _tex := {}             # "front" / "top" / "side": the painted concrete (viewport textures, kept alive by their viewports)
var _ta := Rect2()         # the textures' world rect
var _art := {}             # painted surfaces (the map's "surfaces"): key -> [texture, world rect]; others use the concrete


class Painter extends Node2D:
	var paint: Callable
	func _draw() -> void:
		paint.call(self)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_ta = area.grow(SIDE_MAX + 40.0)
	_tex.front = _bake(_paint_front)
	var paint := Stage.paint(Stage.get_map(map_id))   # the map's surface colours (debris off them takes the same)
	_tex.top = _bake(func(ci): _concrete(ci, _rect_poly(_ta), paint.top, 213, Color8(80, 80, 84)))
	_tex.side = _bake(func(ci): _concrete(ci, _rect_poly(_ta), paint.side, 212, Color8(70, 70, 74)))
	var map := Stage.get_map(map_id)
	for key in map.get("surfaces", {}):   # [file, x0, y0, x1, y1] (a side: x unused, y0..y1 along its front edge)
		var e: Array = map.surfaces[key]
		_art[key] = [load(map.art + e[0] + ".png"), Rect2(e[1], e[2], e[3] - e[1], e[4] - e[2])]


## the camera shows this part of the world: the vanishing x follows its middle
func look(view: Rect2) -> void:
	var map := Stage.get_map(map_id)
	var mid := Stage.camera_box(map).get_center().x   # the map's turn: the vanishing x runs ahead of the camera
	vx = mid + (view.get_center().x - mid) * float(map.get("turn", 1.0))
	if absf(vx - _drawn_vx) * SIDE_K > 0.25:   # redrawn once an edge would move a quarter pixel (not every frame of a pan)
		queue_redraw()


func _bake(fn: Callable) -> Texture2D:
	var sv := SubViewport.new()
	sv.size = Vector2i(ceili(_ta.size.x), ceili(_ta.size.y))
	sv.transparent_bg = true
	sv.disable_3d = true
	sv.render_target_update_mode = SubViewport.UPDATE_ONCE
	var p := Painter.new()
	p.paint = fn
	p.position = -_ta.position
	sv.add_child(p)
	add_child(sv)
	return sv.get_texture()


# ================================================================ the shapes in depth

## a side face's half-depth at x
func _d(x: float, k := 1.0) -> float:
	return minf(SIDE_MAX, absf(vx - x) * SIDE_K) * k


## the vertical edge at x of a face looking n (-1 left, +1 right): [front x, back x, shows]
func _edge(x: float, n: int, k := 1.0) -> Array:
	if (vx - x) * n > 0.0:
		var d := _d(x, k)
		return [x - n * d, x + n * d, true]
	return [x, x, false]


## a floating slab's end at x (n: -1 left, +1 right): [front x, back x, side shows]. Unlike a block's hidden end, both ends
## lean toward vx (front pushed away, back pulled in, by their own depth), so the far end leans more and the top narrows
## toward the back, as in true perspective, instead of fanning out
func _slab_edge(x: float, n: int, k := 1.0) -> Array:
	var d := _d(x, k)
	var s := signf(vx - x)
	return [x - s * d, x + s * d, (vx - x) * n > 0.0]


## whether something solid sits right under block i (it stands on another block's top)
func _stands(map: Dictionary, i: int) -> bool:
	var b: Array = map.blocks[i]
	for j in map.blocks.size():
		var o: Array = map.blocks[j]
		if j != i and o[1] <= b[3] and o[3] > b[3] and o[0] < b[2] and o[2] > b[0]:
			return true
	return false


func _draw() -> void:
	Ink.dry_budget = 999 if _drawn_vx == INF else Ink.DRY_BUILDS   # the first drawing builds every edge; after that a few a frame
	_drawn_vx = vx
	if _tex.is_empty():
		return
	var map := Stage.get_map(map_id)
	var clip := _rect_poly(area.grow(30.0))
	var g := Stage.geo(map)
	var tops := []      # per open top span: its corners, and how each end is bounded
	var sides := []     # [face polygon, front edge top, front edge bottom, back edge top, back edge bottom]
	var fronts := []    # [polygon, block]
	for i in map.blocks.size():
		var b: Array = map.blocks[i]
		var L := _edge(b[0], -1)
		var R := _edge(b[2], 1)
		var tf: float = b[1] + D
		var tb: float = b[1] - D
		var st := _stands(map, i)
		var fb: float = b[3] + D if st else b[3]
		var bb: float = b[3] - D if st else b[3] - 2.0 * D
		fronts.append([_poly([[L[0], tf], [R[0], tf], [R[0], fb], [L[0], fb]]), b, L, R, tf, fb, st, "b%d_front" % i])
		for E in [[L, b[0], -1], [R, b[2], 1]]:
			var e: Array = E[0]
			if e[2] and _face_open(g, E[1], b):
				sides.append([_poly([[e[0], tf], [e[1], tb], [e[1], bb], [e[0], fb]]), Vector2(e[0], tf), Vector2(e[0], fb), Vector2(e[1], tb), Vector2(e[1], bb),
					"b%d_side_%s" % [i, "l" if E[2] < 0 else "r"], E[2]])
		for t in g.tops:
			if t[3] or t[2] != b[1] or t[0] < b[0] or t[1] > b[2]:
				continue
			var wall_l: bool = t[0] > b[0]   # an end where a block standing on this one meets it: that block's side face
			var wall_r: bool = t[1] < b[2]
			var l := _edge(t[0], 1) if wall_l else L
			var r := _edge(t[1], -1) if wall_r else R
			tops.append({ "key": "b%d_top" % i, "fl": Vector2(l[0], tf), "fr": Vector2(r[0], tf), "br": Vector2(r[1], tb), "bl": Vector2(l[1], tb),
				"wall_l": wall_l, "wall_r": wall_r, "open_l": not wall_l and not L[2], "open_r": not wall_r and not R[2] })
	# fills: tops, then the side faces, then the fronts (a block standing on another covers that one's top behind it)
	for t in tops:
		_face(PackedVector2Array([t.fl, t.fr, t.br, t.bl]), "top", clip, t.key)
	for s in sides:
		_face(s[0], "side", clip, s[5], [s[1].x, s[3].x, s[1].y - s[3].y, s[6]])
	for f in fronts:
		_face(f[0], "front", clip, f[7])
	# shade: along each front lip, down each visible front corner, along the inner corners of the side faces, where a wall
	# meets the floor
	for f in fronts:
		var lx: float = f[2][0]
		var rx: float = f[3][0]
		for wa in [[30.0, 0.07], [14.0, 0.1], [5.0, 0.14]]:
			var w: float = wa[0] * 0.5
			_band(f[0], Rect2(lx, f[4], rx - lx, w), Color(Ink.INK, wa[1]), clip)
			if f[2][2]:
				_band(f[0], Rect2(lx, f[4] + w, w, f[5] - f[4] - w), Color(Ink.INK, wa[1]), clip)
			if f[3][2]:
				_band(f[0], Rect2(rx - w, f[4] + w, w, f[5] - f[4] - w), Color(Ink.INK, wa[1]), clip)
	for s in sides:
		for wa in [[30.0, 0.06], [12.0, 0.1]]:
			_clipped_line(PackedVector2Array([s[3], s[4]]), wa[0], Color(Ink.INK, wa[1]), Geometry2D.intersect_polygons(s[0], clip))
		if not _art.has(s[5]):
			_side_marks(s)
	for t in tops:
		if not _art.has(t.key):
			_top_marks(t, map.blocks[0][0], clip)
	_platform_shade(map, tops)
	_platforms(map, clip)
	_ink(map, tops, sides, fronts, clip)


## a side face that isn't up against another block
func _face_open(g: Dictionary, x: float, b: Array) -> bool:
	for fc in g.faces:
		if is_equal_approx(fc[0], x) and fc[1] < b[3] and fc[2] > b[1]:
			return true
	return false


## a face filled from its painted concrete (texture in world space), or from the map's painted surface `key` when it has
## one: a top or front laid over its world rect; a side (sd = [front x, back x, how much higher its back edge is, facing])
## unfolded across its depth, front edge to back edge, so the painting narrows as the face turns
func _face(poly: PackedVector2Array, tex: String, clip: PackedVector2Array, key := "", sd := []) -> void:
	var art: Array = _art.get(key, [])
	for piece in Geometry2D.intersect_polygons(poly, clip):
		var uv := PackedVector2Array()
		for p in piece:
			if art.is_empty():
				uv.append((p - _ta.position) / _ta.size)
			elif sd.is_empty():
				uv.append((p - (art[1] as Rect2).position) / (art[1] as Rect2).size)
			else:
				var u := clampf((p.x - sd[0]) / (sd[1] - sd[0]), 0.0, 1.0) if absf(sd[1] - sd[0]) > 0.01 else 0.0
				var r: Rect2 = art[1]
				uv.append(Vector2(u if sd[3] > 0 else 1.0 - u, (p.y + u * sd[2] - r.position.y) / r.size.y))
		var idx := Geometry2D.triangulate_polygon(piece)
		if idx.is_empty():
			continue
		var cols := PackedColorArray()
		cols.resize(piece.size())
		cols.fill(Color.WHITE)
		var t: Texture2D = _tex[tex] if art.is_empty() else art[0]
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, piece, cols, uv, PackedInt32Array(), PackedFloat32Array(), t.get_rid())


## a translucent band (a shade) inside a face
func _band(face: PackedVector2Array, r: Rect2, col: Color, clip: PackedVector2Array) -> void:
	for a in Geometry2D.intersect_polygons(_rect_poly(r), face):
		for piece in Geometry2D.intersect_polygons(a, clip):
			draw_colored_polygon(piece, col)


## board marks on a side face, running back from its front edge to its back edge
func _side_marks(s: Array) -> void:
	var ft: Vector2 = s[1]
	var fb: Vector2 = s[2]
	var bt: Vector2 = s[3]
	var bb: Vector2 = s[4]
	var y := fb.y - 17.0
	var top := maxf(ft.y, area.position.y - 30.0)
	while y > top:
		var u := (y - ft.y) / maxf(1.0, fb.y - ft.y)
		var back := bt.lerp(bb, u)
		draw_line(Vector2(ft.x, y), back, Color8(30, 30, 34, 36), 1.0, true)
		y -= 17.0
	# hatching in the shade toward the floor (on a tall face)
	if fb.y - ft.y < 160.0:
		return
	y = fb.y - 4.0
	while y > fb.y - 150.0 and y > top:
		var u := (y - ft.y) / maxf(1.0, fb.y - ft.y)
		var back := bt.lerp(bb, u)
		draw_line(back + Vector2(0, -24), Vector2(ft.x, y - 6.0), Color(Ink.INK, 0.2 * (1.0 - (fb.y - y) / 150.0)), 1.0, true)
		y -= 8.0


## expansion joints across a top surface, running back toward vx (lined up with the panels below, from x0); a soft shadow
## where a wall standing on it meets it
func _top_marks(t: Dictionary, x0: float, clip: PackedVector2Array) -> void:
	var fl: Vector2 = t.fl
	var fr: Vector2 = t.fr
	var face := PackedVector2Array([t.fl, t.fr, t.br, t.bl])
	var x := x0 + ceilf((fl.x + 4.0 - x0) / PANEL) * PANEL
	while x < fr.x - 4.0:
		var u := (x - fl.x) / maxf(1.0, fr.x - fl.x)
		var back: Vector2 = (t.bl as Vector2).lerp(t.br, u)
		Ink.fill_clipped(self, Ink.brush_path(PackedVector2Array([Vector2(x, fl.y), back]), 1.3, 0.05, 0.05, 0.2, int(600 + x)), face, Color(Ink.INK, 0.35))
		x += PANEL
	Ink.fill_clipped(self, Ink.brush_path(PackedVector2Array([fl + Vector2(0, -4), fr + Vector2(0, -4)]), 3.0, 0.1, 0.1, 0.4, 610), face, Color(Ink.INK, 0.18))
	var on := Geometry2D.intersect_polygons(face, clip)
	for wa in [[22.0, 0.07], [9.0, 0.11]]:
		if t.wall_r:
			_clipped_line(PackedVector2Array([t.fr, t.br]), wa[0], Color(Ink.INK, wa[1]), on)
		if t.wall_l:
			_clipped_line(PackedVector2Array([t.fl, t.bl]), wa[0], Color(Ink.INK, wa[1]), on)


## each platform's shade on the floor under it (stages/shadow_view.gd: thrown away from the lamp): a band across that floor's
## top surface, from behind its back edge to just past the feet line (a fighter standing in it darkens), soft at its edges
const SHADE_A := [[14.0, 0.06], [7.0, 0.08], [0.0, 0.12]]   # [px the edge grows by, alpha] per wash, widest first

func _platform_shade(map: Dictionary, tops: Array) -> void:
	for p in map.platforms:
		var fy := Stage.floor_below(map, (p[0] + p[1]) * 0.5, p[2] + 1.0, false)
		if is_nan(fy):
			continue
		var a := Shadow.project(map, Vector2(p[0], p[2]), fy)
		var b := Shadow.project(map, Vector2(p[1], p[2]), fy)
		for t in tops:
			if absf((t.fl as Vector2).y - D - fy) > 0.5:
				continue
			var face := PackedVector2Array([t.fl, t.fr, t.br, t.bl])
			for wa in SHADE_A:
				var g: float = wa[0]
				var y0 := fy - D - 2.0
				var y1 := fy + 5.0 + g * 0.4
				var band := PackedVector2Array([Vector2(a.x + 6.0 - g, y0), Vector2(b.x + 10.0 + g, y0), Vector2(b.x + g, y1), Vector2(a.x - 4.0 - g, y1)])
				for piece in Geometry2D.intersect_polygons(band, face):
					draw_colored_polygon(piece, Color(Shadow.INK, wa[1]))


## drop-through platforms: thin precast slabs, a top surface set back like the ground's, a slab edge under the lip
func _platforms(map: Dictionary, clip: PackedVector2Array) -> void:
	var k := PD / D
	for pi in map.platforms.size():
		var p: Array = map.platforms[pi]
		var y: float = p[2]
		var L := _slab_edge(p[0], -1, k)
		var R := _slab_edge(p[1], 1, k)
		var tf := y + PD
		var tb := y - PD
		var top := PackedVector2Array([Vector2(L[0], tf), Vector2(R[0], tf), Vector2(R[1], tb), Vector2(L[1], tb)])
		var front := _poly([[L[0], tf], [R[0], tf], [R[0], tf + PT], [L[0], tf + PT]])
		# a soft shadow under the slab, on whatever is behind it
		for wa in [[10.0, 0.05], [4.0, 0.07]]:
			draw_colored_polygon(_poly([[L[0] + 6, tf + PT], [R[0] - 6, tf + PT], [R[0] - 14, tf + PT + wa[0]], [L[0] + 14, tf + PT + wa[0]]]), Color(Ink.INK, wa[1]))
		_face(top, "top", clip, "p%d_top" % pi)
		for ei in 2:
			var e: Array = [L, R][ei]
			if e[2]:
				_face(_poly([[e[0], tf], [e[1], tb], [e[1], tb + PT], [e[0], tf + PT]]), "side", clip, "p%d_side_%s" % [pi, "lr"[ei]],
					[e[0], e[1], tf - tb, -1 if ei == 0 else 1])
		_face(front, "front", clip, "p%d_front" % pi)
		for wa in [[8.0, 0.1], [3.0, 0.14]]:
			_band(front, Rect2(L[0], tf, R[0] - L[0], wa[0] * 0.5), Color(Ink.INK, wa[1]), clip)
		var ink := Ink.INK
		var sd: int = 500 + pi * 37
		_dry([[L[0], tf], [R[0], tf]], 6.0, sd, { "dry": 0.2, "taper_a": 2.0, "taper_b": 2.0, "break_a": 22.0, "break_b": 22.0, "flecks": true })
		_dry([[L[0] + 2, tf + PT], [R[0] - 2, tf + PT]], 3.2, sd + 1, { "dry": 0.5, "break_a": 14.0, "break_b": 14.0 })
		_dry([[L[1], tb], [R[1], tb]], 2.4, sd + 2, { "dry": 0.6, "break_a": 10.0, "break_b": 10.0 })
		for ei in 2:
			var e: Array = [L, R][ei]
			_dry([[e[0], tf - 1.0], [e[0], tf + PT]], 3.6, sd + 3 + ei, { "dry": 0.0, "taper_a": 1.0, "break_b": 9.0 })
			_dry([[e[0], tf], [e[1], tb]], 2.6, sd + 5 + ei, { "dry": 0.3 })
			if e[2]:
				_dry([[e[1], tb], [e[1], tb + PT]], 2.0, sd + 7 + ei, { "dry": 0.0 })
			draw_circle(Vector2(e[0], tf), 2.6, ink)


## the ink: heaviest on the edges the fighters meet (the front lips, the silhouette down an open edge, a wall's front and back
## corners), lighter on the lines going back. Every line is a dry-brush stroke (Ink.dry_stroke): its width swells, it runs dry
## here and there into bristle hairs, and its free ends break off into bristles. The front lip stays mostly solid (feet meet
## it); its splinters are at the corners.
func _ink(map: Dictionary, tops: Array, sides: Array, fronts: Array, clip: PackedVector2Array) -> void:
	var ink := Ink.INK
	var top_y := area.position.y - 30.0
	var bot_y := area.end.y + 30.0
	for i in tops.size():
		var t: Dictionary = tops[i]
		var fl: Vector2 = t.fl
		var fr: Vector2 = t.fr
		var sd := 7 + i * 13
		_dry([[fl.x - (5.0 if t.wall_l else 0.0), fl.y], [fr.x + (5.0 if t.wall_r else 0.0), fr.y]], LIP, sd,
			{ "dry": 0.15, "swell": 0.16, "taper_a": 2.0, "taper_b": 2.0, "break_a": 26.0 if t.open_l else 0.0, "break_b": 26.0 if t.open_r else 0.0, "break_in": 0.25, "flecks": true })
		_dry([[t.bl.x, t.bl.y], [t.br.x, t.br.y]], BACK, sd + 1, { "dry": 0.6, "swell": 0.3, "break_a": 0.0 if t.wall_l else 16.0, "break_b": 0.0 if t.wall_r else 16.0 })
		for c in [[t.fl, t.bl, t.wall_l], [t.fr, t.br, t.wall_r]]:
			if not (c[0] as Vector2).is_equal_approx(c[1]):
				_dry([[c[0].x, c[0].y], [c[1].x, c[1].y]], 4.0, sd + 2, { "dry": 0.3, "break_b": 0.0 if c[2] else 12.0 })
		if t.open_l:   # an open end: the corner joins the silhouette down the cliff
			draw_circle(fl, 4.5, ink)
		if t.open_r:
			draw_circle(fr, 4.5, ink)
	for k in sides.size():
		var s: Array = sides[k]
		var bt: Vector2 = s[3]
		var bb: Vector2 = s[4]
		var sd := 300 + k * 17
		if bb.y > top_y:   # the back corner of a side face you can see: as bold as its front corner
			var free_top := bt.y > top_y
			_dry([[bt.x, maxf(top_y, bt.y)], [bb.x, bb.y]], LIP * 0.85, sd, { "dry": 0.5, "taper_a": 2.0 if not free_top else 10.0, "taper_b": 3.0, "break_a": 30.0 if free_top else 0.0, "flecks": true })
			draw_circle(bb, LIP * 0.4, ink)
		_dry([[s[2].x, s[2].y], [bb.x, bb.y]], 4.0, sd + 1, { "dry": 0.35, "taper_a": 2.0, "taper_b": 2.0 })
	for m in fronts.size():
		var f: Array = fronts[m]
		var tf: float = f[4]
		var fb: float = minf(f[5], bot_y)
		var free_bottom: bool = f[5] < bot_y and not f[6]   # (a block standing on another meets it: no break there)
		for e in 2:
			var x: float = f[2 + e][0]
			if x < area.position.x - 30.0 or x > area.end.x + 30.0:
				continue
			var y0 := maxf(tf, top_y)
			_dry([[x, y0], [x, fb]], LIP, 100 + m * 31 + e * 7, { "dry": 0.45, "taper_a": 2.0, "taper_b": 10.0 if free_bottom else 2.0, "break_b": 34.0 if free_bottom else 0.0, "flecks": true })
		var b: Array = f[1]
		if free_bottom and is_equal_approx(f[5], b[3]):   # a floating block: its underside's front edge is a silhouette too
			_dry([[f[2][0], fb], [f[3][0], fb]], LIP * 0.8, 120 + m * 31, { "dry": 0.4, "break_a": 24.0, "break_b": 24.0 })


## a dry-brush stroke through pts ([x, y] pairs)
func _dry(pts: Array, w: float, seed: int, o := {}) -> void:
	Ink.dry_stroke(self, _poly(pts), w, seed, o)


# ================================================================ painting the concrete (once, into the textures)

## the front faces: the concrete wash, then board marks, formwork panel joints, tie holes, rain streaks, hatching in the shade
## under each lip and a few cracks, all in world space
func _paint_front(ci: CanvasItem) -> void:
	var map := Stage.get_map(map_id)
	var all := _rect_poly(_ta)
	_concrete(ci, all, Stage.paint(map).front, 211, Color8(60, 60, 66))
	var r := RandomNumberGenerator.new()
	r.seed = 3
	var L := _ta.position.x
	var R := _ta.end.x
	var T := _ta.position.y
	var B := _ta.end.y
	var ink := Ink.INK
	var y := snappedf(T, 17.0)
	while y < B:   # board marks
		Ink.fill(ci, _brush([[L, y], [(L + R) * 0.5, y + (r.randf() - 0.5) * 1.6], [R, y + (r.randf() - 0.5) * 1.6]], 1.1, 0.02, 0.02, 0.4, int(230 + y)), Color8(30, 30, 34, int(255 * (0.1 + r.randf() * 0.07))))
		y += 17.0
	var x0: float = map.blocks[0][0]
	var x := x0 - ceilf((x0 - L) / PANEL) * PANEL
	while x < R:   # panel joints
		Ink.fill(ci, _brush([[x, T], [x + 0.6, (T + B) / 2.0], [x, B]], 1.6, 0.02, 0.02, 0.3, int(400 + x)), Color(ink, 0.45))
		x += PANEL
	y = snappedf(T, 120.0) + 95.0
	while y < B:
		Ink.fill(ci, _brush([[L, y], [R, y]], 1.6, 0.02, 0.02, 0.3, int(450 + y)), Color(ink, 0.35))
		y += 120.0
	x = x0 - ceilf((x0 - L) / PANEL) * PANEL + PANEL / 4.0
	while x < R:   # tie holes
		y = snappedf(T, 60.0) + 46.0
		while y < B:
			_tie(ci, Vector2(x, y))
			y += 82.0
		x += PANEL / 2.0
	for b in map.blocks:
		var lip: float = b[1] + D
		var x1: float = minf(b[2], R)
		var xa: float = maxf(b[0], L)
		if lip < T - 200.0 or xa >= x1:
			continue
		var from := maxf(lip, T)
		for i in int((x1 - xa) / 26.0):   # rain streaks: thin darker washes run down from the lip and fade out
			var sx := xa + 20.0 + r.randf() * (x1 - xa - 40.0)
			var length := 50.0 + r.randf() * (260.0 if lip < T else 130.0)
			var sy := from + 4.0 + (r.randf() * 300.0 if lip < T else 0.0)
			var w := 1.5 + r.randf() * 3.5
			var al := 0.05 + r.randf() * 0.07
			for k in 2:
				Ink.fill(ci, _brush([[sx, sy], [sx + (r.randf() - 0.5) * 2, sy + length * 0.5], [sx + (r.randf() - 0.5) * 3, sy + length]], w * (1.0 + k * 0.8), 0.3, 0.9, 0.4, 500 + i), Color8(40, 40, 46, int(255 * al * 0.6)))
		if lip >= T:   # hatching in the shade under the lip
			var d := xa - 80.0
			while d < x1 + 10.0:
				Ink.fill_clipped(ci, _brush([[d, lip + 4], [d + 70, lip + 74]], 1.1, 0.05, 0.85, 0.2, int(800 + d)), _rect_poly(Rect2(xa, lip, x1 - xa, 90)), Color(ink, 0.22))
				d += 9.0
		for j in 2:   # a few cracks
			var q := RandomNumberGenerator.new()
			q.seed = 560 + j + int(b[0])
			var p := Vector2(xa + (0.3 + 0.4 * j) * (x1 - xa), from + 4.0 + 90.0 * j)
			var pts := [[p.x, p.y]]
			for k in 6:
				p += Vector2((q.randf() - 0.4) * 14.0, 8.0 + q.randf() * 12.0)
				pts.append([p.x, p.y])
			Ink.fill(ci, _brush(pts, 1.2, 0.05, 0.6, 0.2, 560 + j), Color(ink, 0.55))


## a concrete wash: flat grey, soft mottling, aggregate speckle and air pockets
func _concrete(ci: CanvasItem, face: PackedVector2Array, base: Color, seed: int, tint: Color) -> void:
	ci.draw_colored_polygon(face, base)
	var q := RandomNumberGenerator.new()
	q.seed = seed
	var box := _bounds(face)
	for i in int(120.0 * box.size.x * box.size.y / 450000.0):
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
			ci.draw_colored_polygon(e, Color(tint, al * 0.5))
	var n := int(box.size.x * box.size.y / 140.0)
	for i in n:
		var p := Vector2(box.position.x + q.randf() * box.size.x, box.position.y + q.randf() * box.size.y)
		var dark := q.randf() < 0.7
		var s := Vector2(0.6 + q.randf() * 1.1, 0.6 + q.randf() * 0.9)
		ci.draw_rect(Rect2(p, s), Color8(40, 40, 44, 41) if dark else Color8(250, 248, 240, 89))
	for i in int(n / 20.0):
		var p := Vector2(box.position.x + q.randf() * box.size.x, box.position.y + q.randf() * box.size.y)
		ci.draw_circle(p, 0.7 + q.randf() * 1.3, Color8(30, 30, 34, 77))


func _tie(ci: CanvasItem, p: Vector2) -> void:
	ci.draw_circle(p, 2.6, Color(Ink.INK, 0.6))
	ci.draw_circle(p + Vector2(-0.7, -0.8), 1.0, Color8(250, 248, 240, 102))


# ================================================================ helpers

func _poly(pts: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(Vector2(p[0], p[1]))
	return out


func _rect_poly(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


func _bounds(poly: PackedVector2Array) -> Rect2:
	var r := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		r = r.expand(p)
	return r


func _brush(pts: Array, w: float, a := 0.1, b := 0.35, wob := 0.0, seed := 1) -> PackedVector2Array:
	return Ink.brush_path(_poly(pts), w, a, b, wob, seed)


## a wide soft line (a shade band) clipped to a face: the segments are joined into one shape first, so the corner isn't darker
func _clipped_line(pts: PackedVector2Array, w: float, col: Color, clips: Array) -> void:
	var shape := PackedVector2Array()
	for i in pts.size() - 1:
		var u := (pts[i + 1] - pts[i]).normalized()
		var a := pts[i] - u * w / 2.0
		var b := pts[i + 1] + u * w / 2.0
		var n := u.orthogonal() * w / 2.0
		var quad := PackedVector2Array([a + n, b + n, b - n, a - n])
		shape = quad if shape.is_empty() else Geometry2D.merge_polygons(shape, quad)[0]
	for clip in clips:
		for piece in Geometry2D.intersect_polygons(shape, clip):
			draw_colored_polygon(piece, col)
