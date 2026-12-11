extends RefCounted
## Kill blows: the body goes limp and flies with the hit, then rights itself mid-air or gets up off the floor. Damage only goes
## up (to 150%): the more damaged, the longer the ragdoll lasts (0.2 s undamaged, 1.5 s at max) and the harder kill blows
## launch you. Deaths come only from leaving the screen.
##
## The limp body is a skeleton of points (Ray, 2026-12-09): the torso is a rigid outline (pelvis, belly and chest, back and
## front, the neck), the head hangs off the neck, and the arms and legs are chains (elbow, wrist; knee, ankle, toe) hung off
## the shoulder and hips. Bones keep their lengths; joints keep to a body's range (elbows and knees bend one way, the hips,
## neck and ankles only so far) with a little muscle tone, so it's limp but never folds into itself. Every point meets the
## stage on its own: a contact bounces a little (only when it hits hard) and rubs with friction as hard as it hits (Coulomb:
## a glancing hit keeps most of its speed, a body on the floor slides to a stop), so a body tosses and turns off whatever
## touches first. In the air the limbs drag a little against the flight, so the torso leads. A kill blow flings it
## (fling.gd): nobody is left standing against a wall. Every hard contact throws debris off the surface (Stage.debris).
## Each frame the points become the rig's pose and turn (rot), so the body draws as always. All of it is sim state (f.rag):
## saved, restored and hashed like the rest.

const T = preload("res://core/tuning.gd")
const Rig = preload("res://characters/rig.gd")
const Poses = preload("res://animations/poses.gd")
const Stage = preload("res://stages/stage.gd")
const Fling = preload("res://animations/fling.gd")

const MAX_DAMAGE := 200.0   # the damage cap (a fighter's own cap, f.max_dmg, can differ: cards later)
const OVER := 50.0           # the last 50% of the cap: `full` (cap - OVER, 150%) is where launches top out as before...
const OVER_GAIN := 1.6       # ...and past it they grow exponentially: at the cap 1 + this times as strong again...
const OVER_K := 3.0          # ...along exp(K * share of the way) (higher: more of it saved for the very end)
const LAUNCH_GROW := 1.755   # how much damage adds to knockback: at full damage, launches are 1 + this times as strong
const KILL_MIN := 0.5        # kill blows only: at 0% they launch this share of their table numbers, growing to the same
const KILL_POW := 1.5        # 1 + LAUNCH_GROW at full damage along (damage / full) ^ this (a wide spread: 50% ~0.9, 100% ~1.7)
const LINEAR_KEYS := ["dx", "sp", "ly"]   # pose keys that are lengths, not angles
const STAND_EDGE := 14.0     # px: getting up, the feet come down at least this far in from the end of the floor
const GETUP := 0.45          # seconds from the end of the ragdoll to control: flat the first half, rolling upright the second
const MAX_FALL := 1600.0

# ---- the physics (Ray tunes these)
const SUB := 3               # sub-steps per frame...
const ITER := 4              # ...and constraint passes per sub-step near the stage...
const ITER_AIR := 2          # ...and in open air (nothing to push against: the bones settle quickly)
const BOUNCE_V := 260.0      # px/s into a surface: harder than this a point bounces...
const BOUNCE_E := 0.3        # ...keeping this share of it (WALL_E off a wall: it smacks into it)
const WALL_E := 0.12
const MU_HIT := 0.25         # friction on an impact (share of the hit's force: a glancing hit keeps ~80% of its speed)...
const MU_SLIDE := 0.55       # ...and while resting or sliding on a surface
const HIT_V := 200.0         # px/s into a surface: past this a contact counts as an impact
const DRAG := [0.0, 0.7, 1.6]   # per second: air drag on the torso, the head, the limbs (the torso leads, they trail)
const TONE := 0.035          # muscle tone: each sub-step a joint eases this share of the way to its limp angle
const PIN := 600.0           # px/s into a wall: harder than this the body is pinned flat on it...
const PIN_HOLD := [8, 18]    # ...for this many frames (growing with speed to 1500 px/s), sliding down slowly
const SKID_V := 80.0         # px/s: a body sliding along a surface faster than this kicks up dust (Stage.skid)...
const SKID_EVERY := 3        # ...every this many frames
const DEBRIS_V := 260.0      # px/s: an impact this hard throws debris
const SPINE_POSE := { "tl": 0.08, "hp": 0.0, "ab": 0.0, "ch": 0.0, "dx": 0.0, "sp": 0.0, "ly": 0.0 }   # the torso is rigid

# ---- the skeleton's points
enum { P, CB, CF, BB, BF, NK, HD, FE, FW, BE, BW, FK, FA, FT, BK, BA, BT, N_PTS }
## px (collision), sized to Ray's painted parts (2026-12-11; they are chunkier than the old vector body): the helmet round its
## painted middle (HEAD_C), knees and elbows the limbs' half-width, ankles down to the boot's sole, the fists
const RAD := [7.0, 6.0, 6.0, 5.0, 5.0, 8.0, 18.0, 6.0, 8.0, 6.0, 8.0, 7.0, 9.0, 4.0, 7.0, 9.0, 4.0]
const HEAD_C := Vector2(6.0, -19.5)   # the painted helmet's middle, head space (the head point sits here)
const MASS := [3.0, 3.0, 3.0, 3.0, 3.0, 2.0, 3.0, 1.0, 1.0, 1.0, 1.0, 1.5, 1.0, 0.5, 1.5, 1.0, 0.5]
const TORSO := [P, CB, CF, BB, BF, NK]
## each joint's moving points and what they hang off (fixed lists: nothing built while it runs)
const J_HEAD := [HD]
const J_FARM := [FE, FW]
const J_BARM := [BE, BW]
const J_FLEG := [FK, FA, FT]
const J_BLEG := [BK, BA, BT]
const J_FW := [FW]
const J_FE := [FE]
const J_BW := [BW]
const J_BE := [BE]
const J_FSHIN := [FA, FT]
const J_FK := [FK]
const J_BSHIN := [BA, BT]
const J_BK := [BK]
const J_FT := [FT]
const J_FA := [FA]
const J_BT := [BT]
const J_BA := [BA]
const IS_BODY := [true, true, true, true, true, true, false, false, false, false, false, false, false, false, false, false, false]
const INV_MASS := [1.0 / 3.0, 1.0 / 3.0, 1.0 / 3.0, 1.0 / 3.0, 1.0 / 3.0, 1.0 / 3.0, 1.0 / 3.0, 1.0, 1.0, 1.0, 1.0, 1.0 / 1.5, 1.0,
	2.0, 1.0 / 1.5, 1.0, 2.0]
const SLEEP_V := 12.0         # px/s: a body lying on the floor slower than this everywhere...
const SLEEP_AFTER := 8        # ...for this many frames stops being simulated (it can't move again until it gets up)
## joint ranges (rig angles, radians) and the limp angle muscle tone eases toward
const ELBOW := [-2.6, 0.0, -0.5]
const KNEE := [0.0, 2.5, 0.6]
const HIP := [-2.4, 1.0, -0.3]
const NECK := [-0.6, 1.0, 0.45]   # (the head slouches forward when limp in the air; once the body has hit the floor the neck
                                  # goes slack and the head stays wherever the landing threw it, until they get up)
const ANKLE := [-0.5, 1.0, 0.3]   # foot angle against the shin's
const SHOULDER := [-3.0, 0.9, 0.35]
const SHOULDER_B := [-3.0, 0.9, 0.65]   # (the back arm hangs a little further back)
const HIP_B := [-2.4, 1.0, 0.2]          # (the back leg trails a little)
const SHOULDER_TONE := 0.02   # (a weak pull of the arms toward hanging by the body)

static var _cal := {}
   # the skeleton at rest (worked out once from the rig: the same everywhere, never game state)


## a fighter's damage cap, and `full` damage: the cap less the last 50%
static func cap(f: Dictionary) -> float:
	return float(f.get("max_dmg", MAX_DAMAGE))


static func full(f: Dictionary) -> float:
	return cap(f) - OVER


## how long a ragdoll lasts: from damage alone (0.2 s at 0%, 1.5 s at full, on to about 2 s at the cap); nothing in the
## flight (bounces, walls, sliding) makes it longer
static func rag_time(damage: float, cp := MAX_DAMAGE) -> float:
	return 0.2 + 1.3 * pow(clampf(damage / (cp - OVER), 0.0, cp / (cp - OVER)), 1.2)


## how much harder a kill blow launches with damage: a wide spread up to full, then the last 50% on top (Ray, 2026-12-10)
static func kill_scale(damage: float, cp := MAX_DAMAGE) -> float:
	var fu := cp - OVER
	var base := KILL_MIN + (1.0 + LAUNCH_GROW - KILL_MIN) * pow(clampf(damage / fu, 0.0, 1.0), KILL_POW)
	return base * _over(damage, cp)


static func _over(damage: float, cp: float) -> float:
	var o := clampf((damage - (cp - OVER)) / OVER, 0.0, 1.0)
	return 1.0 + OVER_GAIN * (exp(OVER_K * o) - 1.0) / (exp(OVER_K) - 1.0)


static func launch_scale(damage: float, cp := MAX_DAMAGE) -> float:
	var fu := cp - OVER
	var base := 1.0 + LAUNCH_GROW * pow(minf(1.0, damage / fu), 1.1)
	return base * _over(damage, cp)


## sim rng: a 32-bit xorshift, part of the game state (so rollback replays it exactly). Returns 0..1
static func rand(sim: Dictionary) -> float:
	var x: int = sim.rng
	x ^= (x << 13) & 0xFFFFFFFF
	x ^= x >> 17
	x ^= (x << 5) & 0xFFFFFFFF
	sim.rng = x
	return float(x) / 4294967296.0


# ================================================================ the skeleton from the rig, and back
static func _spine(q: Dictionary) -> Dictionary:
	var p := q.duplicate()
	for k in SPINE_POSE:
		p[k] = SPINE_POSE[k]
	return p


## every point of the skeleton from a built rig
static func _points(R: Dictionary) -> Array:
	var pts := []
	pts.resize(N_PTS)
	pts[P] = (R.hips as Transform2D).origin
	pts[CB] = R.chest * Vector2(-11.0, -3.5)
	pts[CF] = R.chest * Vector2(12.0, -3.5)
	pts[BB] = R.abdomen * Vector2(-8.5, -6.5)
	pts[BF] = R.abdomen * Vector2(8.5, -6.5)
	pts[NK] = R.chest * Rig.NECK
	pts[HD] = R.head * HEAD_C
	pts[FE] = (R.fa_lo as Transform2D).origin
	pts[FW] = (R.fa_hd as Transform2D).origin
	pts[BE] = (R.ba_lo as Transform2D).origin
	pts[BW] = (R.ba_hd as Transform2D).origin
	pts[FK] = (R.fl_lo as Transform2D).origin
	pts[FA] = (R.fl_ft as Transform2D).origin
	pts[FT] = R.fl_ft * Rig.TOE_TIP
	pts[BK] = (R.bl_lo as Transform2D).origin
	pts[BA] = (R.bl_ft as Transform2D).origin
	pts[BT] = R.bl_ft * Rig.TOE_TIP
	return pts


## the skeleton at rest, facing right, upright, limbs hanging: the torso's shape, where the shoulder and hips sit on it, bone
## lengths, and the angles the rig adds along its chains
static func cal() -> Dictionary:
	if not _cal.is_empty():
		return _cal
	var q := _spine(Poses.LIMP)
	for k in ["fa1", "fa2", "ba1", "ba2", "fl1", "fl2", "bl1", "bl2", "ff", "bf", "hd", "fa3", "ba3"]:
		q[k] = 0.0
	var R := Rig.build(0.0, 0.0, 1, q, 0.0)
	var pts := _points(R)
	var o: Vector2 = pts[P]
	var rest := []
	for i in TORSO:
		rest.append(pts[i] - o)
	var pairs := []
	for a in TORSO.size():
		for b in range(a + 1, TORSO.size()):
			pairs.append([TORSO[a], TORSO[b], (rest[a] - rest[b]).length()])
	_cal = {
		"rest": rest, "pairs": pairs,
		"sh": R.chest * Rig.SHOULDER - o,                       # the shoulder (both arms)
		"hf": (R.fl_up as Transform2D).origin - o,                # the hips
		"hb": (R.bl_up as Transform2D).origin - o,
		"spine": SPINE_POSE.tl + SPINE_POSE.hp + SPINE_POSE.ab + SPINE_POSE.ch,   # the chest's turn on the body
		"head": HEAD_C.angle(),                                   # neck to the head point, in head space
		"toe": Rig.TOE_TIP.angle(),                               # ankle to toe, in foot space
		"ua": (pts[FE] - (R.chest * Rig.SHOULDER)).length(), "fa": (pts[FW] - pts[FE]).length(),
		"ul": (pts[FK] - (R.fl_up as Transform2D).origin).length(), "ll": (pts[FA] - pts[FK]).length(),
		"hd": (pts[HD] - pts[NK]).length(), "ft": (pts[FT] - pts[FA]).length(),
	}
	return _cal


## angles as the rig sees them: x mirrored for a fighter facing left
static func _ang(v: Vector2, facing: int) -> float:
	return atan2(v.y, v.x * facing)


## the torso's turn on screen (phi)
static func _phi(p: Array, facing: int) -> float:
	var r: Vector2 = cal().rest[TORSO.find(NK)]
	return (p[NK] - p[P]).angle() - Vector2(r.x * facing, r.y).angle()


## a point on the torso, from its rest offset
static func _anchor(p: Array, facing: int, phi: float, rest: Vector2) -> Vector2:
	return p[P] + Vector2(rest.x * facing, rest.y).rotated(phi)


## the pose and turn the points make (written into f.pose / f.rot, unwrapped against the last frame's so nothing spins round)
static func _to_pose(f: Dictionary) -> void:
	var c := cal()
	var p: Array = f.rag.p
	var fc: int = f.facing
	var phi := _phi(p, fc)
	var rot := phi * fc
	var chest := rot + float(c.spine)
	var sh := _anchor(p, fc, phi, c.sh)
	var hf := _anchor(p, fc, phi, c.hf)
	var hb := _anchor(p, fc, phi, c.hb)
	var out := {
		"hd": _ang(p[HD] - p[NK], fc) - chest - float(c.head),
		"fa1": _ang(p[FE] - sh, fc) - PI / 2.0 - chest, "fa2": _ang(p[FW] - p[FE], fc) - _ang(p[FE] - sh, fc),
		"ba1": _ang(p[BE] - sh, fc) - PI / 2.0 - chest, "ba2": _ang(p[BW] - p[BE], fc) - _ang(p[BE] - sh, fc),
		"fl1": _ang(p[FK] - hf, fc) - PI / 2.0 - rot, "fl2": _ang(p[FA] - p[FK], fc) - _ang(p[FK] - hf, fc),
		"bl1": _ang(p[BK] - hb, fc) - PI / 2.0 - rot, "bl2": _ang(p[BA] - p[BK], fc) - _ang(p[BK] - hb, fc),
		"ff": _ang(p[FT] - p[FA], fc) - rot - float(c.toe), "bf": _ang(p[BT] - p[BA], fc) - rot - float(c.toe),
	}
	for k in out:
		var prev: float = f.pose[k]
		f.pose[k] = prev + wrapf(out[k] - prev, -PI, PI)
	for k in SPINE_POSE:
		f.pose[k] = SPINE_POSE[k]
	f.pose.fa3 = -0.2
	f.pose.ba3 = -0.2
	f.rot = f.rot + wrapf(rot - f.rot, -PI, PI)
	f.vx = f.rag.v[P].x
	f.vy = f.rag.v[P].y


# ================================================================ start
static func start(sim: Dictionary, f: Dictionary, vx: float, vy: float, av: float, secs: float, down: bool) -> void:
	f.merge({ "st": "ragdoll", "st_t": 0, "move": "", "dash_t": 0, "slide_hold": false, "wall_slide": false, "flip": 0,
		"carry": false, "stun": 0, "parry_t": 0, "fastfall": false, "land_t": 0, "hurt": 0, "knocked": false, "chain": 0,
		"push_arm": "fa", "hit": [], "slide_k": 0.0, "stretch": 1.0 }, true)
	# the body as it is now (its torso straightened to the ragdoll's rigid one)...
	f.pose = _spine(f.pose)
	var R := Rig.build(f.x, f.y, f.facing, f.pose, f.rot)
	var p := _points(R)
	var com := Vector2.ZERO
	var m := 0.0
	for i in N_PTS:
		com += p[i] * MASS[i]
		m += MASS[i]
	com /= m
	# ...launched: the hit's speed, and its spin as a turn about the middle of the body (gentler on a knockdown)
	var w: float = av * f.facing * (0.45 if down else 0.6)
	var v := []
	for i in N_PTS:
		var r: Vector2 = p[i] - com
		v.append(Vector2(vx, vy) + Vector2(-r.y, r.x) * w)
	f.rag = { "t": 0, "left": T.F(secs), "down": down, "phase": "air", "gt": 0, "p": p, "v": v, "pin": 0,
		"pn": Vector2.ZERO, "touch": 0, "floor_n": 0, "landed": false }
	Fling.start(f.rag, com, Vector2(vx, vy), float(f.damage), full(f), cap(f), down)
	f.vx = vx
	f.vy = vy
	f.ground = false
	_to_pose(f)


# ================================================================ a frame
static func step(sim: Dictionary, f: Dictionary, map: Dictionary) -> void:
	var dt := T.DT
	var g: Dictionary = f.rag
	g.t += 1
	g.left -= 1
	if g.phase == "air" or g.phase == "ground" or g.phase == "wall":
		if g.get("still", 0) < SLEEP_AFTER:   # (asleep: lying still on the floor, nothing to work out)
			_physics(sim, f, map)
			var top := 0.0
			for q in g.v:
				top = maxf(top, (q as Vector2).length_squared())
			g.still = g.get("still", 0) + 1 if g.floor_n > 0 and top < SLEEP_V * SLEEP_V else 0
		var still: bool = (g.v[P] as Vector2).length() < 60.0 and (g.v[NK] as Vector2).length() < 80.0
		if g.left <= 0:   # time's up (by damage alone): on a floor, up off it; anywhere else, righted mid-air. A knockdown
			# (the headbutt's kind) waits to be on the floor first
			if g.floor_n >= 1:
				g.phase = "getup"
				g.gt = 0
			elif not g.down or g.left < -240:
				g.phase = "recover"
		return
	if g.phase == "recover":   # snap upright mid-air and fall normally from there (landing on a floor it reaches: it
		# finishes righting itself standing on it, never sinking through)
		var y0: float = f.y
		f.vy = minf(T.MAX_FALL, f.vy + T.GRAVITY * dt)
		f.x += f.vx * dt
		f.y += f.vy * dt
		f.vx *= pow(0.3, dt)
		if f.vy > 0.0:
			var land := Stage.landing(map, f.x, y0, f.y)
			if not is_nan(land):
				f.y = land
				f.vy = 0.0
				f.vx *= 0.5
		var k := 1.0 - exp(-28.0 * dt)
		f.rot = wrapf(f.rot, -PI, PI) * (1.0 - k)
		_ease_pose(f, Poses.air(clampf(f.vy / 700.0, -1.0, 1.0), 0.0, 0.0), k)
		if absf(f.rot) < 0.08:
			f.rot = 0.0
			_settle_angles(f, Poses.air(clampf(f.vy / 700.0, -1.0, 1.0), 0.0, 0.0))
			f.rag = {}
			f.st = "free"
			f.st_t = 0
			f.knocked = true   # drifting till they steer
			var under := Stage.floor_below(map, f.x, f.y - 8.0)
			if not is_nan(under) and f.y > under:
				f.y = under   # (righted just under a floor line: back on top, so the landing catches it)
		return
	if g.phase == "getup":   # lie there a beat as it fell, then roll upright into the stance, reaching it as control returns
		g.gt += 1
		var n := T.F(GETUP)
		var half := n / 2
		f.vx = 0.0
		f.vy = 0.0
		if g.gt <= half:   # still lying as it came to rest (no actionable-looking pose before control returns)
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
			for q in Rig.KEYS:   # (joint angles the short way round: a limb never whips through a whole turn)
				f.pose[q] = lerpf(float(a[q]), float(b[q]), sm) if q in LINEAR_KEYS else lerp_angle(float(a[q]), float(b[q]), sm)
		if g.gt >= n:
			f.rag = {}
			f.st = "free"
			f.st_t = 0
			f.rot = 0.0
			_settle_angles(f, Poses.idle(f.time * dt))
			f.x = g.get("sx", f.x)
			f.y = g.get("sy", f.y)   # (the floor it got up on: standing on it, never off its end)
			f.ground = true


static func _ease_pose(f: Dictionary, target: Dictionary, k: float) -> void:
	for q in Rig.KEYS:   # (angles the short way round)
		var d: float = target[q] - f.pose[q]
		f.pose[q] += (d if q in LINEAR_KEYS else wrapf(d, -PI, PI)) * k


## handing the body back to the animation: every joint angle put within a half turn of the pose it is heading for, so the
## animation's easing never swings a limb the long way round (the ragdoll's angles can be whole turns off)
static func _settle_angles(f: Dictionary, target: Dictionary) -> void:
	for q in Rig.KEYS:
		if not q in LINEAR_KEYS:
			f.pose[q] = float(target[q]) + wrapf(float(f.pose[q]) - float(target[q]), -PI, PI)


## one frame of the skeleton: sub-steps of gravity, drag, the bones and joints, the stage, then bounce and friction
static func _physics(sim: Dictionary, f: Dictionary, map: Dictionary) -> void:
	var g: Dictionary = f.rag
	var c := cal()
	var h := T.DT / SUB
	var p: Array = g.p
	var v: Array = g.v
	var fc: int = f.facing
	var best := {}   # the hardest impact this frame (for debris)
	var skid := {}   # the fastest the body slides along a surface this frame (for dust)
	var floor_hit := 0.0
	g.touch = 0
	g.floor_n = 0
	var pinned: bool = g.pin > 0
	if pinned:
		g.pin -= 1
	var flung: bool = g.fl.on   # the fling's ball decides where the body goes (fling.gd); the skeleton flops round it
	var impact := {}
	if flung:
		impact = Fling.step(sim, g, map, g.t)
	for s in SUB:
		var x0 := p.duplicate()
		var v0 := v.duplicate()
		var vin := []
		for i in N_PTS:
			var vi: Vector2 = v[i]
			vi.y += T.GRAVITY * h * (0.12 if pinned else 1.0)
			if pinned:
				vi -= (g.pn as Vector2) * 300.0 * h   # (pressed into the wall it hit)
			var d: float = DRAG[0] if IS_BODY[i] else (DRAG[1] if i == HD else DRAG[2])
			vi *= maxf(0.0, 1.0 - d * h)
			vi.y = minf(vi.y, MAX_FALL)
			vin.append(vi)
			p[i] = p[i] + vi * h
		var hit := []
		hit.resize(N_PTS)
		var near := _near(map, p, x0)   # (only the stage pieces this sub-step could reach)
		var blocks: Array = near[0]
		var plats: Array = near[1]
		var any := not blocks.is_empty() or not plats.is_empty()
		var iters := ITER if any else ITER_AIR
		for it in iters:
			_bones(p, fc, c)
			if it % 2 == 1 or it == iters - 1:   # (joint limits every other pass: they move little once in range)
				_joints(p, fc, c, it == iters - 1, not g.get("landed", false))
			if any:
				for i in N_PTS:
					var n := _stage(blocks, plats, p, x0, i)
					if n != Vector2.ZERO:
						hit[i] = n
		for it in (2 if any else 0):   # a hard landing can crush a joint past its range against the floor: open it back up,
			_bones(p, fc, c)             # then out of the stage again
			_joints(p, fc, c, false, not g.get("landed", false))
			for i in N_PTS:
				var n := _stage(blocks, plats, p, x0, i)
				if n != Vector2.ZERO:
					hit[i] = n
		for i in N_PTS:
			var nv: Vector2 = (p[i] - x0[i]) / h
			if hit[i] != null:
				var n: Vector2 = hit[i]
				var into: float = -(vin[i] as Vector2).dot(n)   # how hard it came in (px/s)
				var vn := nv.dot(n)
				var vt := nv - n * vn
				var e := WALL_E if absf(n.x) > 0.5 else BOUNCE_E
				var out := e * into if into > BOUNCE_V else clampf(vn, 0.0, maxf(0.0, -into))   # (a push out of it isn't a bounce)
				var jn := maxf(0.0, out + into)   # the push the surface gave it
				var mu := MU_HIT if into > HIT_V else MU_SLIDE
				if pinned and n.dot(g.pn) > 0.5:
					mu = 1.0
				var lt := vt.length()
				if lt > 0.0:
					vt *= maxf(0.0, 1.0 - mu * jn / lt)
				nv = vt + n * out
				g.touch += 1
				if IS_BODY[i] or i == HD:   # (dust comes off the trailing end of what's sliding, at its speed)
					var at: Vector2 = p[i] - n * RAD[i]
					if skid.is_empty():
						skid = { "at": at, "n": n, "vt": vt }
					else:
						if vt.length() > (skid.vt as Vector2).length():
							skid.vt = vt
						if at.dot(skid.vt) < (skid.at as Vector2).dot(skid.vt):
							skid.at = at
							skid.n = n
				if n.y < -0.5 and IS_BODY[i]:
					g.floor_n += 1
					floor_hit = maxf(floor_hit, into)
				if into > DEBRIS_V and (best.is_empty() or into > best.v):
					best = { "at": p[i] - n * RAD[i], "n": n, "v": into, "vt": vt }
			v[i] = nv
		# the bones and the stage only ever take energy away: whatever the solve added is taken back off (moving with the body)
		var ke0 := 0.0
		var ke1 := 0.0
		var mom := Vector2.ZERO
		var m := 0.0
		for i in N_PTS:
			# (the energy it had, plus what it gained falling: resting on the floor gains nothing)
			ke0 += MASS[i] * ((v0[i] as Vector2).length_squared() + 2.0 * T.GRAVITY * (p[i].y - x0[i].y))
			mom += (v[i] as Vector2) * MASS[i]
			m += MASS[i]
		var vc := mom / m
		for i in N_PTS:
			ke1 += MASS[i] * (v[i] as Vector2).length_squared()
		ke0 = maxf(ke0, 0.0)
		if ke1 > ke0 and ke1 > 0.0:
			var rel := 0.0
			for i in N_PTS:
				rel += MASS[i] * ((v[i] as Vector2) - vc).length_squared()
			var over := ke1 - ke0   # (shrink the spin and wobble first, then the whole body's speed)
			if rel > over and rel > 0.0:
				var k := sqrt((rel - over) / rel)
				for i in N_PTS:
					v[i] = vc + ((v[i] as Vector2) - vc) * k
			else:
				var k2 := sqrt(ke0 / ke1)
				for i in N_PTS:
					v[i] = (v[i] as Vector2) * k2
	if flung:
		_follow(g, p, v, map, fc, c)
		best = impact
	if not skid.is_empty() and (skid.vt as Vector2).length() > SKID_V and g.t - int(g.get("skid_t", -99)) >= SKID_EVERY:
		g.skid_t = g.t   # (the first puff comes the frame it starts sliding)
		Stage.skid(sim, skid.at, skid.n, skid.vt, "body")
	if not best.is_empty():
		Stage.debris(sim, best.at, best.n, best.v, "body", best.vt)
	if floor_hit > 150.0 and g.phase == "air":
		sim.events.append({ "type": "thud", "f": f.id, "x": p[P].x, "y": p[P].y })
	if g.floor_n > 0:
		g.landed = true
	g.phase = "wall" if g.pin > 0 else ("ground" if g.floor_n > 0 else "air")
	_to_pose(f)


## the skeleton follows the fling's ball: moved and sped so its centre is the ball's (its limbs keep their own swing round
## it), then any point that ends up in the stage is pushed back out, the bones kept
static func _follow(g: Dictionary, p: Array, v: Array, map: Dictionary, fc: int, c: Dictionary) -> void:
	var com := Vector2.ZERO
	var vc := Vector2.ZERO
	var m := 0.0
	for i in N_PTS:
		com += (p[i] as Vector2) * MASS[i]
		vc += (v[i] as Vector2) * MASS[i]
		m += MASS[i]
	var dp: Vector2 = g.fl.c - com / m
	var dv: Vector2 = g.fl.v - vc / m
	var was := p.duplicate()
	for i in N_PTS:
		p[i] = (p[i] as Vector2) + dp
		v[i] = (v[i] as Vector2) + dv
	var near := _near(map, p, was)
	var plats := []   # a drop-through platform holds the skeleton only where the ball is on it (else the ball, gone
	for pl in near[1]:   # through it, and the points caught on top would tear the body apart between them)
		if (g.fl.c as Vector2).y <= float(pl[2]) - float(Fling.FLING.r) + 1.0:
			plats.append(pl)
	near[1] = plats
	for it in 3:   # (the bones settled again round anything pushed out)
		for i in N_PTS:
			_stage(near[0], near[1], p, was, i)
		_bones(p, fc, c)
	for i in N_PTS:
		_stage(near[0], near[1], p, was, i)


## bone lengths: the rigid torso, the head on the neck, the limbs on the shoulder and hips and along themselves
static func _bones(p: Array, fc: int, c: Dictionary) -> void:
	_rigid(p, fc, c)
	_link(p, NK, HD, c.hd)
	var phi := _phi(p, fc)
	var sh := _anchor(p, fc, phi, c.sh)
	_hang(p, sh, FE, c.ua, [CB, CF, NK])
	_hang(p, sh, BE, c.ua, [CB, CF, NK])
	_hang(p, _anchor(p, fc, phi, c.hf), FK, c.ul, [P, BB, BF])
	_hang(p, _anchor(p, fc, phi, c.hb), BK, c.ul, [P, BB, BF])
	_link(p, FE, FW, c.fa)
	_link(p, BE, BW, c.fa)
	_link(p, FK, FA, c.ll)
	_link(p, BK, BA, c.ll)
	_link(p, FA, FT, c.ft)
	_link(p, BA, BT, c.ft)


## the torso is rigid: its points are put back in their shape, turned and placed to fit where they are (the best-fit turn about
## their mass centre: it moves as a whole exactly as its points pushed it, so nothing is gained or lost)
static func _rigid(p: Array, fc: int, c: Dictionary) -> void:
	var rest: Array = c.rest
	var cm := Vector2.ZERO
	var rm := Vector2.ZERO
	var m := 0.0
	var n := TORSO.size()
	for k in n:
		var w: float = MASS[TORSO[k]]
		var r: Vector2 = rest[k]
		cm += (p[TORSO[k]] as Vector2) * w
		rm += Vector2(r.x * fc, r.y) * w
		m += w
	cm /= m
	rm /= m
	var sc := 0.0
	var cs := 0.0
	for k in n:
		var w: float = MASS[TORSO[k]]
		var r: Vector2 = rest[k]
		var a := Vector2(r.x * fc, r.y) - rm
		var b: Vector2 = (p[TORSO[k]] as Vector2) - cm
		cs += a.dot(b) * w
		sc += a.cross(b) * w
	var ang := atan2(sc, cs)
	for k in n:
		var r: Vector2 = rest[k]
		p[TORSO[k]] = cm + (Vector2(r.x * fc, r.y) - rm).rotated(ang)


## two points held a bone's length apart, each moving by its share (the heavier moves less: nothing is gained or lost)
static func _link(p: Array, a: int, b: int, L: float) -> void:
	var d: Vector2 = p[b] - p[a]
	var l := d.length()
	if l < 0.0001:
		return
	var wa: float = INV_MASS[a]
	var wb: float = INV_MASS[b]
	var corr: Vector2 = d * ((l - L) / (l * (wa + wb)))
	p[a] = p[a] + corr * wa
	p[b] = p[b] - corr * wb


## a limb's root bone off a point on the torso (the shoulder, a hip): the limb and the torso round it share the pull
static func _hang(p: Array, at: Vector2, b: int, L: float, torso: Array) -> void:
	var d: Vector2 = p[b] - at
	var l := d.length()
	if l < 0.0001:
		return
	var mt := 0.0
	for i in torso:
		mt += MASS[i]
	var wb: float = INV_MASS[b]
	var wt := 1.0 / mt
	var corr: Vector2 = d * ((l - L) / (l * (wt + wb)))
	p[b] = p[b] - corr * wb
	for i in torso:
		p[i] = p[i] + corr * wt


## the joints keep to a body's range, with a little tone toward limp (the last pass only: the bones get the final say)
static func _joints(p: Array, fc: int, c: Dictionary, tone: bool, neck_tone: bool) -> void:
	var phi := _phi(p, fc)
	var rot := phi * fc
	var chest := rot + float(c.spine)
	var sh := _anchor(p, fc, phi, c.sh)
	var k := TONE if tone else 0.0
	var turned := false   # (did the torso turn: then the limbs' roots moved)
	turned = _hinge(p, fc, p[NK], J_HEAD, TORSO, chest + float(c.head), NECK, k if neck_tone else 0.0) or turned
	# shoulders: loose (up over the head in front), but an arm never swings far behind the back; a weak pull to hang by the body
	turned = _hinge(p, fc, sh, J_FARM, TORSO, chest + PI / 2.0, SHOULDER, SHOULDER_TONE if tone else 0.0) or turned
	turned = _hinge(p, fc, sh, J_BARM, TORSO, chest + PI / 2.0, SHOULDER_B, SHOULDER_TONE if tone else 0.0) or turned
	turned = _hinge(p, fc, _anchor(p, fc, phi, c.hf), J_FLEG, TORSO, rot + PI / 2.0, HIP, k * 0.5) or turned
	turned = _hinge(p, fc, _anchor(p, fc, phi, c.hb), J_BLEG, TORSO, rot + PI / 2.0, HIP_B, k * 0.5) or turned
	if turned:
		phi = _phi(p, fc)
	sh = _anchor(p, fc, phi, c.sh)
	var hf := _anchor(p, fc, phi, c.hf)
	var hb := _anchor(p, fc, phi, c.hb)
	_hinge(p, fc, p[FE], J_FW, J_FE, _ang(p[FE] - sh, fc), ELBOW, k)
	_hinge(p, fc, p[BE], J_BW, J_BE, _ang(p[BE] - sh, fc), ELBOW, k)
	_hinge(p, fc, p[FK], J_FSHIN, J_FK, _ang(p[FK] - hf, fc), KNEE, k)
	_hinge(p, fc, p[BK], J_BSHIN, J_BK, _ang(p[BK] - hb, fc), KNEE, k)
	var a0 := float(c.toe) - PI / 2.0   # (a foot at rest against a hanging shin)
	_hinge(p, fc, p[FA], J_FT, J_FA, _ang(p[FA] - p[FK], fc) + a0, ANKLE, k)
	_hinge(p, fc, p[BA], J_BT, J_BA, _ang(p[BA] - p[BK], fc) + a0, ANKLE, k)


## keep the angle of `kids` (the first one's, from `at`, against `base`, as the rig measures it) in [lo, hi], easing `tone`
## of the way toward the limp angle. The limb turns one way and the body it hangs off (`parent`) the other, each by its
## share (the heavier turns less), so a joint at its limit passes the push on instead of making speed from nothing.
## Returns whether it moved anything
static func _hinge(p: Array, fc: int, at: Vector2, kids: Array, parent: Array, base: float, rng: Array, tone: float) -> bool:
	var rel := wrapf(_ang(p[kids[0]] - at, fc) - base, -PI, PI)
	var want := clampf(rel, rng[0], rng[1])
	if tone > 0.0:
		want += (rng[2] - want) * tone
	var d := want - rel
	if absf(d) < 0.00001:
		return false
	var ik := 0.0
	var ip := 0.0
	for i in kids:
		ik += MASS[i] * (p[i] - at).length_squared()
	for i in parent:
		ip += MASS[i] * (p[i] - at).length_squared()
	var share := ip / (ik + ip) if ip > 0.0 else 1.0
	var moved := Vector2.ZERO
	var m := 0.0
	for i in kids:
		var q: Vector2 = at + (p[i] - at).rotated(d * fc * share)
		moved += (q - p[i]) * MASS[i]
		m += MASS[i]
		p[i] = q
	for i in parent:
		var q: Vector2 = at + (p[i] - at).rotated(-d * fc * (1.0 - share))
		moved += (q - p[i]) * MASS[i]
		m += MASS[i]
		p[i] = q
	moved /= m   # (and the two together stay where they were: a joint never moves the body as a whole)
	for i in kids:
		p[i] = p[i] - moved
	for i in parent:
		p[i] = p[i] - moved
	return true


## the blocks and platforms near enough the body (where it was and is, plus its reach) to touch it this sub-step
static func _near(map: Dictionary, p: Array, x0: Array) -> Array:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in N_PTS:
		lo = lo.min(p[i]).min(x0[i])
		hi = hi.max(p[i]).max(x0[i])
	lo -= Vector2(40.0, 40.0)   # (more than any point's radius, plus how far the bones can shift it in a sub-step)
	hi += Vector2(40.0, 40.0)
	var blocks := []
	for b in map.blocks:
		if b[0] < hi.x and b[2] > lo.x and b[1] < hi.y and b[3] > lo.y:
			blocks.append(b)
	var plats := []
	for pl in map.get("platforms", []):
		if pl[0] < hi.x and pl[1] > lo.x and pl[2] < hi.y and pl[2] > lo.y:
			plats.append(pl)
	return [blocks, plats]


## a point against the stage: pushed out of any block it's in (out the face it came in by) or up onto a platform it fell
## onto. Returns the face's normal, or zero
static func _stage(blocks: Array, plats: Array, p: Array, x0: Array, i: int) -> Vector2:
	var r: float = RAD[i]
	var q: Vector2 = p[i]
	var was: Vector2 = x0[i]
	var hit := Vector2.ZERO
	for b in blocks:
		var ex0: float = b[0] - r
		var ey0: float = b[1] - r
		var ex1: float = b[2] + r
		var ey1: float = b[3] + r
		if q.x <= ex0 or q.x >= ex1 or q.y <= ey0 or q.y >= ey1:
			continue
		var side := -1
		if was.y <= ey0 + 0.01:
			side = 0
		elif was.y >= ey1 - 0.01:
			side = 1
		elif was.x <= ex0 + 0.01:
			side = 2
		elif was.x >= ex1 - 0.01:
			side = 3
		else:   # (already inside: out the nearest face)
			var pens := [q.y - ey0, ey1 - q.y, q.x - ex0, ex1 - q.x]
			side = pens.find(pens.min())
		if side == 0:
			q.y = ey0
			hit = Vector2(0, -1)
		elif side == 1:
			q.y = ey1
			hit = Vector2(0, 1)
		elif side == 2:
			q.x = ex0
			hit = Vector2(-1, 0)
		else:
			q.x = ex1
			hit = Vector2(1, 0)
	for pl in plats:
		if q.x >= pl[0] and q.x <= pl[1] and was.y + r <= pl[2] + 0.01 and q.y + r > pl[2]:
			q.y = pl[2] - r
			hit = Vector2(0, -1)
	p[i] = q
	return hit


# ================================================================ after the rig is built
## the drawn body is placed on the skeleton (its pelvis on the pelvis point); while getting up it stays on the floor
static func collide(sim: Dictionary, f: Dictionary, map: Dictionary) -> void:
	var g: Dictionary = f.rag
	if g.is_empty():
		return
	if g.phase == "recover":   # righting itself: the turning body never dips into a floor under it
		var rb := Rig.bounds(f.R)
		var ry := Stage.floor_below(map, f.x, rb.get_center().y)
		if not is_nan(ry) and rb.end.y > ry:
			f.y -= rb.end.y - ry
			f.R = Rig.build(f.x, f.y, f.facing, f.pose, f.rot)
		return
	if g.phase == "getup":   # on the floor it lies on: the body eases (never snaps) to rest on it, and slides in from the
		# end of it to where it can stand (lying over the edge, it gets up on the floor, not off it)
		var box := Rig.bounds(f.R)
		if not g.has("sy"):
			var st := _stand(map, f.x, box)
			g.sy = st.y
			g.sx = st.x
			g.x0 = f.x
			g.e0 = box.end.y - st.y   # how far the lying body's bottom was off the floor as the get-up began
		var n := T.F(GETUP)
		var k := smoothstep(0.0, float(n) * 0.5, float(g.gt))
		f.x = lerpf(float(g.x0), float(g.sx), k)
		f.R = Rig.build(f.x, f.y, f.facing, f.pose, f.rot)
		box = Rig.bounds(f.R)
		f.y -= box.end.y - (float(g.sy) + float(g.e0) * (1.0 - k))
		f.R = Rig.build(f.x, f.y, f.facing, f.pose, f.rot)
		return
	var d: Vector2 = (g.p[P] as Vector2) - (f.R.hips as Transform2D).origin
	if d.length() > 0.01:
		f.x += d.x
		f.y += d.y
		f.R = Rig.build(f.x, f.y, f.facing, f.pose, f.rot)


## where a body lying with this box (feet x) gets up: on the floor its bottom rests on, the feet at least STAND_EDGE in from
## that floor's ends (the nearest such spot). Returns Vector2(x, floor y)
static func _stand(map: Dictionary, x: float, box: Rect2) -> Vector2:
	var best := Vector2(x, box.end.y)
	var bd := INF
	for t in Stage.geo(map).tops:
		var ty: float = t[2]
		if ty < box.get_center().y - 4.0 or ty > box.end.y + 40.0:   # (a floor under the body, about where its bottom is)
			continue
		var a: float = t[0] + STAND_EDGE
		var b: float = t[1] - STAND_EDGE
		if a > b:
			continue
		var sx := clampf(x, a, b)
		var d := absf(sx - x) + absf(ty - box.end.y) * 2.0
		if d < bd:
			bd = d
			best = Vector2(sx, ty)
	return best


## the torso and head (what a limp body hits the stage with), a box round their shapes
static func core(R: Dictionary) -> Rect2:
	var x0 := 1e9
	var y0 := 1e9
	var x1 := -1e9
	var y1 := -1e9
	for bone in ["hips", "abdomen", "chest", "head"]:
		var m: Transform2D = R[bone]
		for q in Rig.PARTS[Rig.BONE_PARTS[bone]].hull:
			var w: Vector2 = m * q
			x0 = minf(x0, w.x); y0 = minf(y0, w.y); x1 = maxf(x1, w.x); y1 = maxf(y1, w.y)
	return Rect2(x0, y0, x1 - x0, y1 - y0)
