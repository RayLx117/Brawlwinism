extends RefCounted
## Kill blows: the body goes limp and flies with the hit, keeping its momentum, then rights itself mid-air or gets up off the
## floor. The torso leads (Ray, 2026-12-09): it turns its back into the flight and the head and limbs drag behind it, more the
## faster it flies. Only the torso and head meet the stage; a limb that reaches a floor or wall folds against it instead of
## propping the body up. It lands flat (a soft bounce only when fast), and a fast hit into a wall smashes it flat against it
## for a beat before it peels off. Every hard contact throws up debris in the surface's colours (Stage.debris). Damage only goes up (to 150%): the more damaged, the longer the ragdoll lasts
## (0.2 s undamaged, 1.5 s at max) and the harder kill blows launch you. Deaths come only from leaving the screen.

const T = preload("res://core/tuning.gd")
const Rig = preload("res://characters/rig.gd")
const Poses = preload("res://animations/poses.gd")
const Stage = preload("res://stages/stage.gd")

const MAX_DAMAGE := 150.0
const LAUNCH_GROW := 1.755   # how much damage adds to knockback: at max damage, launches are 1 + this times as strong
const GETUP := 0.45          # seconds from the end of the ragdoll to control: flat the first half, rolling upright the second
const MAX_FALL := 1600.0
const LEAD := 26.0           # the torso turning its back into the flight: spring per second^2 at full speed (700 px/s)...
const LEAD_DAMP := 5.0       # ...and its damping (the hit's own spin dies away into it)
const JOINT_K := 30.0        # the limbs: how hard each joint springs toward its pose (floppy)...
const JOINT_DAMP := 5.0      # ...and its damping
const NECK := [-0.9, 0.8]    # the head never bends further back / forward than this
const DRAG_SPEED := 900.0    # px/s: the head and limbs trail fully behind the torso from this speed
const FLOOR_BOUNCE := 450.0  # px/s down: faster than this a body bounces off a floor (softly), slower it lands flat
const FLOOR_E := 0.3         # ...keeping this share of its speed
const SPLAT := 450.0         # px/s into a wall: faster than this it smashes flat against it; slower it bounces off
const WALL_E := 0.3          # (a bounce keeps this share)
const SPLAT_HOLD := [9, 20]  # frames stuck flat on the wall: from a hit at SPLAT, growing with speed to this at 1500 px/s
const PEEL := Vector2(150.0, -60.0)   # px/s: it peels off the wall (away from it, up), tipping its top away
## the drag: the torso leads with its back, so the head, arms and legs trail out in front of the body, the body jackknifing
static var TRAIL := Poses.make({ "tl": 0.55, "hd": 0.5, "fa1": -1.3, "fa2": -0.3, "ba1": -1.0, "ba2": -0.4, "fl1": -1.0,
	"fl2": 0.5, "bl1": -0.7, "bl2": 0.6, "ff": 0.3, "bf": 0.3 })
## lying flat: the limbs along the body (an arm over the head, the other by the side, legs out), so nothing props it up
static var FLAT := Poses.make({ "tl": -0.05, "hd": -0.1, "fa1": -2.7, "fa2": -0.2, "ba1": 0.35, "ba2": -0.2, "fl1": -0.15,
	"fl2": 0.35, "bl1": 0.1, "bl2": 0.5, "ff": 0.3, "bf": 0.3 })
## smashed flat on a wall: straight, arms up over the head along it, legs hanging
static var SMASH := Poses.make({ "tl": 0.0, "hd": 0.05, "fa1": -2.6, "fa2": -0.3, "ba1": -2.85, "ba2": -0.3, "fl1": -0.25,
	"fl2": 0.3, "bl1": 0.3, "bl2": 0.4, "ff": 0.2, "bf": 0.2 })


static func rag_time(damage: float) -> float:
	return 0.2 + 1.3 * pow(minf(1.0, damage / MAX_DAMAGE), 1.2)


static func launch_scale(damage: float) -> float:
	return 1.0 + LAUNCH_GROW * pow(minf(1.0, damage / MAX_DAMAGE), 1.1)


## sim rng: a 32-bit xorshift, part of the game state (so rollback replays it exactly). Returns 0..1
static func rand(sim: Dictionary) -> float:
	var x: int = sim.rng
	x ^= (x << 13) & 0xFFFFFFFF
	x ^= x >> 17
	x ^= (x << 5) & 0xFFFFFFFF
	sim.rng = x
	return float(x) / 4294967296.0


static func _kick_joints(sim: Dictionary, f: Dictionary, amt: float) -> void:
	for k in Rig.KEYS:
		if k != "dx" and k != "sp":
			f.rag.pv[k] = float(f.rag.pv.get(k, 0.0)) + (rand(sim) - 0.5) * amt


static func start(sim: Dictionary, f: Dictionary, vx: float, vy: float, av: float, secs: float, down: bool) -> void:
	f.merge({ "st": "ragdoll", "st_t": 0, "move": "", "dash_t": 0, "slide_hold": false, "wall_slide": false, "flip": 0,
		"carry": false, "stun": 0, "parry_t": 0, "fastfall": false, "land_t": 0, "hurt": 0, "knocked": false, "chain": 0,
		"push_arm": "fa", "hit": [] }, true)
	f.rag = { "t": 0, "av": av, "pv": {}, "phase": "air", "left": T.F(secs), "down": down, "flat": NAN, "gt": 0 }
	_kick_joints(sim, f, 7.0)
	f.vx = vx
	f.vy = vy
	f.ground = false


static func step(sim: Dictionary, f: Dictionary, map: Dictionary) -> void:
	var dt := T.DT
	var g: Dictionary = f.rag
	g.t += 1
	g.left -= 1
	if g.phase == "ground" and not f.R.is_empty():   # slid off the edge (measured from the torso: the root swings round it)
		var c := core(f.R)
		var under_y := Stage.floor_below(map, f.x, c.get_center().y)
		if is_nan(under_y) or under_y - c.end.y > 40.0:
			g.phase = "air"
	# (on the floor, a slide still going finishes first: the get-up never cuts it dead)
	if g.left <= 0 and ((g.phase == "air" and not g.down) or (g.phase == "ground" and absf(f.vx) < 20.0)):
		g.phase = "recover" if g.phase == "air" else "getup"
		g.gt = 0
	if g.phase == "recover":   # snap upright mid-air and fall normally from there
		f.vy = minf(T.MAX_FALL, f.vy + T.GRAVITY * dt)
		f.x += f.vx * dt
		f.y += f.vy * dt
		f.vx *= pow(0.3, dt)
		var k := 1.0 - exp(-28.0 * dt)
		f.rot = wrapf(f.rot, -PI, PI) * (1.0 - k)
		_ease_pose(f, Poses.air(clampf(f.vy / 700.0, -1.0, 1.0), 0.0, 0.0), k)
		if absf(f.rot) < 0.08:
			f.rot = 0.0
			f.rag = {}
			f.st = "free"
			f.st_t = 0
			f.knocked = true   # drifting till they steer
			var under := Stage.floor_below(map, f.x, f.y - 8.0)
			if not is_nan(under) and f.y > under:
				f.y = under   # (righted just under a floor line: back on top, so the landing catches it)
		return
	if g.phase == "getup":   # lie there a beat, then roll upright into the stance, reaching it as control returns
		g.gt += 1
		var n := T.F(GETUP)
		var half := n / 2
		f.vx = 0.0
		f.vy = 0.0
		if g.gt <= half:   # still flat: the limbs settle (no actionable-looking pose before control returns)
			var flat := roundf((f.rot - PI / 2.0) / PI) * PI + PI / 2.0
			f.rot += (flat - f.rot) * (1.0 - exp(-20.0 * dt))
			_ease_pose(f, Poses.LIMP, 1.0 - exp(-6.0 * dt))
			if g.gt == half:
				g.rot0 = wrapf(f.rot, -PI, PI)
				g.pose0 = f.pose.duplicate()
		else:   # sit up off the back (knees tucked, a hand planted), then stand into the stance: a body getting up
			var u := float(g.gt - half) / float(n - half)
			var a: Dictionary = g.pose0
			var b: Dictionary = Poses.GETUP
			var r0: float = g.rot0
			var r1: float = g.rot0 * 0.45
			if u >= 0.5:
				a = Poses.GETUP
				b = Poses.idle(f.time * dt)
				r0 = r1
				r1 = 0.0
			var w := fmod(u, 0.5) * 2.0 if u < 1.0 else 1.0
			var sm := w * w * (3.0 - 2.0 * w)
			f.rot = lerpf(r0, r1, sm)
			for q in Rig.KEYS:
				f.pose[q] = lerpf(float(a[q]), float(b[q]), sm)
		if g.gt >= n:
			f.rag = {}
			f.st = "free"
			f.st_t = 0
			f.rot = 0.0
			var fy := Stage.floor_below(map, f.x, f.y - 8.0)
			f.y = fy if not is_nan(fy) else f.y
			f.ground = true
		return
	if g.phase == "wall":   # smashed flat on a wall: stuck a beat, sliding down a little, then it peels off
		g.wt -= 1
		f.vx = -float(g.wn) * 30.0   # (kept against the face; collide holds it there)
		f.vy = minf(f.vy + T.GRAVITY * 0.08 * dt, 60.0)
		f.y += f.vy * dt
		f.rot += (float(g.wrot) - f.rot) * (1.0 - exp(-30.0 * dt))
		g.av = 0.0
		if g.wt <= 0:
			g.phase = "air"
			f.vx = float(g.wn) * PEEL.x
			f.vy = PEEL.y
			var w: float = f.facing * f.rot   # (the body's turn on the screen)
			g.av = f.facing * float(g.wn) * signf(cos(w) if cos(w) != 0.0 else 1.0) * 2.5   # the top tips away from the wall
		_limbs(f, SMASH, 1.0, dt)
		return
	# flying: momentum is kept, only gravity acts
	f.vy = minf(MAX_FALL, f.vy + T.GRAVITY * dt)
	f.x += f.vx * dt
	f.y += f.vy * dt
	var sp := Vector2(f.vx, f.vy).length()
	if g.phase == "ground":   # skidding along the floor: barely any friction while limp (a knockdown slams down and stays put)
		# (a knockdown: about 50 px on its back, Ray's spec; a limp skid slows hard once its time is up, then gets up)
		var fr := 300.0 if g.down else (1400.0 if g.left <= 0 else 260.0)
		f.vx = maxf(0.0, f.vx - fr * dt) if f.vx > 0.0 else minf(0.0, f.vx + fr * dt)
		var flat := roundf((f.rot - PI / 2.0) / PI) * PI + PI / 2.0
		g.av += ((flat - f.rot) * 140.0 - g.av * 24.0) * dt   # (settles flat on its back or front at once, no rocking)
	elif g.down:   # knockdown: swept a quarter turn onto the back and held there till it lands
		if is_nan(g.flat):
			g.flat = f.rot + signf(g.av if g.av != 0.0 else -1.0) * PI / 2.0
		g.av += ((g.flat - f.rot) * 70.0 - g.av * 17.0) * dt   # (damped: lands flat, never rocks past it head first)
		if signf(g.flat - f.rot) != signf(g.flat - (f.rot + g.av * dt)):
			f.rot = g.flat   # (crossing flat this frame: stop on it)
			g.av = 0.0
	elif sp > 120.0:   # the torso leads: it turns its back into the flight, harder the faster it goes
		var err := wrapf(back_into(f, Vector2(f.vx, f.vy)) - f.rot, -PI, PI)
		g.av += (err * LEAD * minf(1.0, sp / 700.0) - g.av * LEAD_DAMP) * dt
	else:
		g.av *= pow(0.2, dt)
	f.rot += g.av * dt
	if g.phase == "ground":
		_limbs(f, FLAT, 1.0, dt)
	else:
		_limbs(f, TRAIL, minf(1.0, sp / DRAG_SPEED) * (0.35 if g.down else 1.0), dt)   # (a knockdown is swept, not flung)


## the body's turn (f.rot) that puts its back into a direction (the torso leading the flight)
static func back_into(f: Dictionary, v: Vector2) -> float:
	var w := v.angle() - Vector2(-f.facing, 0.0).angle()   # (the turn on the screen; the rig mirrors it for facing left)
	return wrapf(w * f.facing, -PI, PI) + roundf((f.rot - wrapf(w * f.facing, -PI, PI)) / TAU) * TAU


## the limbs: floppy springs toward a limp sprawl, `drag` (0..1) of the way to `pose` (the trail behind a flying torso, flat...)
static func _limbs(f: Dictionary, pose: Dictionary, drag: float, dt: float) -> void:
	var g: Dictionary = f.rag
	for q in Rig.KEYS:
		if q == "dx" or q == "sp":
			f.pose[q] *= 1.0 - minf(1.0, 10.0 * dt)
			continue
		var tgt: float = lerpf(Poses.LIMP[q], pose[q], drag)
		var v: float = g.pv.get(q, 0.0)
		v += (JOINT_K * (tgt - f.pose[q]) - JOINT_DAMP * v) * dt
		g.pv[q] = v
		f.pose[q] += v * dt
	if f.pose.hd < NECK[0] or f.pose.hd > NECK[1]:
		f.pose.hd = clampf(f.pose.hd, NECK[0], NECK[1])
		g.pv.hd = 0.0


static func _ease_pose(f: Dictionary, target: Dictionary, k: float) -> void:
	for q in Rig.KEYS:
		f.pose[q] += (target[q] - f.pose[q]) * k


## after the rig is built: only the torso and head meet walls and floors (the limbs fold against them, never prop the body up)
static func collide(sim: Dictionary, f: Dictionary, map: Dictionary) -> void:
	var g: Dictionary = f.rag
	if g.is_empty() or g.phase == "recover":
		return
	var box := core(f.R) if g.phase != "getup" else Rig.bounds(f.R)
	var moved := false
	if g.phase != "getup":
		for fc in Stage.geo(map).faces:
			var fx: float = fc[0]
			var n: int = fc[3]
			var mid := box.get_center().y
			if mid <= fc[1] + Stage.CLIFF_GRACE or mid >= fc[2]:
				continue
			var pen: float = (box.end.x - fx) if n < 0 else (fx - box.position.x)
			if pen <= 0.0 or (n < 0 and f.x >= fx) or (n > 0 and f.x <= fx):
				continue
			f.x += pen * n
			box.position.x += pen * n
			moved = true
			var into: float = -f.vx * n
			if into > 0.0 and g.phase != "wall":
				_impact(sim, f, Vector2(fx, mid), Vector2(n, 0), into)
				if into > SPLAT and not g.down:   # smashed flat against it
					g.phase = "wall"
					g.wn = n
					g.wx = fx
					g.wt = int(lerpf(SPLAT_HOLD[0], SPLAT_HOLD[1], clampf((into - SPLAT) / (1500.0 - SPLAT), 0.0, 1.0)))
					g.wrot = roundf(f.rot / PI) * PI   # (upright or upside down, back or front to the wall)
					f.rot += (float(g.wrot) - f.rot) * 0.7
					for q in Rig.KEYS:   # (slammed most of the way flat at once: the smash, not a slow settle)
						f.pose[q] += (float(SMASH[q]) - f.pose[q]) * 0.7
						g.pv[q] = 0.0
					f.vx = 0.0
					f.vy = minf(f.vy, 0.0) * 0.1
					g.av = 0.0
				else:
					f.vx = into * n * WALL_E
	# the floor under it: the first one below the middle of the body (drop-through platforms catch a limp body too)
	var fy := Stage.floor_below(map, f.x, box.get_center().y)
	if not is_nan(fy):
		var pen: float = box.end.y - fy
		if g.phase == "getup":
			f.y -= pen
			moved = true
		elif pen > 0.0:
			f.y -= pen
			moved = true
			if g.phase == "wall":   # slid down onto the floor
				g.phase = "ground"
				sim.events.append({ "type": "thud", "f": f.id, "x": f.x, "y": fy })
			elif f.vy > 0.0:
				if f.vy > FLOOR_BOUNCE and not g.down:   # (a knockdown slams flat: never bounces)
					_impact(sim, f, Vector2(f.x, fy), Vector2(0, -1), f.vy)
					f.vy = -f.vy * FLOOR_E
					g.phase = "air"
				else:
					if g.phase != "ground":
						sim.events.append({ "type": "thud", "f": f.id, "x": f.x, "y": fy })
						Stage.debris(sim, Vector2(f.x, fy), Vector2(0, -1), f.vy, "body")
					f.vy = 0.0
					g.phase = "ground"
	if moved:
		f.R = Rig.build(f.x, f.y, f.facing, f.pose, f.rot)
	# the limbs fold against what they meet
	if g.phase != "getup":
		if not is_nan(fy) and fy - box.end.y < 70.0:
			_fold(f, Vector2(f.x, fy), Vector2(0, -1))
		if g.phase == "wall":
			_fold(f, Vector2(g.wx, f.y), Vector2(g.wn, 0))


## the torso and head (what a limp body hits the stage with), a box round their shapes
static func core(R: Dictionary) -> Rect2:
	var x0 := 1e9
	var y0 := 1e9
	var x1 := -1e9
	var y1 := -1e9
	for bone in ["hips", "abdomen", "chest", "head"]:
		var m: Transform2D = R[bone]
		for p in Rig.PARTS[Rig.BONE_PARTS[bone]].hull:
			var w: Vector2 = m * p
			x0 = minf(x0, w.x); y0 = minf(y0, w.y); x1 = maxf(x1, w.x); y1 = maxf(y1, w.y)
	return Rect2(x0, y0, x1 - x0, y1 - y0)


const LIMBS := [["fa", "fa_lo", "fa_hd", "fa1", "fa2", "fa3"], ["ba", "ba_lo", "ba_hd", "ba1", "ba2", "ba3"],
	["fl", "fl_lo", "fl_ft", "fl1", "fl2", "ff"], ["bl", "bl_lo", "bl_ft", "bl1", "bl2", "bf"]]


## a limb past a surface (a point on it, n out of it) folds back onto it: the elbow / knee by the shoulder / hip, then the hand /
## foot by the elbow / knee, then by the wrist / ankle (a foot lying flat would point its sole into the floor); it stops
## springing that way
static func _fold(f: Dictionary, p0: Vector2, n: Vector2) -> void:
	for L in LIMBS:
		for j in 3:
			var key: String = L[3 + mini(j, 2)]
			var d0 := _depth(f.R, L, j, p0, n)
			if d0 <= 0.5:
				continue
			f.pose[key] += 0.1
			var d1 := _depth(Rig.build(f.x, f.y, f.facing, f.pose, f.rot), L, j, p0, n)
			f.pose[key] -= 0.1
			var slope := (d1 - d0) / 0.1
			if absf(slope) < 1.0:
				continue
			f.pose[key] += clampf(-d0 / slope, -0.8, 0.8)
			f.rag.pv[key] = 0.0
			f.R = Rig.build(f.x, f.y, f.facing, f.pose, f.rot)


## how far a limb is past a surface (px; 0 or less: clear of it): j 0 its elbow / knee, else the deepest point of its hand / foot
static func _depth(R: Dictionary, L: Array, j: int, p0: Vector2, n: Vector2) -> float:
	if j == 0:
		return -((R[L[1]] as Transform2D).origin - p0).dot(n)
	var m: Transform2D = R[L[2]]
	var d := -1e9
	for p in Rig.PARTS[Rig.BONE_PARTS[L[2]]].hull:
		d = maxf(d, -(m * p - p0).dot(n))
	return d


## a hard contact: a fresh jolt through the limbs, and debris off the surface
static func _impact(sim: Dictionary, f: Dictionary, at: Vector2, n: Vector2, v: float) -> void:
	_kick_joints(sim, f, 8.0 + v / 60.0)
	f.rag.av = f.rag.av * 0.6 + (rand(sim) - 0.5) * 4.0
	Stage.debris(sim, at, n, v, "body")
