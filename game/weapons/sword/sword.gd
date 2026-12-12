extends RefCounted
## The sword: Ray's ink katana (reference/sword-ink.png, traced to reference/sword-trace.svg; sword.png is that trace baked
## with its outline and pale fill). Sim side only: where it sits in the hand, its stances, the keyed swings, and the blade's
## points for the hit test. fighter_view.gd draws it.
##
## Sword space: rig units of the forearm, drawn SCALE times bigger. The fist sits at FIST round the grip, the guard just past
## it at y = GUARD, and the blade runs on along +y, curving a little, to TIP. The wrist turns it by f.sw (radians, against the
## forearm); f.tw is which way the edge faces (1 as drawn, the edge leading a downward cut; -1 turned over, edge up; it
## narrows to a sliver through 0 as it turns).
##
## Keyed swings (moves with "grip"): each key places the grip (arm: [its direction from the shoulder in the body frame,
## 0 down, -pi/2 forward, +-pi up; its reach as a share of the full arm]), the blade's angle in the same frame (blade, or spin:
## its turn from where it started), which way the edge faces (twist) and the body (tl hd dx sp, the legs by angle or by
## ankle: fl / bl = [x, y] from the hip, and the feet); len: the blade's drawn length (f.sl, 1 = full): a blade swung round
## level toward you or away shortens to a sliver as it points at you, and past 0 (negative) it points the other way (the
## Quickdraw's draw round the hips; a swing that doesn't key it is back to full by its first key); far: the blade is on
## the far side of the body (drawn behind it), held until a later key says otherwise; far_arm: the lead forearm and hand go
## behind the head with it (the Draw Cut's wind-up); a one-handed swing with `off_keys` keys the free arm too (off: [its
## direction, its reach], like arm). Values follow a
## smooth curve through the keys (Hermite; zero speed at a stop, the start and the end); both arms are solved to the grip
## every frame with the elbows bending the natural way, and the wrist turns the blade to its angle. Ported from the prototype
## (index.html swordTrack / swordKeyPose), with its times in frames.

const Rig = preload("res://characters/rig.gd")

const FIST := Vector2(0, 19)       # the fist round the grip (sword space)
const GUARD := 27.5                # the guard: where the blade starts
const TIP := Vector2(8.14, 66.66)
const GRIP2 := Vector2(1, 11.5)    # where the off hand holds the grip in a two-handed swing
const SCALE := 1.7                 # drawn this much bigger than the trace
const TEX_RECT := Rect2(-10, 8, 20, 60)   # the area sword.png covers (sword space)
const REACH := Rig.LEN_UPPER_ARM + Rig.LEN_FOREARM + 5.75   # shoulder to fist, arm straight (rig units)

## stances, in the body frame (fa1 / ba1 against the torso as usual; abs = the blade's angle in the body frame)
const GUARD_HOLD := { "fa1": -0.55, "fa2": -1.05, "ba1": -0.42, "ba2": -1.0, "abs": -2.22 }   # both hands on the grip in front, blade up and out
const AIR_ABS := -1.8              # in the air: one hand, the arm as it is, blade out forward and a little up
## the parry, a supported block: the lead hand holds the blade upright in front (lead: upper arm / forearm angles in the body
## frame), the off arm's forearm braced across the back of the blade's middle (off); abs: the blade (+-pi = straight up)
const PARRY_HOLD := { "lead": [0.1, -1.0], "off": [-0.53, -2.6], "abs": -2.75 }
## sliding: the sword at the hip as if sheathed (lead / off: each fist from its shoulder, forward and down, rig units; abs: the
## blade back along the side, a touch up so it rides clear of the floor). The Quickdraw draws from here.
const SLIDE_HOLD := { "lead": Vector2(5.0, 15.0), "off": Vector2(2.0, 16.0), "abs": 1.78 }
const RUN_HOLD := SLIDE_HOLD   # sprinting and dashing: at the hip the same way (Ray 2026-12-12)
const BODY_KEYS := ["tl", "hd", "dx", "sp", "fl1", "fl2", "bl1", "bl2", "ff", "bf"]


## the sword's frame in the world, from the lead hand's bone (lv: a level cut's turn, from level(); zero for any other swing)
static func frame(hand: Transform2D, w: float, tw := 1.0, fs := 1.0, lv := Vector3.ZERO) -> Transform2D:
	var k := (-1.0 if tw < 0.0 else 1.0) * maxf(0.12, absf(tw))
	var base := hand * Transform2D(0.0, Rig.HAND_C) * Transform2D(w, Vector2.ZERO)
	if lv == Vector3.ZERO:
		return base * Transform2D(Vector2(SCALE * k, 0.0), Vector2(0.0, SCALE * fs), Vector2.ZERO) * Transform2D(0.0, -FIST)
	var ax := _level_axes(base.x, base.y, k, fs, lv)
	return Transform2D(ax[0], ax[1], base.origin) * Transform2D(0.0, -FIST)


## a level cut (moves with `level`): the blade swung flat round the body, seen from a little above. Its turn from side-on
## (cos = the drawn length f.sl, sin: + away from you, - toward you) is a real turn in 3D: the whole sword, hilt and all,
## foreshortens along its length and tips up as it points away (down as it points at you), and its flat, seen nearly
## edge-on (LEVEL_K), shows its width as it points into the screen. Eased in over the first frames and out at the end, so
## it starts and ends as the usual side-on sword. Returns (sin, the depth's squash, reach); zero when it's no level cut.
const LEVEL_K := 0.3
const LEVEL_CURVE := 0.4   # the blade's curve as it points at you or away (1 = true to life, reads as a hook at this size)
static func level(mv: Dictionary, t: float, sl: float, reach: float) -> Vector3:
	if not mv.get("level", false):
		return Vector3.ZERO
	var total := float(mv.startup + mv.active + mv.recovery)
	var lam := smoothstep(0.0, 4.0, t) * smoothstep(0.0, 6.0, total - t)
	var s := sqrt(maxf(0.0, 1.0 - sl * sl)) * (-1.0 if t < float(mv.startup) else 1.0)   # toward you before the hit, away after
	return Vector3(s, lerpf(1.0, LEVEL_K, lam), reach)


## a level cut's two axes (sword x: the width, sword y: the length) from the side-on ones (xa, ya; +y down)
static func _level_axes(xa: Vector2, ya: Vector2, k: float, fs: float, lv: Vector3) -> Array:
	var ux := ya.normalized()
	var up := Vector2(ux.y, -ux.x)
	if up.y > 0.0:
		up = -up
	var c := fs / lv.z
	var ln := (ux * c + up * (lv.y * lv.x)) * (ya.length() * SCALE * lv.z)
	var sg := 1.0 if (xa * k).dot(up) >= 0.0 else -1.0
	var wd := (-ux * (lv.x * LEVEL_CURVE) + up * (lv.y * c)) * (sg * xa.length() * SCALE * absf(k))
	return [wd, ln]


## the blade's centre line, guard (u 0) to tip (u 1), in sword space: straight, then curving out to the tip
static func centre(u: float) -> Vector2:
	var y := GUARD + (TIP.y - GUARD) * u
	var c := maxf(0.0, (y - 42.0) / (TIP.y - 42.0))
	return Vector2(1.8 + (TIP.x - 1.8) * c * c, y)


## n points along the blade in the world, tip first (for the hit test)
static func blade_pts(R: Dictionary, w: float, tw: float, n := 4, fs := 1.0, lv := Vector3.ZERO) -> Array:
	var m := frame(R.fa_hd, w, tw, fs, lv)
	var out := []
	for i in n:
		out.append(m * centre(1.0 - float(i) / (n - 1)))
	return out


## the lead arm's direction in the body frame (what the blade lines up with when f.sw is 0)
static func arm_abs(q: Dictionary) -> float:
	return q.tl + q.hp + q.ab + q.ch + q.fa1 + q.fa2 + q.fa3


## the lead fist from the shoulder (rig units, body frame: +x forward, +y down), from the pose
static func fist_from_shoulder(q: Dictionary, arm := "fa") -> Vector2:
	var a1: float = q.tl + q.hp + q.ab + q.ch + q[arm + "1"]
	var a2: float = a1 + q[arm + "2"]
	return Vector2(-sin(a1), cos(a1)) * Rig.LEN_UPPER_ARM + Vector2(-sin(a2), cos(a2)) * (Rig.LEN_FOREARM + Rig.HAND_C.y)


## solve the off arm so its fist holds the grip behind the lead hand (the blade at body-frame angle abs)
static func off_hand(q: Dictionary, abs_a: float, tw: float, fs := 1.0, lv := Vector3.ZERO) -> void:
	var k := (-1.0 if tw < 0.0 else 1.0) * maxf(0.12, absf(tw))
	var g := fist_from_shoulder(q) + Vector2((GRIP2.x - FIST.x) * SCALE * k, (GRIP2.y - FIST.y) * SCALE).rotated(abs_a)
	if lv != Vector3.ZERO:   # a level cut: the grip turned with the blade
		var ax := _level_axes(Vector2.RIGHT.rotated(abs_a), Vector2.DOWN.rotated(abs_a), k, fs, lv)
		g = fist_from_shoulder(q) + ax[0] * (GRIP2.x - FIST.x) + ax[1] * (GRIP2.y - FIST.y)
	var chest_a: float = q.tl + q.hp + q.ab + q.ch
	var a := Rig.arm_ik(chest_a, g)
	q.ba1 = a.x
	q.ba2 = a.y
	q.ba3 = 0.0


# ---------------------------------------------------------------- keyed swings
## at the start of a keyed swing: where it starts from (the pose, the grip, the blade), then the keys with any missing values
## carried on from the key before. Kept in the sim (f.mgrip).
static func track(f: Dictionary, mv: Dictionary) -> Array:
	var q: Dictionary = f.pose
	var k0: Dictionary = mv.keys[0]
	var v := fist_from_shoulder(q)
	var dir := atan2(-v.x, v.y)
	var ext := v.length() / REACH
	var bl: float = arm_abs(q) + f.sw
	var from := { "f": 0.0, "stop": true, "twist": float(f.tw), "len": float(f.sl) }
	var kb := float(k0.get("blade", bl))
	if float(k0.get("len", 1.0)) < 0.0 and absf(wrapf(bl + PI - kb, -PI, PI)) < absf(wrapf(bl - kb, -PI, PI)):
		bl += PI   # into a turned-round first key from a blade already pointing that way (a draw from the hip): stay turned
		from.len = -float(f.sl)
	from.arm = [dir + TAU * round((float(k0.arm[0]) - dir) / TAU), ext]
	var near := wrapf(float(k0.get("blade", 0.0)) - bl, -PI, PI)
	if k0.has("spin"):
		from.blade = bl
	elif absf(near) < 1.2:   # already close (chained straight out of the last swing): the short way, whichever way it's set to turn
		from.blade = float(k0.blade) - near
	elif int(mv.get("blade_dir", 1)) > 0:
		from.blade = float(k0.blade) - fposmod(float(k0.blade) - bl, TAU)
	else:
		from.blade = float(k0.blade) + fposmod(bl - float(k0.blade), TAU)
	for c in BODY_KEYS:
		from[c] = float(q[c])
	var vo := fist_from_shoulder(q, "ba")
	var off_dir := atan2(-vo.x, vo.y)
	for k in mv.keys:   # (the free arm, keyed: from where it is, the short way round)
		if k.has("off"):
			off_dir += TAU * round((float(k.off[0]) - off_dir) / TAU)
			break
	from.off = [off_dir, vo.length() / REACH]
	var tr := [from]
	for k in mv.keys:
		var p: Dictionary = tr[-1]
		var n: Dictionary = k.duplicate()
		for leg in ["fl", "bl"]:   # a leg keyed by its ankle (from the hip, rig units): solved to angles here
			if n.has(leg):
				var a := Rig.leg_ik(float(n[leg][0]), float(n[leg][1]))
				n[leg + "1"] = a.x
				n[leg + "2"] = a.y
				n.erase(leg)
		if n.has("spin"):
			n.blade = float(from.blade) + float(n.spin)
		if tr.size() == 1 and not n.has("len"):   # a swing that doesn't key the length: back to full by its first key
			n.len = 1.0
		for c in BODY_KEYS + ["twist", "off", "len"]:
			if not n.has(c):
				n[c] = p[c]
		tr.append(n)
	return tr


## the pose at frame t of a keyed swing: sets the body, solves the lead arm to the grip (and the off arm, two-handed), and the
## wrist's turn. Returns false once past the last key (the recovery takes over).
static func key_pose(f: Dictionary, mv: Dictionary, t: float) -> bool:
	var tr: Array = f.mgrip
	if tr.is_empty() or t > float(tr[-1].f):
		return false
	var i := 0
	while i < tr.size() - 2 and t >= float(tr[i + 1].f):
		i += 1
	var a: Dictionary = tr[i]
	var b: Dictionary = tr[i + 1]
	var h: float = float(b.f) - float(a.f)
	var u := clampf((t - float(a.f)) / maxf(0.001, h), 0.0, 1.0)
	var q: Dictionary = f.pose
	for c in BODY_KEYS:
		q[c] = _herm(tr, i, u, h, func(k): return float(k[c]))
	var dir := _herm(tr, i, u, h, func(k): return float(k.arm[0]))
	var ext := _herm(tr, i, u, h, func(k): return float(k.arm[1]))
	var blade := _herm(tr, i, u, h, func(k): return float(k.blade))
	f.tw = clampf(_herm(tr, i, u, h, func(k): return float(k.twist)), -1.0, 1.0)
	var ln := _herm(tr, i, u, h, func(k): return float(k.len))
	if ln < 0.0:   # turned through toward you: it now points the other way
		blade += PI
	f.sl = maxf(0.04, absf(ln))
	q.ch = 0.0
	q.ab = 0.0
	q.hp = 0.0
	q.fa3 = 0.0
	var chest_a: float = q.tl
	var arm := Rig.arm_ik_dir(chest_a, dir, ext)
	q.fa1 = arm.x
	q.fa2 = arm.y
	f.sw = blade - arm_abs(q)
	if mv.has("wrist"):   # the swing is in the arms: the wrist bends this much at most (eased in from the start pose)
		var lim := float(mv.wrist) + PI * maxf(0.0, 1.0 - t / 4.0)
		f.sw = clampf(wrapf(f.sw, -PI, PI), -lim, lim)
		blade = arm_abs(q) + f.sw
	if mv.get("two_hand", false):
		var reach: float = preload("res://cards/effects.gd").reach(f)
		off_hand(q, blade, f.tw, reach * f.sl, level(mv, t, f.sl, reach))
	elif mv.get("off_keys", false):   # the free arm keyed too: [direction, reach] like the grip
		var oa := Rig.arm_ik_dir(chest_a, _herm(tr, i, u, h, func(k): return float(k.off[0])), _herm(tr, i, u, h, func(k): return float(k.off[1])))
		q.ba1 = oa.x
		q.ba2 = oa.y
		q.ba3 = 0.0
	return true


## the last keyed frame of the swing in progress (-1: none)
static func keys_last(f: Dictionary) -> float:
	return -1.0 if (f.mgrip as Array).is_empty() else float(f.mgrip[-1].f)


## the blade is on the far side of the body (a key's `far`, held until a later key says otherwise): drawn behind it
static func far(f: Dictionary) -> bool:
	return key_flag(f, "far")


## a held key flag of the swing in progress: the last key at or before this frame that sets it (false outside keyed swings)
## (`far`: the blade behind the body; `far_arm`: the lead forearm and hand behind the head too)
static func key_flag(f: Dictionary, name: String) -> bool:
	if f.st != "attack" or (f.mgrip as Array).is_empty() or float(f.mt) > keys_last(f):
		return false
	var on := false
	for k in f.mgrip:
		if float(k.f) > float(f.mt):
			break
		if k.has(name):
			on = bool(k[name])
	return on


static func _herm(tr: Array, i: int, u: float, h: float, get: Callable) -> float:
	var u2 := u * u
	var u3 := u2 * u
	return (2.0 * u3 - 3.0 * u2 + 1.0) * get.call(tr[i]) + (u3 - 2.0 * u2 + u) * h * _tan(tr, i, get) \
		+ (-2.0 * u3 + 3.0 * u2) * get.call(tr[i + 1]) + (u3 - u2) * h * _tan(tr, i + 1, get)


static func _tan(tr: Array, j: int, get: Callable) -> float:
	if j == 0 or j == tr.size() - 1 or tr[j].get("stop", false):
		return 0.0
	return (get.call(tr[j + 1]) - get.call(tr[j - 1])) / (float(tr[j + 1].f) - float(tr[j - 1].f))


# ---------------------------------------------------------------- holding it
## the arms' stance for a pose target while holding the sword (not in a keyed swing), and the angle the wrist turns the blade
## toward: [target, blade angle (body frame) or NAN to line it up with the forearm, rate per second]
static func hold(f: Dictionary, target: Dictionary) -> Array:
	var st: String = f.st
	if st == "parry" or st == "parrylock":   # hilt to the cheek in both hands, a quick shake as it comes up
		var e: float = f.st_t / 60.0
		var jit := 0.05 * exp(-e / 0.12) * sin(e * 95.0) if st == "parry" else 0.0
		var p := target.duplicate()
		var tl: float = p.tl
		p.hd = 0.07 - tl   # head kept upright (no duck)
		p.fa1 = PARRY_HOLD.lead[0] - tl + jit
		p.fa2 = PARRY_HOLD.lead[1] - PARRY_HOLD.lead[0]
		p.ba1 = PARRY_HOLD.off[0] - tl + jit
		p.ba2 = PARRY_HOLD.off[1] - PARRY_HOLD.off[0]
		p.fa3 = 0.0
		p.ba3 = 0.0
		return [p, PARRY_HOLD.abs, 40.0]
	if st in ["hitstun", "parried", "ragdoll", "pinned"] or f.wall_slide:
		return [target, NAN, 30.0]
	if st == "attack":
		var mv: Dictionary = preload("res://weapons/fists/moves.gd").MOVES[f.move]
		if mv.has("blade_abs"):
			return [target, float(mv.blade_abs), 90.0]
		if mv.has("grip"):   # past its keys: back into the guard (or the air stance)
			if not f.ground:
				return [target, AIR_ABS, 11.0]
			var g := target.duplicate()
			g.fa1 = GUARD_HOLD.fa1
			g.fa2 = GUARD_HOLD.fa2
			return [g, GUARD_HOLD.abs, 11.0]
		return [target, NAN, 30.0]
	if st == "slide" and f.ground:   # carried at the hip as if sheathed: hand on the hilt, the blade lying back along the side
		var p := target.duplicate()
		var chest: float = p.tl + p.hp + p.ab + p.ch
		var fa := Rig.arm_ik(chest, SLIDE_HOLD.lead)
		var ba := Rig.arm_ik(chest, SLIDE_HOLD.off)
		p.fa1 = fa.x
		p.fa2 = fa.y
		p.ba1 = ba.x
		p.ba2 = ba.y
		p.fa3 = 0.0
		p.ba3 = 0.0
		return [p, SLIDE_HOLD.abs, 60.0]
	var run: bool = f.ground and (st == "dash" or (f.gait_s > 0.55 and absf(f.vx) > 220.0))
	if not f.ground and st != "dash":
		return [target, AIR_ABS, 14.0]
	var t := target.duplicate()
	if run:   # sprinting: carried at the hip like the slide, both hands on it, bobbing a little with the stride
		var chest: float = t.tl + t.hp + t.ab + t.ch
		var bob := Vector2(0.0, 0.8 * sin(f.run * 2.0))
		var fa := Rig.arm_ik(chest, RUN_HOLD.lead + bob)
		var ba := Rig.arm_ik(chest, RUN_HOLD.off + bob)
		t.fa1 = fa.x
		t.fa2 = fa.y
		t.ba1 = ba.x
		t.ba2 = ba.y
		t.fa3 = 0.0
		t.ba3 = 0.0
		return [t, RUN_HOLD.abs, 20.0]
	var sway := 0.04 * sin(f.time * 0.1 - 0.75)
	t.fa1 = GUARD_HOLD.fa1 + sway
	t.fa2 = GUARD_HOLD.fa2
	t.ba1 = GUARD_HOLD.ba1 + sway
	t.ba2 = GUARD_HOLD.ba2
	t.fa3 = 0.0
	t.ba3 = 0.0
	return [t, GUARD_HOLD.abs, 16.0]


## the wrist easing the blade toward its stance angle (after the pose is set for the frame)
static func turn_wrist(f: Dictionary, abs_a: float, rate: float) -> void:
	var w := 0.0 if is_nan(abs_a) else abs_a - arm_abs(f.pose)
	var k := 1.0 - exp(-rate / 60.0)
	f.sw += wrapf(w - f.sw, -PI, PI) * k
	f.sl += (1.0 - f.sl) * maxf(k, 1.0 - exp(-24.0 / 60.0))   # (a side-on length never lingers past its swing)
	f.tw += (1.0 - f.tw) * (1.0 - exp(-16.0 / 60.0))
