extends Node2D
## Hit effects, drawn from sim events and the fighters' bodies (never changes the sim). Everything is ink on paper: no glows.
##   - the swing: a dry-brush swoosh that follows the striking fist or foot through the strike and dries off behind it;
##   - the telegraph: on a kill blow's wind-up, ink motes are drawn in onto the striking limb;
##   - the impact: a jagged ink star at the contact point, tapered ink spikes thrown out from it along the hit,
##     and ink drops flung after it that splat where they land. All of it scales with the hit's weight (light, medium, heavy,
##     kill); kill blows also kick the camera along the hit (camera_view.gd kick).
##   - the parry: a sharp burst of short ink ticks straight back at the attacker.
##   - stage debris: chips and dust in the colours of the surface hit (fx/debris_view.gd, from Stage.debris events).
##   - a sword's swing (Ray's design, from the prototype): invisible points along the blade each leave a thin, fading ink
##     hairline along their path while its hitbox is live (fast swings filled in between frames; slow movement draws nothing),
##     and a fast blade sheds small ink flecks off its outer half.
## Randomness here is the view's own (not the sim's): effects can differ between machines, outcomes never do.

const Rig = preload("res://characters/rig.gd")
const Moves = preload("res://weapons/fists/moves.gd")
const Sword = preload("res://weapons/sword/sword.gd")
const Effects = preload("res://cards/effects.gd")
const Attack = preload("res://characters/fighter/attack.gd")
const Stage = preload("res://stages/stage.gd")
const Ragdoll = preload("res://animations/ragdoll.gd")
const Ink = preload("res://art/ink.gd")
const DebrisView = preload("res://fx/debris_view.gd")

const TRAIL_LEAD := 2        # frames before the strike the swoosh starts
const TRAIL_LEN := 7         # sim frames of tip path the swoosh keeps
const TRAIL_DRY := 0.1      # s: the swoosh dries off after the strike
const SPIKES := [5, 7, 9, 12]           # impact spikes for light, medium, heavy, kill
const SPIKE_LEN := [22.0, 30.0, 40.0, 58.0]
const SPIKE_W := [3.6, 4.6, 5.8, 7.4]
const IMPACT_LIFE := [0.18, 0.22, 0.26, 0.34]
const STAR_R := [19.0, 23.0, 28.0, 34.0]   # the ink star's size for light, medium, heavy, kill
const STAR_POINTS := [7, 8, 9, 11]
const DROPS := [3, 5, 8, 14]
const KICK := [1.5, 2.5, 4.0, 9.0]       # camera kick (px) along the hit
const MAX_DROPS := 260
## sword swing hairlines: n points from `from` (0 guard, 1 tip) along the blade; each line lasts a life picked in this range per
## swing (s), so they trail different lengths; width (px), alpha, speed (px/s) where a line starts to show / is at full
## strength, sub = samples per sim frame
const HAIR := { "n": 21, "from": 0.18, "life": [0.012, 0.09], "width": 0.9, "alpha": 0.42, "speed": [700.0, 1400.0], "sub": 3 }
const SHED := { "speed": 520.0, "rate": 1.0 / 16.0, "max": 3 }   # ink shed off a fast blade: from this tip speed, flecks per px

var sim: Dictionary
var map: Dictionary
var camera: RefCounted
var alpha := 1.0

var _rng := RandomNumberGenerator.new()
var _trails := {}      # fighter id -> { move, pts: [[tip, ...] per frame], dry: s since the strike ended (-1 live), heavy }
var _impacts := []     # { p, dir: Vector2, w (0-3), t, spikes: [[angle, len, width, delay]] }
var _drops := []       # { p, v, r, t, floor, splat (-1 flying, else s since landing), sx }
var _motes := []       # telegraph motes { from, id, limb, t, life }
var _ticks := []       # parry ticks { p, a, len, t }
var debris: Node2D     # stage debris (fx/debris_view.gd), drawn over the stage and the fighters
var _hair := {}        # fighter id -> { lines: [[{ p, t, life } or null, ...] per point], life: [per point], live, prev, tip }


func _ready() -> void:
	_rng.seed = 7
	debris = DebrisView.new()
	debris.sim = sim
	debris.map = map
	add_child(debris)


## once per sim frame, after the step
func on_frame(events: Array) -> void:
	debris.on_frame(events)
	for e in events:
		match e.type:
			"hit":
				_impact(e)
			"parried":
				_parry(e)
			"ko":
				_ko(e)
			"planted":   # the plunge stab's point driven into the floor: grit and ink thrown up, the view jolts down
				_spray(e.at + Vector2(0, -2), -PI / 2.0, 1.1, 14, 180.0, 520.0, 2.6)
				if camera != null:
					camera.kick(Vector2.DOWN, 6.0)
			"tug":
				var f = _fighter(e.f)
				if f != null:
					_spray(Vector2(f.stuck_x, f.stuck_y - 2.0), -PI / 2.0, 0.8, 4, 90.0, 220.0, 1.6)
			"unplanted":   # wrenched out
				_spray(e.at + Vector2(0, -2), -PI / 2.0, 0.9, 8, 140.0, 380.0, 2.0)
				if camera != null:
					camera.kick(Vector2.UP, 2.5)
	for f in sim.fighters:
		_track(f)


func _track(f: Dictionary) -> void:
	_blade(f)
	var tr: Dictionary = _trails.get(f.id, {})
	if f.st == "attack" and not f.R.is_empty() and f.move != "" and Moves.MOVES[f.move].hitbox[0][0] != "blade":
		var mv: Dictionary = Moves.MOVES[f.move]
		var t: int = f.mt
		var live: bool = t >= mv.startup - TRAIL_LEAD and t < mv.startup + mv.active
		if tr.is_empty() or tr.move != f.move or tr.get("start", -1) != f.time - t:
			tr = { "move": f.move, "start": f.time - t, "pts": [], "dry": -1.0, "w": _weight(mv) }
			_trails[f.id] = tr
		if live:
			var tips := []
			for hb in mv.hitbox:
				tips.append(_tip(f, hb[0]))
			tr.pts.append(tips)
			if tr.pts.size() > TRAIL_LEN:
				tr.pts.pop_front()
		elif t >= mv.startup + mv.active and tr.dry < 0.0 and not tr.pts.is_empty():
			tr.dry = 0.0
		if mv.get("tele", false) and t < mv.startup - 2 and t % 2 == 0:   # the telegraph: ink drawn in onto the limb
			for i in 3:
				var a := _rng.randf() * TAU
				var tip: Vector2 = _tip(f, mv.hitbox[0][0])
				_motes.append({ "from": tip + Vector2.from_angle(a) * _rng.randf_range(26.0, 44.0), "id": f.id,
					"limb": mv.hitbox[0][0], "t": 0.0, "life": _rng.randf_range(0.14, 0.22), "r": _rng.randf_range(1.0, 2.0) })
	elif not tr.is_empty():
		if tr.dry < 0.0:
			tr.dry = 0.0


## a sword's hairlines and shed ink, once per sim frame (times are the fighter's own sim clock, in seconds)
func _blade(f: Dictionary) -> void:
	var h: Dictionary = _hair.get(f.id, {})
	if f.wpn == "" or f.R.is_empty():
		if not h.is_empty():
			_hair.erase(f.id)
		return
	if h.is_empty():
		h = { "lines": [], "life": [], "live": false, "prev": [], "tip": Vector2.INF }
		for i in HAIR.n:
			h.lines.append([])
		_hair[f.id] = h
	var now: float = f.time / 60.0
	for L in h.lines:
		while not L.is_empty() and (L[0] == null or now - L[0].t > L[0].life):
			L.pop_front()
	var cur := [f.R.fa_hd, float(f.sw), float(f.tw)]
	var prev: Array = h.prev
	h.prev = cur
	var mv: Dictionary = Moves.MOVES[f.move] if f.st == "attack" and f.move != "" else {}
	var blade: bool = not mv.is_empty() and mv.hitbox[0][0] == "blade"
	# ink shed off the blade when it moves fast in an attack: small flecks from the outer half, carried a little along the swing
	var m := Sword.frame(f.R.fa_hd, f.sw, f.tw, Effects.reach(f))
	var tip := m * Sword.centre(1.0)
	var guard := m * Sword.centre(0.0)
	var last: Vector2 = h.tip
	h.tip = tip
	if blade and last != Vector2.INF:
		var vel := (tip - last) * 60.0
		var sp := vel.length()
		if sp >= SHED.speed:
			var n: int = mini(SHED.max, int(floor(sp / 60.0 * SHED.rate + _rng.randf())))
			var floor_y := Stage.floor_below(map, tip.x, tip.y) if not map.is_empty() else INF
			for i in n:
				if _drops.size() >= MAX_DROPS:
					_drops.pop_front()
				var u: float = 0.45 + 0.55 * _rng.randf()
				_drops.append({ "p": guard.lerp(tip, u), "v": vel * 0.12 * u + Vector2(_rng.randf_range(-25, 25), _rng.randf_range(-25, 25)),
					"r": _rng.randf_range(0.35, 0.8), "t": 0.0, "floor": floor_y, "splat": -1.0 })
	var live: bool = blade and f.mt >= mv.startup and f.mt < mv.startup + mv.active
	if not live:
		h.live = false
		return
	if not h.live:   # a new swing: its lines don't join the last one's, and every point gets a fresh life
		h.live = true
		for L in h.lines:
			if not L.is_empty():
				L.append(null)
		h.life = []
		for i in HAIR.n:
			h.life.append(_rng.randf_range(HAIR.life[0], HAIR.life[1]))
	var samples := []
	if not prev.is_empty():   # in between this frame and the last
		for s_ in range(1, HAIR.sub):
			var k: float = float(s_) / HAIR.sub
			var hd: Transform2D = (prev[0] as Transform2D).interpolate_with(cur[0], k)
			samples.append([now - (1.0 - k) / 60.0, _hair_pts(hd, lerp_angle(prev[1], cur[1], k), lerpf(prev[2], cur[2], k), Effects.reach(f))])
	samples.append([now, _hair_pts(cur[0], cur[1], cur[2], Effects.reach(f))])
	for smp in samples:
		var pts: Array = smp[1]
		for i in pts.size():
			h.lines[i].append({ "p": pts[i], "t": smp[0], "life": h.life[i] })


static func _hair_pts(hand: Transform2D, w: float, tw: float, fs: float) -> Array:
	var m := Sword.frame(hand, w, tw, fs)
	var out := []
	for i in HAIR.n:
		out.append(m * Sword.centre(HAIR.from + (1.0 - HAIR.from) * i / (HAIR.n - 1)))
	return out


func _draw_hair(f: Dictionary, h: Dictionary) -> void:
	var now: float = f.time / 60.0
	for i in h.lines.size():
		var L: Array = h.lines[i]
		var tip_k: float = 0.55 + 0.45 * i / (HAIR.n - 1)   # a touch stronger toward the tip
		for j in range(1, L.size()):
			var a = L[j - 1]
			var b = L[j]
			if a == null or b == null:
				continue
			var len: float = (a.p as Vector2).distance_to(b.p)
			var age: float = (now - b.t) / b.life
			if age >= 1.0 or len < 0.5:
				continue
			var v: float = len / maxf(1e-4, b.t - a.t)
			var al: float = HAIR.alpha * tip_k * (1.0 - age) * clampf((v - HAIR.speed[0]) / (HAIR.speed[1] - HAIR.speed[0]), 0.0, 1.0)
			if al < 0.02:
				continue
			draw_line(a.p, b.p, Color(Ink.INK, al), HAIR.width * (0.5 + 0.5 * (1.0 - age)) * (0.7 + 0.3 * tip_k), true)


## the striking end of a hitbox limb (a sword's point for "blade")
static func _tip(f: Dictionary, limb: String) -> Vector2:
	if limb == "blade":
		return Sword.blade_pts(f.R, f.sw, f.tw, 2)[0]
	return Attack.limb_chain(f.R, limb, 1)[0]


static func _weight(mv: Dictionary) -> int:
	return 3 if mv.get("kill", false) else int(mv.get("weight", 0))


func _impact(e: Dictionary) -> void:
	var mv: Dictionary = Moves.MOVES[e.move]
	var w := _weight(mv)
	var dir := Vector2(e.dir, 0.0)
	var p := Vector2(e.x, e.y) - dir * float(mv.r)   # on the surface they were struck on, not inside them
	var launch: Vector2 = e.launch
	if launch.length() > 30.0:
		dir = (dir * 0.5 + launch.normalized()).normalized()   # along where it sends them
	burst(p, dir, w)


## an ink impact at p along dir, weight w (0 light .. 3 kill): the star, spikes, drops and a camera kick (also the Divine
## General's hits, companions/general/general_view.gd)
func burst(p: Vector2, dir: Vector2, w: int) -> void:
	var spikes := []
	for i in SPIKES[w]:
		var back: bool = i >= SPIKES[w] - 1 - w / 2   # a couple thrown back the other way, shorter
		var a := dir.angle() + _rng.randf_range(-1.05, 1.05) + (PI if back else 0.0)
		var l: float = SPIKE_LEN[w] * _rng.randf_range(0.55, 1.0) * (0.5 if back else 1.0)
		spikes.append([a, l, SPIKE_W[w] * _rng.randf_range(0.7, 1.1), _rng.randf_range(0.0, 0.03)])
	var jag := []
	for i in STAR_POINTS[w]:
		jag.append(_rng.randf_range(0.7, 1.15))
	_impacts.append({ "p": p, "dir": dir, "w": w, "t": 0.0, "spikes": spikes, "life": IMPACT_LIFE[w], "jag": jag,
		"rot": _rng.randf() * TAU })
	var floor_y := Stage.floor_below(map, p.x, p.y) if not map.is_empty() else INF
	for i in DROPS[w]:
		if _drops.size() >= MAX_DROPS:
			_drops.pop_front()
		var a := dir.angle() + _rng.randf_range(-0.9, 0.9) - 0.25
		var v := Vector2.from_angle(a) * _rng.randf_range(160.0, 340.0 + 60.0 * w)
		_drops.append({ "p": p, "v": v, "r": _rng.randf_range(1.0, 2.0 + 0.6 * w), "t": 0.0, "floor": floor_y, "splat": -1.0 })
	if camera != null:
		camera.kick(dir, KICK[w])


## ink and grit thrown from p: n drops round the angle a (+- spread), at vmin..vmax px/s, up to rmax px across
func _spray(p: Vector2, a: float, spread: float, n: int, vmin: float, vmax: float, rmax: float) -> void:
	var floor_y := Stage.floor_below(map, p.x, p.y) if not map.is_empty() else INF
	for i in n:
		if _drops.size() >= MAX_DROPS:
			_drops.pop_front()
		var v := Vector2.from_angle(a + _rng.randf_range(-spread, spread)) * _rng.randf_range(vmin, vmax)
		_drops.append({ "p": p + Vector2(_rng.randf_range(-8.0, 8.0), 0.0), "v": v, "r": _rng.randf_range(0.9, rmax), "t": 0.0,
			"floor": floor_y, "splat": -1.0 })


## _spray in a colour: share = how many of the drops take it (the rest ink)
func spray_col(p: Vector2, a: float, spread: float, n: int, vmin: float, vmax: float, rmax: float, col: Color, share := 1.0) -> void:
	_spray(p, a, spread, n, vmin, vmax, rmax)
	if col != Ink.INK:
		for i in range(maxi(0, _drops.size() - n), _drops.size()):
			if _rng.randf() < share:
				_drops[i].c = col


func ko(e: Dictionary) -> void:
	_ko(e)


## a knock-out: a heavy spray of ink thrown in from the edge of the view they left by, redder the more damage they had,
## and a big jolt of the view inward (prototype blastSplash)
func _ko(e: Dictionary) -> void:
	var at: Vector2 = e.get("at", Vector2(e.x, e.y))
	var v: Rect2 = camera.view if camera != null else Rect2(0, 0, 1280, 720)
	var edge := Vector2(clampf(at.x, v.position.x, v.end.x), clampf(at.y, v.position.y, v.end.y))
	var n := Vector2.ZERO   # inward
	if at.x < v.position.x: n.x = 1.0
	elif at.x > v.end.x: n.x = -1.0
	if at.y < v.position.y: n.y = 1.0
	elif at.y > v.end.y: n.y = -1.0
	n = n.normalized() if n != Vector2.ZERO else Vector2.UP
	var red := 0.2 + 0.6 * clampf(float(e.get("damage", 0.0)) / Ragdoll.MAX_DAMAGE, 0.0, 1.0)
	for i in 70:
		if _drops.size() >= MAX_DROPS:
			_drops.pop_front()
		var big := i < 40
		var a := n.angle() + _rng.randf_range(-1.0, 1.0) * (1.0 if big else 1.3)
		var p := edge + Vector2(_rng.randf_range(-20.0, 20.0), _rng.randf_range(-20.0, 20.0))
		var vel := Vector2.from_angle(a) * (_rng.randf_range(300.0, 1100.0) if big else _rng.randf_range(200.0, 900.0)) + Vector2(0, -120)
		var floor_y := Stage.floor_below(map, p.x, p.y) if not map.is_empty() else INF
		_drops.append({ "p": p, "v": vel, "r": _rng.randf_range(1.2, 3.4) if big else _rng.randf_range(0.8, 1.8), "t": 0.0,
			"floor": floor_y, "splat": -1.0, "c": Ink.RED if _rng.randf() < red else Ink.INK })
	if camera != null:
		camera.kick(n, 10.0)


func _parry(e: Dictionary) -> void:
	var p := Vector2(e.x, e.y)
	var att: Dictionary = sim.fighters[e.by] if e.by < sim.fighters.size() else {}
	var back := Vector2(signf(att.x - p.x) if not att.is_empty() else 1.0, 0.0)
	for i in 9:
		_ticks.append({ "p": p, "a": back.angle() + _rng.randf_range(-1.2, 1.2), "len": _rng.randf_range(10.0, 22.0), "t": 0.0 })
	if camera != null:
		camera.kick(back, 2.0)


func _process(delta: float) -> void:
	for id in _trails.keys():
		var tr: Dictionary = _trails[id]
		if tr.dry >= 0.0:
			tr.dry += delta
			if tr.dry > TRAIL_DRY:
				_trails.erase(id)
	for im in _impacts:
		im.t += delta
	_impacts = _impacts.filter(func(im): return im.t < im.life + 0.05)
	for d in _drops:
		d.t += delta
		if d.splat < 0.0:
			d.v.y += 2200.0 * delta
			d.v *= pow(0.4, delta)
			var np: Vector2 = d.p + d.v * delta
			if np.y >= d.floor:
				np.y = d.floor
				d.splat = 0.0
				d.sx = clampf(absf(d.v.x) / 220.0, 0.6, 2.2)
			d.p = np
		else:
			d.splat += delta
	_drops = _drops.filter(func(d): return (d.splat < 0.0 and d.t < 1.2) or (d.splat >= 0.0 and d.splat < 0.9))
	for m in _motes:
		m.t += delta
	_motes = _motes.filter(func(m): return m.t < m.life)
	for k in _ticks:
		k.t += delta
	_ticks = _ticks.filter(func(k): return k.t < 0.16)
	queue_redraw()


func _draw() -> void:
	for id in _trails:
		_draw_trail(_trails[id])
	for id in _hair:
		var f = _fighter(id)
		if f != null:
			_draw_hair(f, _hair[id])
	for m in _motes:
		var f = _fighter(m.id)
		if f == null or f.R.is_empty():
			continue
		var tip: Vector2 = _tip(f, m.limb)
		var u: float = m.t / m.life
		var p: Vector2 = m.from.lerp(tip, u * u)
		var q: Vector2 = m.from.lerp(tip, minf(1.0, u * u + 0.18))
		_spike(q, p, m.r * 1.6, Color(Ink.INK, 0.9))
	for d in _drops:
		if d.splat < 0.0:
			var stretch := clampf(d.v.length() / 400.0, 1.0, 2.4)
			_blob(d.p, d.r, d.v.angle(), stretch, 1.0, 1.0, d.get("c", Ink.INK))
		else:
			var k: float = 1.0 - smoothstep(0.4, 0.9, d.splat)
			_blob(d.p + Vector2(0, -0.6), d.r * 1.15, 0.0, d.sx * 1.6, k * 0.85, 0.45, d.get("c", Ink.INK))
	for im in _impacts:
		_draw_impact(im)
	for k in _ticks:
		var u: float = k.t / 0.16
		var a := Vector2.from_angle(k.a)
		var p0: Vector2 = k.p + a * (6.0 + k.len * u)
		var p1: Vector2 = p0 + a * k.len * (1.0 - u)
		_spike(p0, p1, 2.6 * (1.0 - u * 0.6), Color(Ink.INK, 1.0 - u * u))


func _fighter(id: int):
	for f in sim.fighters:
		if f.id == id:
			return f
	return null


## the swing's swoosh: a brush stroke along the tip's path, solid ink at the head running out into dry bristle lanes at the
## tail. Once the strike is over the tail catches up with the head and it's gone.
func _draw_trail(tr: Dictionary) -> void:
	var n: int = tr.pts.size()
	if n < 2:
		return
	var cut: float = 0.0 if tr.dry < 0.0 else smoothstep(0.0, 1.0, tr.dry / TRAIL_DRY)   # the tail catching up
	var w: float = [12.0, 14.0, 17.0, 21.0][tr.w]
	for limb in tr.pts[0].size():
		var path := PackedVector2Array()
		for fr in tr.pts:
			path.append(fr[limb])
		if path[0].distance_to(path[n - 1]) < 10.0:
			continue
		path = Ink.catmull(path, 4)
		var m := path.size()
		var norms := PackedVector2Array()
		var hw := PackedFloat32Array()
		for i in m:
			var u := float(i) / (m - 1)   # 0 tail, 1 head
			var tan := (path[mini(i + 1, m - 1)] - path[maxi(i - 1, 0)]).normalized()
			norms.append(Vector2(-tan.y, tan.x))
			var v := clampf((u - cut) / maxf(0.001, 1.0 - cut), 0.0, 1.0)   # along what's left of it
			hw.append(w * 0.5 * pow(v, 0.7) * (1.0 - 0.7 * smoothstep(0.82, 1.0, u)) * (1.0 - 0.5 * cut) if u >= cut else 0.0)
		var solid := maxf(cut, 0.0) + (1.0 - cut) * 0.45   # the head half is solid ink...
		var left := PackedVector2Array()
		var right := PackedVector2Array()
		for i in m:
			if float(i) / (m - 1) >= solid:
				left.append(path[i] + norms[i] * hw[i])
				right.append(path[i] - norms[i] * hw[i])
		if left.size() >= 2:
			right.reverse()
			left.append_array(right)
			if Geometry2D.triangulate_polygon(left).size() > 0:
				draw_colored_polygon(left, Color(Ink.INK, 0.92))
		# ...the tail half runs out into bristle lanes, each breaking off at its own point
		for lane in 7:
			var off := -0.8 + lane * 0.8 / 3.0
			var hsh: int = (lane * 37 + tr.start * 11) % 7
			var start: float = cut + (solid - cut) * (0.15 + 0.6 * absf(off) + 0.04 * hsh)
			var pts := PackedVector2Array()
			for i in m:
				var u := float(i) / (m - 1)
				if u < start or u > solid + 0.04:
					continue
				pts.append(path[i] + norms[i] * hw[i] * off)
			if pts.size() >= 2:
				draw_polyline(pts, Color(Ink.INK, 0.9 - 0.3 * absf(off)), maxf(1.2, w * 0.13), true)


## the impact: a jagged ink star stabs out at the contact point and shrinks away into its points while longer spikes fly off
## along the hit
func _draw_impact(im: Dictionary) -> void:
	var w: int = im.w
	var u: float = clampf(im.t / im.life, 0.0, 1.0)
	var R: float = STAR_R[w]
	if u < 0.4:   # stabs out at once, then shrinks away into its points as the spikes fly off
		var size := 1.0 - smoothstep(0.08, 0.4, u)
		_star(im, R * (0.75 + 0.5 * u) * size, 0.4 + 0.25 * u, Ink.INK)
	for s in im.spikes:
		var t: float = im.t - s[3]
		if t <= 0.0:
			continue
		var v := clampf(t / im.life, 0.0, 1.0)
		var grow := 1.0 - pow(1.0 - minf(1.0, v / 0.3), 3.0)   # out fast...
		var fly := smoothstep(0.3, 1.0, v)                     # ...then the base chases the tip off
		var a := Vector2.from_angle(s[0])
		var r0: float = R * 0.7
		var p_tip: Vector2 = im.p + a * (r0 + s[1] * (grow + 0.35 * fly))
		var p_base: Vector2 = im.p + a * (r0 + s[1] * 1.3 * fly)
		if p_base.distance_to(p_tip) < 1.0:
			continue
		_spike(p_base, p_tip, s[2] * (1.0 - 0.5 * fly), Ink.INK)


## the impact's jagged star (its points longer along the hit): points out to r, in to r * ri between them
func _star(im: Dictionary, r: float, ri: float, col: Color) -> void:
	var pts := PackedVector2Array()
	var jag: Array = im.jag
	var n := jag.size()
	var d: Vector2 = im.dir
	for i in n * 2:
		var a: float = TAU * i / (n * 2) + im.rot
		var q := Vector2.from_angle(a)
		var rr: float = r
		if i % 2 == 0:
			rr *= jag[i / 2] * (1.0 + 0.45 * absf(q.dot(d)))
		else:
			rr *= ri
		pts.append(im.p + q * rr)
	draw_colored_polygon(pts, col)


## a tapered brush spike from a (thick) to b (a point)
func _spike(a: Vector2, b: Vector2, w: float, col: Color) -> void:
	var d := (b - a).normalized()
	var n := Vector2(-d.y, d.x) * w * 0.5
	var mid := a.lerp(b, 0.3)
	draw_colored_polygon(PackedVector2Array([a - n * 0.6, mid - n, b, mid + n, a + n * 0.6]), col)


## an ink blob, stretched along angle a
func _blob(p: Vector2, r: float, a: float, stretch: float, alpha_k: float, flat := 1.0, col := Ink.INK) -> void:
	var pts := PackedVector2Array()
	var ca := cos(a)
	var sa := sin(a)
	for i in 10:
		var t := TAU * i / 10.0
		var x := cos(t) * r * stretch
		var y := sin(t) * r * flat
		pts.append(p + Vector2(x * ca - y * sa, x * sa + y * ca))
	draw_colored_polygon(pts, Color(col, alpha_k))
