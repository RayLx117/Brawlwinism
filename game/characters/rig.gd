extends RefCounted
## The fighter's body: part shapes, the pose → bone transforms (the rig), leg and arm IK, and hurtboxes.
## Rig units: each part has its pivot at (0, 0) and hangs along +y; S (1.25) scales rig units to px.
## Pose angles (radians, body frame): limbs swing forward with negative angles; 0 = hanging straight down, −π/2 = straight
## forward, ±π = straight up. tl = torso lean (forward +), hd = head, fa/ba = front/back arm (1 upper, 2 elbow), fl/bl = front/back
## leg (1 hip, 2 knee), ff/bf = foot angle to the ground (toe down +), dx = body shift forward, sp = shoulder push into a punch.

const Tuning = preload("res://core/tuning.gd")
const S := Tuning.S

const KEYS := ["tl", "hd", "fa1", "fa2", "ba1", "ba2", "fl1", "fl2", "bl1", "bl2", "ff", "bf", "dx", "sp"]
const LEN_UPPER_ARM := 18.0
const LEN_FOREARM := 20.0      # elbow to the fist's centre
const LEN_UPPER_LEG := 21.0
const LEN_LOWER_LEG := 18.0
const FIST_C := Vector2(0, 20)
const FIST_TIP := Vector2(0, 23)    # the knuckles, in forearm space (the punch hitbox's tip)
const TOE_TIP := Vector2(12, 5)     # in foot space (the kick hitbox's tip)
const SOLE := [Vector2(-4.25, 6.8), Vector2(13.6, 6.8)]                         # heel, toe (foot space)
const SOLE_TIP := [Vector2(-4.25, 6.8), Vector2(13.6, 6.8), Vector2(17.8, 5.1)]   # plus the pointed toe, for the slide
const SHOULDER := Vector2(1, -27)   # in torso space
const NECK := Vector2(0, -31)
const HIP := Vector2(1.5, 3)        # each hip in pelvis space (x mirrored for the back leg)
const PELVIS_LEAN := 0.3            # the pelvis turns with this share of the torso's lean (the waist joint takes the rest)
const BELLY := Vector2(0, -16)      # whole-body turns pivot here (root space)
## Poses and moves give leg IK targets in the old chibi rig's units (legs 17 + 12 long); they're scaled to the new legs, so every
## pose keeps its shape.
const LEG_K := (LEN_UPPER_LEG + LEN_LOWER_LEG) / 29.0
const ARM_K := (LEN_UPPER_ARM + LEN_FOREARM) / 36.0

# ---- part shapes (rig units). fill = closed silhouette; ink = the brush outline (open where parts flow into each other);
# deco = solid ink marks; thin = fine lines. From the prototype (index.html SRC), refined in shapes.gd.
static var PARTS := {}


static func _static_init() -> void:
	PARTS = preload("res://characters/shapes.gd").build()


# ---------------------------------------------------------------- rig
## Builds every bone's transform for a fighter: where it stands (x, y = feet on the floor line), which way it faces, its pose
## (Dictionary of KEYS), whole-body turn (rot), slide (slide_k 0..1, slide_hold_y: keep this height), rear-leg stretch, and which
## arm the shoulder push (sp) goes into ("fa", "ba", "both"). Returns { torso, head, fa_up, fa_lo, ba_up, ba_lo, fl_up, fl_lo, fl_ft, bl_up, bl_lo, bl_ft, centre }
static func build(x: float, y: float, facing: int, q: Dictionary, rot := 0.0, slide_k := 0.0, stretch_b := 1.0, slide_hold_y := NAN, push_arm := "fa") -> Dictionary:
	var base := Transform2D(Vector2(facing * S, 0), Vector2(0, S), Vector2.ZERO)
	var probe := _legs(base, q, stretch_b)
	var max_y := -1e9
	for side in ["f", "b"]:
		for p in SOLE:
			max_y = maxf(max_y, (probe[side + "_ft"] * p).y)
	var slide_y := NAN
	if slide_k > 0.001:   # sliding: the body drops until the outstretched lead foot rides along the floor
		if not is_nan(slide_hold_y):
			max_y = slide_hold_y
		else:
			var fy := -1e9
			for p in SOLE_TIP:
				fy = maxf(fy, (probe["f_ft"] * p).y)
			max_y += (fy - max_y) * slide_k
		slide_y = max_y
	var root := Transform2D(0, Vector2(x + facing * q.dx * S, y - max_y)) * base
	var centre := root * BELLY
	if rot != 0.0:
		root = root * Transform2D(0, BELLY) * Transform2D(rot, Vector2.ZERO) * Transform2D(0, -BELLY)
	var legs := _legs(root, q, stretch_b)
	var torso := root * Transform2D(q.tl, Vector2.ZERO)
	var pelvis := root * Transform2D(q.tl * PELVIS_LEAN, Vector2.ZERO)
	var head := torso * Transform2D(q.hd, NECK)
	var r := {
		"torso": torso, "pelvis": pelvis, "head": head, "centre": centre, "slide_y": slide_y,
		"fl_up": legs.f_up, "fl_lo": legs.f_lo, "fl_ft": legs.f_ft,
		"bl_up": legs.b_up, "bl_lo": legs.b_lo, "bl_ft": legs.b_ft,
	}
	for a in [["fa", q.fa1, q.fa2], ["ba", q.ba1, q.ba2]]:
		var push: float = q.sp if (push_arm == a[0] or push_arm == "both") else 0.0
		var up: Transform2D = torso * Transform2D(a[1], SHOULDER + Vector2(push, 0))
		r[a[0] + "_up"] = up
		r[a[0] + "_lo"] = up * Transform2D(a[2], Vector2(0, LEN_UPPER_ARM))
	return r


static func _legs(m0: Transform2D, q: Dictionary, stretch_b: float) -> Dictionary:
	var out := {}
	var lean: float = q.tl * PELVIS_LEAN
	for leg in [["f", 1.0, q.fl1, q.fl2, q.ff], ["b", -1.0, q.bl1, q.bl2, q.bf]]:
		var st: float = stretch_b if leg[0] == "b" else 1.0   # a kick at full extension stretches the rear leg a touch past its length
		var hip := Vector2(HIP.x * leg[1], HIP.y).rotated(lean)   # the hip rides on the pelvis; the leg's angle stays in body space
		var up: Transform2D = m0 * Transform2D(leg[2], hip)
		var lo: Transform2D = up * Transform2D(leg[3], Vector2(0, LEN_UPPER_LEG * st))
		var ft: Transform2D = lo * Transform2D(leg[4] - leg[2] - leg[3], Vector2(0, LEN_LOWER_LEG * st))
		if st != 1.0:
			up = up * Transform2D(Vector2(1, 0), Vector2(0, st), Vector2.ZERO)
			lo = lo * Transform2D(Vector2(1, 0), Vector2(0, st), Vector2.ZERO)
		out[leg[0] + "_up"] = up
		out[leg[0] + "_lo"] = lo
		out[leg[0] + "_ft"] = ft
	return out


## The rig's bounding box in world px [x0, y0, x1, y1] (from every part's silhouette)
static func bounds(r: Dictionary) -> Rect2:
	var x0 := 1e9
	var y0 := 1e9
	var x1 := -1e9
	var y1 := -1e9
	for bone in BONE_PARTS:
		var m: Transform2D = r[bone]
		for p in PARTS[BONE_PARTS[bone]].hull:
			var w: Vector2 = m * p
			x0 = minf(x0, w.x); y0 = minf(y0, w.y); x1 = maxf(x1, w.x); y1 = maxf(y1, w.y)
	return Rect2(x0, y0, x1 - x0, y1 - y0)

const BONE_PARTS := { "torso": "torso", "pelvis": "pelvis", "head": "head", "fa_up": "upper_arm", "fa_lo": "forearm", "ba_up": "upper_arm",
	"ba_lo": "forearm", "fl_up": "upper_leg", "fl_lo": "lower_leg", "fl_ft": "foot", "bl_up": "upper_leg", "bl_lo": "lower_leg",
	"bl_ft": "foot" }


# ---------------------------------------------------------------- IK
## two-bone leg IK: hip -> ankle target (rig units, body frame), knee bends forward. Returns [hip angle, knee angle]
static func leg_ik(tx: float, ty: float) -> Vector2:
	tx *= LEG_K
	ty *= LEG_K
	var l1 := LEN_UPPER_LEG
	var l2 := LEN_LOWER_LEG
	var d := minf(l1 + l2 - 0.05, Vector2(tx, ty).length())
	var phi := atan2(-tx, ty)
	var a := acos(clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0))
	var a1 := phi - a
	var kx := -sin(a1) * l1
	var ky := cos(a1) * l1
	return Vector2(a1, atan2(-(tx - kx), ty - ky) - a1)


## two-bone arm IK in the body frame (rig units, from the shoulder): the elbow bends the natural way (the forearm folds toward
## the front of the upper arm), whatever way the arm points. dir: 0 = down, −π/2 = forward, ±π = up; ext = share of full reach.
## tl = the torso's lean (the returned upper-arm angle is against the torso). Returns [upper arm, elbow]
static func arm_ik_dir(tl: float, dir: float, ext: float) -> Vector2:
	var reach := 36.0 * clampf(ext, 0.05, 1.0)   # (old-rig units, like arm_ik's targets)
	return arm_ik(tl, Vector2(-sin(dir), cos(dir)) * reach)


## same, to a target point (rig units, body frame, from the shoulder; +x = forward, +y = down)
static func arm_ik(tl: float, t: Vector2) -> Vector2:
	t *= ARM_K
	var l1 := LEN_UPPER_ARM
	var l2 := LEN_FOREARM
	var d := clampf(t.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.01)
	var base := atan2(t.y, t.x)
	var al := acos(clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0))
	var best := Vector2(INF, INF)
	for sg in [1.0, -1.0]:
		var e := Vector2(cos(base + sg * al), sin(base + sg * al)) * l1
		var au := atan2(-e.x, e.y)                         # a body-frame direction as a limb angle
		var a2 := wrapf(atan2(-(t.x - e.x), t.y - e.y) - au, -PI, PI)
		if best.x == INF or (a2 <= 0.0 and best.y > 0.0):
			best = Vector2(au - tl, a2)
	return best


# ---------------------------------------------------------------- hurtboxes
## ovals riding each part, in that part's own space: [cx, cy, rx, ry]
const HURT := {
	"head": [[1.7, -16.8, 9.7, 13.0], [12.2, -12.6, 5.0, 4.2]],
	"torso": [[0.5, -22.5, 9.0, 10.5], [0, -6.5, 5.0, 7.5]],
	"pelvis": [[0, 2.5, 6.3, 4.8]],
	"upper_arm": [[0, 8.5, 3.4, 10.5]],
	"forearm": [[0, 7.5, 3.4, 8.5], [0.2, 20, 5.4, 5.4]],
	"upper_leg": [[0, 9.5, 4.6, 12.0]],
	"lower_leg": [[0, 7.5, 3.6, 11.0]],
	"foot": [[4.2, 2.9, 8.5, 3.9]],
}


## [{ m: Transform2D (world -> part, inverted once), e: oval }] for quick point tests
static func hurt_shapes(r: Dictionary) -> Array:
	var out := []
	for bone in BONE_PARTS:
		var inv: Transform2D = (r[bone] as Transform2D).affine_inverse()
		var sc := sqrt(absf((r[bone] as Transform2D).determinant()))
		for e in HURT[BONE_PARTS[bone]]:
			out.append([inv, e, sc])
	return out


## is world point p, grown by radius rad (px), inside any hurt oval?
static func hurt_hit(shapes: Array, p: Vector2, rad: float) -> bool:
	for s in shapes:
		var l: Vector2 = (s[0] as Transform2D) * p
		var e: Array = s[1]
		var rl: float = rad / s[2]
		var u: float = (l.x - e[0]) / (e[2] + rl)
		var v: float = (l.y - e[1]) / (e[3] + rl)
		if u * u + v * v <= 1.0:
			return true
	return false
