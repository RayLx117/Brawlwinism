extends Node2D
## The home screen (the game opens here), from the prototype: misty ink mountains across a lake, the shore of the lake along
## the bottom, a red-ochre sun with a flock of birds looping round it, reeds in the near corners, and "Brawlwinism" painted with
## a bristle brush over it. The still layers (sky, hills, sun, lake, reflection, shore, mist) are the prototype's own paintings
## (ui/home/*.png); the moving parts are drawn live: the reflection shimmering in slices, ripples drifting on the lake, mist
## banks sliding between the ridges, the water rising and falling on the shore with foam along its edge, reeds swaying, birds.
## New here: on opening, the title paints itself on stroke by stroke in stroke order, flicking its spatter, then the underline
## sweeps in under it and the menu fades up (any press skips ahead). UI only: what a row does is up to the host (main.gd).

const Ink = preload("res://art/ink.gd")
const Type = preload("res://ui/type.gd")
const MI = preload("res://ui/menu_ink.gd")
const Title = preload("res://ui/home/title.gd")
const SKY := preload("res://ui/home/sky.png")          # 2x
const SHORE := preload("res://ui/home/shore.png")      # 2x, from y 620
const REFL := preload("res://ui/home/refl.png")        # 1x, from y 420
const MIST := [preload("res://ui/home/mist0.png"), preload("res://ui/home/mist1.png"), preload("res://ui/home/mist2.png")]

const GW := 1280.0
const GH := 720.0
const HORIZON := 478.0
const SHORE_Y := 666.0
const TIDE := 7.0
const TIDE_PERIOD := 7.5
const MIST_AT := [[345.0, 9.0], [392.0, -6.0], [428.0, 13.0]]   # each bank's image top (y) and drift (px/s)
const FLOCK := [985.0, 190.0, 150.0, 62.0]   # the birds loop round this patch of sky [cx, cy, rx, ry]
const LOOP := 26.0
## the shore's ragged top edge (x from -20 every 20 px), as painted
const SHORE_TOP := [667.6, 667.4, 667.0, 666.3, 665.4, 663.3, 660.9, 659.4, 658.9, 659.1, 659.1, 658.7, 658.9, 659.4, 659.8, 660.1,
	660.6, 661.5, 663.0, 665.2, 667.4, 669.2, 670.8, 672.3, 673.5, 674.4, 675.2, 675.6, 675.8, 675.4, 674.8, 674.5, 674.9, 675.7, 676.6,
	677.0, 677.0, 676.9, 676.9, 676.5, 675.0, 673.6, 673.1, 673.8, 674.8, 675.4, 675.5, 676.4, 677.2, 677.0, 675.2, 672.8, 671.5, 672.0,
	673.0, 673.8, 673.5, 672.6, 671.5, 670.5, 670.2, 670.4, 670.5, 670.0, 669.0, 668.0, 667.6]
const ROW0 := 430.0
const ROW := 52.0
const BASE := 270.0          # the title's baseline
# the intro (s)
const PAINT_AT := 0.3        # the brush starts
const SPEED := 2600.0        # px/s along a stroke...
const STROKE_MIN := 0.025    # ...plus this for each stroke (landing the brush)
const LIFT := 0.018          # s between strokes
const UNDER := 0.3          # the underline's sweep
const MENU_IN := 0.35

var host: Object
var items := [["Practice Tool", "practice"], ["Quit", "quit"]]
var sel := 0
var t := 0.0
var _sel_t := 0.0
var _title := Title.new()
var _times := []             # when each title mark starts and ends [t0, t1]
var _paint_end := 0.0
var _ripples := []
var _birds := []
var _reeds := []
var _title_node: Node2D
var _title_k := -1.0         # the title as last drawn (redrawn only while it changes)
var _fade := 0.0             # 1 = hidden behind the game (leaving), animated by show_home / leave
var _leaving := false
var _fade_in := 1.0          # coming back from the game: the screen fades up over it
var _last_mouse := Vector2(-999, -999)
var _skipped := false


func _ready() -> void:
	_title.build(GW / 2.0, BASE)
	var at := PAINT_AT
	for m in _title.marks:
		var d: float = 0.16 if m.kind == "spat" else STROKE_MIN + float(m.len) / SPEED
		_times.append([at, at + d])
		at += d + (0.0 if m.kind == "spat" else LIFT)
	_paint_end = at
	_build_scene()
	_title_node = Node2D.new()
	add_child(_title_node)
	_title_node.draw.connect(_draw_title)


## the scene's moving parts, seeded as in the prototype
func _build_scene() -> void:
	var rr := Title.Rng.new(500)
	for i in 46:   # ripples: short pale and dark brush dashes that drift and breathe
		var y := HORIZON + 10.0 + pow(rr.next(), 1.3) * (SHORE_Y - HORIZON - 20.0)
		var depth := (y - HORIZON) / (SHORE_Y - HORIZON)
		var length := 14.0 + rr.next() * 50.0 * (0.5 + depth)
		var w := 0.9 + rr.next() * 1.6 * depth + 0.4
		var path := Title.brush_path([Vector2(-length / 2.0, 0), Vector2(0, -0.6), Vector2(length / 2.0, 0)], w, 0.3, 0.3, 0.0, 510 + i)
		var x := rr.next() * GW
		var light := rr.next() < 0.55
		var ph := rr.next() * TAU
		var sp := 0.35 + rr.next() * 0.5
		var v := 3.0 + rr.next() * 6.0
		_ripples.append({ "x": x, "y": y, "path": path, "light": light, "ph": ph, "sp": sp, "v": v })
	var br := Title.Rng.new(600)
	for i in 6:   # the flock: each bird's place on the loop and its own wing beat
		var ph := i / 6.0 * TAU + br.next() * 0.4
		var off := Vector2((br.next() - 0.5) * 30.0, (br.next() - 0.5) * 22.0)
		_birds.append({ "ph": ph, "off": off, "s": 7.0 + br.next() * 4.0, "flap": 6.0 + br.next() * 3.0, "fp": br.next() * TAU })
	var qr := Title.Rng.new(700)
	for c in [[60.0, 9], [150.0, 5], [1170.0, 7], [1240.0, 10]]:   # reeds in the near corners, each swaying on its own
		var cx: float = c[0]
		for i in int(c[1]):
			var h := 60.0 + qr.next() * 110.0 * (1.2 if (cx < 100.0 or cx > 1200.0) else 0.8)
			var x := cx + (qr.next() - 0.5) * 70.0
			var lean := (qr.next() - 0.5) * 0.5 + (0.12 if cx < 640.0 else -0.12)
			var w := 2.0 + qr.next() * 2.6
			var ph := qr.next() * TAU
			var sp := 0.6 + qr.next() * 0.5
			var head := qr.next() < 0.35
			_reeds.append({ "x": x, "y": GH + 6.0, "h": h, "lean": lean, "w": w, "ph": ph, "sp": sp, "head": head, "seed": 710 + _reeds.size() })


## open the home screen; intro = paint the title on (the first time), else it's already there
func show_home(intro: bool) -> void:
	visible = true
	_leaving = false
	_fade = 0.0
	modulate.a = 1.0
	sel = 0
	_sel_t = 0.0
	_skipped = not intro
	t = 0.0 if intro else _paint_end + UNDER + MENU_IN
	_fade_in = 1.0 if intro else 0.0
	modulate.a = _fade_in
	_title_k = -1.0


## fade away into the game
func leave() -> void:
	_leaving = true


func is_active() -> bool:
	return visible and not _leaving


## one drawn frame of menu input: ui = the presses since the last frame (controls.gd take_ui())
func step(ui: Dictionary, delta: float) -> void:
	t += delta
	_sel_t += delta
	if _fade_in < 1.0:
		_fade_in = minf(1.0, _fade_in + delta / 0.3)
		modulate.a = 1.0 - pow(1.0 - _fade_in, 2.0)
	if _leaving:
		_fade = minf(1.0, _fade + delta / 0.35)
		modulate.a = 1.0 - _fade * _fade
		if _fade >= 1.0:
			visible = false
		return
	var intro := t < _paint_end + UNDER
	if intro:
		if not ui.is_empty() and not ui.has("fullscreen"):   # any press: skip to the painted title and the menu
			t = _paint_end + UNDER + MENU_IN
			_skipped = true
		return
	var n := items.size()
	if ui.has("up"):
		_pick((sel + n - 1) % n)
	if ui.has("down"):
		_pick((sel + 1) % n)
	if ui.has("ok") or ui.has("attack"):
		host.act(items[sel][1])


func _pick(i: int) -> void:
	if i != sel:
		sel = i
		_sel_t = 0.0


func _menu_alpha() -> float:
	return clampf((t - _paint_end - UNDER * 0.5) / MENU_IN, 0.0, 1.0)


func _row_at(p: Vector2) -> int:
	if p.x < GW / 2.0 - 200.0 or p.x > GW / 2.0 + 200.0:
		return -1
	var i := roundi((p.y - ROW0) / ROW)
	return i if i >= 0 and i < items.size() and absf(p.y - (ROW0 + i * ROW)) < ROW * 0.5 else -1


func _input(e: InputEvent) -> void:
	if not is_active():
		return
	if e is InputEventMouseMotion:
		var p := get_local_mouse_position()
		if p.distance_to(_last_mouse) > 3.0 and _menu_alpha() > 0.5:
			_last_mouse = p
			var i := _row_at(p)
			if i >= 0:
				_pick(i)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		if _menu_alpha() < 1.0:
			t = maxf(t, _paint_end + UNDER + MENU_IN)
			return
		var i := _row_at(get_local_mouse_position())
		if i >= 0:
			_pick(i)
			host.act(items[i][1])


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()
		var k := _title_progress()
		if k != _title_k:
			_title_k = k
			_title_node.queue_redraw()


## how much of the title is painted, as a fractional mark count
func _title_progress() -> float:
	var n := _times.size()
	for i in n:
		if t < _times[i][1]:
			return i + clampf((t - _times[i][0]) / (_times[i][1] - _times[i][0]), 0.0, 1.0)
	return float(n)


func _draw() -> void:
	draw_texture_rect(SKY, Rect2(0, 0, GW, GH), false)
	# the water's level on the shore this moment: a slow swell in and out
	var tide := sin(t * TAU / TIDE_PERIOD) * TIDE + sin(t * TAU / (TIDE_PERIOD * 0.43) + 1.0) * TIDE * 0.25
	# the reflection, in thin slices nudged side to side so it shimmers, more toward us
	var y := HORIZON
	while y < SHORE_Y + 20.0:
		var d := (y - HORIZON) / (SHORE_Y - HORIZON)
		var dx := sin(t * 1.1 + y * 0.21) * (0.6 + 2.4 * d) + sin(t * 0.7 + y * 0.05) * 1.2
		draw_texture_rect_region(REFL, Rect2(dx, y, GW, 4), Rect2(0, y - 420.0, GW, 4))
		y += 4.0
	for p in _ripples:   # ripples drift along and fade in and out
		var a := maxf(0.0, sin(t * p.sp + p.ph))
		if a < 0.02:
			continue
		var x: float = fposmod(p.x + t * p.v, GW + 120.0) - 60.0
		draw_set_transform(Vector2(x, p.y))
		var col := Color8(240, 240, 236, int(255 * 0.55 * a)) if p.light else Color8(96, 110, 126, int(255 * 0.32 * a))
		Ink.fill_stroke(self, p.path, col, 0.6)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	for i in 3:   # mist banks sliding between the ridges, each at its own pace
		var off := fposmod(t * MIST_AT[i][1], GW)
		var tex: Texture2D = MIST[i]
		var col := Color(1, 1, 1, 0.75 + 0.2 * sin(t * 0.13 + i))
		for rep in [-1.0, 0.0]:
			draw_texture_rect(tex, Rect2(off + rep * GW, MIST_AT[i][0], GW, tex.get_height()), false, col)
	# the near shore, lifted and lowered by the water
	draw_texture_rect(SHORE, Rect2(0, 620.0 + tide, GW, SHORE.get_height() * 0.5), false)
	var edge := []
	for j in SHORE_TOP.size():
		var x := -20.0 + 20.0 * j
		edge.append(Vector2(x, SHORE_TOP[j] + 2.0 + tide + sin(x * 0.02 + t * 0.9) * 1.4))
	Ink.fill_stroke(self, Title.brush_path(edge, 2.2, 0.02, 0.02, 0.8, 520), Color8(244, 243, 238, 178), 0.6)   # foam where the water laps
	var edge2 := []
	for p in edge:
		edge2.append(Vector2(p.x, p.y - 5.0 - 2.0 * sin(t * 0.6 + p.x * 0.05)))
	Ink.fill_stroke(self, Title.brush_path(edge2, 1.2, 0.05, 0.05, 0.6, 521), Color8(244, 243, 238, 89), 0.6)
	var reed_col := Color8(52, 54, 50, 209)
	for q in _reeds:   # each blade bends a little in a slow breeze, more toward its tip; some carry a seed head
		var sw := sin(t * q.sp + q.ph) * 0.07 + sin(t * 0.37 + q.x * 0.01) * 0.05
		var pts := []
		for j in 5:
			var u := j / 4.0
			var b: float = (q.lean + sw * u) * u * u
			pts.append(Vector2(q.x + sin(b) * q.h * u, q.y - cos(b) * q.h * u))
		Ink.fill_stroke(self, Title.brush_path(pts, q.w, 0.02, 0.85, 0.0, q.seed), reed_col, 0.6)
		if q.head:
			Ink.fill_stroke(self, Title.brush_path([pts[3], (pts[3] + pts[4]) * 0.5, pts[4]], q.w * 2.4, 0.3, 0.4, 0.0, q.seed + 50), reed_col, 0.6)
	var bird_col := Color8(42, 44, 50, 158)
	for b in _birds:   # a slow figure-of-eight round the sky by the sun, each bird on its own beat
		var a: float = t * TAU / LOOP + b.ph
		var x: float = FLOCK[0] + sin(a) * FLOCK[2] + b.off.x + sin(t * 0.5 + b.ph * 3.0) * 8.0
		var yb: float = FLOCK[1] + sin(2.0 * a) * FLOCK[3] * 0.6 + b.off.y + cos(t * 0.7 + b.ph) * 5.0
		var dir := 1.0 if cos(a) >= 0.0 else -1.0
		var wb := sin(t * b.flap + b.fp)
		var s: float = b.s
		var tip := -s * (0.15 + 0.55 * wb)
		var mid_y := yb - s * 0.32 - wb * s * 0.15
		Ink.fill_stroke(self, Title.brush_path([Vector2(x - s * dir, yb + tip), Vector2(x - s * 0.45 * dir, mid_y), Vector2(x, yb)], 1.7, 0.05, 0.15, 0.0, 530), bird_col, 0.5)
		Ink.fill_stroke(self, Title.brush_path([Vector2(x, yb), Vector2(x + s * 0.45 * dir, mid_y), Vector2(x + s * 0.9 * dir, yb + tip * 0.9)], 1.5, 0.15, 0.6, 0.0, 531), bird_col, 0.5)
	_draw_menu()


## the title and its underline: a loaded brush stroke that runs dry into bristle hairlines, swept in after the word
func _draw_title() -> void:
	_title.draw(_title_node, _title_progress(), Ink.INK)
	var g := clampf((t - _paint_end) / UNDER, 0.0, 1.0)
	if g <= 0.0:
		return
	g = 1.0 - pow(1.0 - g, 2.0)
	var l := _title.x0
	var tw := _title.w
	var pts := [Vector2(l - 10, 300), Vector2(l + tw * 0.35, 303), Vector2(l + tw * 0.75, 299), Vector2(l + tw + 14, 301)]
	var full := Title.brush_path(pts, 13.0, 0.03, 0.45, 0.8, 901)
	var half := full.size() / 2
	var shown := maxi(2, int(half * g))
	var part := full.slice(0, shown)
	part.append_array(full.slice(full.size() - shown))
	Ink.fill_stroke(_title_node, part, Ink.INK)
	var r := Title.Rng.new(905)
	for h in 6:   # the dry tail splitting into bristles
		var yy := 296.0 + h * 1.9
		var hx0 := l + tw * (0.62 + r.next() * 0.1)
		var e1 := Vector2(l + tw + 30.0 + r.next() * 30.0, yy + (r.next() - 0.5) * 3.0)
		var e2 := Vector2(l + tw + 50.0 + r.next() * 50.0, yy + (r.next() - 0.3) * 5.0)
		if g > 0.8:
			Ink.fill_stroke(_title_node, Title.brush_path([Vector2(hx0, yy), e1, e2], 1.3, 0.05, 0.6, 0.1, 910 + h), Color(Ink.INK, (g - 0.8) / 0.2), 0.5)


func _draw_menu() -> void:
	var a := _menu_alpha()
	if a <= 0.0:
		return
	for i in items.size():
		var yy := ROW0 + i * ROW
		var on := i == sel
		var col := Color(Ink.INK, a) if on else Color(Ink.INK, 0.6 * a)
		var w := MI.text(self, Type.italic(700 if on else 600), items[i][0], Vector2(GW / 2.0, yy + 10.0), 32, col, 0)
		if on:
			var g := minf(1.0, _sel_t / 0.14)
			var l := GW / 2.0 - w / 2.0
			Ink.fill_stroke(self, Ink.brush_path(PackedVector2Array([Vector2(l - 4, yy + 20), Vector2(l + w * 0.5 * g, yy + 21), Vector2(l + (w + 8) * g, yy + 19)]), 4, 0.05, 0.55, 0.3, 920 + i), Color(Ink.INK, a))
			MI.tick(self, l - 32.0, yy, 930 + i, Color(Ink.INK, a))
	MI.text(self, Type.italic(500), "Enter, Space or A to start", Vector2(GW / 2.0, 640.0), 17, Color(Ink.INK, 0.5 * a), 0)
