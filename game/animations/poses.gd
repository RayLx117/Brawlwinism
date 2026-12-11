extends RefCounted
## The fighter's stock poses and gaits (radians, body frame; see rig.gd for the angle conventions). A pose is a Dictionary with
## every key in Rig.KEYS. Attacks build their own poses from keys (moves.gd); these are everything else.

const Rig = preload("res://characters/rig.gd")
const KEYS := Rig.KEYS

const BOB_W := 7.4   # the fighting stance's bounce, radians per second


static func mix(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var o := {}
	for k in KEYS:
		o[k] = a[k] + (b[k] - a[k]) * t
	return o


## a over b for the keys a has (partial poses like XGUARD)
static func over(base: Dictionary, part: Dictionary) -> Dictionary:
	var o := base.duplicate()
	for k in part:
		o[k] = part[k]
	return o


static func make(v: Dictionary) -> Dictionary:
	var o := {}
	for k in KEYS:
		o[k] = float(v.get(k, 0.0))
	return o


## Fighting stance (rig v2, 2026-12-09): a wide, low base (front foot forward, back foot braced), pelvis tucked and shoulders
## rolled forward over it, the head held nearly level, the guard up: front fist forward at chin height, back fist by the face,
## wrists set so the knuckles face the opponent. The bounce ripples up the body: knees first, then the hips, the chest and
## the fists a beat later, the head last and least (overlapping action). t = seconds, deep = how far into a crouch (0..1+)
const STANCE := {
	"front_foot": 13.0, "back_foot": -15.0,   # ankles, rig units ahead of / behind the hip
	"height": 23.5,                           # hip to ankle at the top of the bounce (legs are 29 long)
	"sink": 2.6,                              # how far the knees sink each bounce
	"lean": 0.34, "pelvis": -0.06, "belly": 0.05, "chest": 0.1,
	"front_fist": Vector2(26.0, 3.0),         # from the shoulder: forward, up (-)
	"back_fist": Vector2(13.0, -7.0),
	"front_aim": -1.75, "back_aim": -1.95,   # where the knuckles point (−π/2 = straight at the opponent, more − = up)
	"head": 0.06,                             # the head's own tilt against the world (chin a touch down)
	"crouch_knee": 95.0,                      # crouched (Ray, 2026-12-11): the back thigh straight up and down, the knee at this
	                                          # inside angle (degrees), the shin back along the floor...
	"crouch_point": 15.0,                     # ...and the foot pointed on from the shin, bent only this much (degrees), its toe
	                                          # down past the floor line onto the ground's top face (the body stays on the front foot)
	"crouch_drop": 10.0,                      # how far the hips come down at full crouch (rig units)
	"crouch_wide": 2.0,                       # the front foot steps this much further out at full crouch
}


static func idle(t: float, deep := 0.0, wide_f := 0.0, wide_b := 0.0) -> Dictionary:
	var c: Dictionary = STANCE
	var ph := t * BOB_W
	var b := 0.5 - 0.5 * cos(ph)            # 0 = top of the bounce, 1 = deepest knee bend
	var bh := 0.5 - 0.5 * cos(ph - 0.45)    # the hips follow...
	var bc := 0.5 - 0.5 * cos(ph - 0.9)     # ...then the chest and the fists...
	var bd := 0.5 - 0.5 * cos(ph - 1.3)     # ...then the head
	var cb := crouch_back()   # [knee bend, foot angle]
	var d: float = c.height - c.sink * b * (1.0 - deep * 0.6) - c.crouch_drop * deep   # hip-to-ankle height
	var dc := clampf(deep, 0.0, 1.0)
	var roll: float = cb.y * dc
	var f := Rig.leg_ik(c.front_foot + wide_f + c.crouch_wide * dc, d)
	var k := Rig.leg_ik(c.back_foot - wide_b, d)
	if dc > 0.0:   # crouching: the back leg eases into the upright thigh, the knee and the pointed foot
		k = k.lerp(Vector2(0.0, cb.x), dc)
	var tl: float = c.lean + 0.04 * bh + 0.4 * deep
	var hp: float = c.pelvis + 0.03 * bh
	var ab: float = c.belly
	var ch: float = c.chest + 0.05 * bc
	var chest_ang := tl + hp + ab + ch
	var fa := Rig.arm_ik(chest_ang, c.front_fist + Vector2(0.0, 1.6 * bc))
	var ba := Rig.arm_ik(chest_ang, c.back_fist + Vector2(0.0, 1.3 * bc))
	var q := make({
		"tl": tl, "hp": hp, "ab": ab, "ch": ch, "hd": c.head - chest_ang - 0.03 * bd - 0.2 * deep,
		"fa1": fa.x, "fa2": fa.y, "fa3": c.front_aim - chest_ang - fa.x - fa.y, "ba1": ba.x, "ba2": ba.y,
		"ba3": c.back_aim - chest_ang - ba.x - ba.y,
		"fl1": f.x, "fl2": f.y, "bl1": k.x, "bl2": k.y, "ff": 0.0, "bf": roll, "dx": 0.0, "sp": 0.0,
	})
	if dc > 0.0:   # the pointed back toe reaches past the front sole's line: the body stays down on the front foot (ly < 0)
		var legs := Rig._legs(Transform2D(Vector2(Rig.S, 0), Vector2(0, Rig.S), Vector2.ZERO), q, 1.0)
		var lf := -1e9
		var lb := -1e9
		for p in Rig.SOLE:
			lf = maxf(lf, (legs.f_ft * p).y)
			lb = maxf(lb, (legs.b_ft * p).y)
		q.ly = minf(0.0, lf - lb) / Rig.S
	return q


## the crouched back leg from STANCE: x = the knee's bend from straight (the thigh straight down), y = the foot's angle
## (pointed on from the shin, crouch_point short of straight, measured along Ray's painted foot to its tip)
static func crouch_back() -> Vector2:
	var bend := PI - deg_to_rad(STANCE.crouch_knee)
	return Vector2(bend, bend + PI / 2.0 - TOE_PAINT.angle() - deg_to_rad(STANCE.crouch_point))


## ---- the gait: walking and running with planted feet (rig v2.5, 2026-12-09)
## Each foot is placed on the floor and stays put while the body passes over it; the knees bend (IK) to reach it. The cycle is
## driven by the distance travelled (gait_stride; fighter_anim.gd gait_step), so a foot on the floor moves back exactly as fast as the body moves forward.
## walk = the first, guarded steps; run = full speed. Everything between is blended by s (0 = walk, 1 = run).
## Lengths in rig units (x forward, y down, from the body's root), angles in radians.
const GAIT := {
	"walk": {
		"cad": 3.0,          # strides (left + right step) per second
		"duty": 0.62,        # share of the stride each foot spends on the floor (over 0.5: both feet down for a moment)
		"height": 30.5,      # hip to floor at mid-stance (the legs are 29 long, the sole sits 8 below the ankle)
		"bob": 0.7,          # how far the hips rise and dip each step
		"centre": -2.5,      # where each foot's time on the floor is centred, ahead of the hips (pushing off on the toes carries it forward)
		"spread": 4.0,       # the front foot's steps sit this much further forward, the back foot's further back (a guarded base)
		"land_ff": -0.12,    # foot angle as it lands (heel first −, ball first +)
		"mid_ff": 0.0,       # ...in the middle of its time on the floor (0 = flat; + = up on the ball of the foot)
		"off_ff": 0.5,       # foot angle as it pushes off (rolled up onto the toes)
		"peel": 0.55,        # share of its time on the floor before the heel starts to lift
		"kick": Vector2(-2.0, 6.0),     # how the heel lifts away behind (back, up)
		"reach": Vector2(5.0, 5.0),     # how the foot comes through and down in front (ahead, up)
		"lean": 0.36, "pelvis": -0.04, "head": 0.06,   # body lean, the hips' own tilt (forward +), the head's tilt in the world
	},
	"run": {
		"cad": 2.9, "duty": 0.3, "height": 32.5, "bob": 2.4, "centre": -12.0, "spread": 0.0, "land_ff": 0.0, "mid_ff": 0.0,
		"off_ff": 0.8, "peel": 0.45, "kick": Vector2(-11.0, 7.0), "reach": Vector2(15.0, 7.0),
		"lean": 0.7, "pelvis": 0.08, "head": 0.05,
		"arm_swing": 0.38,   # a hustle: the arms give a short, quick pump against the legs (radians either way)
		"arm_fwd": -0.05,    # the middle of that swing (− = forward, + = back)
		"elbow": [-1.55, -1.95],  # elbows tucked and bent tight, a little tighter as the arm comes forward
	},
	"sprint": {   # the boost out of a dash: leaning hard, quicker longer steps (blended in by how much boost is left, b)
		"cad": 3.3, "duty": 0.27, "height": 32.0, "bob": 2.6, "centre": -13.0, "spread": 0.0, "land_ff": 0.0, "mid_ff": 0.0,
		"off_ff": 0.9, "peel": 0.4, "kick": Vector2(-13.0, 8.0), "reach": Vector2(17.0, 6.0),
		"lean": 1.0, "pelvis": 0.12, "head": 0.5,   # the head dips forward with the lean, so the whole body reads as tipped in
		"arm_back": 0.45,    # the hustle's pump sits further back...
		"arm_less": 0.3,     # ...and a little smaller (share)
	},
	"crouch": {   # the crouch walk: a low, guarded shuffle (blended in by how far into the crouch, c)
		"cad": 2.6, "duty": 0.7, "height": 21.5, "bob": 0.5, "centre": -2.0, "spread": 17.0, "land_ff": 0.0, "mid_ff": 0.0, "off_ff": 0.35, "peel": 0.55,
		"kick": Vector2(-1.5, 6.0), "reach": Vector2(4.0, 6.0),
		"lean": 0.74, "pelvis": -0.06, "head": -0.14,
	},
}
const MIN_STRIDE := 40.0      # the shortest stride: setting off, the steps are full-length and the cycle turns slower instead
const HEEL := Vector2(-5, 8)   # the sole's ends, foot space (Rig.SOLE)
const TOE := Vector2(16, 8)
const TOE_PAINT := Vector2(12.1, 8.5)   # the painted foot's tip, foot space (its outline's point furthest from the ankle)


## a gait number: walk (s = 0) to run (s = 1), toward the dash sprint by b, then toward the crouch walk by c
static func _gv(key: String, s: float, c := 0.0, bs := 0.0) -> Variant:
	var a: Variant = GAIT.walk[key]
	var b: Variant = GAIT.run[key]
	var v: Variant = a + (b - a) * s
	if bs > 0.0:
		v = v + (GAIT.sprint[key] - v) * bs
	if c > 0.0:
		v = v + (GAIT.crouch[key] - v) * c
	return v


## the stride (rig units the body travels per full cycle) at a speed (px/s); s = walk (0) to run (1)
static func gait_stride(speed: float, s: float, c := 0.0, bs := 0.0) -> float:
	return maxf(MIN_STRIDE * (1.0 - 0.5 * c), absf(speed) / (Rig.S * float(_gv("cad", s, c, bs))))


## the phase a step starts from out of the stance: the front foot planted, the back foot just lifting to step through
static func gait_start(s: float, c := 0.0) -> float:
	return TAU * (float(_gv("duty", s, c)) - 0.5)


## the gait pose. p = cycle phase (radians; the front foot lands at 0, the back foot at π), speed in px/s, s = walk..run,
## c = how far into the crouch
static func gait(p: float, speed: float, s: float, c := 0.0, bs := 0.0) -> Dictionary:
	var g := {}
	for key in GAIT.walk:
		g[key] = _gv(key, s, c, bs)
	var L := gait_stride(speed, s, c, bs)
	var duty: float = g.duty
	var lean: float = g.lean + 0.04 * sin(2.0 * p - TAU * duty * 0.5)   # dips forward a touch into each landing
	var hp: float = g.pelvis
	var hips_ang := lean * Rig.SPINE[0] + hp
	# the hips rise and dip twice a stride: lowest as the body passes over the planted foot, highest in between
	var height: float = g.height - g.bob * cos(2.0 * p - TAU * duty)
	var floor_y := Rig.HIP.y + height
	var feet := {}
	var lowest := -1e9
	for leg in [["f", 0.0, 1.0], ["b", PI, -1.0]]:
		var u := fposmod((p + leg[1]) / TAU, 1.0)
		var hip := Vector2(Rig.HIP.x * leg[2], Rig.HIP.y).rotated(hips_ang)
		var ft := _foot(u, L, duty, g, floor_y) + Vector3(float(g.spread) * leg[2], 0.0, 0.0)
		var ik := Rig.leg_ik(ft.x - hip.x, ft.y - hip.y)
		feet[leg[0]] = Vector3(ik.x, ik.y, ft.z)
		var m := Transform2D(ft.z, Vector2(ft.x, ft.y))
		lowest = maxf(lowest, maxf((m * HEEL).y, (m * TOE).y))
	# the arms: in the walk the guard stays up (stance fists, swaying a little with the steps); in the run they pump against the legs
	var st: Dictionary = STANCE
	var chest_ang := lean + hp
	var sway := sin(p) * (1.0 - 0.6 * c)
	var gf := Rig.arm_ik(chest_ang, st.front_fist + Vector2(-2.0 * sway, 0.8 * absf(sway)))
	var gb := Rig.arm_ik(chest_ang, st.back_fist + Vector2(2.0 * sway, 0.6 * absf(sway)))
	var guard := { "fa1": gf.x, "fa2": gf.y, "fa3": st.front_aim - chest_ang - gf.x - gf.y,
		"ba1": gb.x, "ba2": gb.y, "ba3": st.back_aim - chest_ang - gb.x - gb.y }
	var R: Dictionary = GAIT.run
	var mid: float = R.arm_fwd + float(GAIT.sprint.arm_back) * bs
	var amp: float = R.arm_swing * (1.0 - float(GAIT.sprint.arm_less) * bs)
	var fa: float = mid + amp * cos(p)   # the front arm is furthest back as the front foot lands
	var ba: float = mid - amp * cos(p)
	var ef := 0.5 - 0.5 * cos(p)      # 0 = the front arm swung back, 1 = forward
	var pump := { "fa1": fa - chest_ang, "fa2": lerpf(R.elbow[0], R.elbow[1], ef), "fa3": -0.25,
		"ba1": ba - chest_ang, "ba2": lerpf(R.elbow[0], R.elbow[1], 1.0 - ef), "ba3": -0.25 }
	var q := {
		"tl": lean, "hp": hp, "hd": float(g.head) - chest_ang,
		"fl1": feet.f.x, "fl2": feet.f.y, "ff": feet.f.z, "bl1": feet.b.x, "bl2": feet.b.y, "bf": feet.b.z,
		"ly": maxf(0.0, floor_y - lowest),   # neither foot down: the body is in the air
	}
	var arm_k := smoothstep(0.15, 0.85, s)
	for key in guard:
		q[key] = guard[key] + (pump[key] - guard[key]) * arm_k
	q = make(q)
	if c > 0.0:   # the crouch walk (Ray, 2026-12-11): the back leg keeps the crouch's kneel (thigh straight down, knee 95,
		# foot pointed) and drags its toe along the floor while the front foot steps; the body rides at the floor line, the
		# pointed toe reaching a little past it as in the crouch
		var cb := crouch_back()
		q.bl1 = lerpf(q.bl1, 0.0, c)
		q.bl2 = lerpf(q.bl2, cb.x, c)
		q.bf = lerpf(q.bf, cb.y, c)
		var legs := Rig._legs(Transform2D(Vector2(Rig.S, 0), Vector2(0, Rig.S), Vector2.ZERO), q, 1.0)
		var lo := -1e9
		for side in ["f_ft", "b_ft"]:
			for pt in Rig.SOLE:
				lo = maxf(lo, (legs[side] * pt).y)
		q.ly = lerpf(q.ly, floor_y - lo / Rig.S, c)
	return q


## Stopping and turning: the skid. The stance, sunk lower and braced wider, the body leaning back against the slide
## (along = +1: stopping, still facing the way you slide) or already turned and leaning into the new way (along = -1: turning
## round, sliding backwards). k = how fast (0..1); at 0 it is exactly the stance.
const SKID := {
	"deep": 0.4,            # how far it sinks (share of a crouch)
	"brace": 7.0,           # the leading foot (the one the slide pushes into) braces this much further out
	"lean_stop": -0.28,     # stopping: leaning back
	"lean_turn": 0.32,      # turning: leaning hard into the new way
}


## at an open edge, facing out over it: weight on the back foot, the front foot's toes lifted over nothing, leaning out and
## catching it, both arms wheeling backwards (t = seconds)
const TEETER := { "wheel": 12.5, "radius": 24.0, "lean": 0.3, "sway": 0.15, "lift": 7.0 }
static func teeter(t: float) -> Dictionary:
	var c: Dictionary = STANCE
	var e: Dictionary = TEETER
	var a: float = t * e.wheel
	var d: float = c.height - 1.0
	var f := Rig.leg_ik(c.front_foot + 3.0, d - e.lift)
	var k := Rig.leg_ik(c.back_foot + 6.0, d)
	var tl: float = c.lean + e.lean + e.sway * sin(a * 0.5)
	var chest_ang: float = tl + c.pelvis + c.belly + c.chest
	var r: float = e.radius
	var fa := Rig.arm_ik(chest_ang, Vector2(cos(a), -sin(a)) * r)   # the top of the circle swings backwards
	var ba := Rig.arm_ik(chest_ang, Vector2(cos(a + PI * 0.8), -sin(a + PI * 0.8)) * r)
	return make({
		"tl": tl, "hp": c.pelvis, "ab": c.belly, "ch": c.chest, "hd": c.head + 0.3 - chest_ang,
		"fa1": fa.x, "fa2": fa.y, "fa3": 0.0, "ba1": ba.x, "ba2": ba.y, "ba3": 0.0,
		"fl1": f.x, "fl2": f.y, "bl1": k.x, "bl2": k.y, "ff": -0.45, "bf": 0.0, "dx": 0.0, "sp": 0.0,
	})


static func skid(t: float, along: float, k: float) -> Dictionary:
	var stop := along > 0.0
	var q := idle(t, SKID.deep * k, SKID.brace * k if stop else 0.0, 0.0 if stop else SKID.brace * k)
	var dl: float = (SKID.lean_stop if stop else SKID.lean_turn) * k
	q.tl += dl
	q.hd -= dl   # the head stays level
	return q


## one foot's ankle (x, y) and angle (z) at u, its share through the stride: on the floor from 0 to duty, then swinging through
static func _foot(u: float, L: float, duty: float, g: Dictionary, floor_y: float) -> Vector3:
	if u < duty:
		return _planted(u, L, duty, g, floor_y)
	var a := _planted(duty, L, duty, g, floor_y)          # where it left the floor
	var b := _planted(0.0, L, duty, g, floor_y)           # where it lands
	var v := (u - duty) / (1.0 - duty)
	var p0 := Vector2(a.x, a.y)
	var p3 := Vector2(b.x, b.y)
	var k: Vector2 = g.kick
	var r: Vector2 = g.reach
	var p1 := p0 + Vector2(k.x, -k.y)
	var p2 := p3 + Vector2(r.x, -r.y)
	var w := 1.0 - v
	var pt := w * w * w * p0 + 3.0 * w * w * v * p1 + 3.0 * w * v * v * p2 + v * v * v * p3
	var e := smoothstep(0.0, 1.0, v)
	return Vector3(pt.x, pt.y, a.z + (b.z - a.z) * e + 0.35 * sin(PI * v) * (1.0 - v))   # toe hangs, then comes up to land


## a planted foot: its sole on the floor, moving back under the body as fast as the body moves forward. It lands at its
## landing angle, rolls flat, then peels up onto the toes to push off (pivoting on the heel or the toe so that point stays put).
static func _planted(u: float, L: float, duty: float, g: Dictionary, floor_y: float) -> Vector3:
	var x: float = g.centre + L * (duty * 0.5 - u)    # the ankle's x while the foot is flat
	var t := u / duty
	var mid: float = g.mid_ff
	var ang := mid
	if t < 0.3:
		ang = lerpf(g.land_ff, mid, smoothstep(0.0, 0.3, t))
	elif t > float(g.peel):   # the heel comes up first, rolling onto the toes (which stay put) to push off
		ang = lerpf(mid, g.off_ff, smoothstep(float(g.peel), 1.0, t))
	var flat := Vector2(x, floor_y - TOE.y)
	var pivot := HEEL if ang < 0.0 else TOE
	var pw := flat + pivot                                 # the pivot point on the floor
	var ankle := pw - pivot.rotated(ang)
	return Vector3(ankle.x, ankle.y, ang)


## ---- in the air (Air 1, 2026-12-09): the jump's arc. Built like the stance, from ankle and fist targets (rig units, from the
## hip / the shoulder; x forward, y down), so every column blends smoothly into the next:
##   takeoff  the first frames off the floor: legs driven straight, toes pointed, the arms thrown up (a push, not a hop)
##   rise     going up: the lead knee comes up, the back leg trails, the guard comes back to the chin
##   apex     the top: gathered small, both knees up, guard tight (a moment of hang)
##   fall     coming down: the legs reach for the floor (lead foot lower, toes first), the arms open a little for balance
## drift (−1..1, the way you're drifting against the way you face) leans the body into it and swings the legs behind.
const AIR := {
	"takeoff": { "lean": 0.12, "pelvis": -0.12, "chest": -0.05, "head": -0.1,
		"front_ankle": Vector2(2.0, 28.9), "back_ankle": Vector2(-10.0, 27.2), "ff": 1.2, "bf": 1.3,
		"front_fist": Vector2(24.0, -17.0), "back_fist": Vector2(13.0, -24.0), "front_aim": -2.5, "back_aim": -2.8 },
	"rise": { "lean": 0.22, "pelvis": -0.02, "chest": 0.06, "head": 0.0,
		"front_ankle": Vector2(9.0, 15.5), "back_ankle": Vector2(-9.0, 24.5), "ff": 0.55, "bf": 0.95,
		"front_fist": Vector2(22.0, -2.0), "back_fist": Vector2(10.0, -10.0), "front_aim": -1.9, "back_aim": -2.1 },
	"apex": { "lean": 0.3, "pelvis": 0.04, "chest": 0.1, "head": 0.06,
		"front_ankle": Vector2(8.0, 13.5), "back_ankle": Vector2(-3.0, 15.5), "ff": 0.45, "bf": 0.55,
		"front_fist": Vector2(20.0, 1.0), "back_fist": Vector2(11.0, -6.0), "front_aim": -1.8, "back_aim": -2.0 },
	"fall": { "lean": 0.1, "pelvis": -0.06, "chest": 0.02, "head": 0.16,
		"front_ankle": Vector2(6.5, 26.5), "back_ankle": Vector2(-8.0, 22.0), "ff": 0.25, "bf": 0.45,
		"front_fist": Vector2(23.0, 9.0), "back_fist": Vector2(-3.0, 8.0), "front_aim": -1.4, "back_aim": -1.0 },
	"drift_lean": 0.16, "drift_legs": 5.0,   # leaning into the drift, and how far the feet swing behind (rig units)
}


static func _air_col(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var o := {}
	for k in a:
		o[k] = lerp(a[k], b[k], t)
	return o


## the airborne pose. arc: −1 rising fast, 0 at the top, 1 falling; drift: −1..1; take: 1 just off the floor → 0
static func air(arc: float, drift: float, take: float) -> Dictionary:
	var c: Dictionary
	if arc < 0.0:
		c = _air_col(AIR.apex, AIR.rise, smoothstep(0.0, 1.0, -arc))
	else:
		c = _air_col(AIR.apex, AIR.fall, smoothstep(0.0, 1.0, arc))
	if take > 0.0:
		c = _air_col(c, AIR.takeoff, take)
	var sw: float = AIR.drift_legs * drift
	var f := Rig.leg_ik(c.front_ankle.x - sw, c.front_ankle.y)
	var k := Rig.leg_ik(c.back_ankle.x - sw, c.back_ankle.y)
	var tl: float = c.lean + AIR.drift_lean * drift
	var chest_ang: float = tl + c.pelvis + 0.05 + c.chest
	var fa := Rig.arm_ik(chest_ang, c.front_fist)
	var ba := Rig.arm_ik(chest_ang, c.back_fist)
	return make({
		"tl": tl, "hp": c.pelvis, "ab": 0.05, "ch": c.chest, "hd": c.head - chest_ang,
		"fa1": fa.x, "fa2": fa.y, "fa3": c.front_aim - chest_ang - fa.x - fa.y, "ba1": ba.x, "ba2": ba.y,
		"ba3": c.back_aim - chest_ang - ba.x - ba.y,
		"fl1": f.x, "fl2": f.y, "bl1": k.x, "bl2": k.y, "ff": c.ff, "bf": c.bf, "dx": 0.0, "sp": 0.0,
	})


## the double jump's somersault: balled up tight, knees hauled to the chest, arms wrapped over them, chin tucked
static var TUCK := make({ "tl": 0.6, "hd": 0.35, "fa1": -1.55, "fa2": -1.95, "ba1": -1.2, "ba2": -2.05, "fl1": -2.25, "fl2": 2.5, "bl1": -1.9, "bl2": 2.45, "ff": 0.5, "bf": 0.5 })
## the air dodge (Dodge 2): an ink roll, one forward somersault while it dodges (fighter_anim.gd). It snaps from the air pose
## into TUCK, squeezes into ROLL_TIGHT through the fastest part of the turn, and flings open into ROLL_OPEN as it comes round.
## tight: smaller still, knees crushed to the chest, both arms clamped round the shins, chin buried
static var ROLL_TIGHT := over(TUCK, { "tl": 0.75, "hd": 0.5, "fl1": -2.45, "bl1": -2.1, "fa1": -1.75, "fa2": -2.2, "ba1": -1.45,
	"ba2": -2.25 })
## open: thrown wide out of the roll: lead arm flung up and out, back arm swept down behind, legs opening, chest up
static var ROLL_OPEN := make({ "tl": -0.15, "hd": -0.1, "fa1": -2.3, "fa2": -0.5, "ba1": 0.9, "ba2": -0.4, "fl1": -0.9, "fl2": 0.6,
	"bl1": 0.5, "bl2": 0.9, "ff": 0.6, "bf": 0.7 })
## ground dash: thrown forward low, arms swept back
static var DASH := make({ "tl": 0.85, "hd": -0.55, "fa1": 1.0, "fa2": -0.05, "ba1": 1.15, "ba2": -0.05, "fl1": -0.9, "fl2": 1.5, "bl1": 0.75, "bl2": 0.9, "ff": 0.3, "bf": 0.6 })
## slide (Slide 3; Ray, 2026-12-11): laid back on the hip, the lead leg shot out along the floor with the heel skimming it
## (toe up); the back leg folded under it, its shin flat on the floor and the foot pointed (as in the crouch); both fists
## up in the stance's guard (never over the face, never on the floor); chin down looking ahead
static var SLIDE := _slide({ "tl": -0.85, "hd": 0.55, "fl1": -1.5, "fl2": 0.05, "ff": -0.9 })
## the dash-slide at full speed: lower and flatter still, laid right back
static var SLIDE_LOW := _slide({ "tl": -1.15, "hd": 0.8, "fl1": -1.6, "fl2": 0.0, "ff": -0.95 })
const SLIDE_SHIN := 4.0   # the folded back shin's line this far above the floor (rig units: the shin's half-thickness)


## a slide pose from its body and lead leg: the back leg folded under (thigh forward and down, the shin level and flat on
## the floor, the foot pointed 15° short of straight on from it) and the guard held as in the stance, set against the world
static func _slide(v: Dictionary) -> Dictionary:
	var q := make(v)
	var legs := Rig._legs(Transform2D.IDENTITY, q, 1.0)
	var floor_y := -1e9   # the slide's floor: the lead foot's lowest point (as Rig.build finds it)
	for p in Rig.SOLE_TIP:
		floor_y = maxf(floor_y, ((legs.f_ft as Transform2D) * p).y)
	var hip: Vector2 = (legs.b_up as Transform2D).origin
	q.bl1 = -acos(clampf((floor_y - SLIDE_SHIN - hip.y) / Rig.LEN_UPPER_LEG, -1.0, 1.0))
	q.bl2 = PI / 2.0 - q.bl1   # the shin straight back, level
	q.bf = q.bl1 + q.bl2 + PI / 2.0 - TOE_PAINT.angle() - deg_to_rad(STANCE.crouch_point)
	var ch: float = q.tl + q.hp + q.ab + q.ch
	var fa := Rig.arm_ik(ch, STANCE.front_fist)
	var ba := Rig.arm_ik(ch, STANCE.back_fist)
	q.fa1 = fa.x
	q.fa2 = fa.y
	q.fa3 = STANCE.front_aim - ch - fa.x - fa.y
	q.ba1 = ba.x
	q.ba2 = ba.y
	q.ba3 = STANCE.back_aim - ch - ba.x - ba.y
	return q
## fast fall: lead foot stamped straight down, toe pointed, other knee tucked up, guard held tight
static var FASTFALL := make({ "tl": -0.04, "hd": 0.05, "fa1": -1.0, "fa2": -1.85, "ba1": -0.55, "ba2": -2.1, "fl1": 0.12, "fl2": 0.05, "bl1": -1.35, "bl2": 2.15, "ff": 1.25, "bf": 0.5 })
static var JUMP := make({ "tl": 0.24, "hd": -0.12, "fa1": -0.85, "fa2": -1.75, "ba1": -0.3, "ba2": -2.0, "fl1": -1.35, "fl2": 1.75, "bl1": -0.25, "bl2": 1.25, "ff": 0.45, "bf": 0.6 })
static var FALL := make({ "tl": 0.1, "hd": -0.04, "fa1": -1.05, "fa2": -1.45, "ba1": 0.05, "ba2": -1.9, "fl1": -0.55, "fl2": 0.45, "bl1": 0.35, "bl2": 0.55, "ff": 0.2, "bf": 0.3 })
## wall slide: facing the wall and pressed up against it, both fists flat on it, lead foot braced on it, rear knee tucked under
static var WALLSLIDE := make({ "tl": 0.18, "hd": 0.18, "fa1": -2.26, "fa2": -0.31, "ba1": -1.7, "ba2": -0.92, "fl1": -1.46, "fl2": 1.04, "bl1": -0.26, "bl2": 1.64, "ff": -0.31, "bf": 0.5 })
## catching the wall: elbows give, knees fold, head ducks (mixed in for a moment on the impact)
static var WALLCATCH := make({ "tl": 0.36, "hd": 0.5, "fa1": -2.05, "fa2": -1.05, "ba1": -1.5, "ba2": -1.6, "fl1": -1.7, "fl2": 1.7, "bl1": -0.45, "bl2": 2.15, "ff": -0.4, "bf": 0.6 })
## the wall kick (wall jump away from the wall, which is behind you): both feet planted on it, knees folded, coiled forward...
static var KICK_IN := make({ "tl": 0.6, "hd": -0.2, "fa1": -0.5, "fa2": -1.4, "ba1": 0.5, "ba2": -1.2, "fl1": 0.3, "fl2": 1.5, "bl1": 0.55, "bl2": 1.35, "ff": 0.5, "bf": 0.55 })
## ...then driven straight off it: legs long behind, toes pointed, arms thrown forward like a dive
static var KICK_OUT := make({ "tl": 0.8, "hd": -0.5, "fa1": -2.3, "fa2": -0.25, "ba1": -1.3, "ba2": -0.6, "fl1": 0.55, "fl2": 0.2, "bl1": 0.85, "bl2": 0.3, "ff": 0.9, "bf": 0.9 })
## the wall climb (wall jump holding toward the wall): the front knee up and the hands on the wall...
static var CLIMB_PUSH := make({ "tl": 0.2, "hd": 0.0, "fa1": -2.3, "fa2": -0.7, "ba1": -1.9, "ba2": -1.1, "fl1": -1.7, "fl2": 1.9, "bl1": -0.5, "bl2": 1.5, "ff": -0.2, "bf": 0.4 })
## ...then the front hand reaching high, the back hand pushing down, the back leg straight, driving up
static var CLIMB_REACH := make({ "tl": 0.08, "hd": -0.4, "fa1": -2.95, "fa2": -0.15, "ba1": -1.2, "ba2": -1.3, "fl1": -1.5, "fl2": 1.8, "bl1": 0.15, "bl2": 0.25, "ff": -0.2, "bf": 0.8 })
## ragdoll: weak springs pull the limbs toward this loose sprawl while the body tumbles
## the get-up's middle: sat up off the back, knees tucked, the rear hand planted on the floor behind
static var GETUP := make({ "tl": 0.35, "hd": 0.2, "fa1": -0.5, "fa2": -0.9, "ba1": 1.9, "ba2": 0.15, "fl1": -1.5,
	"fl2": 2.1, "bl1": -1.1, "bl2": 2.0, "ff": 0.2, "bf": 0.3 })
static var LIMP := make({ "tl": -0.25, "hd": -0.35, "fa1": 0.7, "fa2": -0.6, "ba1": 1.5, "ba2": -0.35, "fl1": -0.6, "fl2": 0.8, "bl1": 0.35, "bl2": 0.45, "ff": 0.3, "bf": 0.4 })
# partial poses (laid over another)
const XGUARD := { "tl": 0.08, "hd": 0.12, "fa1": -0.3, "fa2": -2.35, "ba1": -1.3, "ba2": -2.5 }
const RECOIL := { "tl": -0.42, "hd": -0.62, "dx": -4.0, "sp": 0.0, "fa1": 0.35, "fa2": -0.85, "ba1": 0.85, "ba2": -0.7 }   # head snapped back
const GUT := { "tl": 0.62, "hd": 0.5, "dx": -6.0, "sp": 0.0, "fa1": -0.55, "fa2": -2.0, "ba1": -0.25, "ba2": -2.2 }   # doubled over
const LEGS := { "tl": 0.1, "hd": -0.12, "dx": -2.0, "sp": 0.0, "fa1": -2.4, "fa2": -0.2, "ba1": 1.3, "ba2": -0.5,
	"fl1": 0.3, "fl2": 0.95, "ff": 0.45 }   # the lead leg swept back and buckling, the lead arm flung up open (never a fist
	# at the attacker) and the rear one back for balance, head up
const LAUNCH := { "tl": -0.55, "hd": -0.45, "fa1": 0.85, "fa2": -0.35, "ba1": 1.2, "ba2": -0.25 }
const DAZED := { "tl": -0.05, "hd": 0.25, "fa1": -0.2, "fa2": -0.9, "ba1": 0.25, "ba2": -1.1 }


## parry: arms thrown up fast into an X in front of the face, ducking into a half crouch behind them. e = seconds since it came out
static func parry(base: Dictionary, e: float) -> Dictionary:
	var jit := exp(-e / 0.12) * sin(e * 95.0)   # a spastic shake that dies off
	var duck := minf(1.0, e / 0.05)
	var lo := idle(0.0, 0.35 * duck)
	var tl: float = XGUARD.tl + 0.25 * duck
	var lean: float = tl - XGUARD.tl
	var o := over(base, XGUARD)
	o.merge({ "fl1": lo.fl1, "fl2": lo.fl2, "bl1": lo.bl1, "bl2": lo.bl2, "ff": 0.0, "bf": 0.0,
		"tl": tl + 0.04 * jit, "hd": XGUARD.hd + 0.3 * duck,
		"fa1": XGUARD.fa1 - lean - 0.5 * duck + 0.12 * jit, "fa2": XGUARD.fa2 - 0.1 * jit,
		"ba1": XGUARD.ba1 - lean - 0.5 * duck - 0.12 * jit, "ba2": XGUARD.ba2 + 0.1 * jit, "dx": 0.0, "sp": 7.0 }, true)
	return o


## parried: flinch, then stand tall, head back, teetering as if about to fall backwards. e = seconds into the stun
static func parried(base: Dictionary, e: float) -> Dictionary:
	var sw := sin(e * 3.4)
	var sw2 := sin(e * 3.4 - 0.7)
	var fl := Rig.leg_ik(5.0 - 2.0 * sw, 27.6)
	var bl := Rig.leg_ik(-7.0 - 2.0 * sw, 27.6)
	var wob := base.duplicate()
	wob.merge({ "fl1": fl.x, "fl2": fl.y, "bl1": bl.x, "bl2": bl.y, "ff": 0.0, "bf": 0.0,
		"tl": -0.22 - 0.12 * sw, "hd": -0.75 - 0.12 * sw2, "dx": -1.0 - 2.5 * sw,
		"fa1": 0.3 + 0.15 * sw2, "fa2": -0.25, "ba1": 0.45 + 0.15 * sw2, "ba2": -0.2, "sp": 0.0 }, true)
	if e > 0.22:
		return wob
	var flinch := wob.duplicate()
	flinch.merge({ "tl": -0.4, "hd": -0.95, "dx": -5.0, "fa1": -0.1, "fa2": -0.9, "ba1": 0.5, "ba2": -0.8 }, true)
	return mix(flinch, wob, maxf(0.0, (e - 0.1) / 0.12))
