extends Node2D
## Stage debris (a shared mechanic, Ray 2026-12-09): anything that hits the stage hard sends a "debris" sim event
## (stages/stage.gd Stage.debris: where, the way out of the surface, how hard, what hit it) and this draws what it knocks off,
## in the colours of the surface it hit (the map's `paint`: a floor's top, a wall's side), so a stage painted differently
## throws its own colour of debris. Ink on paper: chips of the surface with an ink edge that tumble, land and lie a moment,
## a few specks of ink, and a dust puff of the surface's colour that spreads and thins. More and bigger the harder the hit.
## Drawing only: its randomness is the view's own and it never feeds back into the sim. fx_view.gd owns it and passes it the
## frame's events.

const Stage = preload("res://stages/stage.gd")
const Ink = preload("res://art/ink.gd")

const MIN_V := 140.0        # px/s: softer contacts throw nothing
const FULL_V := 1400.0      # px/s: a hit this hard throws the most
const CHIPS := [3, 24]      # chips thrown, from a soft hit to a full one
const CHIP_R := [2.0, 7.5]  # chip size (px)
const SPECKS := [1, 7]      # ink specks
const PUFFS := [2, 6]       # dust blobs
const GRAVITY := 1700.0
const LIE := [0.7, 1.6]     # s a landed chip lies there before it's gone (fading over the last third)
const MAX_CHIPS := 220

var sim: Dictionary
var map: Dictionary

var _rng := RandomNumberGenerator.new()
var _chips := []   # { p, v, r, a, av, pts (unit polygon), col, ink (an ink speck), t, rest (-1 flying, else s since landing), floor, life }
var _puffs := []   # { p, v, r0, r1, col, t, life, pts }


func _ready() -> void:
	_rng.seed = 11


## once per sim frame, after the step
func on_frame(events: Array) -> void:
	for e in events:
		if e.type == "debris":
			burst(Vector2(e.x, e.y), e.n, float(e.v))


## throw up debris at a point on the stage (n: out of the surface, v: how hard, px/s)
func burst(at: Vector2, n: Vector2, v: float) -> void:
	if v < MIN_V:
		return
	var k := clampf((v - MIN_V) / (FULL_V - MIN_V), 0.0, 1.0)
	var base := Stage.surface_color(map, n)
	var shade := base.darkened(0.28)   # (a fresh break shows darker than the weathered face)
	var floor_y := _floor(at - n * 2.0 + Vector2(0, -2))
	for i in int(round(lerpf(CHIPS[0], CHIPS[1], k))):
		var col := base.lerp(shade, _rng.randf()).lightened(_rng.randf_range(-0.06, 0.08))
		_chip(at, n, k, col, false, floor_y)
	for i in int(round(lerpf(SPECKS[0], SPECKS[1], k))):
		_chip(at, n, k, Ink.INK, true, floor_y)
	for i in int(round(lerpf(PUFFS[0], PUFFS[1], k))):
		var dir := n.rotated(_rng.randf_range(-1.1, 1.1))
		var pts := PackedVector2Array()
		var m := 9
		for j in m:   # a ragged blob, not a perfect circle
			pts.append(Vector2.from_angle(TAU * j / m).rotated(_rng.randf_range(-0.15, 0.15)) * _rng.randf_range(0.75, 1.0))
		_puffs.append({ "p": at + dir * _rng.randf_range(2.0, 8.0), "v": dir * _rng.randf_range(30.0, 90.0) * (0.5 + k),
			"r0": _rng.randf_range(4.0, 7.0), "r1": _rng.randf_range(16.0, 30.0) * (0.6 + 0.7 * k),
			"col": base.darkened(0.12), "t": 0.0, "life": _rng.randf_range(0.35, 0.6), "pts": pts })
	while _chips.size() > MAX_CHIPS:
		_chips.pop_front()


func _chip(at: Vector2, n: Vector2, k: float, col: Color, ink: bool, floor_y: float) -> void:
	var dir := n.rotated(_rng.randf_range(-1.0, 1.0))
	var sp := _rng.randf_range(160.0, 420.0) * (0.55 + 0.75 * k)
	var r := _rng.randf_range(CHIP_R[0], lerpf(CHIP_R[0] + 1.5, CHIP_R[1], k)) * (0.5 if ink else 1.0)
	var pts := PackedVector2Array()
	var m := _rng.randi_range(3, 5)
	for j in m:   # an angular shard
		pts.append(Vector2.from_angle(TAU * j / m + _rng.randf_range(-0.4, 0.4)) * _rng.randf_range(0.55, 1.0))
	_chips.append({ "p": at + dir * 2.0, "v": dir * sp + Vector2(0, -_rng.randf_range(40.0, 160.0)), "r": r,
		"a": _rng.randf() * TAU, "av": _rng.randf_range(-18.0, 18.0), "pts": pts, "col": col, "ink": ink, "t": 0.0,
		"rest": -1.0, "floor": floor_y, "life": _rng.randf_range(LIE[0], LIE[1]), "bounced": false })


## the floor under a point (or far below if none)
func _floor(p: Vector2) -> float:
	var fy := Stage.floor_below(map, p.x, p.y)
	return fy if not is_nan(fy) else p.y + 2000.0


func _process(delta: float) -> void:
	for c in _chips:
		c.t += delta
		if c.rest >= 0.0:
			c.rest += delta
			continue
		c.v.y += GRAVITY * delta
		c.v.x *= pow(0.5, delta)
		c.a += c.av * delta
		var np: Vector2 = c.p + c.v * delta
		if np.x != c.p.x and absf(np.x - c.p.x) > 0.01:
			c.floor = _floor(Vector2(np.x, minf(c.p.y, np.y) - 1.0))
		if np.y >= c.floor and c.v.y > 0.0:
			np.y = c.floor
			if not c.bounced and c.v.y > 260.0:   # one small hop, then it lies there
				c.bounced = true
				c.v = Vector2(c.v.x * 0.45, -c.v.y * 0.25)
				c.av *= 0.4
			else:
				c.rest = 0.0
		c.p = np
	_chips = _chips.filter(func(c): return c.t < 3.0 and (c.rest < 0.0 or c.rest < c.life))
	for p in _puffs:
		p.t += delta
		p.p += p.v * delta
		p.v *= pow(0.15, delta)
	_puffs = _puffs.filter(func(p): return p.t < p.life)
	queue_redraw()


func _draw() -> void:
	for p in _puffs:
		var u: float = p.t / p.life
		var r: float = lerpf(p.r0, p.r1, 1.0 - (1.0 - u) * (1.0 - u))
		var poly := PackedVector2Array()
		for q in p.pts:
			poly.append(p.p + q * r)
		Ink.fill(self, poly, Color(p.col, 0.7 * (1.0 - u)), 0.0)
	for c in _chips:
		var fade := 1.0
		if c.rest >= 0.0:
			fade = clampf((c.life - c.rest) / (c.life / 3.0), 0.0, 1.0)
		var poly := PackedVector2Array()
		for q in c.pts:
			poly.append(c.p + q.rotated(c.a) * c.r)
		if c.ink:
			Ink.fill(self, poly, Color(Ink.INK, 0.9 * fade), 0.6)
			continue
		Ink.fill(self, poly, Color(c.col, fade), 0.0)
		var ring := poly.duplicate()
		ring.append(poly[0])
		draw_polyline(ring, Color(Ink.INK, 0.9 * fade), 1.4 if c.r > 3.0 else 1.0, true)
