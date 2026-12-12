extends Node2D
## The home screen (the game opens here): misty mountains across a lake under a red-ochre sun with a flock of birds looping
## round it, reeds in the near corners, the beach along the bottom, and the "Brawlwinism" logo. Every layer but the birds is Ray's painting
## (Gemini sheets in docs/home-art/, cut into ui/home/art/ by tests/home_cut.py); the motion is live: the reflection shimmering
## in slices, glints drifting on the lake, mist banks sliding between the ridges, waves running up the still sand and sliding
## back (a foam rim, lace left behind, the wet band drying), reeds swaying, the birds (brushed live, two bending strokes each) beating their wings.
## On opening, the logo is brushed on left to right with a ragged, slanted edge, lands with a small punch, and the menu
## fades up (any press skips ahead). UI only: what a row does is up to the host (main.gd).

const Ink = preload("res://art/ink.gd")
const Type = preload("res://ui/type.gd")
const MI = preload("res://ui/menu_ink.gd")
const Title = preload("res://ui/home/title.gd")
const Data = preload("res://ui/home/art_data.gd")
const SKY := preload("res://ui/home/art/sky.png")        # the whole screen
const REFL := preload("res://ui/home/art/refl.png")      # from the horizon down
const LOGO := preload("res://ui/home/title.png")         # Ray's painted logo (its own speed slash under it)
const MIST := [preload("res://ui/home/art/mist0.png"), preload("res://ui/home/art/mist1.png"), preload("res://ui/home/art/mist2.png")]
const GLINTS := preload("res://ui/home/art/glints.png")  # boxes in art_data.gd
const SAND := preload("res://ui/home/art/sand.png")
const WET := preload("res://ui/home/art/wet.png")
const SHEET := preload("res://ui/home/art/sheet.png")    # the thin water over the sand (light)
const FOAM := preload("res://ui/home/art/foam.png")      # the wave's rim (light)
const LACE := preload("res://ui/home/art/lace.png")      # the foam left as it slides back (light)
const REEDS := [preload("res://ui/home/art/reed00.png"), preload("res://ui/home/art/reed01.png"), preload("res://ui/home/art/reed02.png"),
	preload("res://ui/home/art/reed03.png"), preload("res://ui/home/art/reed04.png"), preload("res://ui/home/art/reed05.png"),
	preload("res://ui/home/art/reed06.png"), preload("res://ui/home/art/reed07.png"), preload("res://ui/home/art/reed08.png"),
	preload("res://ui/home/art/reed09.png"), preload("res://ui/home/art/reed10.png"), preload("res://ui/home/art/reed11.png")]
const CATTAILS := [2, 5, 8, 11]   # the reeds with a seed head
const UNDERLINES := [preload("res://ui/home/art/under0.png"), preload("res://ui/home/art/under1.png"), preload("res://ui/home/art/under2.png")]
const TICKS := [preload("res://ui/home/art/tick0.png"), preload("res://ui/home/art/tick1.png"), preload("res://ui/home/art/tick2.png")]

const GW := 1280.0
const GH := 720.0
const HORIZON := 477.0
const SAND_Y := 636.0         # the sand image's top (its painted edge sits a little below)
const LAKE := Color8(182, 200, 212)   # the thin water over the sand
const WAVE := 7.0             # s from one wave to the next
const REACH := 24.0           # px a wave runs up the sand (each wave 70-100% of it)
const SEGS := 40              # the water's edge, in pieces across the screen
const REED_SLICES := 8        # each reed bends in this many pieces
const MIST_AT := [[335.0, 9.0], [384.0, -6.0], [426.0, 13.0]]   # each bank's top (y) and drift (px/s)
const FLOCK := [985.0, 190.0, 150.0, 62.0]   # the birds loop round this patch of sky [cx, cy, rx, ry]
const LOOP := 26.0
const ROW0 := 430.0
const ROW := 52.0
const LOGO_C := Vector2(640.0, 180.0)   # the logo's centre
const LOGO_W := 760.0        # its width on screen
# the intro (s)
const PAINT_AT := 0.3        # the brush starts
const WIPE := 0.5            # the brush crossing the logo
const UNDER := 0.16          # the punch as it lands (1.06 -> 1)
const PUNCH := 0.06
const BANDS := 28            # the wipe's edge: rows, each a little ahead or behind (ragged), leaning with the lettering
const LEAN := 0.35
const MENU_IN := 0.35

var host: Object
var items := [["Practice Tool", "practice"], ["Quit", "quit"]]
var sel := 0
var t := 0.0
var _sel_t := 0.0
var _paint_end := PAINT_AT + WIPE
var _rag := []               # each band's lead or lag on the wipe's edge
var _ripples := []
var _birds := []
var _reeds := []
var _sand_h := GW * SAND.get_height() / SAND.get_width()
var _title_node: Node2D
var _title_k := -1.0         # the title as last drawn (redrawn only while it changes)
var _fade := 0.0             # 1 = hidden behind the game (leaving), animated by show_home / leave
var _leaving := false
var _fade_in := 1.0          # coming back from the game: the screen fades up over it
var _last_mouse := Vector2(-999, -999)
var _skipped := false


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED   # the water strips wrap
	var rg := Title.Rng.new(940)
	for i in BANDS:
		_rag.append((rg.next() - 0.5) * 0.08)
	_build_scene()
	_title_node = Node2D.new()
	add_child(_title_node)
	_title_node.draw.connect(_draw_title)


## the scene's moving parts, seeded as in the prototype
func _build_scene() -> void:
	var rr := Title.Rng.new(500)
	var lake_end := SAND_Y + 8.0
	for i in 46:   # ripples: painted pale glints and dark brush dashes that drift and breathe
		var y := HORIZON + 10.0 + pow(rr.next(), 1.3) * (lake_end - HORIZON - 20.0)
		var depth := (y - HORIZON) / (lake_end - HORIZON)
		var length := 14.0 + rr.next() * 50.0 * (0.5 + depth)
		var w := 0.9 + rr.next() * 1.6 * depth + 0.4
		var path := Title.brush_path([Vector2(-length / 2.0, 0), Vector2(0, -0.6), Vector2(length / 2.0, 0)], w, 0.3, 0.3, 0.0, 510 + i)
		var x := rr.next() * GW
		var light := rr.next() < 0.55
		var ph := rr.next() * TAU
		var sp := 0.35 + rr.next() * 0.5
		var v := 3.0 + rr.next() * 6.0
		_ripples.append({ "x": x, "y": y, "path": path, "light": light, "ph": ph, "sp": sp, "v": v,
			"gi": i % Data.GLINTS.size(), "sc": 0.3 + 0.4 * depth })
	var br := Title.Rng.new(600)
	for i in 6:   # the flock: each bird's place on the loop and its own wing beat
		var ph := i / 6.0 * TAU + br.next() * 0.4
		var off := Vector2((br.next() - 0.5) * 30.0, (br.next() - 0.5) * 22.0)
		_birds.append({ "ph": ph, "off": off, "s": 7.0 + br.next() * 4.0, "flap": 6.0 + br.next() * 3.0, "fp": br.next() * TAU })
	var qr := Title.Rng.new(700)
	var plain := []
	for k in REEDS.size():
		if not k in CATTAILS:
			plain.append(k)
	for c in [[60.0, 9], [150.0, 5], [1170.0, 7], [1240.0, 10]]:   # reeds in the near corners, each swaying on its own
		var cx: float = c[0]
		for i in int(c[1]):
			var h := 60.0 + qr.next() * 110.0 * (1.2 if (cx < 100.0 or cx > 1200.0) else 0.8)
			var x := cx + (qr.next() - 0.5) * 70.0
			var lean := ((qr.next() - 0.5) * 0.5 + (0.12 if cx < 640.0 else -0.12)) * 0.5
			qr.next()
			var ph := qr.next() * TAU
			var sp := 0.6 + qr.next() * 0.5
			var head := qr.next() < 0.35
			var n := _reeds.size()
			var tex: Texture2D = REEDS[CATTAILS[n % CATTAILS.size()]] if head else REEDS[plain[n % plain.size()]]
			_reeds.append({ "x": x, "y": GH + 6.0, "h": h * 1.1, "lean": lean, "ph": ph, "sp": sp, "tex": tex, "flip": n % 3 == 1 })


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


## how far the brush has crossed the logo (0..1), then the punch as it lands (1..2)
func _title_progress() -> float:
	if t < _paint_end:
		return clampf((t - PAINT_AT) / WIPE, 0.0, 1.0)
	return 1.0 + clampf((t - _paint_end) / UNDER, 0.0, 1.0)


func _draw() -> void:
	draw_texture_rect(SKY, Rect2(0, 0, GW, GH), false)
	# the reflection, in thin slices nudged side to side so it shimmers, more toward us
	var k := REFL.get_height() / (GH - HORIZON)
	var y := HORIZON
	while y < GH:
		var d := (y - HORIZON) / (GH - HORIZON)
		var dx := sin(t * 1.1 + y * 0.21) * (0.6 + 2.4 * d) + sin(t * 0.7 + y * 0.05) * 1.2
		draw_texture_rect_region(REFL, Rect2(dx, y, GW, 4), Rect2(0, (y - HORIZON) * k, REFL.get_width(), 4.0 * k))
		y += 4.0
	for p in _ripples:   # glints and ripples drift along and fade in and out
		var a := maxf(0.0, sin(t * p.sp + p.ph))
		if a < 0.02:
			continue
		var x: float = fposmod(p.x + t * p.v, GW + 120.0) - 60.0
		if p.light:
			var g: Rect2 = Data.GLINTS[p.gi]
			var sz: Vector2 = g.size * p.sc
			draw_texture_rect_region(GLINTS, Rect2(Vector2(x, p.y) - sz / 2.0, sz), g, Color(1, 1, 1, 0.75 * a))
		else:
			draw_set_transform(Vector2(x, p.y))
			Ink.fill_stroke(self, p.path, Color8(96, 110, 126, int(255 * 0.25 * a)), 0.6)
			draw_set_transform_matrix(Transform2D.IDENTITY)
	for i in 3:   # mist banks sliding between the ridges, each at its own pace
		var off := fposmod(t * MIST_AT[i][1], GW)
		var tex: Texture2D = MIST[i]
		var h := tex.get_height() * GW / tex.get_width()
		var col := Color(1, 1, 1, 0.75 + 0.2 * sin(t * 0.13 + i))
		for rep in [-1.0, 0.0]:
			draw_texture_rect(tex, Rect2(off + rep * GW, MIST_AT[i][0], GW, h), false, col)
	_draw_shore()
	for q in _reeds:   # each blade bends a little in a slow breeze, more toward its tip
		var sw := sin(t * q.sp + q.ph) * 0.07 + sin(t * 0.37 + q.x * 0.01) * 0.05
		var tex: Texture2D = q.tex
		var h: float = q.h
		var w := h * tex.get_width() / tex.get_height() * (-1.0 if q.flip else 1.0)
		var col := PackedColorArray([Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.85)])
		for j in REED_SLICES:
			var u0 := float(j) / REED_SLICES
			var u1 := float(j + 1) / REED_SLICES
			var o0: float = sin((q.lean + sw * u0) * u0 * u0) * h * u0
			var o1: float = sin((q.lean + sw * u1) * u1 * u1) * h * u1
			var y0: float = q.y - h * u0
			var y1: float = q.y - h * u1
			draw_primitive(PackedVector2Array([Vector2(q.x - w / 2.0 + o0, y0), Vector2(q.x + w / 2.0 + o0, y0), Vector2(q.x + w / 2.0 + o1, y1), Vector2(q.x - w / 2.0 + o1, y1)]),
				col, PackedVector2Array([Vector2(0, 1.0 - u0), Vector2(1, 1.0 - u0), Vector2(1, 1.0 - u1), Vector2(0, 1.0 - u1)]), tex)
	var bird_col := Color8(42, 44, 50, 158)
	for b in _birds:   # a slow figure-of-eight round the sky by the sun, each bird two bending brush strokes on its own beat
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


## the sand's painted top edge at x
func _sand_top(x: float) -> float:
	var f := clampf(x / GW, 0.0, 1.0) * 64.0
	var i := mini(int(f), 63)
	return SAND_Y + lerpf(Data.SAND_TOP[i], Data.SAND_TOP[i + 1], f - i) * _sand_h


## the beach: the sand stays still; every WAVE s the water runs up it (its foam rim leading), holds, and slides back, leaving
## lace that dissolves and a dark wet band that dries until the next one
func _draw_shore() -> void:
	draw_texture_rect(SAND, Rect2(0, SAND_Y, GW, _sand_h), false)
	var c := t / WAVE
	var n := floori(c)
	var p := c - n
	var amp := 0.7 + 0.3 * fposmod(sin(n * 12.9898) * 43758.5453, 1.0)   # this wave's strength
	var r := 0.0                                                          # how far up it is now (0..1)
	if p < 0.28:
		r = 1.0 - pow(1.0 - p / 0.28, 2.0)
	elif p < 0.4:
		r = 1.0
	elif p < 0.85:
		var q := (p - 0.4) / 0.45
		r = 1.0 - q * q * (3.0 - 2.0 * q)
	var xs := PackedFloat32Array()
	var top := PackedFloat32Array()
	var edge := PackedFloat32Array()   # the water's edge now
	var most := PackedFloat32Array()   # as far as this wave gets
	for i in SEGS + 1:
		var x := -10.0 + (GW + 20.0) * i / SEGS
		var tp := _sand_top(x) - 1.0
		var run := amp * (REACH + sin(x * 0.011 + n * 2.3) * 6.0 + sin(x * 0.037 + n * 1.1) * 3.0)
		xs.append(x)
		top.append(tp)
		most.append(tp + run)
		edge.append(tp + r * run + sin(x * 0.05 + t * 1.3) * 1.5 * r)
	var back := clampf((p - 0.4) / 0.6, 0.0, 1.0)   # 0 until it turns back, then 1 by the next wave
	var wet_a := 0.85 * pow(1.0 - back, 0.8)
	if wet_a > 0.01:
		_band(WET, xs, _off(top, -2.0), _off(most, 10.0), 0.0, Color(1, 1, 1, wet_a))
	if r > 0.01:
		var body := PackedColorArray([Color(LAKE, 0.45), Color(LAKE, 0.45), Color(LAKE, 0.5), Color(LAKE, 0.5)])
		for i in SEGS:
			if edge[i] > top[i] + 0.5 or edge[i + 1] > top[i + 1] + 0.5:
				draw_primitive(PackedVector2Array([Vector2(xs[i], top[i] - 3.0), Vector2(xs[i + 1], top[i + 1] - 3.0), Vector2(xs[i + 1], edge[i + 1]), Vector2(xs[i], edge[i])]), body, PackedVector2Array())
		_band(SHEET, xs, _off(top, -3.0), edge, t * 0.01, Color(1, 1, 1, 0.7))
	if back > 0.0:
		_band(LACE, xs, _off(edge, -4.0), _off(most, 4.0), n * 0.37, Color(1, 1, 1, pow(1.0 - back, 1.1)))
	var fa := 0.55 + 0.45 * (r if p < 0.4 else r * 0.6)
	_band(FOAM, xs, _off(edge, -12.0), _off(edge, 6.0), t * 0.004 + n * 0.21, Color(1, 1, 1, fa))
	_band(FOAM, xs, _off(edge, -10.0), _off(edge, 4.0), 0.5 - t * 0.003, Color(1, 1, 1, fa * 0.5))   # a second, offset pass so the rim reads


func _off(a: PackedFloat32Array, d: float) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	for v in a:
		o.append(v + d)
	return o


## a strip texture laid along a band between two edges (one screen width per repeat, sliding by u0)
func _band(tex: Texture2D, xs: PackedFloat32Array, top: PackedFloat32Array, bot: PackedFloat32Array, u0: float, col: Color) -> void:
	var cols := PackedColorArray([col, col, col, col])
	for i in xs.size() - 1:
		if bot[i] - top[i] < 0.5 and bot[i + 1] - top[i + 1] < 0.5:
			continue
		var a := u0 + xs[i] / GW
		var b := u0 + xs[i + 1] / GW
		draw_primitive(PackedVector2Array([Vector2(xs[i], top[i]), Vector2(xs[i + 1], top[i + 1]), Vector2(xs[i + 1], bot[i + 1]), Vector2(xs[i], bot[i])]),
			cols, PackedVector2Array([Vector2(a, 0), Vector2(b, 0), Vector2(b, 1), Vector2(a, 1)]), tex)


## the logo, brushed on in bands: each band shows up to the wipe's edge, which leans with the lettering and is ragged
func _draw_title() -> void:
	var k := _title_progress()
	if k <= 0.0:
		return
	var sz := Vector2(LOGO_W, LOGO_W * LOGO.get_height() / LOGO.get_width())
	if k >= 1.0:
		var g := k - 1.0
		var sc := 1.0 + PUNCH * (1.0 - g) * (1.0 - g)
		_title_node.draw_texture_rect(LOGO, Rect2(LOGO_C - sz * sc / 2.0, sz * sc), false)
		return
	var tw := LOGO.get_width()
	var th := LOGO.get_height()
	var e := 1.0 - pow(1.0 - k, 2.0)
	for i in BANDS:
		var v0 := float(i) / BANDS
		var v1 := float(i + 1) / BANDS
		var u := clampf(e * (1.0 + LEAN + 0.1) - LEAN * (1.0 - (v0 + v1) * 0.5) + _rag[i], 0.0, 1.0)
		if u <= 0.0:
			continue
		var dst := Rect2(LOGO_C.x - sz.x / 2.0, LOGO_C.y - sz.y / 2.0 + v0 * sz.y, sz.x * u, sz.y / BANDS + 0.5)
		_title_node.draw_texture_rect_region(LOGO, dst, Rect2(0, v0 * th, tw * u, th / float(BANDS) + 0.5))


func _draw_menu() -> void:
	var a := _menu_alpha()
	if a <= 0.0:
		return
	for i in items.size():
		var yy := ROW0 + i * ROW
		var on := i == sel
		var col := Color(Ink.INK, a) if on else Color(Ink.INK, 0.6 * a)
		var w := MI.text(self, Type.italic(700 if on else 600), items[i][0], Vector2(GW / 2.0, yy + 10.0), 32, col, 0)
		if on:   # Ray's painted underline swept in under it, and the painted pointer
			var g := minf(1.0, _sel_t / 0.14)
			var l := GW / 2.0 - w / 2.0
			var ut: Texture2D = UNDERLINES[i % 3]
			var uw := w + 16.0
			var uh := minf(ut.get_height() * uw / ut.get_width(), 13.0)
			draw_texture_rect_region(ut, Rect2(l - 8.0, yy + 15.0, uw * g, uh), Rect2(0, 0, ut.get_width() * g, ut.get_height()), Color(1, 1, 1, a))
			var tt: Texture2D = TICKS[i % 3]
			draw_texture_rect(tt, Rect2(l - 36.0, yy - 10.0, 17.0, 20.0), false, Color(1, 1, 1, a))
	MI.text(self, Type.italic(500), "Enter, Space or A to start", Vector2(GW / 2.0, 616.0), 17, Color(Ink.INK, 0.5 * a), 0)
