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
}


static func idle(t: float, deep := 0.0) -> Dictionary:
	var c: Dictionary = STANCE
	var ph := t * BOB_W
	var b := 0.5 - 0.5 * cos(ph)            # 0 = top of the bounce, 1 = deepest knee bend
	var bh := 0.5 - 0.5 * cos(ph - 0.45)    # the hips follow...
	var bc := 0.5 - 0.5 * cos(ph - 0.9)     # ...then the chest and the fists...
	var bd := 0.5 - 0.5 * cos(ph - 1.3)     # ...then the head
	var d: float = c.height - c.sink * b * (1.0 - deep * 0.6) - 13.0 * deep   # hip-to-ankle height
	var f := Rig.leg_ik(c.front_foot, d)
	var k := Rig.leg_ik(c.back_foot, d)
	var tl: float = c.lean + 0.04 * bh + 0.4 * deep
	var hp: float = c.pelvis + 0.03 * bh
	var ab: float = c.belly
	var ch: float = c.chest + 0.05 * bc
	var chest_ang := tl + hp + ab + ch
	var fa := Rig.arm_ik(chest_ang, c.front_fist + Vector2(0.0, 1.6 * bc))
	var ba := Rig.arm_ik(chest_ang, c.back_fist + Vector2(0.0, 1.3 * bc))
	return make({
		"tl": tl, "hp": hp, "ab": ab, "ch": ch, "hd": c.head - chest_ang - 0.03 * bd - 0.2 * deep,
		"fa1": fa.x, "fa2": fa.y, "fa3": c.front_aim - chest_ang - fa.x - fa.y, "ba1": ba.x, "ba2": ba.y,
		"ba3": c.back_aim - chest_ang - ba.x - ba.y,
		"fl1": f.x, "fl2": f.y, "bl1": k.x, "bl2": k.y, "ff": 0.0, "bf": 0.0, "dx": 0.0, "sp": 0.0,
	})


## first steps: an upright, guarded walk (p = stride phase, radians)
static func walk(p: float) -> Dictionary:
	var f := _walk_leg(p)
	var b := _walk_leg(p + PI)
	return make({
		"tl": 0.12, "hd": -0.1, "fa1": -0.65 + 0.28 * sin(p), "fa2": -1.7, "ba1": -0.2 - 0.28 * sin(p), "ba2": -2.0,
		"fl1": f.x, "fl2": f.y, "bl1": b.x, "bl2": b.y, "ff": f.z, "bf": b.z, "dx": 0.0, "sp": 0.0,
	})


static func _walk_leg(q: float) -> Vector3:
	return Vector3(-(0.05 + 0.45 * sin(q)), 0.15 + 0.75 * maxf(0.0, cos(q - 0.4)),
		0.3 * maxf(0.0, -sin(q - 0.5)) - 0.08 * maxf(0.0, sin(q)))


## full sprint: deep lean with the head driving forward, high knee drive, heel kicked up behind, arms swept back
static func sprint(p: float) -> Dictionary:
	var f := _sprint_leg(p)
	var b := _sprint_leg(p + PI)
	return make({
		"tl": 0.62 + 0.03 * sin(2.0 * p), "hd": -0.42,
		"fa1": 0.62 + 0.1 * sin(p), "fa2": -0.12, "ba1": 0.8 - 0.1 * sin(p), "ba2": -0.08,
		"fl1": f.x, "fl2": f.y, "bl1": b.x, "bl2": b.y, "ff": f.z, "bf": b.z, "dx": 0.0, "sp": 0.0,
	})


static func _sprint_leg(q: float) -> Vector3:
	return Vector3(-(0.15 + 1.1 * sin(q)), 0.35 + 1.95 * maxf(0.0, cos(q - 0.55)),
		0.65 * maxf(0.0, -sin(q - 0.5)) - 0.1 * maxf(0.0, sin(q)))


static var TUCK := make({ "tl": 0.45, "hd": 0.25, "fa1": -1.35, "fa2": -1.7, "ba1": -1.05, "ba2": -1.9, "fl1": -1.95, "fl2": 2.35, "bl1": -1.6, "bl2": 2.25, "ff": 0.3, "bf": 0.3 })
static var AIRDASH := make({ "tl": 0.15, "hd": -0.2, "fa1": 0.5, "fa2": -0.1, "ba1": 0.7, "ba2": -0.1, "fl1": 0.25, "fl2": 0.5, "bl1": 0.55, "bl2": 0.35, "ff": 0.6, "bf": 0.7 })
## ground dash: thrown forward low, arms swept back
static var DASH := make({ "tl": 0.85, "hd": -0.55, "fa1": 1.0, "fa2": -0.05, "ba1": 1.15, "ba2": -0.05, "fl1": -0.9, "fl2": 1.5, "bl1": 0.75, "bl2": 0.9, "ff": 0.3, "bf": 0.6 })
## slide: leaning back, lead leg shot out flat along the floor, back leg tucked, trailing hand down
static var SLIDE := make({ "tl": -0.55, "hd": 0.3, "fa1": -1.0, "fa2": -1.55, "ba1": 1.25, "ba2": -1.5, "fl1": -1.45, "fl2": 0.15, "bl1": -1.4, "bl2": 2.75, "ff": -0.25, "bf": 0.0 })
## fast fall: lead foot stamped straight down, toe pointed, other knee tucked up, guard held tight
static var FASTFALL := make({ "tl": -0.04, "hd": 0.05, "fa1": -1.0, "fa2": -1.85, "ba1": -0.55, "ba2": -2.1, "fl1": 0.12, "fl2": 0.05, "bl1": -1.35, "bl2": 2.15, "ff": 1.25, "bf": 0.5 })
static var JUMP := make({ "tl": 0.24, "hd": -0.12, "fa1": -0.85, "fa2": -1.75, "ba1": -0.3, "ba2": -2.0, "fl1": -1.35, "fl2": 1.75, "bl1": -0.25, "bl2": 1.25, "ff": 0.45, "bf": 0.6 })
static var FALL := make({ "tl": 0.1, "hd": -0.04, "fa1": -1.05, "fa2": -1.45, "ba1": 0.05, "ba2": -1.9, "fl1": -0.55, "fl2": 0.45, "bl1": 0.35, "bl2": 0.55, "ff": 0.2, "bf": 0.3 })
## wall slide: facing the wall and pressed up against it, both fists flat on it, lead foot braced on it, rear knee tucked under
static var WALLSLIDE := make({ "tl": 0.18, "hd": 0.18, "fa1": -2.26, "fa2": -0.31, "ba1": -1.7, "ba2": -0.92, "fl1": -1.46, "fl2": 1.04, "bl1": -0.26, "bl2": 1.64, "ff": -0.31, "bf": 0.5 })
## ragdoll: weak springs pull the limbs toward this loose sprawl while the body tumbles
static var LIMP := make({ "tl": -0.25, "hd": -0.35, "fa1": 0.7, "fa2": -0.6, "ba1": 1.5, "ba2": -0.35, "fl1": -0.6, "fl2": 0.8, "bl1": 0.35, "bl2": 0.45, "ff": 0.3, "bf": 0.4 })
# partial poses (laid over another)
const XGUARD := { "tl": 0.08, "hd": 0.12, "fa1": -0.3, "fa2": -2.35, "ba1": -1.3, "ba2": -2.5 }
const RECOIL := { "tl": -0.32, "hd": -0.3, "fa1": -0.35, "fa2": -1.0, "ba1": 0.45, "ba2": -1.2 }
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
