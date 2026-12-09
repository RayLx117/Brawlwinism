extends RefCounted
## The sword's plunge stab (weapons/sword/moves.gd "sword_dair") past its first hit. Sim only. Ported from the prototype
## (index.html resolveStabs / pinOn / stuckPose).
##   impale   the first one the blade meets is run through the torso and carried down on its point, on their back ("pinned")
##   plant    once the point is BURY px into a solid floor it sticks (state "stuck"), always for the whole pull-out
##   stuck    the pull-out (PULL): standing just behind the blade, two tugs, then it comes free. With someone on it: pinned to the
##            floor beside you, your front foot goes on their chest, and as it comes out they're kicked off it (sword_kick, a
##            kill blow at half strength)
##   release  let go of whoever's on it (the plunge let off mid-air, or the carrier hit / knocked out): they drop off it

const T = preload("res://core/tuning.gd")
const Rig = preload("res://characters/rig.gd")
const Stage = preload("res://stages/stage.gd")
const State = preload("res://characters/fighter/state.gd")
const Sword = preload("res://weapons/sword/sword.gd")

const BURY := 41.0                # px of the point in the floor when it sticks
const STUCK := 90                 # frames the pull-out always takes (1.5 s)
## the pull-out, in frames: the foot going on (with someone pinned), two tugs (their peaks), the sword wrenched free
## (free > out), the kick (with someone pinned) and its end
const PULL := { "foot": [5, 16], "tug1": 32, "tug2": 50, "free": 63, "out": 70, "kick": 72, "kick_end": 83 }
const STAND := 40.0               # px behind the blade you stand to pull it out
const RIDE := 16.0                # px back up the blade from the point to the middle of someone carried on it
const LIE := 13.0                 # px above the floor the middle of someone pinned to it sits
const LET_GO_STUN := 21           # frames of hitstun for someone dropped off the blade (0.35 s)
## run through, on their back (rot -pi/2: the body's front faces up, its back the floor; limb angles in the body frame, so 0 points
## at the carrier, -pi/2 straight up, +pi/2 into the floor): arms flung up and out over the head, knees up, limp
const PINNED := { "tl": 0.05, "hd": -0.25, "fa1": -2.35, "fa2": -0.5, "ba1": 2.75, "ba2": -0.35, "fl1": -1.0, "fl2": 1.45, "bl1": -0.45,
	"bl2": 0.95, "ff": 0.2, "bf": 0.3, "dx": 0.0, "sp": 0.0 }


static func by_id(sim: Dictionary, id: int):
	for f in sim.fighters:
		if f.id == id:
			return f
	return null


## the point and the guard in the world: [tip, guard]
static func ends(f: Dictionary) -> Array:
	return Sword.blade_pts(f.R, f.sw, f.tw, 2, preload("res://cards/effects.gd").reach(f))


# ---------------------------------------------------------------- carried on the blade
## run through: b is carried on a's blade (a combo hit has just been applied to b)
static func impale(sim: Dictionary, a: Dictionary, b: Dictionary) -> void:
	if a.pin >= 0 or b.pin_by >= 0:
		return
	b.merge({ "st": "pinned", "st_t": 0, "vx": 0.0, "vy": 0.0, "ground": false, "knocked": true, "pin_by": a.id }, true)
	a.pin = b.id
	State.event(sim, "impale", b, { "by": a.id })


## every frame a's blade has someone on it: where their middle goes (on the point while falling, on the floor once planted)
static func carry(sim: Dictionary, a: Dictionary) -> void:
	var b = by_id(sim, a.pin)
	if b == null or b.pin_by != a.id or a.R.is_empty():
		a.pin = -1
		return
	var at: Vector2
	if a.st == "stuck":
		at = Vector2(a.stuck_x, a.stuck_y - LIE)
	else:
		var e := ends(a)
		var tip: Vector2 = e[0]
		at = tip - (tip - (e[1] as Vector2)).normalized() * RIDE
		var fy := Stage.floor_below(Stage.get_map(sim.map_id), at.x, at.y - 60.0)
		if not is_nan(fy):
			at.y = minf(at.y, fy - LIE)   # never carried down into the floor
	b.pin_at = at
	b.facing = -a.facing
	b.vx = a.vx
	b.vy = a.vy
	place(b)


## a pinned fighter's body put where it's held: on their back (rot is in the body frame: the head out away from the carrier),
## its middle on the spot
static func place(b: Dictionary) -> void:
	b.rot = -PI / 2.0
	var body := preload("res://characters/fighter/body.gd")
	b.R = body.build_rig(b)
	var d: Vector2 = (b.pin_at as Vector2) - (b.R.centre as Vector2)
	b.x += d.x
	b.y += d.y
	b.R = body.build_rig(b)
	b.box = Rig.bounds(b.R)


## the pinned body's pose eases into PINNED (called by the animation)
static func pinned_pose(f: Dictionary) -> void:
	for k in PINNED:
		f.pose[k] += (float(PINNED[k]) - f.pose[k]) * 0.3


## let go of whoever's on a's blade: they drop off it, carrying its speed, briefly stunned
static func release(sim: Dictionary, a: Dictionary) -> void:
	var b = by_id(sim, a.pin) if a.pin >= 0 else null
	a.pin = -1
	if b != null and b.pin_by == a.id:
		b.pin_by = -1
		b.merge({ "st": "hitstun", "st_t": 0, "stun": LET_GO_STUN, "ground": false, "hurt": 0 }, true)


## a knockout, respawn or a hit ends any pin f is part of, either way round
static func clear(sim: Dictionary, f: Dictionary) -> void:
	if f.pin >= 0:
		release(sim, f)
	if f.pin_by >= 0:
		var a = by_id(sim, f.pin_by)
		if a != null and a.pin == f.id:
			a.pin = -1
		f.pin_by = -1


# ---------------------------------------------------------------- stuck in the floor
## after the rig is built, while plunging: the point BURY px into a solid floor sticks there. (Platforms don't hold it: holding
## down, you're falling through them anyway.)
static func check(sim: Dictionary, f: Dictionary, map: Dictionary) -> void:
	var mv: Dictionary = preload("res://weapons/fists/moves.gd").MOVES[f.move]
	if not mv.has("plunge") or f.mt < mv.startup or f.mt >= mv.startup + mv.active:
		return
	var e := ends(f)
	var tip: Vector2 = e[0]
	var fy := Stage.floor_below(map, tip.x, (e[1] as Vector2).y, false)
	if not is_nan(fy) and tip.y >= fy + BURY:
		plant(sim, f, tip.x, fy)


## the feet down before the point was in (a shallow angle): it goes in where it is if there's solid floor under it; else false
## (a normal landing)
static func land(sim: Dictionary, f: Dictionary, floor_y: float) -> bool:
	if f.R.is_empty():
		return false
	var tip: Vector2 = ends(f)[0]
	if is_nan(Stage.floor_at(Stage.get_map(sim.map_id), tip.x, floor_y, 1.0, false)):
		return false
	plant(sim, f, tip.x, floor_y)
	return true


static func plant(sim: Dictionary, f: Dictionary, x: float, floor_y: float) -> void:
	State.set_state(f, "stuck")
	f.hit = []
	f.stuck_t = 0
	f.stuck_x = x
	f.stuck_y = floor_y
	f.stuck_on = f.pin >= 0
	f.vx = 0.0
	f.vy = maxf(f.vy, 0.0) * 0.2
	f.fastfall = false
	State.event(sim, "planted", f, { "at": Vector2(x, floor_y), "pinned": f.stuck_on })


## one frame of the pull-out (before the movement step, which drops you the last bit to the floor and stands you just behind
## the blade)
static func stuck(sim: Dictionary, f: Dictionary) -> void:
	f.stuck_t += 1
	var t: int = f.stuck_t
	f.vx = 0.0
	if f.ground:
		f.vx = (f.stuck_x - f.facing * STAND - f.x) * 0.3 * 60.0
	if t == PULL.tug1 or t == PULL.tug2:
		State.event(sim, "tug", f)
	if t == PULL.out:
		State.event(sim, "unplanted", f, { "at": Vector2(f.stuck_x, f.stuck_y) })
	if t == PULL.kick and f.pin >= 0:   # the sword's out: kick them off it
		var b = by_id(sim, f.pin)
		f.pin = -1
		if b != null and b.pin_by == f.id:
			b.pin_by = -1
			var c: Vector2 = b.R.centre if b.R.has("centre") else Vector2(b.x, b.y - 27.0)
			preload("res://hitboxes/combat.gd").land(sim, f, b, c, "sword_kick")
	if t >= STUCK:
		State.set_state(f, "free")


## the lead hand's still on the planted sword
static func gripping(f: Dictionary) -> bool:
	return f.st == "stuck" and f.stuck_t < (PULL.kick_end if f.stuck_on else PULL.out + 7)


## the point's still in the floor (the view cuts the blade off at the floor line)
static func in_floor(f: Dictionary) -> bool:
	return f.st == "stuck" and f.stuck_t < PULL.out


static func _bump(e: float, c: float, w: float) -> float:
	return maxf(0.0, 1.0 - absf(e - c) / w)


## the pull-out's pose: eased toward its body each frame, then the lead arm solved exactly to the grip (the point stays put in
## the floor, lifted a little on each tug, then all the way as it comes free)
static func pose(f: Dictionary, base: Dictionary) -> void:
	var e := float(f.stuck_t)
	var on: bool = f.stuck_on
	var tug := maxf(_bump(e, PULL.tug1, 6.3), _bump(e, PULL.tug2, 6.3))
	var dip := maxf(_bump(e, PULL.tug1 - 8.0, 3.6), _bump(e, PULL.tug2 - 8.0, 3.6))   # a little crouch, then the heave
	var free := clampf((e - PULL.free) / float(PULL.out - PULL.free), 0.0, 1.0)
	var t := base.duplicate()
	t.merge({ "dx": 0.0, "sp": 0.0, "ff": 0.0, "bf": 0.4 }, true)
	if on:   # the back leg planted, the front foot up on their chest; heave back against it, then kick them off
		var fo := clampf((e - PULL.foot[0]) / float(PULL.foot[1] - PULL.foot[0]), 0.0, 1.0)
		var kick := 0.0
		if e >= PULL.kick:
			kick = minf(1.0, (e - PULL.kick) / 3.0) * (1.0 if e < PULL.kick_end else maxf(0.0, 1.0 - (e - PULL.kick_end) / 5.4))
		var cf := Rig.leg_ik(21.0, 9.0)    # the foot on their chest
		var kf := Rig.leg_ik(29.0, -10.0)  # shot straight out
		t.merge({ "tl": 0.15 + 0.22 * dip - 0.55 * tug - 0.3 * free - 0.2 * kick, "hd": 0.05 + 0.2 * tug,
			"bl1": 0.12 + 0.12 * tug, "bl2": 0.12 + 0.35 * dip, "bf": 0.15 }, true)
		t.fl1 = -0.15 + (cf.x + 0.15) * fo + (kf.x - cf.x) * kick
		t.fl2 = 0.35 + (cf.y - 0.35) * fo + (kf.y - cf.y) * kick
		t.ff = -0.2 * fo - 0.3 * kick
	else:   # bent over the grip, heaving it up
		t.merge({ "tl": 0.6 + 0.15 * dip - 0.45 * tug - 0.5 * free, "hd": -0.1 + 0.2 * tug, "fl1": -0.6 + 0.25 * tug,
			"fl2": 1.25 + 0.3 * dip - 0.6 * tug - 0.4 * free, "bl1": 0.6 - 0.2 * tug, "bl2": 1.0 + 0.3 * dip - 0.5 * tug - 0.4 * free }, true)
	var k := 1.0 - exp(-30.0 * T.DT)
	for key in Rig.KEYS:
		f.pose[key] += (float(t[key]) - f.pose[key]) * k
	if not gripping(f):
		return
	var q: Dictionary = f.pose
	q.hp = 0.0
	q.ab = 0.0
	q.ch = 0.0
	q.fa3 = 0.0
	# the fist that puts the point where it is: half the blade in the floor, lifted on the tugs and as it comes free
	var lift := 17.0 * tug - 4.0 * dip + (BURY + 22.0) * free
	var fist := Vector2(f.stuck_x - f.facing * (Sword.TIP.x - Sword.FIST.x) * Sword.SCALE * Rig.S,
		f.stuck_y + BURY - lift - (Sword.TIP.y - Sword.FIST.y) * Sword.SCALE * Rig.S)
	var r := Rig.build(f.x, f.y, f.facing, q, f.rot, f.slide_k, f.stretch)
	var sh: Vector2 = (r.fa_up as Transform2D).origin
	var g := Vector2((fist.x - sh.x) * f.facing, fist.y - sh.y) / Rig.S
	var a := Rig.arm_ik(q.tl, g)
	q.fa1 = a.x
	q.fa2 = a.y
	f.sw = -Sword.arm_abs(q)   # the blade straight down
	f.tw = 1.0
