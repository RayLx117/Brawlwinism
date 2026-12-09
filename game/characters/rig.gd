extends RefCounted
## The fighter's body: part shapes, the pose → bone transforms (the rig), leg and arm IK, and hurtboxes.
## Rig units: each part has its pivot at (0, 0) and hangs along +y; S (1.25) scales rig units to px.
## Pose angles (radians, body frame): limbs swing forward with negative angles; 0 = hanging straight down, −π/2 = straight
## forward, ±π = straight up. tl = torso lean (forward +), hd = head, fa/ba = front/back arm (1 upper, 2 elbow, 3 wrist), fl/bl = front/back
## leg (1 hip, 2 knee), ff/bf = foot angle to the ground (toe down +), dx = body shift forward, sp = shoulder push into a punch.

const Tuning = preload("res://core/tuning.gd")
const S := Tuning.S

const KEYS := ["tl", "hd", "fa1", "fa2", "ba1", "ba2", "fl1", "fl2", "bl1", "bl2", "ff", "bf", "dx", "sp",
	"ch", "ab", "hp", "fa3", "ba3", "ly"]
## Rig v2 joints (2026-12-08). tl, the torso lean, is shared out along a three-piece spine: hips (SPINE[0]), abdomen (SPINE[1]),
## chest (SPINE[2]); the shares add up to 1, so the chest ends up at tl like the old one-piece torso. ch / ab / hp bend the chest,
## abdomen and hips on top of that (forward +), and fa3 / ba3 bend the front / back wrist (0 = straight, forward −). All start
## at 0, so every pose and move made before them looks the same. ly lifts the whole body off the floor (rig units, up +): the
## run's moment in the air, when neither foot is down.
const SPINE := [0.15, 0.35, 0.5]
const LEN_UPPER_ARM := 17.0
const LEN_FOREARM := 14.0      # elbow to the wrist
const HAND_C := Vector2(0, 5.75)  # the fist's centre, in hand space
const FIST_TIP := Vector2(0, 13)     # the knuckles, in hand space (the punch hitbox's tip)
const TOE_TIP := Vector2(14, 6)     # in foot space (the kick hitbox's tip)
const LEN_UPPER_LEG := 17.0
const LEN_LOWER_LEG := 12.0
const SOLE := [Vector2(-5, 8), Vector2(16, 8)]                    # heel, toe (foot space)
const SOLE_TIP := [Vector2(-5, 8), Vector2(16, 8), Vector2(21, 6)]   # plus the pointed toe, for the slide
const WAIST := Vector2(0, -7)       # the abdomen's pivot, in hips space
const RIBS := Vector2(0, -11)       # the chest's pivot, in abdomen space
const SHOULDER := Vector2(1, -3)    # in chest space
const NECK := Vector2(0, -7)        # in chest space
const HIP := Vector2(1.5, -1)       # each hip in hips space (x mirrored for the back leg)
const BELLY := Vector2(0, -22)      # whole-body turns pivot here (root space)

# ---- part shapes (rig units). fill = closed silhouette; ink = the brush outline (open where parts flow into each other);
# deco = solid ink marks; thin = fine lines. From the prototype (index.html SRC), refined in shapes.gd.
static var PARTS := {}


static func _static_init() -> void:
	PARTS = preload("res://characters/shapes.gd").build()


# ---------------------------------------------------------------- rig
## Builds every bone's transform for a fighter: where it stands (x, y = feet on the floor line), which way it faces, its pose
## (Dictionary of KEYS), whole-body turn (rot), slide (slide_k 0..1, slide_hold_y: keep this height), rear-leg stretch, and which
## arm the shoulder push (sp) goes into ("fa", "ba", "both"); twist: the share of it the other shoulder draws back. Returns { hips, abdomen, chest, head, fa_up, fa_lo, fa_hd, ba_up, ba_lo, ba_hd, fl_up, fl_lo, fl_ft, bl_up, bl_lo, bl_ft, centre }
static func build(x: float, y: float, facing: int, q: Dictionary, rot := 0.0, slide_k := 0.0, stretch_b := 1.0, slide_hold_y := NAN, push_arm := "fa", twist := 0.0) -> Dictionary:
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
	var root := Transform2D(0, Vector2(x + facing * q.dx * S, y - max_y - q.ly * S)) * base
	var centre := root * BELLY
	if rot != 0.0:
		root = root * Transform2D(0, BELLY) * Transform2D(rot, Vector2.ZERO) * Transform2D(0, -BELLY)
	var legs := _legs(root, q, stretch_b)
	var hips := root * Transform2D(q.tl * SPINE[0] + q.hp, Vector2.ZERO)
	var abdomen := hips * Transform2D(q.tl * SPINE[1] + q.ab, WAIST)
	var chest := abdomen * Transform2D(q.tl * SPINE[2] + q.ch, RIBS)
	var head := chest * Transform2D(q.hd, NECK)
	var r := {
		"hips": hips, "abdomen": abdomen, "chest": chest, "head": head, "centre": centre, "slide_y": slide_y,
		"fl_up": legs.f_up, "fl_lo": legs.f_lo, "fl_ft": legs.f_ft,
		"bl_up": legs.b_up, "bl_lo": legs.b_lo, "bl_ft": legs.b_ft,
	}
	for a in [["fa", q.fa1, q.fa2, q.fa3], ["ba", q.ba1, q.ba2, q.ba3]]:
		var push: float = q.sp if (push_arm == a[0] or push_arm == "both") else -q.sp * twist   # (twist: the torso turns, so
		# the other shoulder draws back as the punching one drives on)
		var up: Transform2D = chest * Transform2D(a[1], SHOULDER + Vector2(push, 0))
		var lo: Transform2D = up * Transform2D(a[2], Vector2(0, LEN_UPPER_ARM))
		r[a[0] + "_up"] = up
		r[a[0] + "_lo"] = lo
		r[a[0] + "_hd"] = lo * Transform2D(a[3], Vector2(0, LEN_FOREARM))
	return r


static func _legs(m0: Transform2D, q: Dictionary, stretch_b: float) -> Dictionary:
	var out := {}
	var lean: float = q.tl * SPINE[0] + q.hp
	for leg in [["f", 1.0, q.fl1, q.fl2, q.ff], ["b", -1.0, q.bl1, q.bl2, q.bf]]:
		var st: float = stretch_b if leg[0] == "b" else 1.0   # a kick at full extension stretches the rear leg a touch past its length
		var hip := Vector2(HIP.x * leg[1], HIP.y).rotated(lean)   # the hip rides on the hips; the leg's angle stays in body space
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

const BONE_PARTS := { "hips": "hips", "abdomen": "abdomen", "chest": "chest", "head": "head", "fa_up": "upper_arm",
	"fa_lo": "forearm", "fa_hd": "hand", "ba_up": "upper_arm", "ba_lo": "forearm", "ba_hd": "hand", "fl_up": "upper_leg", "fl_lo": "lower_leg", "fl_ft": "foot", "bl_up": "upper_leg", "bl_lo": "lower_leg",
	"bl_ft": "foot" }


# ---------------------------------------------------------------- IK
## keep the front foot on the floor: if its sole floats above the lowest point of the body (a rear heel up onto the toe, a
## keyed step), the front leg reaches down until it's planted (q's fl1 / fl2, changed in place; the foot keeps its angle)
static func plant_front(q: Dictionary, stretch_b := 1.0) -> void:
	var base := Transform2D(Vector2(S, 0), Vector2(0, S), Vector2.ZERO)
	var legs := _legs(base, q, stretch_b)
	var low := { "f": -1e9, "b": -1e9 }
	for side in low:
		for p in SOLE:
			low[side] = maxf(low[side], ((legs[side + "_ft"] as Transform2D) * p).y)
	var d: float = (low.b - low.f) / S   # rig units the front sole floats
	if d <= 0.05:
		return
	var lean: float = q.tl * SPINE[0] + q.hp
	var inv := base.affine_inverse()
	var ankle: Vector2 = inv * (legs.f_ft as Transform2D).origin - HIP.rotated(lean)
	var a := leg_ik(ankle.x, ankle.y + d)
	q.fl1 = a.x
	q.fl2 = a.y
	# out of reach: the rear leg, held at its length, swings further back for the rest (the body sinks onto the planted
	# front foot; a driving rear leg stays straight, heel up)
	legs = _legs(base, q, stretch_b)
	var lf := -1e9
	for p in SOLE:
		lf = maxf(lf, ((legs.f_ft as Transform2D) * p).y)
	var rest: float = (low.b - lf) / S
	if rest <= 0.05:
		return
	var back: Vector2 = (inv * (legs.b_ft as Transform2D).origin - Vector2(-HIP.x, HIP.y).rotated(lean)) / stretch_b
	var ny: float = back.y - rest / stretch_b
	a = leg_ik(-sqrt(maxf(0.0, back.length_squared() - ny * ny)), ny)
	q.bl1 = a.x
	q.bl2 = a.y


## two-bone leg IK: hip -> ankle target (rig units, body frame), knee bends forward. Returns [hip angle, knee angle]
static func leg_ik(tx: float, ty: float) -> Vector2:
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
	var reach := (LEN_UPPER_ARM + LEN_FOREARM + HAND_C.y) * clampf(ext, 0.05, 1.0)
	return arm_ik(tl, Vector2(-sin(dir), cos(dir)) * reach)


## same, to a target point (rig units, body frame, from the shoulder; +x = forward, +y = down)
static func arm_ik(tl: float, t: Vector2) -> Vector2:
	var l1 := LEN_UPPER_ARM
	var l2 := LEN_FOREARM + HAND_C.y   # to the fist's centre (the wrist straight)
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
	"head": [[2, -20, 11.5, 15.5], [14.5, -15, 6, 5]],
	"chest": [[0.5, -3.5, 11.5, 7.5]],
	"abdomen": [[0, -6.5, 8.5, 6.0], [0, 5.5, 5.5, 5.0]],
	"hips": [[0, -2.0, 4.6, 4.5]],
	"upper_arm": [[0.3, 6, 5.8, 10.5]],
	"forearm": [[0, 6.5, 3.8, 8.0]],
	"hand": [[0.1, 5.6, 5.4, 6.2]],
	"upper_leg": [[0, 6.5, 5.9, 10.5]],
	"lower_leg": [[0, 5, 4.5, 8.8]],
	"foot": [[5, 3.4, 10, 4.6]],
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
