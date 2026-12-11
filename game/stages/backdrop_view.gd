extends Node2D
## The depth behind a stage (cosmetic): layers listed in the map's "backdrop" as [kind, depth], back to front. Depth 0 moves with
## the stage, 1 would stay fixed on the screen; a layer in between moves and zooms only that share less than the stage as the
## camera moves (parallax), so the stage reads as standing in front of a deep space, like a Brawlhalla backdrop.
## An optional third number fades a layer (its strength, 1 = as painted), so the backdrop never fights the fighters.
## Painted layers: "image:<name>" draws stages/art/<map>/<name>.png (Ray's art), back to front like the rest.
## Each layer is painted once, at rest (the camera centred on the map, zoom 1, the layer lined up with the world), over the
## camera edge plus stage_view.EDGE; look() only moves it. Kinds: "paper" (the sheet of graph paper the whole stage sits on),
## "skyline" (far brutalist towers fading into mist), "hall" (the concrete frame of a training hall: columns and a beam).
## The look: pale ink and wash on paper, low contrast so the fighters always read; things fade out at the bottom into
## mist the way ink-wash scenery does (stacked paper-coloured washes, no gradients).

const Ink = preload("res://art/ink.gd")
const Stage = preload("res://stages/stage.gd")
const Tex = preload("res://art/textures.gd")

const GRID := 100.0   # px between the bold grid lines on the paper

var map_id := "practice"
var area := Rect2()       # the world the art covers (set by stage_view before this is added)
var _layers := []         # [node, depth]
var _anchor := Vector2()  # where every layer lines up with the world: the middle of the camera edge


class Layer extends Node2D:
	var paint: Callable
	func _draw() -> void:
		paint.call(self)


func _ready() -> void:
	var map := Stage.get_map(map_id)
	_anchor = Stage.camera_box(map).get_center()
	for entry in map.get("backdrop", [["paper", 0.0]]):
		var l := Layer.new()
		l.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		l.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		var kind: String = entry[0]
		if kind.begins_with("image:"):   # a painted layer: stages/art/<map>/<name>.png
			l.paint = _paint_image.bind(load(map.get("art", "") + kind.substr(6) + ".png"))
		else:
			l.paint = Callable(self, "_paint_" + kind)
		add_child(l)
		if entry.size() > 2:   # [kind, depth, strength]: the layer faded to this share (1 = as painted)
			l.modulate.a = float(entry[2])
		_layers.append([l, float(entry[1])])


## the camera shows this part of the world: place each layer for it. A layer at depth p sees the camera as if it had moved only
## (1 - p) of the way from the anchor and zoomed only z^(1 - p)
func look(view: Rect2) -> void:
	var z := 1280.0 / view.size.x
	var c := view.get_center()
	for e in _layers:
		var p: float = e[1]
		var k := pow(z, 1.0 - p) / z
		var lc := c * (1.0 - p) + _anchor * p
		(e[0] as Node2D).transform = Transform2D(0.0, Vector2(k, k), 0.0, c - lc * k)


# ================================================================ the layers

## a painted layer ("image:<name>" in the map's backdrop): the picture laid over the art's whole area (plus a margin), scaled to
## cover it and centred, its bottom on the area's bottom (where painted layers fade into mist)
func _paint_image(ci: CanvasItem, tex: Texture2D) -> void:
	var a := area.grow(60.0)
	var k := maxf(a.size.x / tex.get_width(), a.size.y / tex.get_height())
	var sz := Vector2(tex.get_width(), tex.get_height()) * k
	ci.draw_texture_rect(tex, Rect2(Vector2(a.get_center().x - sz.x * 0.5, a.end.y - sz.y), sz), false)


var _paper: ImageTexture   # textures are held here: one freed after _draw leaves the draw call pointing at nothing (white)
var _grid: ImageTexture


## the sheet: flat paper with a faint grain, and the graph grid (a smooth tiled texture, 2 texels per px, mipmapped, so the
## lines keep their weight at any zoom and never flicker as the camera moves), lined up with the map's first block
func _paint_paper(ci: CanvasItem) -> void:
	var map := Stage.get_map(map_id)
	var a := area.grow(60.0)
	if _paper == null:
		_paper = _make_paper(a.size)
		_grid = _make_grid()
	ci.draw_texture_rect(_paper, a, false)
	var o := Vector2(map.blocks[-1][0], map.blocks[0][1])
	var from := o - ((o - a.position) / GRID).ceil() * GRID
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2(0.5, 0.5))
	ci.draw_texture_rect(_grid, Rect2(from * 2.0, (a.end - from) * 2.0), true)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


## far brutalist towers: a few tall watercolour stains in grey-blue (tide lines and paper gaps), stepped roofs, a scatter of
## window slots, a dry ink edge down the shadow side, sinking into mist toward the floor
func _paint_skyline(ci: CanvasItem) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 71
	var tex := _stain(Color8(118, 134, 152), 31)
	var floor_y := _floor_y()
	var x := area.position.x + 10.0
	while x < area.end.x:
		var w := 110.0 + r.randf() * 110.0
		var top := area.position.y + 150.0 + r.randf() * 220.0
		var bot := floor_y + 120.0
		var al := 0.2 + r.randf() * 0.08
		_stain_fill(ci, _wobbly_rect(Rect2(x, top, w, bot - top), 2.0, r.randi()), tex, al)
		var roof := Color(Ink.INK, 0.2)
		var rl := PackedVector2Array([Vector2(x - 2.0, top + 0.5), Vector2(x + w * 0.5, top - 0.6), Vector2(x + w + 2.0, top + 0.4)])
		Ink.fill(ci, Ink.brush_path(rl, 1.6, 0.05, 0.3, 0.5, r.randi()), roof)   # the roof line in light ink
		if r.randf() < 0.7:   # a stepped roof
			var sw := w * (0.35 + r.randf() * 0.3)
			var sx := x + r.randf() * (w - sw)
			var sy := top - 26.0 - r.randf() * 34.0
			_stain_fill(ci, _wobbly_rect(Rect2(sx, sy, sw, 70.0), 1.6, r.randi()), tex, al * 0.9)
			Ink.fill(ci, Ink.brush_path(PackedVector2Array([Vector2(sx - 1.0, sy), Vector2(sx + sw + 1.0, sy + 0.3)]), 1.3, 0.05, 0.3, 0.4, r.randi()), roof)
		var kind := r.randf()
		var rx := x + 14.0 + r.randf() * (w - 40.0)
		if kind < 0.3:   # a water tank on legs
			_stain_fill(ci, _wobbly_rect(Rect2(rx, top - 30.0, 22.0, 18.0), 1.0, r.randi()), tex, al * 1.2)
			for lx in [rx + 3.0, rx + 19.0]:
				ci.draw_line(Vector2(lx, top - 12.0), Vector2(lx, top), roof, 1.2, true)
			ci.draw_line(Vector2(rx - 1.0, top - 30.0), Vector2(rx + 11.0, top - 37.0), roof, 1.2, true)
			ci.draw_line(Vector2(rx + 11.0, top - 37.0), Vector2(rx + 23.0, top - 30.0), roof, 1.2, true)
		elif kind < 0.55:   # an antenna mast with a crossbar or two
			var h := 40.0 + r.randf() * 50.0
			Ink.fill(ci, Ink.brush_path(PackedVector2Array([Vector2(rx, top), Vector2(rx + 0.4, top - h)]), 1.4, 0.0, 0.8, 0.3, r.randi()), roof)
			for k in range(1, 3):
				var cy := top - h * (0.45 + 0.25 * k)
				ci.draw_line(Vector2(rx - 7.0 + k, cy), Vector2(rx + 7.0 - k, cy), Color(Ink.INK, 0.14), 1.0, true)
		var wy := top + 22.0
		while wy < floor_y - 60.0:   # window slots
			var wx := x + 12.0
			while wx < x + w - 20.0:
				if r.randf() < 0.3:
					ci.draw_rect(Rect2(wx, wy, 10.0, 2.4), Color(Ink.INK, 0.1))
				wx += 18.0
			wy += 26.0
		var ex := x + w if x + w / 2.0 < _anchor.x else x   # the edge away from the middle is in shade
		Ink.fill(ci, Ink.brush_path(PackedVector2Array([Vector2(ex, top), Vector2(ex + 0.6, (top + floor_y) / 2.0), Vector2(ex, floor_y)]), 2.0, 0.02, 0.7, 0.6, r.randi()), Color(Ink.INK, 0.16))
		x += w + 70.0 + r.randf() * 110.0
	_mist(ci, floor_y - 230.0, floor_y + 20.0, 8, 73)


## the training hall: big board-formed concrete columns and a deep beam across the top, in a warm grey stain with light ink,
## nearer than the skyline (so it moves more), fading into mist toward the floor
func _paint_hall(ci: CanvasItem) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 91
	var map := Stage.get_map(map_id)
	var floor_y := _floor_y()
	var tex := _stain(Color8(150, 146, 138), 57)
	var beam_y := area.position.y + 60.0
	var x0: float = map.blocks[0][0] + 130.0
	var x := x0 - ceilf((x0 - area.position.x + 80.0) / 430.0) * 430.0
	while x < area.end.x + 80.0:   # the columns: a front face and a narrow side face toward the middle, like the ground
		var w := 78.0
		var side := 18.0 * signf(_anchor.x - (x + w / 2.0))
		var sx := x + w if side > 0.0 else x
		_stain_fill(ci, PackedVector2Array([Vector2(sx, beam_y + 70.0), Vector2(sx + side, beam_y + 60.0), Vector2(sx + side, floor_y + 200.0), Vector2(sx, floor_y + 200.0)]), tex, 0.36)
		_stain_fill(ci, _wobbly_rect(Rect2(x, beam_y + 60.0, w, floor_y + 200.0 - beam_y), 1.4, r.randi()), tex, 0.26)
		var y := beam_y + 80.0
		while y < floor_y:   # board marks
			ci.draw_line(Vector2(x + 3.0, y), Vector2(x + w - 3.0, y + (r.randf() - 0.5) * 1.2), Color(Ink.INK, 0.06), 1.0, true)
			y += 17.0
		for ex in [x, x + w]:
			Ink.fill(ci, Ink.brush_path(PackedVector2Array([Vector2(ex, beam_y + 66.0), Vector2(ex + 0.6, (beam_y + floor_y) / 2.0), Vector2(ex, floor_y)]), 2.0, 0.02, 0.6, 0.6, r.randi()), Color(Ink.INK, 0.26))
		x += 430.0
	var bx0 := area.position.x - 60.0
	var bx1 := area.end.x + 60.0
	_stain_fill(ci, _wobbly_rect(Rect2(bx0, beam_y, bx1 - bx0, 66.0), 1.4, 5), tex, 0.3)
	var y := beam_y + 8.0
	while y < beam_y + 62.0:   # hatching in the shade under the beam's lip
		Ink.fill(ci, Ink.brush_path(PackedVector2Array([Vector2(bx0, y), Vector2(bx1, y)]), 0.8, 0.0, 0.0, 0.3, int(y)), Color(Ink.INK, 0.05))
		y += 7.0
	Ink.fill(ci, Ink.brush_path(PackedVector2Array([Vector2(bx0, beam_y + 66.0), Vector2((bx0 + bx1) / 2.0, beam_y + 67.0), Vector2(bx1, beam_y + 66.0)]), 2.6, 0.0, 0.0, 0.7, 8), Color(Ink.INK, 0.3))
	Ink.fill(ci, Ink.brush_path(PackedVector2Array([Vector2(bx0, beam_y), Vector2(bx1, beam_y)]), 1.6, 0.0, 0.0, 0.6, 9), Color(Ink.INK, 0.2))
	_mist(ci, floor_y - 170.0, floor_y + 20.0, 7, 93)


## a storm sky (Drowned Tower): the paper under heavy grey-blue cloud banks, darker overhead, thinning toward the horizon
func _paint_storm(ci: CanvasItem) -> void:
	var a := area.grow(60.0)
	ci.draw_rect(a, Ink.PAPER_DEEP)
	var r := RandomNumberGenerator.new()
	r.seed = 17
	var col := Color8(104, 116, 128)   # flat washes (a stain texture this big would show its tiling)
	ci.draw_rect(a, Color(col, 0.16))   # an overall cold wash
	var y := a.position.y - 40.0
	var i := 0
	while y < _floor_y() + 100.0:   # cloud banks: long wavy-bottomed washes, heavier the higher they are
		var pts := PackedVector2Array([Vector2(a.position.x - 80.0, a.position.y - 100.0), Vector2(a.end.x + 80.0, a.position.y - 100.0)])
		var x := a.end.x + 80.0
		var ph := r.randf() * TAU
		var f1 := r.randf_range(0.003, 0.007)
		var f2 := r.randf_range(0.012, 0.024)
		var amp := r.randf_range(18.0, 46.0)
		while x >= a.position.x - 80.0:
			pts.append(Vector2(x, y + sin(x * f1 + ph) * amp + sin(x * f2 + ph * 2.0) * amp * 0.35))
			x -= 30.0
		var k := clampf(1.0 - (y - a.position.y) / (_floor_y() + 100.0 - a.position.y), 0.0, 1.0)
		ci.draw_colored_polygon(pts, Color(col, 0.04 + 0.07 * k))
		ci.draw_polyline(pts.slice(2), Color(col.darkened(0.2), 0.04 + 0.06 * k), 2.5, true)   # the bank's soft tide line
		y += 110.0 + r.randf() * 120.0
		i += 1
	_mist(ci, _floor_y() + 40.0, _floor_y() + 260.0, 5, 29)


## the drowned city, far (pale, small) and near (darker, bigger): towers standing in the flood, each cut off at the water with
## a broken reflection under it, ripple strokes on the water
func _paint_drowned_far(ci: CanvasItem) -> void:
	_drowned(ci, 61, Color8(112, 126, 138), 0.24, 0.7, 0.55)


func _paint_drowned_near(ci: CanvasItem) -> void:
	_drowned(ci, 83, Color8(84, 96, 108), 0.3, 1.0, 1.0)


func _drowned(ci: CanvasItem, seed: int, col: Color, al: float, size: float, ink: float) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed
	var water: float = Stage.get_map(map_id).get("water", _floor_y() + 220.0) - 40.0 * size
	var mid := _anchor.x
	var x := area.position.x - 40.0
	while x < area.end.x + 40.0:
		var w := (70.0 + r.randf() * 120.0) * size
		if absf(x + w * 0.5 - mid) < 480.0 * size and size > 0.9:   # keep the near towers clear of the stage's middle
			x += 60.0
			continue
		var top := water - (180.0 + r.randf() * 420.0) * size
		_wash(ci, _wobbly_rect(Rect2(x, top, w, water - top), 2.0, r.randi()), col, al, r.randi())
		var line := Color(Ink.INK, 0.22 * ink)
		Ink.fill(ci, Ink.brush_path(PackedVector2Array([Vector2(x - 2.0, top), Vector2(x + w + 2.0, top + 0.5)]), 1.6, 0.05, 0.3, 0.5, r.randi()), line)
		if r.randf() < 0.45:   # a broken top: a jagged notch
			var nx := x + w * (0.2 + r.randf() * 0.5)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(nx, top - 1.0), Vector2(nx + w * 0.25, top - 1.0), Vector2(nx + w * 0.12, top + 18.0 * size)]), Ink.PAPER_DEEP.lerp(col, 0.25))
		var wy := top + 18.0 * size
		while wy < water - 14.0:   # window slots, some dark (empty, gutted)
			var wx := x + 8.0 * size
			while wx < x + w - 14.0 * size:
				if r.randf() < 0.45:
					ci.draw_rect(Rect2(wx, wy, 9.0 * size, 3.0 * size), Color(Ink.INK, (0.08 + r.randf() * 0.1) * ink))
				wx += 16.0 * size
			wy += 22.0 * size
		var ex := x + w if x + w / 2.0 < mid else x
		Ink.fill(ci, Ink.brush_path(PackedVector2Array([Vector2(ex, top), Vector2(ex, water)]), 2.0, 0.02, 0.4, 0.6, r.randi()), Color(Ink.INK, 0.18 * ink))
		var ry := water + 4.0
		while ry < water + (water - top) * 0.35:   # the reflection: broken horizontal strokes, fading down
			var f := 1.0 - (ry - water) / ((water - top) * 0.35)
			var sx := x + (r.randf() - 0.5) * 10.0
			ci.draw_line(Vector2(sx, ry), Vector2(sx + w * (0.4 + r.randf() * 0.6), ry), Color(col, al * 1.4 * f), 3.0 * size, true)
			ry += 7.0 * size
		x += w + (30.0 + r.randf() * 110.0) * size
	var wa := PackedVector2Array([Vector2(area.position.x - 80.0, water), Vector2(area.end.x + 80.0, water), Vector2(area.end.x + 80.0, area.end.y + 200.0), Vector2(area.position.x - 80.0, area.end.y + 200.0)])
	ci.draw_colored_polygon(wa, Color(col, al * 0.7))   # the flood
	Ink.fill(ci, Ink.brush_path(PackedVector2Array([Vector2(area.position.x - 80.0, water), Vector2(area.end.x + 80.0, water)]), 1.4, 0.0, 0.0, 0.5, seed), Color(Ink.INK, 0.2 * ink))
	for i in 40:   # ripples
		var px := area.position.x + r.randf() * area.size.x
		var py := water + 8.0 + r.randf() * 160.0 * size
		ci.draw_line(Vector2(px, py), Vector2(px + (20.0 + r.randf() * 60.0) * size, py), Color(Ink.INK, 0.08 * ink), 1.2, true)


# ================================================================ helpers

## where the backdrop's ground line sits: the map's main floor (the first block's top)
func _floor_y() -> float:
	return Stage.get_map(map_id).blocks[0][1]


var _stains := {}   # stain textures by seed (held here so they stay alive)


func _stain(col: Color, seed: int) -> ImageTexture:
	if not _stains.has(seed):
		_stains[seed] = Tex.stain(col, seed)
	return _stains[seed]


## a watercolour stain over the paper: the stain texture (tide lines, paper gaps) laid on translucently in world space
func _stain_fill(ci: CanvasItem, poly: PackedVector2Array, tex: Texture2D, al: float) -> void:
	var uv := PackedVector2Array()
	for p in poly:
		uv.append(p / 120.0)
	ci.draw_colored_polygon(poly, Color(1, 1, 1, al), uv, tex)


## a flat watercolour wash: the body, a slightly offset second pass (the wash pooling), and a darker tide line at its edge
func _wash(ci: CanvasItem, poly: PackedVector2Array, col: Color, al: float, seed: int) -> void:
	ci.draw_colored_polygon(poly, Color(col, al))
	var r := RandomNumberGenerator.new()
	r.seed = seed
	var inner := Geometry2D.offset_polygon(poly, -3.0 - r.randf() * 3.0)
	for p in inner:
		ci.draw_colored_polygon(p, Color(col, al * 0.35))
	var ring := poly.duplicate()
	ring.append(poly[0])
	ci.draw_polyline(ring, Color(col.darkened(0.25), al * 1.3), 1.4, true)


## mist: paper-coloured washes stacked from top to bottom, each with a wavy top edge, so what's behind fades out into the paper
func _mist(ci: CanvasItem, top: float, bot: float, n: int, seed: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed
	for i in n:
		var y := lerpf(top, bot, float(i) / n)
		var pts := PackedVector2Array()
		var x := area.position.x - 80.0
		while x <= area.end.x + 80.0:
			pts.append(Vector2(x, y + sin(x * 0.011 + i * 1.7) * 9.0 + (r.randf() - 0.5) * 4.0))
			x += 40.0
		pts.append(Vector2(area.end.x + 80.0, bot + 400.0))
		pts.append(Vector2(area.position.x - 80.0, bot + 400.0))
		ci.draw_colored_polygon(pts, Color(Ink.PAPER_DEEP, 0.26))


func _wobbly_rect(r: Rect2, wob: float, seed: int) -> PackedVector2Array:
	var q := RandomNumberGenerator.new()
	q.seed = seed
	var out := PackedVector2Array()
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var n := maxi(2, int(a.distance_to(b) / 40.0))
		for j in n:
			var p := a.lerp(b, float(j) / n)
			out.append(p + Vector2((q.randf() - 0.5) * wob, (q.randf() - 0.5) * wob))
	return out


## the sheet: flat paper with a faint grain, one texel per px
static func _make_paper(size: Vector2) -> ImageTexture:
	var w := int(ceilf(size.x))
	var h := int(ceilf(size.y))
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGB8)
	img.fill(Ink.PAPER_DEEP)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var grain := Color8(90, 70, 45)
	for i in int(6000.0 * w * h / (1280.0 * 720.0)):
		var x := rng.randi_range(0, w - 2)
		var y := rng.randi_range(0, h - 2)
		for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)]:
			var c := img.get_pixelv(Vector2i(x, y) + d)
			img.set_pixelv(Vector2i(x, y) + d, c.lerp(grain, 0.05 if d == Vector2i.ZERO else 0.02))
	return ImageTexture.create_from_image(img)


## one tile of the grid: GRID px square at 2 texels per px, a bold line on its left and top edges and four fine ones between
static func _make_grid() -> ImageTexture:
	var n := int(GRID * 2.0)
	var img := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
	var line := PackedFloat32Array()   # per texel column: how much line covers it (bold and fine lines as alpha)
	line.resize(n)
	for i in n:
		var a := 0.0
		for k in 5:
			var c := k * GRID * 2.0 / 5.0
			var hw := 1.2 if k == 0 else 0.8   # half-width in texels (lines 1.2 / 0.8 px wide)
			var al := 0.2 if k == 0 else 0.09
			for cc in [c, c + n]:   # the bold line at 0 wraps round to the tile's far edge
				var cover := clampf(minf(i + 1.0, cc + hw) - maxf(float(i), cc - hw), 0.0, 1.0)
				a = maxf(a, cover * al)
		line[i] = a
	var col := Color(0.275, 0.39, 0.51)
	for y in n:
		for x in n:
			var al := 1.0 - (1.0 - line[x]) * (1.0 - line[y])
			img.set_pixel(x, y, Color(col, al))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
