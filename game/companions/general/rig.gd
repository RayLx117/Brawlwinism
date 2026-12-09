extends RefCounted
## The Divine General's skeleton: his bones (world transforms) from his pose, his hurt shapes, and the points his attacks
## strike from. Pure maths, shared by the sim (hits) and the view (drawing). Ported from the prototype's dgRig.
## He's drawn in his own units (S game px each): front = +x, the pelvis `hip` units above the floor.

const S := 2.0   # his units -> game px (about 3x a fighter's height)

## the pose channels (angles in radians, the rest in his units): torso lean, head, the front (blade) arm and the back arm,
## hip height, front / back foot targets from under the hip, a sway, and how much the scarf and blades flare
const KEYS := ["tl", "hd", "fa1", "fa2", "ba1", "ba2", "hip", "ffx", "ffy", "bfx", "bfy", "dx", "flare"]

## hurt ovals per bone kind: [x, y, rx, ry] in that bone's units (the same format as the fighters', characters/rig.gd)
const HURT := { "torso": [[2, -35, 34, 34]], "head": [[2, -20, 19, 22]], "upper_arm": [[0, 13, 13, 17]], "lower_arm": [[0, 24, 12, 24]],
	"skirt": [[2, 22, 22, 26]], "shin": [[0, 15, 11, 16]] }


static func T(x: float, y: float) -> Transform2D:
	return Transform2D(0.0, Vector2(x, y))


static func R(a: float) -> Transform2D:
	return Transform2D(a, Vector2.ZERO)


static func Sc(x: float, y: float) -> Transform2D:
	return Transform2D(Vector2(x, 0.0), Vector2(0.0, y), Vector2.ZERO)


## two equal 30-unit bones from the hip to an ankle target, the knee bending forward: [thigh angle, knee angle]
static func leg_ik(tx: float, ty: float) -> Vector2:
	var L := 30.0
	var d := minf(2.0 * L - 0.05, Vector2(tx, ty).length())
	var phi := atan2(-tx, ty)
	var A := acos(clampf(d / (2.0 * L), -1.0, 1.0))
	var a1 := phi - A
	var kx := -sin(a1) * L
	var ky := cos(a1) * L
	return Vector2(a1, atan2(-(tx - kx), ty - ky) - a1)


## his bones from g (x, y on the floor under him, facing, rot, tail, pose)
static func build(g: Dictionary) -> Dictionary:
	var q: Dictionary = g.pose
	var f := float(g.facing)
	var root := T(g.x + f * q.dx * S, g.y) * Sc(f * S, S)
	if g.rot != 0.0:
		root = root * T(0, -80) * R(g.rot) * T(0, 80)
	var pelvis := root * T(0, -q.hip)
	var LF := _leg(pelvis, q, 12.0, q.ffx, q.ffy)
	var LB := _leg(pelvis, q, -12.0, q.bfx, q.bfy)
	var torso := pelvis * T(0, -4) * R(q.tl)
	var head := torso * T(2, -69) * R(q.hd)
	var sash := pelvis * T(0, -2) * R(q.tl * 0.25)
	var fa_up := torso * T(31, -57) * R(q.fa1)
	var ba_up := torso * T(-29, -57) * R(q.ba1)
	var fl: float = q.flare
	return {
		"root": root, "pelvis": pelvis, "torso": torso, "head": head, "sash": sash,
		"lf_up": LF[0], "lf_lo": LF[1], "lf_ft": LF[2], "lb_up": LB[0], "lb_lo": LB[1], "lb_ft": LB[2],
		"fa_up": fa_up, "fa_lo": fa_up * T(0, 30) * R(q.fa2), "ba_up": ba_up, "ba_lo": ba_up * T(0, 30) * R(q.ba2),
		"sk_f": pelvis * T(12, -2) * R(LF[3] * (0.45 + 0.4 * clampf(q.ffy / 50.0, 0.0, 1.0))),
		"sk_b": pelvis * T(-12, -2) * R(LB[3] * 0.45),
		"tail": sash * T(14, -1) * R(g.get("tail", 0.0)),
		"hw_nu": head * T(21, -26) * R(-0.42 - 0.1 * fl), "hw_nl": head * T(21.4, -20) * R(-0.04 - 0.06 * fl),
		"hw_fu": head * T(-18, -26) * Sc(-1, 1) * R(-0.44 - 0.1 * fl), "hw_fl": head * T(-18.6, -20) * Sc(-1, 1) * R(-0.06 - 0.06 * fl),
		"wheel": head * Vector2(1, -76), "centre": root * Vector2(0, -80),
	}


## one leg: [thigh, shin, foot, thigh angle]
static func _leg(pelvis: Transform2D, q: Dictionary, hx: float, fx: float, fy: float) -> Array:
	var a := leg_ik(fx - hx, q.hip - 8.0 - fy)
	var up := pelvis * T(hx, 0) * R(a.x)
	var lo := up * T(0, 30) * R(a.y)
	var ft := lo * T(0, 30) * R(-a.x - a.y + (0.3 if fy > 0.5 else 0.0))
	return [up, lo, ft, a.x]


## his hurt shapes, in the format characters/rig.gd hurt_hit reads: [inverse bone, oval, scale]
static func hurt_shapes(B: Dictionary) -> Array:
	var out := []
	for e in [["torso", "torso"], ["head", "head"], ["fa_up", "upper_arm"], ["fa_lo", "lower_arm"], ["ba_up", "upper_arm"],
			["ba_lo", "lower_arm"], ["sk_f", "skirt"], ["sk_b", "skirt"], ["lf_lo", "shin"], ["lb_lo", "shin"]]:
		var m: Transform2D = B[e[0]]
		var inv := m.affine_inverse()
		var sc := sqrt(absf(m.determinant()))
		for o in HURT[e[1]]:
			out.append([inv, o, sc])
	return out


## the blade's point (the sword held point-down in the front fist), the back fist, the front foot, the front shoulder
static func blade_tip(B: Dictionary) -> Vector2:
	return (B.fa_lo as Transform2D) * Vector2(7.6, 118)


static func back_fist(B: Dictionary) -> Vector2:
	return (B.ba_lo as Transform2D) * Vector2(0, 40)


static func front_foot(B: Dictionary) -> Vector2:
	return (B.lf_ft as Transform2D) * Vector2(8, 4)


static func shoulder(B: Dictionary) -> Vector2:
	return (B.fa_up as Transform2D).origin
