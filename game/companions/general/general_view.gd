extends Node2D
## Drawing the Divine General (view only, never changes the sim): his body in the fighters' stain-and-brush treatment with a
## heavy goo border (red rising up it with damage), the gold wheel over his head, the scarf, the blade, the red warning zones,
## the pierce's crown of thorns, the thrown Wheel of Judgement, cracks from parries, the ascension's burning wheel, the regen
## shimmer, floor shockwaves, the pierce's flash line, and his callouts. Effects from his events go to fx_view's ink drops.

const GR = preload("res://companions/general/rig.gd")
const A = preload("res://companions/general/attacks.gd")
const Shapes = preload("res://companions/general/shapes.gd")
const Ink = preload("res://art/ink.gd")
const Tex = preload("res://art/textures.gd")
const Type = preload("res://ui/type.gd")
const MI = preload("res://ui/menu_ink.gd")

const STROKE := 3.0              # outline width (his units)
const LIGHT := Vector2(-0.8, -0.8)
const TILE := 82.0
const BACK_TINT := Color(0.8, 0.77, 0.74)
const GOLD := Color8(200, 148, 40)
const GOLD_DARK := Color(0.478, 0.322, 0.071, 0.8)
const GOLD_LIT := Color(0.965, 0.886, 0.667, 0.55)
const ZONE := Color8(150, 28, 22)
const GREEN := Color8(104, 186, 104)
const BONES := ["root", "pelvis", "torso", "head", "sash", "lf_up", "lf_lo", "lf_ft", "lb_up", "lb_lo", "lb_ft", "fa_up", "fa_lo",
	"ba_up", "ba_lo", "sk_f", "sk_b", "tail", "hw_nu", "hw_nl", "hw_fu", "hw_fl"]

var sim: Dictionary
var alpha := 1.0
var fx: Node2D           # fx/fx_view.gd: ink drops and camera kicks
var camera: RefCounted

var _P := {}             # his parts (shapes.gd)
var _tex := {}           # stain textures
var _waves := []         # shockwaves along the floor { x, y, dir, t, life }
var _booms := []         # the pierce's flash line { a, b, t }
var _rings := []         # the ascension roar / the break: an expanding ink ring { p, t, life, r, col }
var _shards := []        # gold shards off a broken wheel { p, v, a, av, t }
var _trail := []         # the backhand's fist path
var _crack_t := 0.0      # s since the last crack (a flash on the wheel)
var _hurt_t := 0.0       # s since he was last hit (the white flash)
var _t := 0.0
var _wheel_xf := Transform2D.IDENTITY
var _wheels := {}         # the wheel's shapes, kept per size, tilt and turn (building them is the costly part)
var _bands := {}          # each part's shading bands, kept per light direction (in the part's own units)
var _ci: CanvasItem = self   # what the drawing goes onto (this node, or the HUD portrait)
var _bust := false        # drawing the portrait bust (no wheel cracks or flames off the busy body)
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_P = Shapes.parts()
	for k in _P:
		if _P[k] is Dictionary and not _P[k].has("prepped"):
			_P[k].prepped = _P[k].strokes.map(func(st): return _prep(st, Ink.INK, 0.0))
	_tex = {
		"skin": Tex.stain(Color8(190, 187, 178), 61), "head": Tex.stain(Color8(194, 191, 182), 67, true),
		"cloth": Tex.stain(Color8(172, 168, 156), 71), "sash": Tex.stain(Color8(206, 199, 182), 73, true),
		"gold": Tex.stain(Color8(200, 152, 46), 79, true), "wrap": Tex.stain(Color8(220, 213, 196), 83, true),
	}
	_rng.seed = 4242


# ================================================================ events

func on_frame(events: Array) -> void:
	for e in events:
		match e.type:
			"dg_slam":
				_slam(e)
			"dg_entrance":
				_spray(Vector2(e.x, e.y - 4.0), -PI / 2.0, 1.4, 40, 300.0, 900.0, 3.0)
				_kick(Vector2.DOWN, 12.0)
			"dg_hit":
				fx.burst(Vector2(e.x, e.y), Vector2(e.dir, -0.3).normalized(), 3 if e.kill else 2)
			"hit":
				if int(e.f) == 100:
					_hurt_t = 0.0
			"dg_boom":
				var a := Vector2(e.x, e.y)
				_booms.append({ "a": a, "b": a + Vector2(e.dx, e.dy) * float(e.len), "t": 0.0 })
				_kick(Vector2(e.dx, e.dy), 5.0)
			"dg_crown":
				_spray(Vector2(e.x, e.y - 3.0), -PI / 2.0, 1.0, 26, 260.0, 760.0, 2.6, Ink.RED, 0.35)
				_kick(Vector2.DOWN, 8.0)
			"dg_crack":
				_crack_t = 0.0
				var w := _wheel_pos()
				for i in 6:
					_shards.append({ "p": w, "v": Vector2.from_angle(_rng.randf_range(-PI, 0.0)) * _rng.randf_range(120.0, 300.0), "a": 0.0,
						"av": _rng.randf_range(-12.0, 12.0), "t": 0.0, "s": _rng.randf_range(3.0, 6.0) })
			"dg_break":
				_crack_t = 0.0
				var w := _wheel_pos()
				for i in 18:
					_shards.append({ "p": w, "v": Vector2.from_angle(_rng.randf_range(-PI, 0.2)) * _rng.randf_range(200.0, 520.0), "a": 0.0,
						"av": _rng.randf_range(-16.0, 16.0), "t": 0.0, "s": _rng.randf_range(4.0, 9.0) })
				_rings.append({ "p": w, "t": 0.0, "life": 0.45, "r": 180.0, "col": GOLD })
				_kick(Vector2.DOWN, 9.0)
			"dg_ascend":
				_rings.append({ "p": _wheel_pos(), "t": 0.0, "life": 0.6, "r": 140.0, "col": GOLD })
			"dg_roar":
				var p := Vector2(e.x, e.y)
				_rings.append({ "p": p, "t": 0.0, "life": 0.55, "r": float(A.ASCEND_R), "col": Ink.INK })
				_rings.append({ "p": p, "t": -0.08, "life": 0.5, "r": float(A.ASCEND_R) * 0.7, "col": Ink.RED })
				_kick(Vector2.UP, 12.0)
			"dg_bounce":
				_spray(Vector2(e.x, e.y - 3.0), -PI / 2.0, 1.2, 18, 200.0, 600.0, 2.6)
				_kick(Vector2.DOWN, 7.0)
			"dg_throw", "dg_catch":
				_spray(Vector2(e.x, e.y), -PI / 2.0, 1.6, 8, 120.0, 300.0, 1.6, GOLD, 1.0)
			"dg_falls":
				fx.ko({ "at": Vector2(e.x, e.y), "damage": 150.0 })


func _wheel_pos() -> Vector2:
	var g: Dictionary = sim.get("dg", {})
	return g.B.wheel if not g.is_empty() and not g.B.is_empty() else Vector2.ZERO


func _kick(d: Vector2, n: float) -> void:
	if camera != null:
		camera.kick(d, n)


func _spray(p: Vector2, a: float, spread: float, n: int, vmin: float, vmax: float, rmax: float, col := Ink.INK, share := 1.0) -> void:
	fx.spray_col(p, a, spread, n, vmin, vmax, rmax, col, share)


## the stomp and the landings: ink erupting along the zone (thickest at his foot) and shockwaves racing both ways
func _slam(e: Dictionary) -> void:
	var y: float = e.y
	if e.stomp:
		var fxx: float = e.fx
		for i in 4:
			var x: float = lerpf(e.x0, e.x1, (i + 0.5) / 4.0)
			_spray(Vector2(x, y - 3.0), -PI / 2.0, 0.4, 7, 260.0, 640.0, 2.2)
		_spray(Vector2(fxx, y - 3.0), -PI / 2.0, 0.9, 22, 300.0, 900.0, 3.0)
	if e.wave:
		for d in [-1.0, 1.0]:
			_waves.append({ "x": float(e.x) + d * 40.0, "y": y, "dir": d, "t": 0.0, "life": 0.42 })
		_spray(Vector2(e.x, y - 4.0), -PI / 2.0, 1.3, 18, 200.0, 600.0, 2.4)
		_kick(Vector2.DOWN, 10.0)
	else:
		_kick(Vector2.DOWN, 4.0)


# ================================================================ frame

func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_t += dt
	_crack_t += dt
	_hurt_t += dt
	for w in _waves:
		w.t += dt
		w.x += w.dir * 1050.0 * dt
	_waves = _waves.filter(func(w): return w.t < w.life)
	for b in _booms:
		b.t += dt
	_booms = _booms.filter(func(b): return b.t < 0.3)
	for r in _rings:
		r.t += dt
	_rings = _rings.filter(func(r): return r.t < r.life)
	for s in _shards:
		s.t += dt
		s.v.y += 1400.0 * dt
		s.p += s.v * dt
		s.a += s.av * dt
	_shards = _shards.filter(func(s): return s.t < 0.9)
	var g: Dictionary = sim.get("dg", {})
	if not g.is_empty() and g.st == "atk" and g.atk.k == "backhand" and not g.B.is_empty():
		var at: Dictionary = A.ATK.backhand
		if g.atk.t > at.tele - 2 and g.atk.t < at.tele + at.act + 4:
			_trail.append(GR.back_fist(g.B))
			if _trail.size() > 14:
				_trail.pop_front()
		elif g.atk.t >= at.tele + at.act + 10:
			_trail.clear()
	else:
		_trail.clear()
	queue_redraw()


func _bones(g: Dictionary) -> Dictionary:
	var B: Dictionary = g.B
	var P: Dictionary = g.B_prev
	if alpha >= 0.999 or P.is_empty():
		return B
	var out := B.duplicate()
	for k in BONES:
		var m: Transform2D = B[k]
		if P.has(k) and signf((P[k] as Transform2D).determinant()) == signf(m.determinant()):
			out[k] = (P[k] as Transform2D).interpolate_with(m, alpha)
	out.wheel = (P.wheel as Vector2).lerp(B.wheel, alpha)
	out.centre = (P.centre as Vector2).lerp(B.centre, alpha)
	return out



func _draw() -> void:
	_ci = self
	if sim.is_empty():
		return
	var g: Dictionary = sim.get("dg", {})
	for w in _waves:
		_draw_wave(w)
	if not g.is_empty() and not g.B.is_empty():
		_draw_zone(g)
		var B := _bones(g)
		_shadow(g)
		_body(g, B)
		_draw_disc(g)
		_draw_crown(g)
		_draw_trail(g)
		_draw_label(g, B)
	_ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	for b in _booms:
		_draw_boom(b)
	for r in _rings:
		_draw_ring(r)
	for s in _shards:
		_draw_shard(s)


# ================================================================ his body

## the parts back to front: [part, bone, back?, texture]
func _layers(B: Dictionary) -> Array:
	return [
		["upperArm", B.fa_up, true, "skin"], ["lowerArmF", B.fa_lo, true, "wrap"],
		["shin", B.lb_lo, true, "skin"], ["foot", B.lb_ft, true, "skin"], ["shin", B.lf_lo, false, "skin"], ["foot", B.lf_ft, false, "skin"],
		["skirtL", B.sk_b, true, "cloth"], ["skirtR", B.sk_f, false, "cloth"],
		["torso", B.torso, false, "skin"], ["sash", B.sash, false, "sash"], ["sashTail", B.tail, false, "sash"], ["knot", B.sash, false, "sash"],
		["headWing", B.hw_fu, false, "head"], ["headWing", B.hw_fl, false, "head"], ["headWing", B.hw_nu, false, "head"],
		["headWing", B.hw_nl, false, "head"], ["head", B.head, false, "head"],
		["upperArmN", B.ba_up, false, "skin"], ["lowerArmB", B.ba_lo, false, "skin"],
	]


func _body(g: Dictionary, B: Dictionary) -> void:
	var layers := _layers(B)
	var d01 := clampf(float(g.damage) / A.MAX, 0.0, 1.0)
	var scarf := _scarf(g)
	# the goo border: every part stroked in heavy ink (with a lagging wet layer), the blade too
	var wob := sin(_t * 2.3)
	var lag := Transform2D(0.0, Vector2(0.6 * sin(_t * 1.7), 0.5 * cos(_t * 1.3)))
	_goo(layers, B, scarf, Ink.INK, wob, lag, null)
	if d01 > 0.0:   # red rising up the border with damage, from his feet
		var lev: float = float(g.y) - 340.0 * pow(d01, 1.25) + 6.0
		_goo(layers, B, scarf, Ink.RED, wob, lag, lev)
	var broken: bool = g.st == "broken"
	var flash := clampf(1.0 - _hurt_t / 0.09, 0.0, 1.0) * 0.75
	_draw_scarf(B.head, scarf)
	for L in layers:
		if L[0] == "head":
			_draw_wheel_on(g, B)
		_part(L[0], L[1], L[2], _tex[L[3]], flash)
		if L[0] == "lowerArmF":
			_blade(L[1])
		if L[0] == "torso":
			_necklace(L[1])
	_ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	if float(g.regen_fx) < 33.0:
		_regen_band(g, B, layers)
	if broken:   # broken: a dry grey wash over him, breathing
		var k := 0.18 + 0.06 * sin(_t * 5.0)
		for L in layers:
			_ci.draw_set_transform_matrix(L[1])
			_ci.draw_colored_polygon(_P[L[0]].fill, Color(Ink.PAPER, k))
		_ci.draw_set_transform_matrix(Transform2D.IDENTITY)


func _goo(layers: Array, B: Dictionary, scarf: Dictionary, col: Color, wob: float, lag: Transform2D, lev) -> void:
	var items := []
	for L in layers:
		items.append([_P[L[0]].fill, L[1]])
	items.append([scarf.fill, B.head])
	items.append([_P.blade.fill, B.fa_lo])
	for it in items:
		var poly: PackedVector2Array = it[0]
		var m: Transform2D = it[1]
		if lev != null:   # only what's below the red line
			var inv := m.affine_inverse()
			var below := PackedVector2Array([inv * Vector2(-4000, lev), inv * Vector2(4000, lev), inv * Vector2(4000, lev + 4000),
				inv * Vector2(-4000, lev + 4000)])
			var cut := Geometry2D.intersect_polygons(poly, below)
			if cut.is_empty():
				continue
			poly = cut[0]
		_ci.draw_set_transform_matrix(m)
		var ring := poly.duplicate()
		ring.append(poly[0])
		_ci.draw_polyline(ring, col, 4.4, true)
		Ink.fill(_ci, poly, col, 0.0)
		_ci.draw_set_transform_matrix(m * lag)
		_ci.draw_polyline(ring, col, 5.2 + 0.8 * wob, true)


## a part: stain fill nudged toward the light over its outline, dry shading on the far side, its brush strokes and bands
func _part(id: String, m: Transform2D, back: bool, tex: Texture2D, flash: float) -> void:
	var part: Dictionary = _P[id]
	_ci.draw_set_transform_matrix(m)
	var inv := m.affine_inverse()
	var o := inv.basis_xform(LIGHT * 2.0)
	var h := inv.basis_xform(Vector2(-part.shade * 0.8, -part.shade) * 2.0)
	for sp in part.ink:
		var pts: PackedVector2Array = sp[0]
		if sp[1]:
			pts = pts.duplicate()
			pts.append(pts[0])
		_ci.draw_polyline(pts, Ink.INK, STROKE, true)
	o = (o * 2.0).round() * 0.5   # (kept per half unit of light offset: rotations change them slowly)
	h = h.round()
	var key := "%s|%s|%s" % [id, o, h]
	var bands: Array = _bands.get(key, [])
	if bands.is_empty():
		if _bands.size() > 3000:
			_bands.clear()
		var lit := PackedVector2Array()
		var uvs := PackedVector2Array()
		for p in part.fill:
			lit.append(p + o)
			uvs.append((p + o) / TILE)
		bands = [lit, uvs, Geometry2D.clip_polygons(lit, _shift(lit, h)), Geometry2D.clip_polygons(lit, _shift(lit, h * 0.3))]
		_bands[key] = bands
	var lit: PackedVector2Array = bands[0]
	_ci.draw_colored_polygon(lit, BACK_TINT if back else Color.WHITE, bands[1], tex)
	for piece in bands[2]:
		_ci.draw_colored_polygon(piece, Color(Ink.INK, 0.22))
	for piece in bands[3]:
		_ci.draw_colored_polygon(piece, Color(Ink.INK, 0.75))
	for d in part.deco:
		_ci.draw_colored_polygon(d, Ink.INK)
	for s in part.prepped:
		_put(s)
	if flash > 0.0:
		_ci.draw_colored_polygon(lit, Color(1, 1, 1, flash))


## the tasseled necklace: the cord, five rings (hollow) and their tassels
func _necklace(m: Transform2D) -> void:
	_ci.draw_set_transform_matrix(m)
	var N: Array = _P.necklace
	Ink.fill_stroke(_ci, N[0], Ink.INK, 0.5)
	for i in range(1, N.size(), 2):
		var ring: PackedVector2Array = N[i]
		var c := Vector2.ZERO
		for q in ring.slice(0, ring.size() - 1):
			c += q
		c /= ring.size() - 1
		_ci.draw_arc(c, ring[0].distance_to(c) - 0.5, 0.0, TAU, 12, Ink.INK, 1.1, true)
		var t: PackedVector2Array = N[i + 1]
		var top := (t[0] + t[1]) * 0.5
		Ink.fill_stroke(_ci, Ink.brush_path(PackedVector2Array([top, (t[2] + t[3]) * 0.5]), 2.6, 0.05, 0.6, 0.0, 970 + i), Ink.INK, 0.5)


static func _shift(poly: PackedVector2Array, d: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in poly:
		out.append(p + d)
	return out


## the sword in the front fist, point down: solid ink with a pale edge
func _blade(m: Transform2D) -> void:
	_ci.draw_set_transform_matrix(m)
	_ci.draw_colored_polygon(_P.blade.fill, Ink.INK)
	for gp in _P.blade.guard:
		_ci.draw_colored_polygon(gp, Ink.INK)
	for t in _P.blade.thin:
		_ci.draw_polyline(t, Color(0.925, 0.894, 0.827, 0.55), 1.2, true)


## the scarf from the back of his head (head units): it hangs behind his back, stirring in a slow wind, lifting as he flares
func _scarf(g: Dictionary) -> Dictionary:
	var t: float = g.time
	var fl: float = g.pose.flare
	var n := 24
	var C := PackedVector2Array()
	var W := []
	for i in n + 1:
		var s := float(i) / n
		var wv := sin(t * 2.6 - s * 5.2) * (1.5 + 7.0 * s)
		C.append(Vector2(-16.0 - 74.0 * s + 4.0 * sin(t * 1.7 - s * 3.5) * s + 34.0 * s * s, -22.0 + 6.0 * s + (88.0 - 30.0 * fl) * s * s + wv))
		W.append(4.0 + 22.0 * sin(PI * pow(s, 0.6)) * (1.0 - 0.45 * s) * (0.88 + 0.12 * sin(t * 3.3 - s * 7.0)))
	var L := PackedVector2Array()
	var Rt := PackedVector2Array()
	for i in n + 1:
		var d := C[mini(n, i + 1)] - C[maxi(0, i - 1)]
		var nr := Vector2(-d.y, d.x).normalized() * float(W[i]) * 0.5
		L.append(C[i] + nr)
		Rt.append(C[i] - nr)
	var fill := L.duplicate()
	var rr := Rt.duplicate()
	rr.reverse()
	fill.append_array(rr)
	var folds := []
	var f1 := PackedVector2Array()
	for i in range(3, 17):
		f1.append(C[i] + Vector2(0, float(W[i]) * 0.18))
	folds.append(Ink.brush_path(f1, 2.2, 0.2, 0.4, 0.5, 960))
	var f2 := PackedVector2Array()
	for i in range(8, 22):
		f2.append(C[i] - Vector2(2, float(W[i]) * 0.3))
	folds.append(Ink.brush_path(f2, 1.4, 0.3, 0.5, 0.4, 961))
	folds.append(Ink.brush_path(L.slice(2, 20), 3.2, 0.15, 0.3, 0.6, 962))
	return { "fill": fill, "folds": folds }


func _draw_scarf(m: Transform2D, sc: Dictionary) -> void:
	_ci.draw_set_transform_matrix(m)
	var uvs := PackedVector2Array()
	for p in sc.fill:
		uvs.append(p / TILE)
	if Geometry2D.triangulate_polygon(sc.fill).is_empty():   # (a hard fold can tangle it for a frame: a plain fill then)
		Ink.fill(_ci, sc.fill, Color8(190, 184, 168), 0.0)
	else:
		_ci.draw_colored_polygon(sc.fill, BACK_TINT, uvs, _tex.wrap)
	Ink.fill(_ci, sc.fill, Color(0.11, 0.086, 0.063, 0.14), 0.0)
	var ring: PackedVector2Array = sc.fill.duplicate()
	ring.append(sc.fill[0])
	_ci.draw_polyline(ring, Ink.INK, 3.0, true)
	for f in sc.folds:
		Ink.fill_stroke(_ci, f, Ink.INK, 0.5)


# ================================================================ the wheel

## the wheel above his head (along the head's up, tipping with it), cracked by parries, burning once he's ascended
func _draw_wheel_on(g: Dictionary, B: Dictionary) -> void:
	if not g.disc.is_empty() or (g.st == "atk" and g.atk.k == "wheel" and g.atk.get("thrown", false)):
		return   # (it's out, flying)
	var hm: Transform2D = B.head
	var up := -(hm.y.normalized())
	var tilt := atan2(-hm.y.x, hm.y.y)   # how far the head is tipped from upright, whichever way he faces
	var bob := 3.0 * sin(_t * 2.4)
	var c: Vector2 = B.wheel + up * bob
	if g.st == "broken":   # it slumps low over his hung head, tipped and dim
		c = (B.torso as Transform2D) * Vector2(0, -120) + Vector2(0, 28)
		tilt = 0.45 * float(g.facing)
	if g.ascended:
		_flames(c, 2.0, _t)
	_wheel(c, 2.0, float(g.wheel_rot) + _t * 0.15, -0.12 * float(g.facing) + tilt, int(g.cracks), g.st == "broken")


## gold dry-brush strokes: a double rim, eight spokes, a hub and knobs on stalks past each spoke, seen at a slant (the far
## half behind the near half). cracks: dark breaks across the rim (one per parry in the run)
func _wheel(c: Vector2, k: float, rot: float, tilt: float, cracks := 0, dim := false) -> void:
	var step := PI / 4.0   # (eight spokes: a turn of one spoke looks the same, so the shapes are kept per 1/24 of that)
	var q := int(round(fposmod(rot, step) / step * 24.0)) % 24
	var key := "%d|%d|%d" % [roundi(k * 20.0), q, 1 if dim else 0]   # (the tilt is just a turn of the whole wheel: done when drawn)
	if not _wheels.has(key):
		if _wheels.size() > 200:
			_wheels.clear()
		_wheels[key] = _wheel_items(k, q * step / 24.0, 0.0, dim)
	_wheel_xf = Transform2D(tilt, c)
	_ci.draw_set_transform_matrix(_wheel_xf)
	for it in _wheels[key]:
		_put(it)
	var Rr := 34.0 * k
	var P := func(a: float, r: float) -> Vector2:
		return Vector2(cos(a) * r, sin(a) * r * 0.46)
	for i in cracks:   # the cracks: a dark jagged break across the rim, fixed spots round the wheel (they turn with it)
		var a: float = rot + 0.9 + i * 2.2
		var pts := PackedVector2Array([P.call(a, Rr * 0.62), P.call(a + 0.06, Rr * 0.8), P.call(a - 0.05, Rr * 0.95), P.call(a + 0.04, Rr * 1.12)])
		Ink.fill_stroke(_ci, Ink.brush_path(pts, 3.2 * k, 0.05, 0.6, 0.6, 600 + i), Ink.INK, 0.6)
	if cracks > 0 and _crack_t < 0.18:   # the moment it cracks: a white flash over it
		_ci.draw_circle(Vector2.ZERO, Rr * 1.1, Color(1, 1, 1, 0.5 * (1.0 - _crack_t / 0.18)))
	_ci.draw_set_transform_matrix(Transform2D.IDENTITY)


## a brush stroke (from Ink.brush_path) made ready to draw again and again: the same strip of quads Ink.fill_stroke builds,
## kept: { pts, idx, cols, edge, col, aa }
static func _prep(poly: PackedVector2Array, col: Color, aa_w: float) -> Dictionary:
	var m := poly.size() / 2
	if aa_w > 0.0:
		poly = poly.duplicate()
		for i in m:
			var j := 2 * m - 1 - i
			var d := poly[j] - poly[i]
			var l := d.length()
			var sh := minf(aa_w * 0.5, l * 0.45)
			if l > 0.0:
				poly[i] += d / l * sh
				poly[j] -= d / l * sh
	var idx := PackedInt32Array()
	for i in m - 1:
		var r0 := 2 * m - 1 - i
		idx.append_array([i, i + 1, r0 - 1, i, r0 - 1, r0])
	var cols := PackedColorArray()
	cols.resize(poly.size())
	cols.fill(col)
	var edge := poly.duplicate()
	if poly.size() > 0:
		edge.append(poly[0])
	return { "pts": poly, "idx": idx, "cols": cols, "edge": edge, "col": col, "aa": aa_w }


## draw a kept shape: a prepared stroke, or a circle [at, r, colour] (or an ellipse [at, r, colour, squash, tilt])
func _put(it) -> void:
	if it is Dictionary:
		if it.idx.is_empty():
			return
		RenderingServer.canvas_item_add_triangle_array(_ci.get_canvas_item(), it.idx, it.pts, it.cols)
		if it.aa > 0.0:
			_ci.draw_polyline(it.edge, it.col, it.aa, true)
	elif it.size() > 3:
		_ci.draw_set_transform_matrix(_wheel_xf * Transform2D(it[4], Vector2(1.0, it[3]), 0.0, it[0]))
		_ci.draw_circle(Vector2.ZERO, it[1], it[2])
		_ci.draw_set_transform_matrix(_wheel_xf)
	else:
		_ci.draw_circle(it[0], it[1], it[2])


## the wheel's shapes round (0, 0), back to front
func _wheel_items(k: float, rot: float, tilt: float, dim: bool) -> Array:
	var out := []
	var Rr := 34.0 * k
	var sq := 0.46
	var ct := cos(tilt)
	var st := sin(tilt)
	var P := func(a: float, r: float) -> Vector2:
		var x := cos(a) * r
		var y := sin(a) * r * sq
		return Vector2(x * ct - y * st, x * st + y * ct)
	var arc := func(r: float, a0: float, a1: float, n: int) -> PackedVector2Array:
		var o := PackedVector2Array()
		for i in n + 1:
			o.append(P.call(a0 + (a1 - a0) * float(i) / n, r))
		return o
	var gold := GOLD.darkened(0.35) if dim else GOLD
	var stroke := func(pts: PackedVector2Array, w: float, seed: int, taper: float) -> void:
		out.append(_prep(Ink.brush_path(pts, w, taper, taper + 0.1, w * 0.13, seed), gold, 0.6))
		out.append(_prep(Ink.brush_path(_off(pts, Vector2(0.18, 0.26) * w), w * 0.32, taper + 0.1, 0.5, w * 0.2, seed + 1), GOLD_DARK, 0.0))
		out.append(_prep(Ink.brush_path(_off(pts, Vector2(-0.12, -0.16) * w), w * 0.14, 0.3, 0.55, w * 0.1, seed + 2), GOLD_LIT, 0.0))
	var knob := func(a: float, i: int) -> void:
		out.append(_prep(Ink.brush_path(PackedVector2Array([P.call(a, Rr * 1.04), P.call(a, Rr * 1.2)]), 2.6 * k, 0.05, 0.15, 0.3 * k, 300 + i), gold, 0.0))
		var p: Vector2 = P.call(a, Rr * 1.27)
		out.append([p, 2.6 * k, gold])
		out.append([p + Vector2(0.5, 0.6) * k, 1.8 * k, GOLD_DARK])
		out.append([p - Vector2(1.0, 1.1) * k, 0.8 * k, GOLD_LIT])
	var sp := []
	for i in 8:
		sp.append(rot + i * PI / 4.0)
	for i in 8:
		if sin(sp[i]) < 0.0:
			knob.call(sp[i], i)
	stroke.call(arc.call(Rr, PI - 0.15, 1.55 * PI, 14), 7.6 * k, 310, 0.25)
	stroke.call(arc.call(Rr, 1.45 * PI, TAU + 0.12, 14), 7.2 * k, 311, 0.25)
	stroke.call(arc.call(Rr * 0.76, PI, TAU, 14), 3.2 * k, 312, 0.15)
	for i in 8:
		stroke.call(PackedVector2Array([P.call(sp[i], 7.0 * k), P.call(sp[i], Rr * 0.5), P.call(sp[i], Rr * 0.98)]), 4.4 * k, 320 + 3 * i, 0.12)
	out.append([Vector2.ZERO, 8.5 * k, gold, 0.46, tilt])
	out.append(_prep(Ink.brush_path(arc.call(8.5 * k, 0.1 * PI, 1.15 * PI, 12), 2.2 * k, 0.2, 0.3, 0.3 * k, 340), GOLD_DARK, 0.4))
	out.append([Vector2.ZERO, 2.4 * k, Color(0.478, 0.322, 0.071, 0.9)])
	stroke.call(arc.call(Rr, -0.12, 0.55 * PI, 14), 8.0 * k, 313, 0.25)
	stroke.call(arc.call(Rr, 0.45 * PI, PI + 0.15, 14), 7.8 * k, 314, 0.25)
	stroke.call(arc.call(Rr * 0.76, 0.0, PI, 14), 3.4 * k, 315, 0.15)
	for i in 8:
		if sin(sp[i]) >= 0.0:
			knob.call(sp[i], i)
	var r := RandomNumberGenerator.new()
	r.seed = 77
	for i in 14:   # dry-brush spatter flung off the rim
		out.append([P.call(r.randf() * TAU, Rr * (1.05 + r.randf() * 0.35)), (0.5 + r.randf() * 1.1) * k, gold])
	return out


static func _off(pts: PackedVector2Array, d: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(p + d)
	return out


## ascended: the wheel burns: tongues of ink and red licking up off it, flickering
func _flames(c: Vector2, k: float, t: float) -> void:
	_ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	for i in 9:
		var a := -PI / 2.0 + (i - 4) * 0.32
		var base := c + Vector2(cos(a) * 30.0 * k, sin(a) * 14.0 * k)
		var hgt := (26.0 + 16.0 * sin(t * 7.0 + i * 1.9)) * k * (1.0 - absf(i - 4) * 0.12)
		var sway := 6.0 * k * sin(t * 5.0 + i)
		var pts := PackedVector2Array([base, base + Vector2(sway * 0.5, -hgt * 0.5), base + Vector2(sway, -hgt)])
		Ink.fill_stroke(_ci, Ink.brush_path(pts, (7.0 + 2.0 * sin(t * 9.0 + i)) * k, 0.05, 0.8, 0.8, 700 + i), Color(Ink.RED, 0.85), 0.5)
		Ink.fill_stroke(_ci, Ink.brush_path(pts, 2.6 * k, 0.05, 0.85, 0.4, 720 + i), Color(Ink.INK, 0.8), 0.4)


## the Wheel of Judgement in flight: spinning on its edge, a smear of ink behind it
func _draw_disc(g: Dictionary) -> void:
	var d: Dictionary = g.disc
	if d.is_empty():
		return
	var p: Vector2 = d.p
	var tail := ((d.to as Vector2) - (d.from as Vector2)).normalized() * (-1.0 if not d.back else 1.0)
	for i in 3:   # speed hairs
		var o := Vector2(-tail.y, tail.x) * (i - 1) * 16.0
		var pts := PackedVector2Array([p + o + tail * 30.0, p + o + tail * 80.0, p + o + tail * 130.0])
		Ink.fill_stroke(_ci, Ink.brush_path(pts, 6.0 - absf(i - 1) * 2.0, 0.05, 0.9, 0.5, 740 + i), Color(Ink.INK, 0.7), 0.5)
	if g.ascended:
		_flames(p, 1.6, _t)
	_wheel(p, 2.2, float(d.rot), 1.2 * signf(tail.x), int(g.cracks))


# ================================================================ warnings and marks

## the red warning zone: a watercolour wash filling toward the moment it lands, hatched with red brush lines
func _draw_zone(g: Dictionary) -> void:
	_ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	if g.st != "atk":
		return
	var a: Dictionary = g.atk
	var at: Dictionary = A.ATK[a.k]
	var z: Dictionary = a.get("zone", {})
	var T1: float = float(at.tele) + float(at.get("air", 0))
	if z.is_empty() or a.t >= T1:
		return
	var p := minf(1.0, a.t / T1)
	var last: bool = T1 - a.t < 6.0
	var shape := PackedVector2Array()
	var bx0: float
	var bx1: float
	var by0: float
	var by1: float
	if z.kind == "ell":
		for i in 32:
			var an := TAU * i / 32.0
			shape.append(Vector2(z.cx + cos(an) * z.rx, z.cy + sin(an) * z.ry))
		bx0 = z.cx - z.rx
		bx1 = z.cx + z.rx
		by0 = z.cy - z.ry
		by1 = z.cy + z.ry
	else:
		bx0 = z.x0
		bx1 = z.x1
		by0 = z.y0
		by1 = z.y1
		shape = PackedVector2Array([Vector2(bx0, by0), Vector2(bx1, by0), Vector2(bx1, by1), Vector2(bx0, by1)])
	_ci.draw_colored_polygon(shape, Color(ZONE, 0.1))
	var w := bx1 - bx0
	var h := by1 - by0
	var filled := PackedVector2Array()
	match String(z.get("from", "grow")):
		"x":
			var x0: float = z.ox if z.dir > 0 else z.ox - w * p
			filled = _box(maxf(bx0, minf(x0, z.ox)), by0, w * p, h)
		"up":
			filled = _box(bx0, by1 - h * p, w, h * p)
		"down":
			filled = _box(bx0, by0, w, h * p)
		"mid":
			filled = _box((bx0 + bx1) * 0.5 - w * p * 0.5, by0, w * p, h)
		_:
			for i in 32:
				var an := TAU * i / 32.0
				filled.append(Vector2(z.cx + cos(an) * z.rx * p, z.cy + sin(an) * z.ry * p))
	for piece in Geometry2D.intersect_polygons(filled, shape):
		_ci.draw_colored_polygon(piece, Color(ZONE, 0.2 + 0.18 * p))
	var hatch := Color(ZONE, 0.28 + 0.2 * p)
	var x := bx0 - h
	var i := 0
	while x < bx1:
		var line := Ink.brush_path(PackedVector2Array([Vector2(x, by1), Vector2(x + h * 0.5, (by0 + by1) * 0.5), Vector2(x + h, by0)]), 1.6, 0.1, 0.1, 0.4, 60 + (i & 7))
		for piece in Geometry2D.intersect_polygons(line, shape):
			Ink.fill(_ci, piece, hatch, 0.0)
		x += 18.0
		i += 1
	var edge := Color(ZONE, 0.95 if last else 0.65)
	var lw := 4.5 if last else 2.6
	var ring := shape.duplicate()
	ring.append(shape[0])
	for j in ring.size() - 1:
		Ink.fill_stroke(_ci, Ink.brush_path(PackedVector2Array([ring[j], ring[j].lerp(ring[j + 1], 0.5), ring[j + 1]]), lw, 0.04, 0.08, 0.5, 71 + (j & 7)), edge, 0.5)


static func _box(x: float, y: float, w: float, h: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h)])


## the pierce's mark: a red crescent of thorns circling the target's head, drawing tighter as he hones in, snapping in at the
## lock, falling away as the jab goes in
func _draw_crown(g: Dictionary) -> void:
	if g.st != "atk" or g.atk.k != "pierce":
		return
	var a: Dictionary = g.atk
	var at: Dictionary = A.ATK.pierce
	var T1: float = at.tele
	var TL: float = T1 - at.lock
	var fall := maxf(0.0, a.t - T1) / 60.0
	if fall > 0.24 or a.has("pin0"):
		return
	var E: Dictionary = {}
	for f in sim.fighters:
		if f.id != g.owner and f.st != "dead" and not f.R.is_empty():
			E = f
	if E.is_empty():
		return
	var hm: Transform2D = E.R.head
	var hc: Vector2 = hm * Vector2(0, -8)
	if a.get("locked", false):
		hc = a.T + (hc - E.R.centre) if fall <= 0.0 else hc
	hc += Vector2(0, 60.0 * fall + 3200.0 * fall * fall)
	var hone := minf(1.0, a.t / TL)
	var lk := clampf((a.t - TL) / 7.0, 0.0, 1.0) if a.get("locked", false) else 0.0
	var pop := minf(1.0, a.t / 4.0)
	var sc := (1.55 - 0.4 * hone * hone - 0.15 * (1.0 - (1.0 - pop) * (1.0 - pop))) * (1.0 - 0.14 * sin(PI * lk)) - 0.06 * lk
	var al := (1.0 - fall / 0.24 if fall > 0.0 else minf(1.0, a.t / 3.0)) * (0.75 + 0.25 * maxf(hone, lk))
	var rr := 31.0 * sc * 1.6
	var gap := 0.7
	var a0 := PI / 2.0 + gap
	var a1 := PI / 2.0 - gap + TAU
	var tip := 2.6 * fall
	var P := func(an: float, d := 0.0) -> Vector2:
		return hc + Vector2.from_angle(an + tip) * (rr + d)
	for pass_i in 2:
		var col := Ink.RED if pass_i == 0 else Color8(72, 12, 9)
		var wk := 1.0 if pass_i == 0 else 0.4
		col.a = al
		var pts := PackedVector2Array()
		for i in 29:
			pts.append(P.call(a0 + (a1 - a0) * i / 28.0))
		Ink.fill_stroke(_ci, Ink.brush_path(pts, 7.0 * 1.6 * sc * wk, 0.42, 0.42, 0.8 * wk, 811), col, 0.5)
		for i in range(1, 10):
			var an := a0 + (a1 - a0) * i / 10.0
			var th := sin(PI * (an - a0) / (a1 - a0))
			if th < 0.2:
				continue
			var b: Vector2 = P.call(an, 2.0)
			var t2: Vector2 = P.call(an + 0.12, (5.0 + 9.0 * th) * sc * 1.6)
			Ink.fill_stroke(_ci, Ink.brush_path(PackedVector2Array([b, b.lerp(t2, 0.5), t2]), (2.4 + 2.6 * th) * 1.6 * sc * wk, 0.02, 0.95, 0.0, 820 + i), col, 0.4)


## the backhand's fist path: a heavy dry-brush swoosh
func _draw_trail(g: Dictionary) -> void:
	if _trail.size() < 3:
		return
	var pts := PackedVector2Array(_trail)
	Ink.fill_stroke(_ci, Ink.brush_path(pts, 22.0, 0.9, 0.06, 0.6, 41), Color(Ink.INK, 0.8))
	Ink.fill_stroke(_ci, Ink.brush_path(_off(pts, Vector2(0, -9)), 8.0, 0.9, 0.1, 0.8, 42), Color(Ink.INK, 0.35))


## a breaking crest of ink running along the floor
func _draw_wave(w: Dictionary) -> void:
	var k: float = 1.0 - w.t / w.life
	var h := 54.0 * k + 10.0
	var x: float = w.x
	var d: float = w.dir
	var y: float = w.y
	var pts := PackedVector2Array([Vector2(x - d * 90.0, y), Vector2(x - d * 30.0, y - h * 0.55), Vector2(x, y - h), Vector2(x + d * 14.0, y - h * 0.6)])
	Ink.fill_stroke(_ci, Ink.brush_path(pts, 12.0 * k + 4.0, 0.7, 0.1, 1.2, 50 + (1 if d > 0 else 0)), Color(Ink.INK, 0.9 * minf(1.0, k * 2.0)), 0.6)


## the pierce's flash: a single straight ink line along the jab, thinning as it fades
func _draw_boom(b: Dictionary) -> void:
	var k: float = 1.0 - b.t / 0.3
	var pts := PackedVector2Array([b.a, (b.a as Vector2).lerp(b.b, 0.5), b.b])
	Ink.fill_stroke(_ci, Ink.brush_path(pts, 18.0 * k, 0.05, 0.6, 0.8, 880), Color(Ink.INK, 0.85 * k), 0.6)
	Ink.fill_stroke(_ci, Ink.brush_path(pts, 5.0 * k, 0.05, 0.7, 0.0, 881), Color(Ink.PAPER, 0.7 * k), 0.0)


## an ink ring opening out (the roar, the break)
func _draw_ring(r: Dictionary) -> void:
	if r.t < 0.0:
		return
	var e: float = r.t / r.life
	var rad: float = r.r * (1.0 - (1.0 - e) * (1.0 - e))
	var pts := PackedVector2Array()
	for i in 41:
		pts.append(r.p + Vector2.from_angle(TAU * i / 40.0) * rad * Vector2(1.0, 0.8))
	var col: Color = r.col
	col.a = 0.85 * (1.0 - e)
	Ink.fill_stroke(_ci, Ink.brush_path(pts, 14.0 * (1.0 - e) + 2.0, 0.02, 0.02, 1.5, 900), col)


func _draw_shard(s: Dictionary) -> void:
	var k: float = 1.0 - s.t / 0.9
	var sz: float = s.s
	var q := PackedVector2Array([Vector2(-sz, -sz * 0.4), Vector2(sz, 0), Vector2(-sz * 0.3, sz * 0.5)])
	var out := PackedVector2Array()
	for p in q:
		out.append(s.p + p.rotated(s.a))
	_ci.draw_colored_polygon(out, Color(GOLD, k))


## regen: a band of green shimmer runs down his silhouette, head to feet
func _regen_band(g: Dictionary, B: Dictionary, layers: Array) -> void:
	var e: float = float(g.regen_fx) / 33.0
	var top: float = minf(B.wheel.y, ((B.head as Transform2D) * Vector2(0, -60)).y) - 30.0
	var bot: float = float(g.y) + 10.0
	var yc := top + (bot - top) * (e * (2.0 - e))
	var fade := minf(1.0, (1.0 - e) * 4.0)
	for band in [[150.0, 0.1], [96.0, 0.14], [56.0, 0.2], [24.0, 0.3]]:
		var hh: float = band[0]
		for L in layers:
			var m: Transform2D = L[1]
			var inv := m.affine_inverse()
			var clip := PackedVector2Array([inv * Vector2(-4000, yc - hh * 0.5), inv * Vector2(4000, yc - hh * 0.5),
				inv * Vector2(4000, yc + hh * 0.5), inv * Vector2(-4000, yc + hh * 0.5)])
			_ci.draw_set_transform_matrix(m)
			for piece in Geometry2D.intersect_polygons(_P[L[0]].fill, clip):
				_ci.draw_colored_polygon(piece, Color(GREEN, float(band[1]) * fade))
	_ci.draw_set_transform_matrix(Transform2D.IDENTITY)


## a soft shadow on the floor under him
func _shadow(g: Dictionary) -> void:
	_ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	var fy: float = g.floor
	if g.x < g.x0 - 110.0 or g.x > g.x1 + 120.0 or g.y < fy - 600.0:
		return
	var sc := maxf(0.3, 1.0 - maxf(0.0, fy - float(g.y)) / 500.0)
	var e := PackedVector2Array()
	for j in 28:
		var a := TAU * j / 28.0
		e.append(Vector2(float(g.x) + cos(a) * 110.0 * sc, fy + 4.0 + sin(a) * 9.0 * sc))
	_ci.draw_colored_polygon(e, Color8(40, 30, 20, int(66.0 * sc)))


## his callouts ("Divine General", "unshaken", "broken!") over his head
func _draw_label(g: Dictionary, B: Dictionary) -> void:
	if float(g.label_t) <= 0.0 or String(g.label) == "":
		return
	_ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	var p: Vector2 = (B.head as Transform2D) * Vector2(0, -100)
	if camera != null:   # (kept on screen: he's tall)
		var v: Rect2 = camera.view
		p.y = clampf(p.y, v.position.y + 70.0, v.end.y - 40.0)
		p.x = clampf(p.x, v.position.x + 220.0, v.end.x - 220.0)
	var a := minf(1.0, float(g.label_t) / 18.0)
	var big: bool = g.label == "Divine General" or g.label == "the General ascends"
	MI.text(_ci, Type.italic(600), String(g.label), p, 40 if big else 26, Color(Ink.INK, a), 0, 4, Color(Ink.PAPER, 0.8 * a))


## his bust (head, shoulders, wheel) for the HUD portrait: onto ci, his chest at c, k px per unit, breathing at t
func draw_bust(ci: CanvasItem, c: Vector2, k: float, t: float, face: float, d01: float) -> void:
	if _P.is_empty():
		return
	_ci = ci
	var g := { "x": 0.0, "y": 0.0, "facing": int(face), "rot": 0.0, "tail": 0.0, "pose": A.idle(t) }
	var B := GR.build(g)
	var xf := Transform2D(0.0, Vector2(k / GR.S, k / GR.S), 0.0, c) * Transform2D(0.0, -((B.head as Transform2D) * Vector2(0, -6)))
	var ls := [["upperArm", "fa_up", true, "skin"], ["torso", "torso", false, "skin"], ["headWing", "hw_fu", false, "head"],
		["headWing", "hw_fl", false, "head"], ["headWing", "hw_nu", false, "head"], ["headWing", "hw_nl", false, "head"],
		["head", "head", false, "head"], ["upperArmN", "ba_up", false, "skin"]]
	var lev := c.y + 70.0 - 110.0 * d01
	for col in [Ink.INK, Ink.RED]:
		if col == Ink.RED and d01 <= 0.0:
			continue
		for L in ls:
			var m: Transform2D = xf * (B[L[1]] as Transform2D)
			var poly: PackedVector2Array = m * (_P[L[0]].fill as PackedVector2Array)
			for o in Geometry2D.offset_polygon(poly, 2.6):
				if col == Ink.RED:
					for piece in Geometry2D.intersect_polygons(o, PackedVector2Array([Vector2(c.x - 200, lev), Vector2(c.x + 200, lev), Vector2(c.x + 200, lev + 400), Vector2(c.x - 200, lev + 400)])):
						Ink.fill(ci, piece, col)
				else:
					Ink.fill(ci, o, col)
	for L in ls:
		var m: Transform2D = xf * (B[L[1]] as Transform2D)
		if L[0] == "head":
			var w: Vector2 = xf * (B.wheel as Vector2)
			_wheel(w + Vector2(0, 2.0 * sin(t * 2.4)), k * 0.5, t * 0.4, -0.12 * face, 0)
		_part(L[0], m, L[2], _tex[L[3]], 0.0)
		if L[0] == "torso":
			_necklace(m)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	_ci = self
