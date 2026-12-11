extends RefCounted
## Run through on the sword's point (sim only): the one a blade impales (combat.gd, a move's "impale") is carried on the
## point, on their back ("pinned"), until they're let go (release) or flung off (the move's fling: weapons/sword/moves.gd).
## Ported from the old plunge stab (prototype index.html pinOn).
##   impale   b is run through and carried on a's blade
##   carry    every frame: b's middle held on the point, a little back up the blade
##   release  let go of whoever's on it (the carrier hit or knocked out): they drop off it, briefly stunned
##   fling    a kill blow that impales (the Zenith) keeps its launch in the carrier's f.fling until the move's fling_at
##            frame: then they're thrown off the point as the kill (a ragdoll)

const T = preload("res://core/tuning.gd")
const Rig = preload("res://characters/rig.gd")
const Stage = preload("res://stages/stage.gd")
const State = preload("res://characters/fighter/state.gd")
const Sword = preload("res://weapons/sword/sword.gd")

const RIDE := 16.0                # px back up the blade from the point to the middle of someone carried on it
const LIE := 13.0                 # px above the floor the middle of someone pinned to it sits
const LET_GO_STUN := 21           # frames of hitstun for someone dropped off the blade (0.35 s)
const SETTLE := 0.55               # each frame, what's left of the gap between where they were run through and where they ride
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
	return Sword.blade_pts(f.R, f.sw, f.tw, 2, preload("res://cards/effects.gd").reach(f) * f.sl)


# ---------------------------------------------------------------- carried on the blade
## run through: b is carried on a's blade (a combo hit has just been applied to b)
static func impale(sim: Dictionary, a: Dictionary, b: Dictionary) -> void:
	if a.pin >= 0 or b.pin_by >= 0:
		return
	b.merge({ "st": "pinned", "st_t": 0, "vx": 0.0, "vy": 0.0, "ground": false, "knocked": true, "pin_by": a.id }, true)
	a.pin = b.id
	var e := ends(a)   # where they are against where they'll ride: eased out over a few frames (the blade drives on in)
	var at: Vector2 = (e[0] as Vector2) - ((e[0] as Vector2) - (e[1] as Vector2)).normalized() * RIDE
	b.pin_off = (b.R.centre as Vector2) - at
	State.event(sim, "impale", b, { "by": a.id })


## every frame a's blade has someone on it: where their middle goes (on the point while falling, on the floor once planted)
static func carry(sim: Dictionary, a: Dictionary) -> void:
	var b = by_id(sim, a.pin)
	if b == null or b.pin_by != a.id or a.R.is_empty():
		a.pin = -1
		return
	var e := ends(a)
	var tip: Vector2 = e[0]
	var at: Vector2 = tip - (tip - (e[1] as Vector2)).normalized() * RIDE
	var fy := Stage.floor_below(Stage.get_map(sim.map_id), at.x, at.y - 60.0)
	if not is_nan(fy):
		at.y = minf(at.y, fy - LIE)   # never carried down into the floor
	b.pin_off = (b.pin_off as Vector2) * SETTLE
	b.pin_at = at + (b.pin_off as Vector2)
	b.rot += wrapf(-PI / 2.0 - b.rot, -PI, PI) * (1.0 - SETTLE)   # tipped over onto their back
	b.facing = -a.facing
	b.vx = a.vx
	b.vy = a.vy
	place(b)
	var fl: Dictionary = a.fling
	if not fl.is_empty() and (a.st != "attack" or a.mt >= int(fl.at)):   # flung off the point: the kill
		a.pin = -1
		a.fling = {}
		b.pin_by = -1
		preload("res://animations/ragdoll.gd").start(sim, b, fl.v.x, fl.v.y, fl.spin, fl.secs, false)
		State.event(sim, "fling", b, { "by": a.id })


## a pinned fighter's body put where it's held: on their back (rot is in the body frame: the head out away from the carrier),
## its middle on the spot
static func place(b: Dictionary) -> void:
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
	a.fling = {}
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
			a.fling = {}
		f.pin_by = -1
