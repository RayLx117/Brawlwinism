extends Node2D
## Hit effects, drawn from sim events and the fighters' bodies (never changes the sim). Everything is ink on paper: no glows.
##   - the swing (fists, kicks, headbutt): thin, fading ink hairlines left by points along the live hitbox capsules (the
##     same look as the sword's; HAIR_LIMB), on the limbs as drawn; moves marked swing "split" (the jab, the split kick)
##     instead part the air: curved ink lines open from the fist or foot's front and stream back along its sides (SPLIT);
##   - the telegraph: on a kill blow's wind-up, ink motes are drawn in onto the striking limb;
##   - the impact: a brief ink splash at the contact point, like a drop landing in a puddle: a round splat pops out and
##     sinks away while a few round droplets leap off along the hit (SPLASH; no spikes). Kill blows splash bigger and white
##     lightning cracks branch out over the ink (BOLT).
##     Then ink drops flung from the contact point along the hit; a drop only ever stops on a real surface (a floor,
##     a platform from above, a wall or a ceiling) and splats flat along it, else it falls on out of sight. More drops the
##     heavier the hit (light, medium, heavy, kill); hits also kick the camera along the hit (camera_view.gd kick).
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
const FighterView = preload("res://characters/fighter/fighter_view.gd")
const Ink = preload("res://art/ink.gd")
const DebrisView = preload("res://fx/debris_view.gd")

const DROPS := [3, 5, 8, 14]            # impact drops for light, medium, heavy, kill
## the impact splash per weight (light, medium, heavy, kill): splat radius (px), life (s), droplets, how far they leap (px)
const SPLASH := { "r": [7.0, 8.5, 10.5, 16.0], "life": [0.11, 0.12, 0.14, 0.17], "beads": [4, 5, 6, 9], "leap": [12.0, 15.0, 19.0, 30.0] }
## a kill blow's lightning over the splash: main branches, their reach (share of the splat radius), forks per branch, life (s),
## how many times it re-strikes (a new crack each time), white core width (px) and its ink edge
const BOLT := { "n": 3, "reach": [1.4, 2.2], "forks": 1, "life": 0.12, "strikes": 2, "w": 1.6, "edge": 0.9 }
const DROP_FLY := 2.0                    # s a drop that never meets a surface keeps falling before it's dropped
const KICK := [1.5, 2.5, 4.0, 9.0]       # camera kick (px) along the hit
const MAX_DROPS := 260
## sword swing hairlines: n points from `from` (0 guard, 1 tip) along the blade; each line lasts a life picked in this range per
## swing (s), so they trail different lengths; width (px), alpha, speed (px/s) where a line starts to show / is at full
## strength, sub = samples per sim frame
const HAIR := { "n": 21, "from": 0.18, "life": [0.012, 0.09], "width": 0.9, "alpha": 0.42, "speed": [700.0, 1400.0], "sub": 3 }
## the same hairlines for fists, feet and the head: n points spread along each live hitbox capsule (its chain of joints, out to
## the capsule's end at the tip)
const HAIR_LIMB := { "n": 9, "life": [0.012, 0.09], "width": 0.9, "alpha": 0.42, "speed": [450.0, 1100.0], "sub": 3 }
## the air split: per live frame where the tip moves at least `speed` px/s, `lanes` lines a side open from the tip's front out
## to the capsule's side (gap past its radius, then `step` px between lanes) and stream back `back` of the frame's travel,
## flaring out `flare` px; each lasts `life` s, drifting outward as it fades; width, alpha of the inner lane
const SPLIT := { "speed": 350.0, "lanes": 3, "gap": 1.5, "step": 3.5, "back": [0.9, 0.55], "min_len": 12.0, "max_len": 46.0,
	"flare": 5.0, "drift": 7.0, "life": 0.13, "width": 1.4, "alpha": 0.75 }
const SHED := { "speed": 520.0, "rate": 1.0 / 16.0, "max": 3 }   # ink shed off a fast blade: from this tip speed, flecks per px

var sim: Dictionary
var map: Dictionary
var camera: RefCounted
var alpha := 1.0

var _rng := RandomNumberGenerator.new()
var _splashes := []   # impact splashes { p, dir, w, t, life, lump: [..], beads: [[angle, leap, r]], bolts: [[PackedVector2Array, w]] per strike }
var _drops := []       # { p, v, r, t, splat (-1 flying, else s since landing), n: the surface's way out, sx, c }
var _motes := []       # telegraph motes { from, id, limb, t, life }
var _ticks := []       # parry ticks { p, a, len, t }
var debris: Node2D     # stage debris (fx/debris_view.gd), drawn over the stage and the fighters
var _hair := {}        # fighter id -> { lines: [[{ p, t, life } or null, ...] per point], life: [per point], live, prev, tip, cfg }
var _splits := []     # air splits { strokes: [[PackedVector2Array, side normal, lane]], t, life }
var _limb_hair := {}   # fighter id -> the same for fists, feet and the head (prev: last frame's hitbox points)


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
	_limbs(f)
	if f.st == "attack" and not f.R.is_empty() and f.move != "" and Moves.MOVES[f.move].hitbox[0][0] != "blade":
		var mv: Dictionary = Moves.MOVES[f.move]
		if mv.get("tele", false) and f.mt < mv.startup - 2 and f.mt % 2 == 0:   # the telegraph: ink drawn in onto the limb
			for i in 3:
				var a := _rng.randf() * TAU
				var tip: Vector2 = _tip(f, mv.hitbox[0][0])
				_motes.append({ "from": tip + Vector2.from_angle(a) * _rng.randf_range(26.0, 44.0), "id": f.id,
					"limb": mv.hitbox[0][0], "t": 0.0, "life": _rng.randf_range(0.14, 0.22), "r": _rng.randf_range(1.0, 2.0) })


## a fist, foot or head strike's hairlines, once per sim frame: points along each live hitbox capsule leave fading lines,
## filled in between frames (straight lerp of the points)
func _limbs(f: Dictionary) -> void:
	var mv: Dictionary = Moves.MOVES[f.move] if f.st == "attack" and f.move != "" and not f.R.is_empty() else {}
	if mv.is_empty() or mv.hitbox[0][0] == "blade":
		var old: Dictionary = _limb_hair.get(f.id, {})
		if not old.is_empty():
			old.live = false
			old.prev = []
			old.tips = []
		return
	var h: Dictionary = _limb_hair.get(f.id, {})
	if h.is_empty():
		h = { "lines": [], "life": [], "live": false, "prev": [], "cfg": HAIR_LIMB }
		_limb_hair[f.id] = h
	var now: float = f.time / 60.0
	for L in h.lines:
		while not L.is_empty() and (L[0] == null or now - L[0].t > L[0].life):
			L.pop_front()
	var B: Dictionary = f.R.duplicate()
	FighterView._fit_arms(B)   # the limbs as drawn
	var cur := _capsule_pts(B, mv)
	var prev: Array = h.prev
	h.prev = cur
	var live: bool = f.mt >= mv.startup and f.mt < mv.startup + mv.active
	if mv.get("swing", "") == "split":
		var tips: Array = h.get("tips", [])
		var now_tips := []
		for hb in mv.hitbox:
			now_tips.append(Attack.limb_chain(B, hb[0], 2))
		h.tips = now_tips
		if live and tips.size() == now_tips.size():
			for i in now_tips.size():
				_split(tips[i][0], now_tips[i][0], now_tips[i][1], float(mv.r))
		h.live = live
		return
	if not live:
		h.live = false
		return
	if not h.live:   # a new strike: fresh lines (kept apart from the last one's) and a fresh life per point
		h.live = true
		if h.lines.size() != cur.size():
			h.lines = []
			for i in cur.size():
				h.lines.append([])
		else:
			for L in h.lines:
				if not L.is_empty():
					L.append(null)
		h.life = []
		for i in cur.size():
			h.life.append(_rng.randf_range(HAIR_LIMB.life[0], HAIR_LIMB.life[1]))
	if prev.size() == cur.size():   # in between this frame and the last
		for s_ in range(1, HAIR_LIMB.sub):
			var k: float = float(s_) / HAIR_LIMB.sub
			for i in cur.size():
				h.lines[i].append({ "p": (prev[i] as Vector2).lerp(cur[i], k), "t": now - (1.0 - k) / 60.0, "life": h.life[i] })
	for i in cur.size():
		h.lines[i].append({ "p": cur[i], "t": now, "life": h.life[i] })


## one frame of air parting round a striking tip that moved from `from` to `tip` (`base`: the next joint back): the lines
## open at the fist or foot's face and run back along the limb's sides, never out ahead of it
func _split(from: Vector2, tip: Vector2, base: Vector2, r: float) -> void:
	var mv := tip - from
	var sp := mv.length() * 60.0
	if sp < SPLIT.speed:
		return
	var d := (tip - base).normalized()   # along the limb, so the stream hugs it
	var n := Vector2(-d.y, d.x)
	var len: float = clampf(mv.length(), SPLIT.min_len, SPLIT.max_len)
	var strokes := []
	for side in [-1.0, 1.0]:
		for k in SPLIT.lanes:
			var o: float = r + SPLIT.gap + SPLIT.step * k
			var front: Vector2 = tip + n * side * (o * 0.35) - d * (r * 0.5 + k * 1.5)   # where the air splits, on the face
			var flank: Vector2 = tip + n * side * o - d * (r * 1.1 + k * 2.0)
			var back: float = len * lerpf(SPLIT.back[0], SPLIT.back[1], float(k) / maxf(1.0, SPLIT.lanes - 1))
			var tail: Vector2 = flank - d * back + n * side * SPLIT.flare * (1.0 + k * 0.5)
			var pts := PackedVector2Array()
			for j in 9:   # the bend round the front, then the stream back along the side
				var u := j / 8.0
				var a := front.lerp(flank, u)
				var b := flank.lerp(tail, u)
				pts.append(a.lerp(b, u))
			strokes.append([pts, n * side, k])
	_splits.append({ "strokes": strokes, "t": 0.0, "life": SPLIT.life * _rng.randf_range(0.85, 1.15) })


## HAIR_LIMB.n points spread evenly along each of a move's hitbox capsules, on bones B (the limbs as drawn): from the tip
## back along the joints the hitbox uses
static func _capsule_pts(B: Dictionary, mv: Dictionary) -> Array:
	var out := []
	for hb in mv.hitbox:
		var ch: Array = Attack.limb_chain(B, hb[0], hb[1])
		if ch.size() < 2:
			continue
		var path: Array = ch.duplicate()
		var total := 0.0
		for i in range(1, path.size()):
			total += (path[i] as Vector2).distance_to(path[i - 1])
		for j in HAIR_LIMB.n:
			var d: float = total * j / (HAIR_LIMB.n - 1)
			var i := 1
			while i < path.size() - 1 and d > (path[i] as Vector2).distance_to(path[i - 1]):
				d -= (path[i] as Vector2).distance_to(path[i - 1])
				i += 1
			var seg: float = maxf(1e-4, (path[i] as Vector2).distance_to(path[i - 1]))
			out.append((path[i - 1] as Vector2).lerp(path[i], clampf(d / seg, 0.0, 1.0)))
	return out


## a sword's hairlines and shed ink, once per sim frame (times are the fighter's own sim clock, in seconds)
func _blade(f: Dictionary) -> void:
	var h: Dictionary = _hair.get(f.id, {})
	if f.wpn == "" or f.R.is_empty():
		if not h.is_empty():
			_hair.erase(f.id)
		return
	if h.is_empty():
		h = { "lines": [], "life": [], "live": false, "prev": [], "tip": Vector2.INF, "cfg": HAIR }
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
			for i in n:
				var u: float = 0.45 + 0.55 * _rng.randf()
				_drop(guard.lerp(tip, u), vel * 0.12 * u + Vector2(_rng.randf_range(-25, 25), _rng.randf_range(-25, 25)),
					_rng.randf_range(0.35, 0.8))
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
	var cfg: Dictionary = h.cfg
	for i in h.lines.size():
		var L: Array = h.lines[i]
		var tip_k: float = 0.55 + 0.45 * (1.0 - float(i % cfg.n) / (cfg.n - 1)) if cfg == HAIR_LIMB else 0.55 + 0.45 * i / (cfg.n - 1)   # a touch stronger toward the tip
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
			var al: float = cfg.alpha * tip_k * (1.0 - age) * clampf((v - cfg.speed[0]) / (cfg.speed[1] - cfg.speed[0]), 0.0, 1.0)
			if al < 0.02:
				continue
			draw_line(a.p, b.p, Color(Ink.INK, al), cfg.width * (0.5 + 0.5 * (1.0 - age)) * (0.7 + 0.3 * tip_k), true)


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


## an ink impact at p along dir, weight w (0 light .. 3 kill): the drops and a camera kick (also the Divine General's hits,
## companions/general/general_view.gd)
func burst(p: Vector2, dir: Vector2, w: int) -> void:
	_splash(p, dir, w)
	for i in DROPS[w]:
		var a := dir.angle() + _rng.randf_range(-0.9, 0.9) - 0.25
		_drop(p, Vector2.from_angle(a) * _rng.randf_range(160.0, 340.0 + 60.0 * w), _rng.randf_range(1.0, 2.0 + 0.6 * w))
	if camera != null:
		camera.kick(dir, KICK[w])


## the impact splash at p (see SPLASH, BOLT)
func _splash(p: Vector2, dir: Vector2, w: int) -> void:
	var lump := []
	for i in 3:
		lump.append([_rng.randf_range(0.06, 0.16), _rng.randf() * TAU])
	var beads := []
	for i in SPLASH.beads[w]:
		var a := dir.angle() + _rng.randf_range(-1.3, 1.3)
		beads.append([a, SPLASH.leap[w] * _rng.randf_range(0.6, 1.1), _rng.randf_range(0.18, 0.32) * SPLASH.r[w]])
	var strikes := []
	if w == 3:
		for k in BOLT.strikes:
			strikes.append(_bolts(dir, SPLASH.r[w]))
	_splashes.append({ "p": p, "dir": dir, "w": w, "t": 0.0, "life": SPLASH.life[w], "lump": lump, "beads": beads,
		"bolts": strikes })


## one strike of lightning: BOLT.n jagged branches out from the centre (leaning along the hit), each with a few forks;
## points relative to the splash's centre, [points, width share] each
func _bolts(dir: Vector2, r: float) -> Array:
	var out := []
	for i in BOLT.n:
		var a := dir.angle() + TAU * (float(i) + _rng.randf_range(-0.3, 0.3)) / BOLT.n
		a = lerp_angle(a, dir.angle(), 0.25)
		var reach: float = r * _rng.randf_range(BOLT.reach[0], BOLT.reach[1])
		var pts := _crack(Vector2.from_angle(a) * r * 0.25, a, reach, 8)
		out.append([pts, 1.0])
		for k in BOLT.forks:
			var j := _rng.randi_range(1, pts.size() - 2)
			var fa := a + _rng.randf_range(0.5, 1.0) * (1.0 if _rng.randf() < 0.5 else -1.0)
			out.append([_crack(pts[j], fa, reach * _rng.randf_range(0.3, 0.45), 4), 0.6])
	return out


## a jagged line of n segments from p along angle a, len long
func _crack(p: Vector2, a: float, len: float, n: int) -> PackedVector2Array:
	var pts := PackedVector2Array([p])
	var d := Vector2.from_angle(a)
	var nrm := Vector2(-d.y, d.x)
	for i in n:
		var u := float(i + 1) / n
		pts.append(p + d * len * u + nrm * len * _rng.randf_range(-0.09, 0.09) * (1.0 if i < n - 1 else 0.4))
	return pts


## a flying ink drop (the oldest go once there are MAX_DROPS)
func _drop(p: Vector2, v: Vector2, r: float, col := Ink.INK) -> void:
	if _drops.size() >= MAX_DROPS:
		_drops.pop_front()
	_drops.append({ "p": p, "v": v, "r": r, "t": 0.0, "splat": -1.0, "c": col })


## the first stage surface the move from p to q meets: [where, its way out (normal)], or [] if none. Floors and platforms
## stop it from above only; walls and ceilings only when it's moving into them
func _surface_hit(p: Vector2, q: Vector2) -> Array:
	if map.is_empty():
		return []
	var g := Stage.geo(map)
	var best := 2.0
	var out := []
	var d := q - p
	if d.y > 0.0:
		for t in g.tops:
			var y: float = t[2]
			if p.y <= y and q.y >= y:
				var k := (y - p.y) / d.y
				var x := p.x + d.x * k
				if k < best and x >= t[0] and x <= t[1]:
					best = k
					out = [Vector2(x, y), Vector2.UP]
	elif d.y < 0.0:
		for c in g.ceilings:
			var y: float = c[2]
			if p.y >= y and q.y <= y:
				var k := (y - p.y) / d.y
				var x := p.x + d.x * k
				if k < best and x >= c[0] and x <= c[1]:
					best = k
					out = [Vector2(x, y), Vector2.DOWN]
	if d.x != 0.0:
		for f in g.faces:
			var x: float = f[0]
			if d.x * f[3] < 0.0 and (p.x - x) * (q.x - x) <= 0.0:
				var k := (x - p.x) / d.x
				var y := p.y + d.y * k
				if k < best and y >= f[1] and y <= f[2]:
					best = k
					out = [Vector2(x, y), Vector2(f[3], 0.0)]
	return out


## ink and grit thrown from p: n drops round the angle a (+- spread), at vmin..vmax px/s, up to rmax px across
func _spray(p: Vector2, a: float, spread: float, n: int, vmin: float, vmax: float, rmax: float) -> void:
	for i in n:
		var v := Vector2.from_angle(a + _rng.randf_range(-spread, spread)) * _rng.randf_range(vmin, vmax)
		_drop(p + Vector2(_rng.randf_range(-8.0, 8.0), 0.0), v, _rng.randf_range(0.9, rmax))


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
		var big := i < 40
		var a := n.angle() + _rng.randf_range(-1.0, 1.0) * (1.0 if big else 1.3)
		var p := edge + Vector2(_rng.randf_range(-20.0, 20.0), _rng.randf_range(-20.0, 20.0))
		var vel := Vector2.from_angle(a) * (_rng.randf_range(300.0, 1100.0) if big else _rng.randf_range(200.0, 900.0)) + Vector2(0, -120)
		_drop(p, vel, _rng.randf_range(1.2, 3.4) if big else _rng.randf_range(0.8, 1.8), Ink.RED if _rng.randf() < red else Ink.INK)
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
	for sp in _splits:
		sp.t += delta
	_splits = _splits.filter(func(sp): return sp.t < sp.life)
	for sp in _splashes:
		sp.t += delta
	_splashes = _splashes.filter(func(sp): return sp.t < sp.life)
	for d in _drops:
		d.t += delta
		if d.splat < 0.0:
			d.v.y += 2200.0 * delta
			d.v *= pow(0.4, delta)
			var np: Vector2 = d.p + d.v * delta
			var hit := _surface_hit(d.p, np)
			if hit.is_empty():
				d.p = np
			else:   # splat flat along the surface, spread by how fast it slid along it
				d.p = hit[0]
				d.n = hit[1]
				d.splat = 0.0
				var along := Vector2(-d.n.y, d.n.x)
				d.sx = clampf(absf(d.v.dot(along)) / 220.0, 0.6, 2.2)
		else:
			d.splat += delta
	_drops = _drops.filter(func(d): return (d.splat < 0.0 and d.t < DROP_FLY) or (d.splat >= 0.0 and d.splat < 0.9))
	for m in _motes:
		m.t += delta
	_motes = _motes.filter(func(m): return m.t < m.life)
	for k in _ticks:
		k.t += delta
	_ticks = _ticks.filter(func(k): return k.t < 0.16)
	queue_redraw()


func _draw() -> void:
	for sp in _splits:
		_draw_split(sp)
	for hd in [_hair, _limb_hair]:
		for id in hd:
			var f = _fighter(id)
			if f != null:
				_draw_hair(f, hd[id])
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
			var n: Vector2 = d.n
			_blob(d.p + n * 0.6, d.r * 1.15, n.angle() + PI / 2.0, d.sx * 1.6, k * 0.85, 0.45, d.get("c", Ink.INK))
	for sp in _splashes:
		_draw_splash(sp)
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


## an air split: each line tapers in at both ends, drifts outward and fades; the tail end dries away first
func _draw_split(sp: Dictionary) -> void:
	var u: float = sp.t / sp.life
	for st in sp.strokes:
		var pts: PackedVector2Array = st[0]
		var k: int = st[2]
		var off: Vector2 = (st[1] as Vector2) * SPLIT.drift * u
		var al: float = SPLIT.alpha * (1.0 - u) * (1.0 - 0.25 * k)
		var cut: int = int(floor(u * 0.7 * (pts.size() - 1)))   # the tail shortens toward the front
		var m := pts.size() - cut
		for j in range(1, m):
			var v := float(j) / (m - 1)
			var w: float = SPLIT.width * (1.0 - 0.3 * k) * sin(PI * clampf(v * 0.9 + 0.05, 0.0, 1.0)) * (1.0 - 0.4 * u)
			if w < 0.15:
				continue
			draw_line(pts[j - 1] + off * (j - 1) / (pts.size() - 1), pts[j] + off * j / (pts.size() - 1), Color(Ink.INK, al), w, true)


## the impact splash: the splat pops out fast and sinks back to nothing, its droplets leap out shrinking; lightning on top
func _draw_splash(sp: Dictionary) -> void:
	var u: float = sp.t / sp.life
	var w: int = sp.w
	var R: float = SPLASH.r[w]
	var grow := 1.0 - pow(1.0 - minf(1.0, u / 0.25), 3.0)   # out in the first quarter...
	var sink := 1.0 - smoothstep(0.35, 1.0, u)                # ...then it sinks away
	var r := R * grow * sink
	if r > 0.4:
		var pts := PackedVector2Array()
		for i in 18:
			var a := TAU * i / 18.0
			var k := 1.0
			for l in sp.lump:
				k += l[0] * sin(a * 3.0 + l[1])
			k *= 1.0 + 0.25 * maxf(0.0, Vector2.from_angle(a).dot(sp.dir))   # a little longer along the hit
			pts.append(sp.p + Vector2.from_angle(a) * r * k)
		draw_colored_polygon(pts, Color(Ink.INK, 0.95))
	var fly := 1.0 - pow(1.0 - u, 2.0)
	for b in sp.beads:
		var br: float = b[2] * (1.0 - u)
		if br < 0.3:
			continue
		var bp: Vector2 = sp.p + Vector2.from_angle(b[0]) * (R * 0.6 + b[1] * fly)
		_blob(bp, br, b[0], 1.0 + 0.8 * (1.0 - u), 0.95)
	if sp.bolts.is_empty() or u > BOLT.life / sp.life:
		return
	var strike: Array = sp.bolts[mini(sp.bolts.size() - 1, int(sp.t / (BOLT.life / sp.bolts.size())))]
	var fade := 1.0 - smoothstep(0.6, 1.0, sp.t / BOLT.life)
	for br in strike:
		var pts: PackedVector2Array = (br[0] as PackedVector2Array).duplicate()
		for i in pts.size():
			pts[i] += sp.p
		var bw: float = BOLT.w * br[1]
		draw_polyline(pts, Color(Ink.INK, fade), bw + BOLT.edge * 2.0, true)
		draw_polyline(pts, Color(1.0, 1.0, 1.0, fade), bw, true)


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
