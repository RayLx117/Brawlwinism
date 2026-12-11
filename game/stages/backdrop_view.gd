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


## a night storm sky (Drowned Tower): deep blue-grey ink overhead, heavy cloud banks whose undersides catch the city's light,
## and the city's warm haze rising from below the horizon
const NIGHT := Color8(30, 35, 47)
const NIGHT_LOW := Color8(58, 56, 64)
const CITY_LIGHT := Color8(255, 168, 96)
const WINDOW_WARM := Color8(255, 196, 120)
const WINDOW_COOL := Color8(176, 206, 236)


func _paint_night(ci: CanvasItem) -> void:
	var a := area.grow(60.0)
	var r := RandomNumberGenerator.new()
	r.seed = 17
	var hy := _floor_y() + 160.0   # the horizon (where the city's haze is thickest)
	var n := 14
	for i in n:   # the sky darkening upward: flat bands, each a little lighter toward the horizon (wavy edges, no gradient)
		var u := float(i) / (n - 1)
		var y := lerpf(a.position.y - 60.0, hy, u)
		ci.draw_colored_polygon(_band(a, y, a.end.y + 100.0, 14.0, r.randf() * TAU), NIGHT.lerp(NIGHT_LOW, u) if i == 0 else Color(NIGHT.lerp(NIGHT_LOW, u), 0.35))
	var y := a.position.y + 20.0
	while y < hy - 60.0:   # cloud banks: dark washes, their wavy undersides lit warm by the city
		var ph := r.randf() * TAU
		var f1 := r.randf_range(0.0015, 0.004)
		var amp := r.randf_range(30.0, 80.0)
		var pts := PackedVector2Array([Vector2(a.position.x - 80.0, a.position.y - 100.0), Vector2(a.end.x + 80.0, a.position.y - 100.0)])
		var x := a.end.x + 80.0
		while x >= a.position.x - 80.0:
			pts.append(Vector2(x, y + sin(x * f1 + ph) * amp + sin(x * 0.009 + ph * 2.0) * amp * 0.35 + sin(x * 0.031 + ph) * 5.0))
			x -= 30.0
		var k := clampf((y - a.position.y) / (hy - a.position.y), 0.0, 1.0)   # lower banks catch more light
		ci.draw_colored_polygon(pts, Color(Color8(16, 18, 26), 0.22))
		ci.draw_polyline(pts.slice(2), Color(CITY_LIGHT, 0.02 + 0.06 * k), 2.0, true)
		y += 120.0 + r.randf() * 110.0
	for i in 9:   # the city's haze: warm washes stacked up from below the horizon, thinning upward
		var top := hy - 40.0 - i * 55.0
		ci.draw_colored_polygon(_band(a, top, a.end.y + 100.0, 10.0, i * 1.3), Color(CITY_LIGHT, 0.045))


## the city in depth, through the rain's fog: the further a layer, the more the fog swallows it, until only its lit windows
## show, soft and spread (fog 0 = crisp, 1 = gone but the lights)
const FOG := Color8(64, 62, 70)


## the furthest city: lost in the fog, only soft window lights and a few red mast lights
func _paint_city_haze(ci: CanvasItem) -> void:
	_city(ci, 47, Color8(36, 39, 52), 0.45, 0.16, 380.0, 0.9)


## the far city: fogged, soft-edged, its lights spread
func _paint_city_far(ci: CanvasItem) -> void:
	_city(ci, 61, Color8(36, 39, 52), 0.62, 0.09, 300.0, 0.55)


## the mid city: dark and crisp, rooftop clutter; kept low behind the middle of the stage
func _paint_city_mid(ci: CanvasItem) -> void:
	_city(ci, 83, Color8(24, 26, 35), 1.0, 0.1, 200.0, 0.12)


func _city(ci: CanvasItem, seed: int, col: Color, size: float, lit: float, hmin: float, fog: float) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed
	var base := area.end.y + 120.0
	var mid := _anchor.x
	var x := area.position.x - 60.0
	while x < area.end.x + 60.0:   # irregular: widths, heights and gaps all vary, like a real skyline
		var w := (70.0 + r.randf() * 120.0) * size
		var h := (hmin + r.randf() * r.randf() * 520.0) * size
		if size > 0.9 and absf(x + w * 0.5 - mid) < 700.0:
			h = minf(h, 150.0 + r.randf() * 110.0)   # behind the stage's middle: just over the roof, so the fighters have sky
		var top := _floor_y() + 60.0 - h
		_city_block(ci, r, Rect2(x, top, w, base - top), col, size, lit, fog)
		x += w + (30.0 + r.randf() * 110.0) * size
	ci.draw_colored_polygon(_band(area.grow(60.0), _floor_y() + 40.0, base + 100.0, 8.0, float(seed)), Color(CITY_LIGHT, 0.05))   # haze at their feet
	for i in int(fog * 6.0):   # the rain's fog in front of this layer: veils thickening downward
		ci.draw_colored_polygon(_band(area.grow(60.0), _floor_y() - 260.0 + i * 70.0, base + 100.0, 12.0, float(seed + i)), Color(FOG, 0.07))


## one city building: a dark watercolour wash (pooling, a tide line), sometimes a broken notch or a stepped roof, a faint lit roof
## edge, the shade side in ink, windows (tall slots like the tower's, loosely set: floors and bays skipped, some lit in runs) and
## rooftop clutter
func _city_block(ci: CanvasItem, r: RandomNumberGenerator, b: Rect2, col: Color, size: float, lit: float, fog := 0.0) -> void:
	var crisp := 1.0 - fog
	col = col.lerp(FOG, fog * 0.85)
	var body := 1.0 - fog * 0.75   # deep in the fog the building is barely there
	_wash(ci, _wobbly_rect(b, 2.0 + fog * 4.0, r.randi()), col, body, r.randi())
	var top := b.position.y
	if r.randf() < 0.5:   # a stepped roof
		var sw := b.size.x * (0.3 + r.randf() * 0.35)
		var sx := b.position.x + r.randf() * (b.size.x - sw)
		var sh := (20.0 + r.randf() * 40.0) * size
		_wash(ci, _wobbly_rect(Rect2(sx, top - sh, sw, sh + 4.0), 1.5 + fog * 3.0, r.randi()), col, body, r.randi())
		ci.draw_line(Vector2(sx, top - sh + 1.0), Vector2(sx + sw, top - sh + 1.0), Color(CITY_LIGHT, 0.1 * crisp), 1.4, true)
	ci.draw_line(b.position + Vector2(0, 1), Vector2(b.end.x, top + 1.0), Color(CITY_LIGHT, 0.12 * crisp), 1.4, true)   # the roof's edge catching light
	var ex := b.end.x if b.get_center().x < _anchor.x else b.position.x   # the side away from the middle in shade
	Ink.fill(ci, Ink.brush_path(PackedVector2Array([Vector2(ex, top), Vector2(ex, b.end.y)]), 2.0, 0.02, 0.4, 0.6, r.randi()), Color(Ink.INK, 0.35 * crisp * crisp))
	# windows: tall slots, the bays spread across the face, each floor sometimes skipped or dark; lit ones come in runs
	var ws := Vector2(9.0, 15.0) * size
	var bays := maxi(1, int((b.size.x - 12.0 * size) / (ws.x * 2.4)))
	var gx := (b.size.x - 12.0 * size) / bays
	var y := top + 16.0 * size
	while y < b.end.y - 20.0 and y < _floor_y() + 440.0:
		if r.randf() < 0.82:
			var run := 0
			for c in bays:
				if r.randf() < 0.15:
					continue
				if run <= 0 and r.randf() < lit:
					run = r.randi_range(1, 4)   # a lit run: an office floor, a flat
				var p := Vector2(b.position.x + 6.0 * size + c * gx + (gx - ws.x) * 0.5 + (r.randf() - 0.5) * 1.5, y)
				if run > 0:
					var wc := WINDOW_WARM if r.randf() < 0.8 else WINDOW_COOL
					var a := 0.5 + r.randf() * 0.4
					var wr := Rect2(p, ws)
					if fog > 0.3:   # through the fog the light spreads: a soft halo, a dimmer core
						for g in [[6.0, 0.08], [3.5, 0.14], [1.5, 0.22]]:
							ci.draw_rect(wr.grow(g[0] * size * fog * 2.0), Color(wc, a * g[1]))
						ci.draw_rect(wr, Color(wc.lerp(FOG, fog * 0.3), a * 0.75))
					else:
						ci.draw_rect(wr, Color(wc, a))
						ci.draw_rect(Rect2(p + Vector2(0, ws.y * 0.55), Vector2(ws.x, ws.y * 0.45)), Color(0, 0, 0, 0.18))
					run -= 1
				elif fog < 0.8:
					ci.draw_rect(Rect2(p, ws), Color(0.0, 0.0, 0.0, 0.32 * crisp))
		y += ws.y + 12.0 * size
	var k := r.randf()
	var rx := b.position.x + 8.0 + r.randf() * maxf(1.0, b.size.x - 30.0)
	if k < 0.35:   # a mast
		var h := (30.0 + r.randf() * 50.0) * size
		ci.draw_line(Vector2(rx, top), Vector2(rx, top - h), Color(col.lightened(0.1), body), 2.0, true)
		if size < 0.9 and r.randf() < 0.7:   # a small steady red light on far masts (spread by the fog)
			ci.draw_circle(Vector2(rx, top - h), 1.8 + fog * 4.0, Color(1.0, 0.25, 0.18, 0.15 * fog))
			ci.draw_circle(Vector2(rx, top - h), 1.8, Color(1.0, 0.25, 0.18, 0.8))
	elif k < 0.6:   # a water tank on legs
		var tw := 20.0 * size
		ci.draw_rect(Rect2(rx, top - 22.0 * size, tw, 13.0 * size), Color(col, body))
		for lx in [rx + 3.0, rx + tw - 3.0]:
			ci.draw_line(Vector2(lx, top - 9.0 * size), Vector2(lx, top), Color(col, body), 1.5, true)


## the low buildings beside the tower (hardly any parallax): roofs well under the stage's floor, stood just past each end of the
## main block so they show only when the camera nears an edge. Dark, lit windows, parapets catching the city's light
func _paint_lowrise(ci: CanvasItem) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 29
	var map := Stage.get_map(map_id)
	var bl: Array = map.blocks[0]
	var base := area.end.y + 120.0
	for side in [-1, 1]:
		var x: float = bl[0] + 120.0 if side < 0 else bl[2] - 120.0   # starting just behind the block's end, going outward
		var reach := area.position.x - 60.0 if side < 0 else area.end.x + 60.0
		while (x - reach) * side < 0.0:
			var w := 130.0 + r.randf() * 170.0
			var top := _floor_y() + 90.0 + r.randf() * 180.0
			var bx := x - w if side < 0 else x
			_city_block(ci, r, Rect2(bx, top, w, base - top), Color8(20, 22, 29), 1.7, 0.18)
			# a parapet lip and its ink line
			ci.draw_rect(Rect2(bx - 3.0, top - 6.0, w + 6.0, 7.0), Color8(28, 30, 38))
			Ink.fill(ci, Ink.brush_path(PackedVector2Array([Vector2(bx - 3.0, top - 6.0), Vector2(bx + w + 3.0, top - 6.0)]), 1.6, 0.05, 0.1, 0.4, r.randi()), Color(CITY_LIGHT, 0.25))
			x += (w + 20.0 + r.randf() * 50.0) * side


## a band across the area from y to bot, its top edge wavy (wob px)
func _band(a: Rect2, y: float, bot: float, wob: float, ph: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var x := a.position.x - 80.0
	while x <= a.end.x + 80.0:
		pts.append(Vector2(x, y + sin(x * 0.007 + ph) * wob + sin(x * 0.023 + ph * 1.7) * wob * 0.4))
		x += 40.0
	pts.append(Vector2(a.end.x + 80.0, bot))
	pts.append(Vector2(a.position.x - 80.0, bot))
	return pts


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
