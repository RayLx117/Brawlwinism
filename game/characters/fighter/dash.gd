extends RefCounted
## Shift: the ground dash, the 8-way air dash, the parry; and the slide.

const T = preload("res://core/tuning.gd")
const State = preload("res://characters/fighter/state.gd")
const Attack = preload("res://characters/fighter/attack.gd")


static func try_dash(sim: Dictionary, f: Dictionary, v: Vector2, buffered := false) -> void:
	if f.st in ["dash", "land"] and not buffered:   # too soon: remember it and fire when ready
		f.dbuf = State.DASH_BUFFER
		f.dbuf_v = v
		return
	if not (f.st in ["free", "attack", "slide"]):
		return
	if f.ground:
		if f.dash_cd > 0:
			f.dbuf = 0 if buffered else State.DASH_BUFFER
			f.dbuf_v = v
			return
		State.set_state(f, "dash")
		f.dash_t = State.F_DASH
		f.dash_v = Vector2(signf(v.x), 0.0)
		f.facing = int(f.dash_v.x)
		f.dash_cd = T.F(T.DASH_COOLDOWN)
		f.since_dash = 0
		f.dbuf = 0
		f.chain = 0
		State.event(sim, "dash", f)
		return
	if f.airdashes <= 0:
		return
	if f.airdash_cd > 0:
		f.dbuf = 0 if buffered else State.DASH_BUFFER
		f.dbuf_v = v
		return
	State.set_state(f, "airdash")
	f.dash_t = State.F_AIR_DASH
	f.float_t = 0
	f.dash_v = v
	f.airdashes -= 1
	f.airdash_cd = T.F(T.AIR_DASH_COOLDOWN)
	f.since_dash = 0
	f.dbuf = 0
	f.flip = 0
	f.fastfall = false
	f.carry = false
	f.chain = 0
	if absf(v.x) > 0.2:
		f.facing = int(signf(v.x))
	State.event(sim, "airdash", f, { "dir": v })


## the air dash (or the chase dash) is over, at its end or cancelled into an attack or a jump: you keep its speed, and
## gravity eases back in
static func end_airdash(f: Dictionary) -> void:
	State.set_state(f, "free")
	f.dash_t = 0
	if absf(f.dash_v.x) > 0.1:
		f.carry = true
		f.carry_top = T.AIR_DASH_EXIT
	f.float_t = State.F_AIR_DASH_FLOAT
	f.float_n = State.F_AIR_DASH_FLOAT


## the chase dash: just after landing a combo hit (f.confirm), once the hit frames are over. Not straight down on the floor
static func can_chase(f: Dictionary, v: Vector2) -> bool:
	if f.confirm <= 0 or (f.ground and v.y > 0.5):
		return false
	return f.st == "free" or Attack.cancel_ok(f)


## after the one you just hit: a short, quick dash any of 8 ways that ignores the air dash's cooldown and doesn't use it up.
## It's no dodge (you can be hit out of it), and there's one per hit
static func chase(sim: Dictionary, f: Dictionary, v: Vector2) -> void:
	if f.ground and v.y > 0.0:
		v = Vector2(signf(v.x), 0.0)
	State.set_state(f, "chase")
	f.dash_t = State.F_CHASE
	f.dash_v = v
	f.confirm = 0
	f.float_t = 0
	f.flip = 0
	f.fastfall = false
	f.carry = false
	f.chain = 0
	f.dbuf = 0
	f.abuf = 0
	if absf(v.x) > 0.2:
		f.facing = int(signf(v.x))
	if v.y < -0.1:
		f.ground = false
		f.coyote = 0
	State.event(sim, "chase", f, { "dir": v })


## 8-way: a stick's aim snaps to the nearest of the eight ways, so every dash is the same clean line
static func snap8(a: Vector2) -> Vector2:
	return Vector2.from_angle(roundf(a.angle() / (PI / 4.0)) * (PI / 4.0)).snapped(Vector2(0.0001, 0.0001)).normalized()


static func try_parry(sim: Dictionary, f: Dictionary) -> void:
	if f.parry_cd > 0 or not (f.st in ["free", "attack", "dash", "slide"]):
		return
	f.parry_cd_was = f.parry_cd
	State.set_state(f, "parry")
	f.parry_t = T.F(T.PARRY_WINDOW)
	f.parry_ok = false
	f.parry_cd = T.F(T.PARRY_COOLDOWN)
	f.chain = 0
	f.abuf = 0
	if f.ground:
		f.vx = 0.0
	State.event(sim, "parry", f)


## the slide: a burst of speed along the floor, easing off to the sprint boost's speed. fast = the dash-slide (an air dash
## diagonally down into the floor)
static func start_slide(sim: Dictionary, f: Dictionary, d: int, fast := false) -> void:
	if d == 0:
		d = f.facing
	State.set_state(f, "slide")
	f.slide_n = T.F(T.DASH_SLIDE_TIME if fast else T.SLIDE_TIME)
	f.slide_t = f.slide_n
	f.slide_v0 = T.DASH_SLIDE_SPEED if fast else T.SLIDE_SPEED
	f.facing = d
	f.vx = d * f.slide_v0
	f.chain = 0
	f.boost_t = 0
	State.event(sim, "slide", f, { "fast": fast })


## the slide's speed u of the way through (0..1)
static func slide_speed(f: Dictionary, u: float) -> float:
	return T.SLIDE_END_SPEED + (f.slide_v0 - T.SLIDE_END_SPEED) * pow(1.0 - u, T.SLIDE_EASE)


## leaving the floor out of a slide (a jump, or off a ledge): the slide's speed is kept as a carry, up to SLIDE_JUMP_KEEP
static func slide_carry(f: Dictionary) -> void:
	f.carry = true
	f.carry_top = minf(absf(f.vx), T.SLIDE_JUMP_KEEP)
