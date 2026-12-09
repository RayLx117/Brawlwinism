extends RefCounted
## Attacks: starting one, each frame of it (string links, lunges, hops, floats), and its live hitbox.

const Rig = preload("res://characters/rig.gd")
const Moves = preload("res://weapons/fists/moves.gd")
const State = preload("res://characters/fighter/state.gd")


static func start(sim: Dictionary, f: Dictionary, id: String, dir: int) -> void:
	var mv: Dictionary = Moves.MOVES[id]
	var from_slide: bool = f.st == "slide"
	State.set_state(f, "attack")
	f.since_atk = 999
	f.move = id
	f.mt = 0
	f.mhit = []
	f.queued = false
	f.abuf = 0
	f.lunged = false
	f.hopped = false
	f.floated = false
	f.chain = int(mv.get("next", 0))
	f.push_arm = String(mv.get("push_arm", "fa"))
	if mv.get("turn", false) and dir != 0:
		f.facing = dir
	# the body as it is now: the first key flows out of it (an over-the-top swing unwinds the short way first)
	var from := {}
	for k in Rig.KEYS:
		var v: float = f.pose[k]
		if k in ["fa1", "ba1", "fl1", "bl1"]:
			if v > PI + 0.3:
				v -= TAU
			elif v < -PI - 0.3:
				v += TAU
		from[k] = v
	from["st"] = f.stretch
	f.mfrom = from
	f.pose = from.duplicate()
	f.pose.erase("st")
	if from_slide or mv.get("slide", false):
		f.slide_hold = true   # the body stays down at the slide's height while the foot flicks up
	if id == "dair":
		f.fastfall = false
		f.vy = minf(f.vy, float(mv.hang))
	f.flip = 0
	State.event(sim, "attack", f, { "move": id })


## one frame of an attack: chaining the string, lunges and hops, aerial floats, and the end
static func tick(sim: Dictionary, f: Dictionary, dir: int, down: bool) -> void:
	f.mt += 1
	var mv: Dictionary = Moves.MOVES[f.move]
	var t: int = f.mt
	if f.abuf > 0 and mv.has("link") and t >= mv.startup / 2:
		f.queued = true
		f.abuf = 0
	if f.queued and mv.has("link") and t >= mv.link and f.ground:
		var ctx := { "ground": true, "slide": false, "dash": false, "crouch": false, "dir": dir, "up": false, "down": down,
			"chain": f.chain }
		start(sim, f, Moves.pick(ctx), dir)
		return
	if t == mv.startup - 2:
		State.event(sim, "swing", f, { "move": f.move })
	if mv.has("hop") and not f.hopped and t >= mv.startup - 1:
		f.hopped = true
		if f.ground:
			f.vy = -float(mv.hop)
			f.ground = false
			f.coyote = 0
	if not f.floated and t >= mv.startup:
		f.floated = true
		if mv.has("float"):   # the flying kick drives you on toward its direction
			var fl: Array = mv.float
			var v: float = f.vx * f.facing
			f.vx = f.facing * maxf(v, minf(fl[1], v + fl[0]))
			if f.vy > 0.0:
				f.vy *= fl[2]
		if mv.has("float_up"):
			f.vy = minf(f.vy, float(mv.float_up))
		if mv.has("float_down"):
			f.vy = maxf(f.vy, float(mv.float_down))
		f.fastfall = false
	if t >= Moves.total(mv):
		State.set_state(f, "free")


## an attack that hit can be cancelled (jump, a tap of down, the chase dash) once its hit frames are over (moves with jc)
static func cancel_ok(f: Dictionary) -> bool:
	if f.st != "attack" or f.mhit.is_empty():
		return false
	var mv: Dictionary = Moves.MOVES[f.move]
	return mv.get("jc", false) and f.mt >= mv.startup + mv.active


## the live hitbox this frame: capsules along the striking parts, plus the path each tip swept since the last frame
static func hitbox(f: Dictionary) -> void:
	var mv: Dictionary = Moves.MOVES[f.move]
	if f.mt < mv.startup or f.mt >= mv.startup + mv.active:
		return
	var caps := []
	var r: float = mv.r
	for hb in mv.hitbox:
		var now := limb_chain(f.R, hb[0], hb[1])
		var before := limb_chain(f.R_prev, hb[0], hb[1]) if not f.R_prev.is_empty() else now
		for i in now.size() - 1:
			caps.append([now[i], now[i + 1], r])
		caps.append([before[0], now[0], r])   # the sweep
	f.hit = caps


## points along a limb, striking end first: fist > elbow > shoulder, or toe > ankle > knee > hip (n = how many)
static func limb_chain(R: Dictionary, limb: String, n: int) -> Array:
	var pts := []
	if limb[1] == "a":
		pts = [R[limb + "_hd"] * Rig.FIST_TIP, R[limb + "_lo"].origin, R[limb + "_up"].origin]
	else:
		var s := limb[0]
		pts = [R[s + "l_ft"] * Rig.TOE_TIP, R[s + "l_ft"].origin, R[s + "l_lo"].origin, R[s + "l_up"].origin]
	return pts.slice(0, n)
