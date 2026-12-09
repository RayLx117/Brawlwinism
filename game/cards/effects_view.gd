extends Node2D
## Drawing what weapon modifiers leave in the world (cards/effects.gd; view only), from the prototype's drawWpnFx: Ink Pool
## puddles (a flat ink stain on the floor, fading as it dries), Thunderclap crests (a brushed wave racing along the floor,
## shrinking), Phantom ghost swings (a faint ink copy of the strike, fading), and the name of whichever modifier just went off,
## in gold-brown italic rising off the hit. Ink drops for Splash come from the "splash" event.

const Ink = preload("res://art/ink.gd")
const Type = preload("res://ui/type.gd")
const MI = preload("res://ui/menu_ink.gd")
const Effects = preload("res://cards/effects.gd")

const PROC_LIFE := 1.1
const PROC_COL := Color8(120, 86, 24)

var sim: Dictionary
var _procs := []   # { text, p, t }
var _drops := []   # { p, v, r, t }
var _rng := RandomNumberGenerator.new()


func on_frame(events: Array) -> void:
	for e in events:
		match e.type:
			"proc":
				_procs.append({ "text": e.text, "p": Vector2(e.x, e.y - 40.0), "t": 0.0 })
			"splash":   # ink sprayed off the hit
				for i in 12:
					var a := _rng.randf() * TAU
					_drops.append({ "p": Vector2(e.x, e.y), "v": Vector2(cos(a) * 380.0, sin(a) * 300.0 - 80.0), "r": 1.6 + _rng.randf() * 1.8, "t": 0.0 })
			"wdmg":   # a few drops off whoever took it
				for i in 5:
					_drops.append({ "p": Vector2(e.x, e.y), "v": Vector2((_rng.randf() - 0.5) * 260.0, -120.0 - _rng.randf() * 200.0),
						"r": 1.5 + _rng.randf() * 1.4, "t": 0.0, "red": _rng.randf() < 0.4 })


func _process(delta: float) -> void:
	for p in _procs:
		p.t += delta
	_procs = _procs.filter(func(p): return p.t < PROC_LIFE)
	for d in _drops:
		d.t += delta
		d.v.y += 1400.0 * delta
		d.p += d.v * delta
	_drops = _drops.filter(func(d): return d.t < 0.6)
	queue_redraw()


func _draw() -> void:
	if not sim.has("wfx"):
		return
	var W: Dictionary = sim.wfx
	for p in W.pool:   # the puddle, drying
		var a := minf(1.0, float(p.t) / 36.0)
		_ellipse(Vector2(p.x, p.y + 2.0), Vector2(Effects.POOL_R, 7.0), Color(Ink.INK, 0.55 * a))
		_ellipse(Vector2(p.x + 10.0, p.y + 1.0), Vector2(Effects.POOL_R * 0.6, 4.0), Color(Ink.INK, 0.3 * a))
	for w in W.wave:   # the crest
		var k := 1.0 - float(w.t) / Effects.WAVE_LIFE
		var h := 40.0 * k + 8.0
		var d: float = w.dir
		var x: float = w.x
		var y: float = w.y
		Ink.fill_stroke(self, Ink.brush_path(PackedVector2Array([Vector2(x - d * 70.0, y), Vector2(x - d * 24.0, y - h * 0.55), Vector2(x, y - h),
			Vector2(x + d * 12.0, y - h * 0.6)]), 10.0 * k + 3.0, 0.7, 0.1, 1.2, 1400 + (1 if d > 0.0 else 0)), Color(Ink.INK, 0.9 * minf(1.0, k * 2.0)))
	for g in W.ghost:   # the ghost swing, once it has struck
		if g.t > 0:
			continue
		var a := maxf(0.0, 1.0 + float(g.t) / Effects.GHOST_FADE) * 0.45
		var i := 0
		for c in g.caps:
			var p0: Vector2 = c[0]
			var p1: Vector2 = c[1]
			if p0.distance_to(p1) > 2.0:
				Ink.fill_stroke(self, Ink.brush_path(PackedVector2Array([p0, (p0 + p1) * 0.5, p1]), 7.0, 0.1, 0.6, 0.5, 1410 + i), Color(Ink.INK, a))
			i += 1
	for d in _drops:
		var a: float = 1.0 - float(d.t) / 0.6
		draw_circle(d.p, d.r, Color(Ink.RED if d.get("red", false) else Ink.INK, a))
	for p in _procs:   # which modifier just went off
		var a: float = minf(1.0, (PROC_LIFE - float(p.t)) / 0.3)
		MI.text(self, Type.italic(700), p.text, (p.p as Vector2) - Vector2(0.0, 30.0 * float(p.t)), 15, Color(PROC_COL, a), 0, 4, Color(Ink.PAPER, a))


func _ellipse(c: Vector2, r: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 28:
		var a := TAU * i / 28.0
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	draw_colored_polygon(pts, col)
