extends Node2D
## Hit effects, drawn from sim events and the fighters' bodies (never changes the sim). Everything is ink on paper: no glows.
##   - the swing (fists, kicks, headbutt): thin, fading ink hairlines left by points along the live hitbox capsules (the
##     same look as the sword's; HAIR_LIMB), on the limbs as drawn; moves marked swing "split" (the jab, the split kick)
##     instead part the air: curved ink lines open from the fist or foot's front and stream back along its sides (SPLIT);
##   - the telegraph: on a kill blow's wind-up, ink motes are drawn in onto the striking limb;
##   - the impact: an ink splatter stamped at the contact point along the hit (Ray's pick, style E of
##     previews/impact-samples.png): a blot with a spatter of dots thrown out along the hit (a few back), spreading out fast and
##     vanishing (SPLAT.vanish); drawn at most SPLAT.alpha opaque, overlaps included (a CanvasGroup); kill blows stamp bigger with long streaks. Then ink drops flung from the contact point along the hit; a drop only ever stops on a real surface (a floor,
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

## the splatter stamp per weight (light, medium, heavy, kill): dots, reach (px), biggest dot (px), the blot (px), life (s),
## long streaks (every nth dot, 0 none); it spreads out over the first `spread` of its life and fades from `fade` on
const SPLAT := { "n": [12, 14, 18, 26], "reach": [26.0, 30.0, 36.0, 50.0], "rmax": [2.2, 2.4, 2.7, 3.2],
	"blot": [3.5, 4.0, 4.8, 6.0], "life": [0.12, 0.13, 0.16, 0.25], "streak": [0, 0, 0, 5], "spread": 0.3, "fade": 0.45,
	"alpha": 0.75, "vanish": "scatter" }
## how a stamp goes (from `fade` of its life on): "shrink" the dots shrink away, the outer ones first; "hollow" it empties
## from the inside out (a clear hole opens from the centre, eating the blot and the dots as it passes); "dry" each dot dries
## from its middle (a ring thinning to nothing); "scatter" the dots keep flying out along the hit as they shrink
const VANISHES := ["shrink", "hollow", "dry", "scatter"]
const DROPS := [3, 5, 8, 14]            # impact drops for light, medium, heavy, kill
const DROP_FLY := 2.0                    # s a drop that never meets a surface keeps falling before it's dropped
const KICK := [1.5, 2.5, 4.0, 9.0]       # camera kick (px) along the hit
const MAX_DROPS := 260
## No Scope's exit splat: drops (normal, the 360), the cone's half-angle, speeds (px/s), an upward toss (px/s), sizes (px)
## and a second, denser stamp blown out the back (dots, reach px, sizes px, life s)
const EXIT_SPLAT := { "n": [70, 95], "spread": 0.6, "v": [300.0, 1300.0], "lift": 260.0, "r": [1.4, 4.6],
	"dots": 40, "reach": 56.0, "dot_r": [1.5, 4.5], "life": 0.32 }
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
var _stamp_layer: Node2D   # draws the stamps inside a CanvasGroup, so their overlaps stay at SPLAT.alpha
var vanish: String = SPLAT.vanish   # (previews switch it)
var _stamps := []     # splatter stamps { p, w, t, life, dots: [[angle, dist, r]] }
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
	var group := CanvasGroup.new()
	group.self_modulate = Color(1, 1, 1, SPLAT.alpha)
	add_child(group)
	_stamp_layer = Layer.new()
	_stamp_layer.host = self
	group.add_child(_stamp_layer)


class Layer extends Node2D:
	var host
	func _draw() -> void:
		for st in host._stamps:
			host._draw_stamp(self, st)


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
			"snipe":
				if e.hit and not e.parried:
					_exit_splat(e)
	for f in sim.fighters:
		_track(f)


func _track(f: Dictionary) -> void:
	_blade(f)
	_limbs(f)
	if f.st == "attack" and not f.R.is_empty() and f.move != "" and not Moves.MOVES[f.move].hitbox.is_empty() \
			and Moves.MOVES[f.move].hitbox[0][0] != "blade":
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
	if mv.is_empty() or mv.hitbox.is_empty() or mv.hitbox[0][0] == "blade":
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
	var mv: Dictionary = Moves.MOVES[f.move] if f.st == "attack" and f.move != "" else {}
	var cur := [f.R.fa_hd, float(f.sw), float(f.tw), Effects.reach(f) * float(f.sl), Sword.level(mv, float(f.mt), float(f.sl), Effects.reach(f))]
	var prev: Array = h.prev
	h.prev = cur
	var blade: bool = not mv.is_empty() and not mv.hitbox.is_empty() and mv.hitbox[0][0] == "blade"
	# ink shed off the blade when it moves fast in an attack: small flecks from the outer half, carried a little along the swing
	var m := Sword.frame(f.R.fa_hd, f.sw, f.tw, cur[3], cur[4])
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
			samples.append([now - (1.0 - k) / 60.0, _hair_pts(hd, lerp_angle(prev[1], cur[1], k), lerpf(prev[2], cur[2], k), lerpf(prev[3], cur[3], k), (prev[4] as Vector3).lerp(cur[4], k))])
	samples.append([now, _hair_pts(cur[0], cur[1], cur[2], cur[3], cur[4])])
	for smp in samples:
		var pts: Array = smp[1]
		for i in pts.size():
			h.lines[i].append({ "p": pts[i], "t": smp[0], "life": h.life[i] })


static func _hair_pts(hand: Transform2D, w: float, tw: float, fs: float, lv := Vector3.ZERO) -> Array:
	var m := Sword.frame(hand, w, tw, fs, lv)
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
		return Sword.blade_pts(f.R, f.sw, f.tw, 2, f.sl)[0]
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
	var dots := []
	for i in SPLAT.n[w]:
		var a := dir.angle() + _rng.randf_range(-0.9, 0.9) + (PI if _rng.randf() < 0.15 else 0.0)
		dots.append([a, _rng.randf_range(4.0, SPLAT.reach[w]), _rng.randf_range(0.8, SPLAT.rmax[w])])
	_stamps.append({ "p": p, "w": w, "t": 0.0, "life": SPLAT.life[w], "dots": dots })
	for i in DROPS[w]:
		var a := dir.angle() + _rng.randf_range(-0.9, 0.9) - 0.25
		_drop(p, Vector2.from_angle(a) * _rng.randf_range(160.0, 340.0 + 60.0 * w), _rng.randf_range(1.0, 2.0 + 0.6 * w))
	if camera != null:
		camera.kick(dir, KICK[w])


## No Scope's round coming out of the target's back: a kill-sized stamp there and a big spray of drops on along the shot, landing
## on whatever surfaces it reaches (bigger still for the 360, a double jump before the shot)
func _exit_splat(e: Dictionary) -> void:
	var p := Vector2(e.ex, e.ey)
	var u := Vector2(e.ux, e.uy)
	burst(p, u, 3)
	var dots := []
	for i in EXIT_SPLAT.dots:
		dots.append([u.angle() + _rng.randf_range(-EXIT_SPLAT.spread, EXIT_SPLAT.spread), _rng.randf_range(6.0, EXIT_SPLAT.reach),
			_rng.randf_range(EXIT_SPLAT.dot_r[0], EXIT_SPLAT.dot_r[1])])
	_stamps.append({ "p": p + u * 6.0, "w": 3, "t": 0.0, "life": EXIT_SPLAT.life, "dots": dots })
	var n: int = EXIT_SPLAT.n[1 if e.trick else 0]
	for i in n:
		var a := u.angle() + _rng.randf_range(-EXIT_SPLAT.spread, EXIT_SPLAT.spread) * (0.35 + 0.65 * _rng.randf())
		var v := Vector2.from_angle(a) * _rng.randf_range(EXIT_SPLAT.v[0], EXIT_SPLAT.v[1]) + Vector2(0.0, -EXIT_SPLAT.lift * _rng.randf())
		_drop(p + u * _rng.randf_range(0.0, 10.0), v, _rng.randf_range(EXIT_SPLAT.r[0], EXIT_SPLAT.r[1]))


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
	for st in _stamps:
		st.t += delta
	_stamps = _stamps.filter(func(st): return st.t < st.life)
	if _stamp_layer != null:
		_stamp_layer.queue_redraw()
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
			_blob(d.p, d.r, d.v.angle(), stretch, SPLAT.alpha, 1.0, d.get("c", Ink.INK))
		else:
			var k: float = 1.0 - smoothstep(0.4, 0.9, d.splat)
			var n: Vector2 = d.n
			_blob(d.p + n * 0.6, d.r * 1.15, n.angle() + PI / 2.0, d.sx * 1.6, k * SPLAT.alpha, 0.45, d.get("c", Ink.INK))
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


## a splatter stamp onto ci (the stamp layer), solid ink (the group makes it see-through): the dots spread out to their
## spots fast, the further out the smaller, then it goes the `vanish` way
func _draw_stamp(ci: CanvasItem, st: Dictionary) -> void:
	var u: float = st.t / st.life
	var w: int = st.w
	var grow := 1.0 - pow(1.0 - minf(1.0, u / SPLAT.spread), 3.0)
	var v := clampf((u - SPLAT.fade) / (1.0 - SPLAT.fade), 0.0, 1.0)   # 0 .. 1 through the vanish
	var far: float = SPLAT.reach[w] * 1.2
	var hole := v * far * 1.15 if vanish == "hollow" else -1.0
	var out := 1.0 + 0.7 * v * v if vanish == "scatter" else 1.0
	var blot: float = SPLAT.blot[w] * grow
	match vanish:
		"shrink", "scatter":
			_ink_dot(ci, st.p, blot * (1.0 - v), 0.0)
		"hollow":
			_ink_dot(ci, st.p, blot, minf(hole, blot))
		"dry":
			_ink_dot(ci, st.p, blot, blot * v)
	for i in st.dots.size():
		var dt: Array = st.dots[i]
		var dist: float = dt[1] * grow * out
		var p: Vector2 = st.p + Vector2.from_angle(dt[0]) * dist
		var r: float = dt[2] * (1.2 - dt[1] * grow / far)
		var r_in := 0.0
		match vanish:
			"shrink":   # the outer dots go first
				var k := clampf(v * 1.6 - 0.6 * (1.0 - dt[1] / SPLAT.reach[w]), 0.0, 1.0)
				r *= 1.0 - k
			"scatter":
				r *= 1.0 - v
			"hollow":   # eaten as the hole passes
				r *= clampf((dist - hole) / 6.0, 0.0, 1.0) if hole > 0.0 else 1.0
			"dry":
				r_in = r * v
		var streak: bool = SPLAT.streak[w] > 0 and i % SPLAT.streak[w] == 0 and dist > 1.0
		if streak and (vanish != "hollow" or dist * 1.4 > hole):   # a long streak on past the dot
			var q: Vector2 = st.p + Vector2.from_angle(dt[0]) * dist * 1.4
			var base: Vector2 = p if vanish != "hollow" or hole < dist else st.p + Vector2.from_angle(dt[0]) * hole
			var sw := 1.4 * (1.0 - v if vanish != "hollow" else 1.0)
			var nrm := Vector2.from_angle(dt[0] + PI / 2.0) * sw
			if sw > 0.2 and base.distance_to(q) > 0.5:
				ci.draw_colored_polygon(PackedVector2Array([base - nrm, base + nrm, q]), Ink.INK)
		_ink_dot(ci, p, r, r_in)


## a solid ink dot of radius r, with a clear middle of radius r_in (a ring) when r_in > 0
static func _ink_dot(ci: CanvasItem, p: Vector2, r: float, r_in: float) -> void:
	if r <= 0.3 or r_in >= r - 0.15:
		return
	if r_in <= 0.05:
		ci.draw_circle(p, r, Ink.INK, true, -1.0, true)
	else:
		ci.draw_arc(p, (r + r_in) * 0.5, 0.0, TAU, maxi(10, int(r * 4.0)), Ink.INK, r - r_in, true)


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
