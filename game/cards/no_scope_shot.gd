extends RefCounted
## No Scope (passive card), ported from the prototype: when an enemy is ragdolled and the card is ready, a red crosshair marks
## them; X whips out a sniper and shoots them, through the ragdoll (an exception: ragdolls can't normally be hit).
## The shot takes ANIM: the rifle whipped from over the back (WHIP), swung onto the target and tracking their torso right up to
## the shot (it's on them to time a parry), then the shot; the rifle stays up HOLD more. The shot is a line straight through
## their torso and on across the screen: that line is the hitbox. On the ground the shooter drops to one knee.
## The kb / pop are half a full horizontal kill, scaled by their damage as usual; the shot restarts their ragdoll, added to how
## they're already flying. Sim side (rollback-ready: frames, all state in f.snipe and f.card_cd); drawn by no_scope_view.gd.
## Card cooldowns live here too (f.card_cd: id -> [frames left, full length]); the HUD shows them as badges.

const T = preload("res://core/tuning.gd")
const In = preload("res://netcode/input.gd")
const Rig = preload("res://characters/rig.gd")
const State = preload("res://characters/fighter/state.gd")
const Ragdoll = preload("res://animations/ragdoll.gd")
const Effects = preload("res://cards/effects.gd")

const ID := "noScope"
const CD := 600            # frames (10 s); the card file shows it as CARD.cd
const DMG := 20.0
const KB := 280.0
const POP := 115.0
const SPIN := 8.0
const ANIM := 42           # frames from the press to the shot
const WHIP := 19           # the whip over the back
const HOLD := 15           # the rifle stays up after the shot
const RANGE := 2600.0
const SCALE := 1.35        # the rifle's size (px per rifle unit)
## how it's held once shouldered: the trigger hand GRIP_DOWN px below the eye line; FORE where the far hand holds the handguard
## (rifle units); REACH how straight the far arm is; STOCK where the stock is cut short at the shoulder; MAG where the near fist
## holds it (rifle units)
const GRIP_DOWN := 3.0
const FORE := Vector2(25.0, 6.5)
const REACH := 0.97
const STOCK := -9.0
const MAG := Vector2(13.5, 6.0)
const MUZZLE := 92.0
const BACK := 2.55         # the whip starts with the lead arm here against the torso, back behind the shoulder
## on one knee: the front foot's place from the hip (rig units), the back thigh / shin / foot laid along the floor, the lean
const KNEEL := { "fx": 10.0, "fy": 12.0, "bl1": 0.1, "bl2": 1.47, "bf": 2.9, "tl": 0.18 }


# ---- card cooldowns

static func cd_left(f: Dictionary, id: String) -> int:
	return int(f.card_cd[id][0]) if f.card_cd.has(id) else 0


static func start_cd(f: Dictionary, id: String, frames: int) -> void:
	if f.no_card_cd:
		f.card_cd.erase(id)
	else:
		f.card_cd[id] = [frames, frames]


static func tick_cds(f: Dictionary) -> void:
	if f.st != "snipe" and not (f.snipe as Dictionary).is_empty():   # knocked out of the shot (a hit, a knock-out)
		f.snipe = {}
	for id in f.card_cd.keys():
		f.card_cd[id][0] -= 1
		if f.card_cd[id][0] <= 0 or f.no_card_cd:
			f.card_cd.erase(id)


# ---- the shot

static func has_card(f: Dictionary) -> bool:
	return (f.cards as Array).has(ID)


static func ready(f: Dictionary) -> bool:
	return has_card(f) and cd_left(f, ID) <= 0 and not (f.st in ["ragdoll", "dead", "pinned", "snipe"])


## who it would shoot: a ragdolled enemy (the first one), or {}
static func target(sim: Dictionary, f: Dictionary) -> Dictionary:
	for o in sim.fighters:
		if o.id != f.id and o.st == "ragdoll" and o.R.has("centre"):
			return o
	return {}


## where on them it aims: the middle of the torso
static func aim_of(o: Dictionary) -> Vector2:
	return (o.R.abdomen as Transform2D) * Vector2(0.0, -4.0)


## X with the mark up: the rifle comes out (instead of attacking). -> true if it did
static func try_fire(sim: Dictionary, f: Dictionary, inp: PackedInt32Array) -> bool:
	if not In.pressed(inp, In.SNIPE) or not ready(f):
		return false
	var o := target(sim, f)
	if o.is_empty():
		return false
	start_cd(f, ID, CD)
	State.set_state(f, "snipe")
	f.abuf = 0
	f.snipe = { "t": 0, "at": aim_of(o), "tid": o.id, "fired": false }
	f.facing = int(signf(f.snipe.at.x - f.x)) if f.snipe.at.x != f.x else f.facing
	State.event(sim, "snipe_draw", f)
	return true


## every frame of the shot: tracking the target, the shot at ANIM, put away after HOLD
static func step(sim: Dictionary, f: Dictionary) -> void:
	if (f.snipe as Dictionary).is_empty():
		return
	if f.st != "snipe":   # knocked out of it
		f.snipe = {}
		return
	var S: Dictionary = f.snipe
	S.t += 1
	var o: Dictionary = sim.fighters[S.tid]
	var alive: bool = o.st != "dead" and o.R.has("centre")
	if alive and not S.fired:   # tracking their torso right up to the shot, turning to face them
		S.at = aim_of(o)
		if absf(S.at.x - f.x) > 1.0:
			f.facing = int(signf(S.at.x - f.x))
	if not S.fired and S.t >= ANIM:
		S.fired = true
		_shoot(sim, f, o if alive else {})
	if S.t >= ANIM + HOLD:
		f.snipe = {}
		State.set_state(f, "free")


static func _shoot(sim: Dictionary, f: Dictionary, o: Dictionary) -> void:
	var S: Dictionary = f.snipe
	var fr := rifle_frame(f.R, f)
	var at: Vector2 = S.at
	# the round starts at the back of the (cut) stock, on the barrel's line, so a target pressed right up against the shooter
	# still gets shot forward, never backward out of the muzzle
	var origin: Vector2 = fr.h + (fr.u * STOCK - fr.p) * SCALE
	var u := (at - origin).normalized() if at.distance_to(origin) > 0.5 else Vector2(f.facing, 0.0)
	var hit = null
	if not o.is_empty():
		var shapes := Rig.hurt_shapes(o.R)
		var d := 0.0
		while d <= RANGE:
			var q := origin + u * d
			if Rig.hurt_hit(shapes, q, 6.0):
				hit = q
				break
			d += 6.0
	sim.events.append({ "type": "snipe", "f": f.id, "x0": origin.x, "y0": origin.y, "x1": origin.x + u.x * RANGE, "y1": origin.y + u.y * RANGE,
		"hit": hit != null, "hx": hit.x if hit != null else 0.0, "hy": hit.y if hit != null else 0.0, "ux": u.x, "uy": u.y })
	if hit == null:
		return
	var dir := signf(u.x) if u.x != 0.0 else float(f.facing)
	if o.st == "parry":   # parried: the round is turned aside
		o.parry_ok = true
		o.parry_cd = 0
		o.parry_ready = 18
		Effects.proc(sim, o, "parried", hit)
		return
	Effects.add_damage(sim, o, DMG, f.id, hit)
	var ls := Ragdoll.launch_scale(o.damage, Ragdoll.cap(o))
	var rag: bool = o.st == "ragdoll"
	Ragdoll.start(sim, o, (o.vx if rag else 0.0) + dir * KB * ls, minf(o.vy if rag else 0.0, 0.0) - POP * ls, dir * SPIN, Ragdoll.rag_time(o.damage, Ragdoll.cap(o)), false)
	o.combo = 0
	Effects.proc(sim, f, "No Scope", hit)


# ---- the rifle's frame and the pose (shared with the view)

## the shoulder (world px)
static func shoulder(R: Dictionary) -> Vector2:
	return (R.fa_up as Transform2D).origin


## shouldered: the barrel on the line from the shoulder to the target, the grip pushed forward just far enough that the far
## hand, nearly straight, reaches the handguard in front of the bipod. -> { h: the grip, u: along the barrel }
static func hold(R: Dictionary, at: Vector2) -> Dictionary:
	var s := shoulder(R)
	var u := (at - s).normalized() if at.distance_to(s) > 0.5 else Vector2(1, 0)
	var p := _down(u)
	var reach := (Rig.LEN_UPPER_ARM + Rig.LEN_FOREARM + Rig.HAND_C.y) * Rig.S * REACH
	var fx := FORE.x * SCALE
	var fy := FORE.y * SCALE + GRIP_DOWN
	var a := maxf(2.0, sqrt(maxf(0.0, reach * reach - fy * fy)) - fx)
	return { "h": s + u * a + p * GRIP_DOWN, "u": u }


## whichever side of the barrel faces down, so the scope stays on top
static func _down(u: Vector2) -> Vector2:
	var p := Vector2(-u.y, u.x)
	return -p if p.y < 0.0 else p


## the rifle in the world: its grip h, along the barrel u, its down side p, the muzzle m. During the whip it lies along the lead
## forearm; over the end of the whip it swings round onto the aim line. It hangs from the near fist, at the mag
static func rifle_frame(R: Dictionary, f: Dictionary) -> Dictionary:
	var lo: Transform2D = R.fa_lo
	var fist: Vector2 = lo * Vector2(0.0, Rig.LEN_FOREARM + Rig.HAND_C.y)
	var u := lo.y.normalized()
	var S: Dictionary = f.snipe
	if not S.is_empty():
		var h := hold(R, S.at)
		var e := clampf((float(S.t) - WHIP * 0.55) / (WHIP * 0.45 + 3.0), 0.0, 1.0)
		var k := e * e * (3.0 - 2.0 * e)
		var a0 := u.angle()
		u = Vector2.from_angle(a0 + wrapf((h.u as Vector2).angle() - a0, -PI, PI) * k)
	var p := _down(u)
	var g := fist - (u * MAG.x + p * MAG.y) * SCALE
	return { "h": g, "u": u, "p": p, "m": g + u * MUZZLE * SCALE - p * SCALE }


## the pose while the rifle is out: whipped over the back, then shouldered on the aim; on one knee on the ground. tg: the pose it
## would have had; build: builds a rig from a pose (fighter.gd's, passed in so this file needn't know the body)
static func pose(f: Dictionary, tg: Dictionary, build: Callable) -> Dictionary:
	var S: Dictionary = f.snipe
	var out := tg.duplicate()
	var sy: float = f.y - 50.0
	var at: Vector2 = S.at
	var phi := atan2(sy - at.y, maxf(1.0, absf(at.x - f.x)))   # how far above level the target is
	# the chest turns to face the target (within what a body can do); the arms then hold the rifle the same way every time
	out.tl = clampf((KNEEL.tl if f.ground else 0.1) - phi, -1.1, 0.9)
	out.hp = 0.0
	out.ab = 0.0
	out.ch = 0.0
	out.hd = 0.08
	out.sp = 0.0
	if f.ground:   # down on one knee: front foot planted forward with its knee up, back knee on the floor, shin flat behind
		var fl := Rig.leg_ik(KNEEL.fx, KNEEL.fy)
		out.fl1 = fl.x
		out.fl2 = fl.y
		out.ff = 0.0
		out.bl1 = KNEEL.bl1
		out.bl2 = KNEEL.bl2
		out.bf = KNEEL.bf
		out.dx = 0.0
	var aim_abs := -PI / 2.0 - phi
	var hold_a: float = aim_abs - out.tl
	var kick := 0.25 * maxf(0.0, 1.0 - float(S.t - ANIM) / 7.2) if S.fired else 0.0
	# both hands placed by IK on the shouldered rifle: the near fist on the mag, the far arm out nearly straight to the handguard
	var R: Dictionary = build.call(out)
	var h := hold(R, at)
	var u: Vector2 = h.u
	var p := _down(u)
	var g: Vector2 = h.h - u * kick * 6.0   # recoil: kicked back along itself
	var q := shoulder(R)
	var near_t := g + (u * MAG.x + p * MAG.y) * SCALE
	var far_t := g + (u * FORE.x + p * FORE.y) * SCALE
	var fwd := float(f.facing)
	var nf := Rig.arm_ik(out.tl, Vector2((near_t.x - q.x) * fwd, near_t.y - q.y) / Rig.S)
	var nb := Rig.arm_ik(out.tl, Vector2((far_t.x - q.x) * fwd, far_t.y - q.y) / Rig.S)
	var end := hold_a + TAU   # the whip ends on the far side of the turn: the long way round, over the head
	var nf1: float = nf.x + TAU * roundf((end - nf.x) / TAU)
	var nb1: float = nb.x + TAU * roundf((end + 0.55 - nb.x) / TAU)
	var e := minf(1.0, float(S.t) / WHIP)
	var s := e * e * (3.0 - 2.0 * e)
	out.fa1 = BACK + (nf1 - BACK) * s
	out.fa2 = -0.05 + (nf.y + 0.05) * s
	out.fa3 = 0.0
	out.ba1 = (BACK + 0.55) + (nb1 - BACK - 0.55) * s
	out.ba2 = -1.0 + (nb.y + 1.0) * s
	out.ba3 = 0.0
	return out
