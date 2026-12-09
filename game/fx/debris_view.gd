extends Node2D
## Stage debris (a shared mechanic, Ray 2026-12-09): anything that hits the stage hard sends a "debris" sim event
## (stages/stage.gd Stage.debris: where, the way out of the surface, how hard, what hit it, how fast it skidded) and this
## draws what it knocks off, in the colours of the surface it hit (the map's `paint`: a floor's top, a wall's side), so a
## stage painted differently throws its own colour of debris. Ink on paper: chips of the surface with a bold ink edge that
## burst off the surface (out of it in a cone, and along it the way the body skidded), slow fast in the air and fade and
## shrink away within half a second, a few specks of ink, and a dust puff of the surface's colour that spreads along it and
## thins. More, bigger and faster the harder the hit. Nothing lands or lies on the floor.
## Drawing only: its randomness is the view's own and it never feeds back into the sim. fx_view.gd owns it and passes it the
## frame's events.

const Stage = preload("res://stages/stage.gd")
const Ink = preload("res://art/ink.gd")

const MIN_V := 140.0         # px/s: softer contacts throw nothing
const FULL_V := 1300.0       # px/s: a hit this hard throws the most
const CHIPS := [5, 22]       # chips thrown, from a soft hit to a full one
const CHIP_R := [3.0, 9.0]   # chip size (px)
const SPEED := [350.0, 950.0]   # px/s they burst out at (soft to full)
const CONE := 0.9            # rad either side of straight out of the surface
const SKID := 0.4            # share of the body's skid along the surface the chips carry
const SPECKS := [2, 8]       # ink specks
const PUFFS := [2, 5]        # dust blobs
const GRAVITY := 900.0
const AIR := 0.02            # share of their speed left after a second (they slow hard)
const LIFE := [0.25, 0.5]    # s
const MAX_CHIPS := 220

var sim: Dictionary
var map: Dictionary

var _rng := RandomNumberGenerator.new()
var _chips := []   # { p, v, r, a, av, pts (unit polygon), col, ink (an ink speck), t, life }
var _puffs := []   # { p, v, r0, r1, col, t, life, pts }


func _ready() -> void:
	_rng.seed = 11


## once per sim frame, after the step
func on_frame(events: Array) -> void:
	for e in events:
		if e.type == "debris":
			burst(Vector2(e.x, e.y), e.n, float(e.v), e.get("vt", Vector2.ZERO))


## throw debris off a point on the stage (n: out of the surface, v: how hard, px/s; vt: the skid along it)
func burst(at: Vector2, n: Vector2, v: float, vt := Vector2.ZERO) -> void:
	if v < MIN_V:
		return
	var k := clampf((v - MIN_V) / (FULL_V - MIN_V), 0.0, 1.0)
	var base := Stage.surface_color(map, n)
	var shade := base.darkened(0.45)   # (a fresh break shows darker than the weathered face)
	var skid := vt * SKID
	for i in int(round(lerpf(CHIPS[0], CHIPS[1], k))):
		var col := base.lerp(shade, _rng.randf_range(0.2, 1.0))
		_chip(at, n, k, col, false, skid)
	for i in int(round(lerpf(SPECKS[0], SPECKS[1], k))):
		_chip(at, n, k, Ink.INK, true, skid)
	var t := Vector2(-n.y, n.x)
	for i in int(round(lerpf(PUFFS[0], PUFFS[1], k))):
		var side := -1.0 if i % 2 == 0 else 1.0   # (dust rolls out along the surface both ways)
		var dir := (t * side + n * _rng.randf_range(0.2, 0.7)).normalized()
		var pts := PackedVector2Array()
		var m := 9
		for j in m:   # a ragged blob, not a perfect circle
			pts.append(Vector2.from_angle(TAU * j / m).rotated(_rng.randf_range(-0.15, 0.15)) * _rng.randf_range(0.75, 1.0))
		_puffs.append({ "p": at + n * 4.0, "v": dir * _rng.randf_range(80.0, 200.0) * (0.5 + k) + skid * 0.5,
			"r0": _rng.randf_range(5.0, 8.0), "r1": _rng.randf_range(16.0, 28.0) * (0.6 + 0.7 * k),
			"col": base.darkened(0.2), "t": 0.0, "life": _rng.randf_range(0.3, 0.45), "pts": pts })
	while _chips.size() > MAX_CHIPS:
		_chips.pop_front()


func _chip(at: Vector2, n: Vector2, k: float, col: Color, ink: bool, skid: Vector2) -> void:
	var dir := n.rotated(_rng.randf_range(-CONE, CONE))
	var sp := lerpf(SPEED[0], SPEED[1], k) * _rng.randf_range(0.55, 1.0) * (1.2 if ink else 1.0)
	var r := _rng.randf_range(CHIP_R[0], lerpf(CHIP_R[0] + 2.0, CHIP_R[1], k)) * (0.45 if ink else 1.0)
	var pts := PackedVector2Array()
	var m := _rng.randi_range(3, 5)
	for j in m:   # an angular shard
		pts.append(Vector2.from_angle(TAU * j / m + _rng.randf_range(-0.4, 0.4)) * _rng.randf_range(0.55, 1.0))
	_chips.append({ "p": at + n * 3.0, "v": dir * sp + skid * _rng.randf_range(0.6, 1.2), "r": r,
		"a": _rng.randf() * TAU, "av": _rng.randf_range(-22.0, 22.0), "pts": pts, "col": col, "ink": ink, "t": 0.0,
		"life": _rng.randf_range(LIFE[0], LIFE[1]) })


func _process(delta: float) -> void:
	var air := pow(AIR, delta)
	for c in _chips:
		c.t += delta
		c.v *= air
		c.v.y += GRAVITY * delta
		c.a += c.av * delta
		c.p += c.v * delta
	_chips = _chips.filter(func(c): return c.t < c.life)
	for p in _puffs:
		p.t += delta
		p.p += p.v * delta
		p.v *= pow(0.05, delta)
	_puffs = _puffs.filter(func(p): return p.t < p.life)
	queue_redraw()


func _draw() -> void:
	for p in _puffs:
		var u: float = p.t / p.life
		var r: float = lerpf(p.r0, p.r1, 1.0 - (1.0 - u) * (1.0 - u))
		var poly := PackedVector2Array()
		for q in p.pts:
			poly.append(p.p + q * r)
		Ink.fill(self, poly, Color(p.col, 0.75 * (1.0 - u)), 0.0)
	for c in _chips:
		var u: float = c.t / c.life
		var fade := 1.0 - u * u                   # holds, then goes quickly
		var size: float = c.r * (1.0 - 0.6 * u)   # and shrinks as it goes
		var poly := PackedVector2Array()
		for q in c.pts:
			poly.append(c.p + q.rotated(c.a) * size)
		if c.ink:
			Ink.fill(self, poly, Color(Ink.INK, 0.95 * fade), 0.6)
			continue
		Ink.fill(self, poly, Color(c.col, fade), 0.0)
		var ring := poly.duplicate()
		ring.append(poly[0])
		draw_polyline(ring, Color(Ink.INK, 0.95 * fade), 1.8 if size > 3.5 else 1.2, true)
