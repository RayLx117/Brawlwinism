extends RefCounted
## Moving: walk and run, air control, dashes and slides in motion, gravity, wall slide, landing and floor collision.

const T = preload("res://core/tuning.gd")
const Moves = preload("res://weapons/fists/moves.gd")
const Stage = preload("res://stages/stage.gd")
const State = preload("res://characters/fighter/state.gd")
const Dash = preload("res://characters/fighter/dash.gd")
const Effects = preload("res://cards/effects.gd")


static func toward(v: float, target: float, rate: float) -> float:
	return maxf(target, v - rate) if v > target else minf(target, v + rate)


static func move(sim: Dictionary, f: Dictionary, map: Dictionary, dir: int) -> void:
	var dt := T.DT
	if f.boost_t > 0 and (not f.ground or f.st != "free" or dir != f.facing or f.crouch_k > 0.5 or f.knocked):
		f.boost_t = 0   # the sprint boost only lasts while you keep running the same way
	# ---- horizontal
	match f.st:
		"dash":
			var u := 1.0 - float(f.dash_t) / State.F_DASH
			f.vx = f.dash_v.x * lerpf(T.DASH_SPEED, T.DASH_END_SPEED, u)
		"airdash":
			var u := 1.0 - float(f.dash_t) / State.F_AIR_DASH
			var sp := airdash_speed(u)
			f.vx = f.dash_v.x * sp
			f.vy = f.dash_v.y * sp * airdash_up(u)
		"chase":
			var u := 1.0 - float(f.dash_t) / State.F_CHASE
			var sp := chase_speed(u)
			f.vx = f.dash_v.x * sp
			f.vy = 0.0 if f.ground else f.dash_v.y * sp
		"slide":
			f.vx = f.facing * Dash.slide_speed(f, 1.0 - float(f.slide_t) / maxf(1.0, f.slide_n))
		"parry", "parrylock":
			f.vx = 0.0 if f.ground else toward(f.vx, 0.0, 900.0 * dt)
		"parried":
			f.vx = toward(f.vx, 0.0, T.GROUND_FRICTION * 0.5 * dt) if f.ground else f.vx * pow(T.KNOCK_AIR_DRAG, dt)
		"hitstun":
			f.lock_v = maxf(0.0, f.lock_v - T.KNOCK_FRICTION * dt)
			var by := locker(sim, f)
			var gap := Moves.gap(Moves.MOVES[by.move], f.lock_gap) if not by.is_empty() else 0.0
			if not by.is_empty() and (f.x - by.x) * by.facing < gap - 2.0:
				# the combo lock: too close for the attacker's move (a first hit from point-blank, pinned on a wall), eased out
				# onto its spot. It never pulls anyone in or carries them along: each hit's shove shows, the next lunge closes it
				var out: float = minf((by.x + by.facing * gap - f.x) * by.facing * T.LOCK_RATE, T.LOCK_MAX)
				f.vx = by.facing * maxf(out, f.lock_v)   # (a hit's shove still plays out)
			else:
				f.vx = toward(f.vx, 0.0, T.KNOCK_FRICTION * dt) if f.ground else f.vx * pow(T.KNOCK_AIR_DRAG, dt) + f.steer * T.KNOCK_STEER * dt
		"land":
			f.vx = toward(f.vx, 0.0, T.GROUND_FRICTION * dt)
		"snipe":   # No Scope: down on one knee on the ground; drifting on through the air
			if f.ground:
				f.vx = toward(f.vx, 0.0, T.GROUND_FRICTION * dt)
			else:
				air_control(f, 0, false)
		"stuck":
			pass   # (set by the pull-out: weapons/sword/plunge.gd)
		"attack":
			var mv: Dictionary = Moves.MOVES[f.move]
			if f.ground:
				if mv.get("slide", false):
					f.vx = signf(f.vx) * maxf(0.0, absf(f.vx) - State.SLIDE_DECEL * dt)
				elif mv.has("lunge") and f.mt >= mv.lunge[0] and f.mt < mv.lunge[0] + mv.lunge[1] and f.mhit.is_empty() \
						and not crowded(sim, f, Moves.gap(mv, T.LUNGE_STOP)):
					var v: float = maxf(f.vx * f.facing, float(mv.lunge[2]))   # stepping into it...
					var room := ahead_of(sim, f) - Moves.gap(mv, T.LUNGE_STOP)
					if room < INF and (mv.has("gap") or mv.has("lock")):   # (moves that declare where they land)
						v = minf(v, maxf(0.0, room) / dt)   # ...never past the gap in one step
						if mv.get("arrive", false) and f.mt < mv.startup:   # carried speed spread to land on the contact frame
							v = minf(v, maxf(0.0, room) / (dt * float(mv.startup - f.mt)))
					f.vx = f.facing * v
				elif mv.has("lunge") and f.mt >= mv.lunge[0] and f.mt < mv.lunge[0] + mv.lunge[1] and f.mhit.is_empty():
					f.vx = 0.0   # the step stops dead at the move's gap (no sliding on inside it)
				elif mv.has("lunge") and f.mt == mv.lunge[0] + mv.lunge[1] and not mv.get("skid", false) \
						and (mv.has("gap") or mv.has("lock")):   # (the fists' standard; the sword's swings keep their slide)
					f.vx = 0.0   # ...and when its window ends: planted, no slide on into the target
				else:
					f.vx = toward(f.vx, 0.0, T.GROUND_FRICTION * dt)   # ground attacks plant you
			else:
				var v0: float = f.vx * f.facing
				air_control(f, dir, false)
				if mv.has("gap"):   # an aerial's drift arrives like a lunge: never inside its reach before the hit, and
					var v: float = f.vx * f.facing   # no speeding back up after it
					if not f.mhit.is_empty():
						v = minf(v, maxf(v0, 0.0))
					elif f.mt < mv.startup + mv.active:
						var room := ahead_of(sim, f) - float(mv.gap)
						if room < INF:
							v = minf(v, maxf(0.0, room) / dt)
					f.vx = f.facing * v
		_:
			if f.knocked and dir == 0:   # knocked about with no control: sliding to a stop / drifting through the air
				f.vx = toward(f.vx, 0.0, T.KNOCK_FRICTION * dt) if f.ground else f.vx * pow(T.KNOCK_AIR_DRAG, dt)
			elif f.ground:
				if f.crouch_k > 0.5:
					f.vx = toward(f.vx, dir * T.CROUCH_SPEED, (T.GROUND_FRICTION if absf(f.vx) > T.CROUCH_SPEED else T.CROUCH_ACCEL) * dt)
					if dir != 0:
						f.facing = dir
				elif dir != 0:
					f.walk_t += 1
					var top := T.WALK_SPEED if f.walk_t < T.F(T.WALK_TIME) else T.RUN_SPEED
					if f.boost_t > 0:
						top = T.RUN_SPEED + (T.SPRINT_BOOST_SPEED - T.RUN_SPEED) * boost_k(f)
						f.boost_t -= 1
					top *= Effects.run_k(sim, f)   # a weapon's Light, an Ink Pool underfoot
					var sp: float = f.vx * dir
					if sp < 0.0:
						f.vx += dir * T.GROUND_TURN * dt   # skid and turn
					elif sp <= top:
						f.vx = dir * minf(top, sp + T.GROUND_ACCEL * dt)
					else:
						f.vx = dir * maxf(top, sp - T.GROUND_FRICTION * dt)
					f.facing = dir
				else:
					f.walk_t = 0
					f.vx = toward(f.vx, 0.0, T.GROUND_FRICTION * dt)
			else:
				air_control(f, dir, true)

	# ---- vertical
	var vy0: float = f.vy
	if not f.ground and not (f.st in ["airdash", "chase"]):
		var g := T.GRAVITY
		if f.float_t > 0 and not f.fastfall:   # just out of an air dash, or an aerial that hit: gravity eases back in
			g *= 1.0 - float(f.float_t) / maxf(1.0, f.float_n)
		if f.st == "attack":
			var mv: Dictionary = Moves.MOVES[f.move]
			if mv.has("grav"):
				if f.mt < mv.startup:
					g *= mv.grav[0]
				elif f.mt < mv.startup + mv.active:
					g *= mv.grav[1]
		var top := T.FAST_FALL if f.fastfall else T.MAX_FALL
		if f.st == "hitstun" and not locker(sim, f).is_empty():   # locked in the air: they hang for the next hit
			g *= T.LOCK_GRAV
			top = T.LOCK_FALL
		f.vy = minf(top, f.vy + g * dt)
	if f.flip > 0:
		f.flip -= 1

	# ---- the wall slide: airborne, falling, pressed to a wall and not pushing away from it
	var wd: int = -f.wall_n   # the way the wall is from you
	var was_sliding: bool = f.wall_slide
	f.wall_slide = f.st == "free" and not f.ground and f.wall_touch and f.vy >= 0.0 and dir * wd >= 0 and not f.fastfall and not f.knocked
	if f.wall_slide:
		if not was_sliding:   # caught the wall: the arms and knees soak it up
			f.wall_sq = State.WALL_SQUASH
			f.wall_k = clampf(maxf(f.wall_in, vy0) / State.WALL_HARD, 0.0, 1.0)
		f.wall_t += dt
		var vmax := minf(T.WALL_SLIDE_MAX, T.WALL_SLIDE_V0 + T.WALL_SLIDE_ACC * f.wall_t)
		if vy0 > vmax:
			f.vy = maxf(vmax, vy0 - T.WALL_SLIDE_BRAKE * dt)   # a fast fall onto the wall is caught over a moment (the wall holds you up)
		else:
			f.vy = minf(f.vy, vmax)
		f.vx = 60.0 * wd
		f.facing = wd
		f.carry = false
		f.flip = 0
		f.jumps = T.AIR_JUMPS   # the wall gives back the double jump, and the air dash once it's off cooldown
		if f.airdash_cd <= 0:
			f.airdashes = T.AIR_DASHES
	if not f.ground and f.wall_touch:
		f.wall_coyote = T.F(T.WALL_GRIP)
	ledge_pop(sim, f, map, dir)

	# ---- integrate and collide: walls, ceilings, floors (platforms only from above, and not while dropping through)
	var prev_x: float = f.x
	var prev_y: float = f.y
	f.x += f.vx * dt
	f.y += f.vy * dt
	var side: Array = Stage.sweep_x(map, prev_x, f.x, f.y)
	if side[1] != 0:
		f.x = side[0]
		f.vx = minf(f.vx, 0.0) if side[1] < 0 else maxf(f.vx, 0.0)
	if f.vy < 0.0:
		var cy := Stage.ceiling(map, f.x, prev_y, f.y)
		if not is_nan(cy):
			f.y = cy + Stage.BODY_H
			f.vy = 0.0
	if not f.ground and f.vy >= 0.0:
		var ly := Stage.landing(map, f.x, prev_y, f.y, f.drop <= 0)
		if not is_nan(ly):
			land(sim, f, ly)
	if f.ground and is_nan(Stage.floor_at(map, f.x, f.y)):
		f.ground = false
	if f.ground:
		f.jumps = T.AIR_JUMPS
		f.airdashes = T.AIR_DASHES
		f.wall_t = 0.0
		f.wall_slide = false
		f.fastfall = false
	elif f.vy < -100.0:
		f.fastfall = false
	f.teeter += ((1.0 if teetering(f, map, dir) else 0.0) - f.teeter) * (1.0 - exp(-12.0 * dt))


## standing still at an open edge (no wall beyond it), facing out over it: the front foot is over nothing
static func teetering(f: Dictionary, map: Dictionary, dir: int) -> bool:
	if not f.ground or f.st != "free" or dir != 0 or absf(f.vx) > 40.0 or f.crouch_k > 0.3:
		return false
	var span := Stage.floor_span(map, f.x, f.y)
	if span.is_empty():
		return false
	var edge: float = span[1] if f.facing > 0 else span[0]
	if (edge - f.x) * f.facing > T.TEETER_REACH:
		return false
	var past := Vector2(edge + f.facing * 2.0, f.y)
	return is_nan(Stage.floor_at(map, past.x, past.y, 2.0)) and not Stage.solid_at(map, past + Vector2(0.0, -10.0))


## topping out just under a floor's corner (a climb that won't clear it, or falling past it), holding toward it: a hop up and
## over onto the floor instead of snagging on the lip
static func ledge_pop(sim: Dictionary, f: Dictionary, map: Dictionary, dir: int) -> void:
	if f.ground or not f.wall_touch or f.st != "free" or f.knocked or f.fastfall:
		return
	var wd: int = -f.wall_n
	if dir != wd:
		return
	var under: float = f.y - f.wall_top
	if under <= 0.0 or under > T.LEDGE_POP:
		return
	if f.vy < 0.0 and f.vy * f.vy / (2.0 * T.GRAVITY) > under + 2.0:
		return   # it'll clear the corner by itself
	if is_nan(Stage.floor_at(map, f.wall_x + wd * 2.0, f.wall_top)):
		return   # no floor on top of this wall
	f.vy = -sqrt(2.0 * T.GRAVITY * (under + T.LEDGE_POP_CLEAR))
	f.vx = wd * maxf(absf(f.vx), T.LEDGE_POP_SPEED)
	f.facing = wd
	f.wall_slide = false
	f.wall_kick = State.WALL_KICK
	f.wall_climb = true
	State.event(sim, "ledgepop", f, { "at": Vector2(f.wall_x, f.wall_top) })


static func air_control(f: Dictionary, dir: int, can_turn: bool) -> void:
	var dt := T.DT
	if dir != 0:
		var sp: float = f.vx * dir
		var top := T.AIR_SPEED * (1.0 + Effects.stat(f, "light") / 100.0)   # (a weapon's Light)
		if sp < 0.0:
			f.carry = false   # pushing back against an air dash's carry breaks it
		if sp > top:
			f.vx = dir * maxf(top, sp - carry_drag(f, sp) * dt)
		else:
			f.vx = dir * minf(top, sp + T.AIR_ACCEL * dt)
		if can_turn:
			f.facing = dir
	else:
		f.vx = toward(f.vx, 0.0, carry_drag(f, absf(f.vx)) * dt)


## how fast speed over the top bleeds off in the air: a carry (out of an air dash, a slide jump) hardly slows (above its top,
## from a dash cancel, it brakes quickly down to it); anything else slows like normal drift
static func carry_drag(f: Dictionary, sp: float) -> float:
	if not f.carry:
		return T.AIR_FRICTION
	return T.AIR_DASH_BRAKE if sp > f.carry_top + 1.0 else T.CARRY_DRAG


## the vertical part's share of that speed: a touch quicker through the dash, fading to AIR_DASH_UP_KEEP at its end, so an
## up or down dash covers the same distance as a sideways one and still rolls smoothly into the fall
static func airdash_up(u: float) -> float:
	return State.AIR_DASH_UP_COMP * lerpf(1.0, T.AIR_DASH_UP_KEEP / State.AIR_DASH_UP_COMP, u * u * u)


## the chase dash's speed u of the way through: the same burst shape as the air dash, shorter and a touch slower
static func chase_speed(u: float) -> float:
	return T.AIR_DASH_EXIT + (T.CHASE_SPEED - T.AIR_DASH_EXIT) * pow(1.0 - u, T.AIR_DASH_EASE)


## the air dash's speed u of the way through (0..1): a burst that eases off to the exit speed
static func airdash_speed(u: float) -> float:
	return T.AIR_DASH_EXIT + (T.AIR_DASH_SPEED - T.AIR_DASH_EXIT) * pow(1.0 - u, T.AIR_DASH_EASE)


static func land(sim: Dictionary, f: Dictionary, floor_y: float) -> void:
	var impact: float = f.vy
	f.land_k = clampf((impact - State.LAND_SOFT) / (State.LAND_HARD - State.LAND_SOFT), 0.15, 1.0)
	f.squash = State.LAND_SQUASH
	f.y = floor_y
	f.vy = 0.0
	f.ground = true
	f.flip = 0
	f.carry = false
	f.fastfall = false
	f.float_t = 0
	match f.st:
		"attack":
			var mv: Dictionary = Moves.MOVES[f.move]
			if mv.has("plunge") and f.mt >= mv.startup and f.mt < mv.startup + mv.active \
					and preload("res://weapons/sword/plunge.gd").land(sim, f, floor_y):
				pass   # the plunge stab: stuck in the floor
			elif mv.air:   # landing cuts an aerial short, with a little landing lag
				State.set_state(f, "land")
				f.land_t = int(mv.get("land", 4))
		"airdash":
			if f.dash_v.y > 0.3 and absf(f.dash_v.x) > 0.3:   # diagonally down into the floor: the dash-slide, even faster
				Dash.start_slide(sim, f, int(signf(f.dash_v.x)), true)
			else:   # straight down: a hard landing, right where it comes down
				State.set_state(f, "free")
				f.dash_t = 0
				f.vx = 0.0
				f.land_k = 1.0
		"chase":   # a chase into the floor ends there, still moving
			State.set_state(f, "free")
			f.dash_t = 0
		"hitstun":
			f.stun = maxi(f.stun, 7)   # knocked down onto the floor: a beat before they can act
	State.event(sim, "land", f, { "v": impact })


## a lunge stops short of stepping into someone's body: anyone standing in front of you, closer than `stop` (centre to centre:
## the move's gap, where it lands at full reach; otherwise LUNGE_STOP)
static func crowded(sim: Dictionary, f: Dictionary, stop0 := T.LUNGE_STOP) -> bool:
	for o in sim.fighters:
		if o.id == f.id or o.st in ["ragdoll", "dead"]:
			continue
		var ahead: float = (o.x - f.x) * f.facing
		var stop := stop0
		if ahead > -4.0 and ahead < stop and absf(o.y - f.y) < 60.0:
			return true
	return false


## how far ahead (centre to centre) the nearest fighter standing in front of f is, or INF
static func ahead_of(sim: Dictionary, f: Dictionary) -> float:
	var best := INF
	for o in sim.fighters:
		if o.id == f.id or o.st in ["ragdoll", "dead"]:
			continue
		var ahead: float = (o.x - f.x) * f.facing
		if ahead > -4.0 and absf(o.y - f.y) < 60.0:
			best = minf(best, ahead)
	return best


## the fighter holding f in a combo lock, or {} when f isn't locked (any more): the lock lasts while f is in hitstun from that
## string hit and the attacker is still attacking on the ground, and lets go if f ends up far off the spot
static func locker(sim: Dictionary, f: Dictionary) -> Dictionary:
	if f.lock_by < 0 or f.lock_t <= 0 or f.st != "hitstun":
		return {}
	var a: Dictionary = sim.fighters[f.lock_by]
	if a.st != "attack" or not a.ground:
		return {}
	if absf(f.x - (a.x + a.facing * Moves.gap(Moves.MOVES[a.move], f.lock_gap))) > T.LOCK_LEASH:
		return {}
	return a


## how much of the sprint boost is left (1 just out of the dash, 0 back to the run): held, then easing off
static func boost_k(f: Dictionary) -> float:
	var u := float(f.boost_t) / T.F(T.SPRINT_BOOST_TIME)
	return 1.0 - (1.0 - u) * (1.0 - u)
