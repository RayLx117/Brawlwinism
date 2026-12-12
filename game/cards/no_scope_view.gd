extends Node2D
## Drawing No Scope (cards/no_scope_shot.gd; view only), from the prototype: the red crosshair painted over a ragdolled enemy
## while the player's card is ready (and on them until the shot), the shot (a faded black line from the back of the stock down
## the barrel and across the screen, under the fighters, thinning and fading fast), and the rifle itself (Ray's traced ink sniper, exported from the prototype) with its muzzle flash, drawn by
## fighter_view.gd between the arms through draw_rifle().

const Ink = preload("res://art/ink.gd")
const Shot = preload("res://cards/no_scope_shot.gd")

const RIFLE_FULL := preload("res://cards/art/rifle_full.png")   # the stock full length (during the whip)...
const RIFLE_CUT := preload("res://cards/art/rifle_cut.png")     # ...and cut short at the shoulder once it's up
const PIVOT_FULL := Vector2(80, 51)   # the grip in each image (4 px per rifle unit)
const PIVOT_CUT := Vector2(44, 51)
const MARK := preload("res://cards/art/crosshair.png")          # 4 px per unit, with its paper halo
const MARK_PIVOT := Vector2(105, 104)
const PX := 4.0
const FADE := 0.22    # s the shot's line takes to fade
const FLASH := 0.09   # s the muzzle flash lasts

var sim: Dictionary
var who := 0           # whose card the mark is shown for (the local player)
var _lines := []       # { a, b, t }
var _t := 0.0
var line_layer: Node2D   # the shot's line, drawn under the fighters (main.gd puts it there), so it runs behind the rifle


class Layer extends Node2D:
	var host: Node2D
	func _draw() -> void:
		host.draw_lines(self)


func _init() -> void:
	line_layer = Layer.new()
	line_layer.host = self


func on_frame(events: Array) -> void:
	for e in events:
		if e.type == "snipe":   # the hitbox itself: from the back of the stock straight down the barrel and out of the muzzle
			_lines.append({ "a": Vector2(e.x0, e.y0), "b": Vector2(e.x1, e.y1), "t": 0.0 })


func _process(delta: float) -> void:
	_t += delta
	for l in _lines:
		l.t += delta
	_lines = _lines.filter(func(l): return l.t < FADE)
	queue_redraw()
	line_layer.queue_redraw()


func draw_lines(ci: CanvasItem) -> void:
	for l in _lines:   # the shot
		var k: float = l.t / FADE
		ci.draw_line(l.a, l.b, Color(Ink.INK, 0.28 * (1.0 - k)), 9.0 * (1.0 - k * 0.6), true)
		ci.draw_line(l.a, l.b, Color(Ink.INK, 0.75 * (1.0 - k)), 2.4 * (1.0 - k) + 0.4, true)


func _draw() -> void:
	if who >= sim.fighters.size():
		return
	var f: Dictionary = sim.fighters[who]
	var at = null   # the mark: on the target while the card is ready, then on them until the shot
	if Shot.ready(f):
		var o := Shot.target(sim, f)
		if not o.is_empty():
			at = Shot.aim_of(o)
	elif not (f.snipe as Dictionary).is_empty() and not f.snipe.fired:
		var o: Dictionary = sim.fighters[f.snipe.tid]
		if o.R.has("centre"):
			at = Shot.aim_of(o)
	if at != null:
		var sc := (1.0 + 0.06 * sin(_t * 9.0)) / PX
		draw_set_transform(at, 0.12 * sin(_t * 2.3), Vector2(sc, sc))
		draw_texture(MARK, -MARK_PIVOT)
		draw_set_transform_matrix(Transform2D.IDENTITY)


## the rifle in fighter f's hands (B: the drawn rig, xf: the drawing's transform)
static func draw_rifle(ci: CanvasItem, f: Dictionary, B: Dictionary, xf: Transform2D) -> void:
	var S: Dictionary = f.snipe
	if S.is_empty():
		return
	var fr := Shot.rifle_frame(B, f)
	var secs := float(S.t) / 60.0
	var a := clampf(minf(secs / 0.06, (float(S.ft + Shot.HOLD - S.t) / 60.0) / 0.08 if S.fired else 1.0), 0.0, 1.0)
	var k := Shot.SCALE / PX
	var m := xf * Transform2D((fr.u as Vector2) * Shot.SCALE, (fr.p as Vector2) * Shot.SCALE, fr.h)   # rifle units -> screen
	var cut: bool = S.t >= Shot.WHIP
	ci.draw_set_transform_matrix(m * Transform2D(0.0, Vector2(1.0 / PX, 1.0 / PX), 0.0, Vector2.ZERO))
	ci.draw_texture(RIFLE_CUT if cut else RIFLE_FULL, -(PIVOT_CUT if cut else PIVOT_FULL), Color(1, 1, 1, a))
	var ft := float(S.t - S.ft) / 60.0
	if S.fired and ft < FLASH:
		ci.draw_set_transform_matrix(m)
		_flash(ci, ft / FLASH, a)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


## the muzzle flash (rifle units, k 0..1 through its life): brushed flame petals, red outside, yellow in the core, bursting
## out and shrinking back to the muzzle
static func _flash(ci: CanvasItem, k: float, a: float) -> void:
	var g := 0.75 + k if k < 0.25 else 1.0 - (k - 0.25) * 0.9
	var al := maxf(0.0, 1.0 - k * k) * a
	var X := 93.0
	var Y := -Shot.BORE   # (on the bore)
	for set in [[[[30, 0.0, 11], [17, -0.8, 6.5], [17, 0.8, 6.5], [10, -1.7, 4], [10, 1.7, 4]], Color8(196, 38, 24), 1510],
			[[[19, 0.0, 5.5], [10, -0.65, 3.5], [10, 0.65, 3.5]], Color8(255, 214, 60), 1550]]:
		for p in set[0]:
			var L: float = float(p[0]) * g
			var an: float = p[1]
			var bend := sin(float(set[2]) + an * 10.0) * 0.12
			var d := Vector2(cos(an), sin(an))
			var nrm := Vector2(-d.y, d.x)
			var pts := PackedVector2Array([Vector2(X - 1.0, Y), Vector2(X, Y) + d * L * 0.5 + nrm * L * bend, Vector2(X, Y) + d * L])
			Ink.fill_stroke(ci, Ink.brush_path(pts, float(p[2]) * g, 0.02, 0.7, 0.25, int(set[2] + an * 10.0)), Color(set[1], al), 0.0)
