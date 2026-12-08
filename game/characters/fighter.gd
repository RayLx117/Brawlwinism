extends RefCounted
## One fighter: its state (a plain Dictionary, so the whole game can be saved, restored and hashed for rollback) and everything
## it does in a frame from its input packet. Both players run exactly this code; only where their packets come from differs.
## Hits aren't applied here: each step only builds this frame's live hitbox (f.hit); combat.gd then applies everyone's hits
## together, so neither player's attack lands first.
##
## States (f.st):
##   free       standing, walking, running, crouching, or in the air (jumps, fast fall, wall slide)
##   dash       the ground dash                 airdash    the 8-way air dash (no gravity)
##   slide      down out of a run or a dash     attack     an attack (f.move, frame f.mt)
##   land       landing lag after an aerial     parry      the parry window        parrylock   a missed parry
##   parried    stunned by someone's parry      hitstun    hit by a combo hit      ragdoll     launched by a kill blow
##   dead       knocked out, waiting to drop back in

const T = preload("res://core/tuning.gd")
const In = preload("res://netcode/input.gd")
const Rig = preload("res://characters/rig.gd")
const Poses = preload("res://animations/poses.gd")
const Moves = preload("res://weapons/fists/moves.gd")
const Stage = preload("res://stages/stage.gd")
const Ragdoll = preload("res://animations/ragdoll.gd")

const ATTACK_BUFFER := 10     # frames an attack press waits to come out
const DASH_BUFFER := 8        # a dash pressed this soon before its cooldown ends still comes out
const COMBO_GAP := 18         # a press this soon after a string move ends still continues the string
const PARRY_READY := 18       # the parry-ready flash
const HURT_FRAMES := 14       # the flinch on being hit
const LAND_SQUASH := 5        # landing from a jump: a short knee bend (looks only: you can act at once)
const WALL_PAD := 2.0         # px kept between the outline and a wall
const RESPAWN := [0, 72]      # frames a KO keeps each fighter out (the player drops straight back in, the bot after 1.2 s)

static var F_DASH := T.F(T.DASH_TIME)
static var F_AIR_DASH := T.F(T.AIR_DASH_TIME)
static var F_SLIDE := T.F(T.SLIDE_TIME)
static var SLIDE_DECEL := (T.SLIDE_SPEED - T.SLIDE_END_SPEED) / T.SLIDE_TIME


static func create(id: int, map: Dictionary) -> Dictionary:
	var sp: Array = map.spawns[id]
	var f := {
		"id": id, "x": float(sp[0]), "y": float(map.floor[2]), "vx": 0.0, "vy": 0.0, "facing": int(sp[1]), "ground": true,
		"home": [float(map.homes[id][0]), float(map.homes[id][1])], "respawn": RESPAWN[mini(id, RESPAWN.size() - 1)],
		"st": "free", "st_t": 0, "time": 54 * id,
		# attacks
		"move": "", "mt": 0, "mhit": [], "mfrom": {}, "queued": false, "chain": 0, "since_atk": 999, "lunged": false, "hopped": false,
		"floated": false,
		# movement
		"walk_t": 0, "jumps": T.AIR_JUMPS, "airdashes": T.AIR_DASHES, "coyote": 0, "jbuf": 0, "abuf": 0, "dbuf": 0, "dbuf_v": Vector2.ZERO,
		"dash_v": Vector2.ZERO, "dash_t": 0, "dash_cd": 0, "airdash_cd": 0, "airdash_ready": 0, "since_dash": 999, "carry": false,
		"slide_t": 0, "slide_k": 0.0, "slide_hold": false, "slide_y": 0.0, "crouch_k": 0.0, "fastfall": false, "flip": 0,
		"land_t": 0, "squash": 0,
		"wall_touch": false, "wall_slide": false, "wall_t": 0.0, "wall_coyote": 0, "wall_x": 0.0, "wall_y": 0.0,
		# defence and damage
		"parry_t": 0, "parry_ok": false, "parry_cd": 0, "parry_ready": 0,
		"stun": 0, "hurt": 0, "hurt_kind": 0, "knocked": false, "damage": 0.0, "combo": 0, "rag": {}, "dead": 0,
		# body
		"pose": Poses.idle(54 * id * T.DT), "run": 0.0, "rot": 0.0, "stretch": 1.0, "push_arm": "fa",
		"R": {}, "R_prev": {}, "hit": [], "box": Rect2(),
	}
	f.R = build_rig(f)
	f.R_prev = f.R
	return f


# ================================================================ the step
static func step(sim: Dictionary, f: Dictionary, inp: PackedInt32Array) -> void:
	var map := Stage.get_map(sim.map_id)
	f.R_prev = f.R
	f.hit = []
	f.time += 1
	if f.st == "dead":
		f.dead -= 1
		if f.dead > 0:
			return
		respawn(sim, f)
	_timers(sim, f)
	if f.st == "ragdoll":
		Ragdoll.step(sim, f, map)
		_finish(sim, f, map)
		return

	var locked: bool = f.st in ["hitstun", "parried", "parry", "parrylock", "land"]
	var dir := 0 if locked else In.dir_x(inp)
	var down := not locked and In.held(inp, In.DOWN)
	var up := not locked and In.held(inp, In.UP)
	if f.knocked and dir != 0:
		f.knocked = false   # steering again after a hit
	if not locked:
		if In.pressed(inp, In.JUMP):
			f.jbuf = T.F(T.JUMP_BUFFER)
		if In.pressed(inp, In.ATTACK):
			f.abuf = ATTACK_BUFFER
	else:
		f.jbuf = 0
		f.abuf = 0
		f.dbuf = 0

	# ---- Shift: a dash with a direction, a parry without one. Both cancel a normal attack.
	if not locked and f.st != "airdash" and In.pressed(inp, In.SHIFT):
		if f.ground:
			if dir != 0:
				_try_dash(sim, f, Vector2(dir, 0))
			else:
				_try_parry(sim, f)
		else:
			var a := In.aim(inp)
			if a.length() > 0.1:
				_try_dash(sim, f, a.normalized())
			else:
				_try_parry(sim, f)
	elif f.dbuf > 0 and f.st in ["free", "attack", "slide"]:
		_try_dash(sim, f, f.dbuf_v, true)

	# ---- the state's own logic
	match f.st:
		"dash":
			f.dash_t -= 1
			if down and f.ground:
				_start_slide(sim, f, int(signf(f.dash_v.x)))
			elif f.dash_t <= 0:
				_set_state(f, "free")
				f.vx = f.dash_v.x * T.DASH_END_SPEED
				f.walk_t = T.F(T.WALK_TIME)   # you come out of it running
		"airdash":
			f.dash_t -= 1
			if f.dash_t <= 0:
				_set_state(f, "free")
				if absf(f.dash_v.x) > 0.1:
					f.vx = f.dash_v.x * T.AIR_DASH_EXIT
					f.carry = true
				else:
					f.vx *= 0.5
				f.vy = f.dash_v.y * T.AIR_DASH_EXIT * 0.6
		"slide":
			f.slide_t -= 1
			if not f.ground or f.slide_t <= 0:
				_set_state(f, "free")
		"land":
			f.land_t -= 1
			if f.land_t <= 0:
				_set_state(f, "free")
		"parry":
			f.parry_t -= 1
			if f.parry_t <= 0:
				if f.parry_ok:
					_set_state(f, "free")
				else:
					_set_state(f, "parrylock")
					f.land_t = T.F(T.PARRY_MISS_LOCK)
		"parrylock":
			f.land_t -= 1
			if f.land_t <= 0:
				_set_state(f, "free")
		"parried", "hitstun":
			f.stun -= 1
			if f.stun <= 0:
				_set_state(f, "free")
		"attack":
			_attack_tick(sim, f, dir, down)

	# ---- free: slides, crouching, attacks out of movement
	if f.st == "free" and f.ground:
		var running: bool = absf(f.vx) >= T.SLIDE_MIN_ENTRY * T.RUN_SPEED and dir == int(signf(f.vx))
		var out_of_dash: bool = f.since_dash <= T.F(T.DASH_GRACE) and absf(f.vx) > 200.0
		if (In.pressed(inp, In.DOWN) and running) or (down and out_of_dash):
			_start_slide(sim, f, int(signf(f.vx)))
	var crouching: bool = f.st == "free" and f.ground and down and absf(f.vx) < 200.0
	f.crouch_k += ((1.0 if crouching else 0.0) - f.crouch_k) * (1.0 - exp(-18.0 * T.DT))
	if f.abuf > 0 and f.st in ["free", "dash", "slide"]:
		var ctx := {
			"ground": f.ground, "slide": f.st == "slide", "dir": dir, "up": up, "down": down,
			"dash": f.ground and (f.st == "dash" or f.since_dash <= T.F(T.DASH_GRACE)),
			"crouch": f.crouch_k > 0.5 and down,
			"chain": f.chain if f.since_atk <= COMBO_GAP else 0,
		}
		_start_attack(sim, f, Moves.pick(ctx), dir)

	# ---- jumping
	_jump(sim, f, inp, dir)

	# ---- fast fall: down in the air, once near the top of the jump or coming down
	if f.st == "free" and not f.ground and down and not f.fastfall and f.vy > T.FAST_FALL_FROM:
		f.fastfall = true
		f.vy = maxf(f.vy, T.FAST_FALL_KICK)
		f.flip = 0
		_event(sim, "fastfall", f)

	_move(sim, f, map, dir)
	_finish(sim, f, map)


# ================================================================ timers
static func _timers(sim: Dictionary, f: Dictionary) -> void:
	f.st_t += 1
	f.since_dash += 1
	f.since_atk += 1
	f.jbuf = maxi(0, f.jbuf - 1)
	f.abuf = maxi(0, f.abuf - 1)
	f.dbuf = maxi(0, f.dbuf - 1)
	f.dash_cd = maxi(0, f.dash_cd - 1)
	f.hurt = maxi(0, f.hurt - 1)
	f.squash = maxi(0, f.squash - 1)
	f.coyote = T.F(T.COYOTE) if f.ground else maxi(0, f.coyote - 1)
	f.wall_coyote = maxi(0, f.wall_coyote - 1)
	f.parry_ready = maxi(0, f.parry_ready - 1)
	f.airdash_ready = maxi(0, f.airdash_ready - 1)
	if f.parry_cd > 0 and f.st != "parry":
		f.parry_cd -= 1
		if f.parry_cd == 0:
			f.parry_ready = PARRY_READY
	if f.airdash_cd > 0:
		f.airdash_cd -= 1
		if f.airdash_cd == 0:
			f.airdash_ready = PARRY_READY


static func _set_state(f: Dictionary, st: String) -> void:
	if f.st == "attack" and st != "attack":
		f.since_atk = 0
		f.move = ""
		f.slide_hold = false
		f.push_arm = "fa"
	if f.st == "slide" and st != "slide":
		f.slide_hold = false
	f.st = st
	f.st_t = 0


# ================================================================ dash and parry
static func _try_dash(sim: Dictionary, f: Dictionary, v: Vector2, buffered := false) -> void:
	if f.st in ["dash", "land"] and not buffered:   # too soon: remember it and fire when ready
		f.dbuf = DASH_BUFFER
		f.dbuf_v = v
		return
	if not (f.st in ["free", "attack", "slide"]):
		return
	if f.ground:
		if f.dash_cd > 0:
			f.dbuf = 0 if buffered else DASH_BUFFER
			f.dbuf_v = v
			return
		_set_state(f, "dash")
		f.dash_t = F_DASH
		f.dash_v = Vector2(signf(v.x), 0.0)
		f.facing = int(f.dash_v.x)
		f.dash_cd = T.F(T.DASH_COOLDOWN)
		f.since_dash = 0
		f.dbuf = 0
		f.chain = 0
		_event(sim, "dash", f)
		return
	if f.airdashes <= 0:
		return
	if f.airdash_cd > 0:
		f.dbuf = 0 if buffered else DASH_BUFFER
		f.dbuf_v = v
		return
	_set_state(f, "airdash")
	f.dash_t = F_AIR_DASH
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
	_event(sim, "airdash", f, { "dir": v })


static func _try_parry(sim: Dictionary, f: Dictionary) -> void:
	if f.parry_cd > 0 or not (f.st in ["free", "attack", "dash", "slide"]):
		return
	_set_state(f, "parry")
	f.parry_t = T.F(T.PARRY_WINDOW)
	f.parry_ok = false
	f.parry_cd = T.F(T.PARRY_COOLDOWN)
	f.chain = 0
	f.abuf = 0
	if f.ground:
		f.vx = 0.0
	_event(sim, "parry", f)


static func _start_slide(sim: Dictionary, f: Dictionary, d: int) -> void:
	if d == 0:
		d = f.facing
	_set_state(f, "slide")
	f.slide_t = F_SLIDE
	f.facing = d
	f.vx = d * T.SLIDE_SPEED
	f.chain = 0
	_event(sim, "slide", f)


# ================================================================ attacks
static func _start_attack(sim: Dictionary, f: Dictionary, id: String, dir: int) -> void:
	var mv: Dictionary = Moves.MOVES[id]
	var from_slide: bool = f.st == "slide"
	_set_state(f, "attack")
	f.since_atk = 999
	f.move = id
	f.mt = 0
	f.mhit = []
	f.queued = false
	f.abuf = 0
	f.lunged = false
	f.hopped = false
	f.floated = false
	f.chain = int(mv.get("next", 0))
	f.push_arm = String(mv.get("push_arm", "fa"))
	if mv.get("turn", false) and dir != 0:
		f.facing = dir
	# the body as it is now: the first key flows out of it (an over-the-top swing unwinds the short way first)
	var from := {}
	for k in Rig.KEYS:
		var v: float = f.pose[k]
		if k in ["fa1", "ba1", "fl1", "bl1"]:
			if v > PI + 0.3:
				v -= TAU
			elif v < -PI - 0.3:
				v += TAU
		from[k] = v
	from["st"] = f.stretch
	f.mfrom = from
	f.pose = from.duplicate()
	f.pose.erase("st")
	if from_slide or mv.get("slide", false):
		f.slide_hold = true   # the body stays down at the slide's height while the foot flicks up
	if id == "dair":
		f.fastfall = false
		f.vy = minf(f.vy, float(mv.hang))
	f.flip = 0
	_event(sim, "attack", f, { "move": id })


## one frame of an attack: chaining the string, lunges and hops, aerial floats, and the end
static func _attack_tick(sim: Dictionary, f: Dictionary, dir: int, down: bool) -> void:
	f.mt += 1
	var mv: Dictionary = Moves.MOVES[f.move]
	var t: int = f.mt
	if f.abuf > 0 and mv.has("link") and t >= mv.startup / 2:
		f.queued = true
		f.abuf = 0
	if f.queued and mv.has("link") and t >= mv.link and f.ground:
		var ctx := { "ground": true, "slide": false, "dash": false, "crouch": false, "dir": dir, "up": false, "down": down,
			"chain": f.chain }
		_start_attack(sim, f, Moves.pick(ctx), dir)
		return
	if t == mv.startup - 2:
		_event(sim, "swing", f, { "move": f.move })
	if mv.has("hop") and not f.hopped and t >= mv.startup - 1:
		f.hopped = true
		if f.ground:
			f.vy = -float(mv.hop)
			f.ground = false
			f.coyote = 0
	if not f.floated and t >= mv.startup:
		f.floated = true
		if mv.has("float"):   # the flying kick drives you on toward its direction
			var fl: Array = mv.float
			var v: float = f.vx * f.facing
			f.vx = f.facing * maxf(v, minf(fl[1], v + fl[0]))
			if f.vy > 0.0:
				f.vy *= fl[2]
		if mv.has("float_up"):
			f.vy = minf(f.vy, float(mv.float_up))
		if mv.has("float_down"):
			f.vy = maxf(f.vy, float(mv.float_down))
		f.fastfall = false
	if t >= Moves.total(mv):
		_set_state(f, "free")


# ================================================================ jumping
static func _jump(sim: Dictionary, f: Dictionary, inp: PackedInt32Array, dir: int) -> void:
	# slid too long without landing: the wall won't give you a jump any more (not even the double jump while you're on it)
	var wall_locked: bool = T.WALL_SLIDE_V0 + T.WALL_SLIDE_ACC * f.wall_t >= T.WALL_LOCK and not f.ground and f.wall_coyote > 0
	if f.jbuf > 0 and wall_locked:
		f.jbuf = 0
	if f.jbuf <= 0:
		_short_hop(f, inp)
		return
	var can := false
	match f.st:
		"free", "dash", "slide":
			can = true
		"attack":   # jump-cancel: an attack that hit lets you jump out once its hit frames are over
			var mv: Dictionary = Moves.MOVES[f.move]
			can = mv.get("jc", false) and not f.mhit.is_empty() and f.mt >= mv.startup + mv.active
	if not can:
		_short_hop(f, inp)
		return
	var grounded: bool = f.ground or f.coyote > 0
	var wall: bool = not f.ground and f.coyote <= 0 and f.wall_coyote > 0
	if not grounded and not wall and f.jumps <= 0:
		return
	f.jbuf = 0
	if f.st == "dash":
		f.vx = f.dash_v.x * T.DASH_END_SPEED   # a dash-jump keeps the run
	_set_state(f, "free")
	f.fastfall = false
	if wall:   # wall jump: holding toward the wall climbs it, anything else kicks off it
		var climb := In.held(inp, In.RIGHT)
		f.vy = -T.WALL_JUMP_V
		f.vx = -(T.WALL_JUMP_UP if climb else T.WALL_JUMP_OFF)
		f.facing = -1
		f.wall_coyote = 0
		f.wall_slide = false
		f.carry = false
		f.flip = 0
		_event(sim, "walljump", f, { "at": Vector2(f.wall_x, f.wall_y) })
	elif grounded:
		f.vy = -T.JUMP_V
		f.ground = false
		f.coyote = 0
		_event(sim, "jump", f)
	else:
		f.jumps -= 1
		f.vy = -T.DOUBLE_JUMP_V
		f.flip = T.F(T.FLIP_TIME)
		_event(sim, "djump", f)


## let go of jump while rising: the rise is cut short (not the somersault double jump, a hop out of an attack or a hit)
static func _short_hop(f: Dictionary, inp: PackedInt32Array) -> void:
	if f.st == "free" and not f.knocked and not In.held(inp, In.JUMP) and f.vy < -T.SHORT_HOP_V and f.flip <= 0 and not f.ground:
		f.vy = -T.SHORT_HOP_V


# ================================================================ moving
static func _toward(v: float, target: float, rate: float) -> float:
	return maxf(target, v - rate) if v > target else minf(target, v + rate)


static func _move(sim: Dictionary, f: Dictionary, map: Dictionary, dir: int) -> void:
	var dt := T.DT
	# ---- horizontal
	match f.st:
		"dash":
			var u := 1.0 - float(f.dash_t) / F_DASH
			f.vx = f.dash_v.x * lerpf(T.DASH_SPEED, T.DASH_END_SPEED, u)
		"airdash":
			var u := 1.0 - float(f.dash_t) / F_AIR_DASH
			var sp := lerpf(T.AIR_DASH_SPEED, T.AIR_DASH_EXIT, u)
			f.vx = f.dash_v.x * sp
			f.vy = f.dash_v.y * sp
		"slide":
			f.vx = signf(f.vx) * maxf(T.SLIDE_END_SPEED, absf(f.vx) - SLIDE_DECEL * dt)
		"parry", "parrylock":
			f.vx = 0.0 if f.ground else _toward(f.vx, 0.0, 900.0 * dt)
		"parried":
			f.vx = _toward(f.vx, 0.0, T.GROUND_FRICTION * 0.5 * dt) if f.ground else f.vx * pow(T.KNOCK_AIR_DRAG, dt)
		"hitstun":
			f.vx = _toward(f.vx, 0.0, T.KNOCK_FRICTION * dt) if f.ground else f.vx * pow(T.KNOCK_AIR_DRAG, dt)
		"land":
			f.vx = _toward(f.vx, 0.0, T.GROUND_FRICTION * dt)
		"attack":
			var mv: Dictionary = Moves.MOVES[f.move]
			if f.ground:
				if mv.get("slide", false):
					f.vx = signf(f.vx) * maxf(0.0, absf(f.vx) - SLIDE_DECEL * dt)
				elif mv.has("lunge") and f.mt >= mv.lunge[0] and f.mt < mv.lunge[0] + mv.lunge[1] and f.mhit.is_empty():
					f.vx = f.facing * maxf(f.vx * f.facing, float(mv.lunge[2]))   # stepping into it
				else:
					f.vx = _toward(f.vx, 0.0, T.GROUND_FRICTION * dt)   # ground attacks plant you
			else:
				_air_control(f, dir, false)
		_:
			if f.knocked and dir == 0:   # knocked about with no control: sliding to a stop / drifting through the air
				f.vx = _toward(f.vx, 0.0, T.KNOCK_FRICTION * dt) if f.ground else f.vx * pow(T.KNOCK_AIR_DRAG, dt)
			elif f.ground:
				if f.crouch_k > 0.5:
					f.vx = _toward(f.vx, dir * T.CROUCH_SPEED, (T.GROUND_FRICTION if absf(f.vx) > T.CROUCH_SPEED else T.CROUCH_ACCEL) * dt)
					if dir != 0:
						f.facing = dir
				elif dir != 0:
					f.walk_t += 1
					var top := T.WALK_SPEED if f.walk_t < T.F(T.WALK_TIME) else T.RUN_SPEED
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
					f.vx = _toward(f.vx, 0.0, T.GROUND_FRICTION * dt)
			else:
				_air_control(f, dir, true)

	# ---- vertical
	if not f.ground and f.st != "airdash":
		var g := T.GRAVITY
		if f.st == "attack":
			var mv: Dictionary = Moves.MOVES[f.move]
			if mv.has("grav"):
				if f.mt < mv.startup:
					g *= mv.grav[0]
				elif f.mt < mv.startup + mv.active:
					g *= mv.grav[1]
		f.vy = minf(T.FAST_FALL if f.fastfall else T.MAX_FALL, f.vy + g * dt)
	if f.flip > 0:
		f.flip -= 1

	# ---- the wall slide: airborne, falling, pressed to a wall and not pushing away
	f.wall_slide = f.st == "free" and not f.ground and f.wall_touch and f.vy >= 0.0 and dir >= 0 and not f.fastfall and not f.knocked
	if f.wall_slide:
		f.wall_t += dt
		var vmax := minf(T.WALL_SLIDE_MAX, T.WALL_SLIDE_V0 + T.WALL_SLIDE_ACC * f.wall_t)
		if f.vy > vmax:
			f.vy = maxf(vmax, f.vy - T.WALL_SLIDE_BRAKE * dt)   # a fast fall onto the wall is caught over a moment
		f.vx = 60.0
		f.facing = 1
		f.carry = false
		f.flip = 0
		f.jumps = T.AIR_JUMPS   # the wall gives back the double jump, and the air dash once it's off cooldown
		if f.airdash_cd <= 0:
			f.airdashes = T.AIR_DASHES
	if not f.ground and f.wall_touch:
		f.wall_coyote = T.F(T.WALL_GRIP)

	# ---- integrate and collide
	var prev_x: float = f.x
	var prev_y: float = f.y
	f.x += f.vx * dt
	f.y += f.vy * dt
	var floor_y: float = map.floor[2]
	if f.x > map.wall - 6.0:
		f.x = map.wall - 6.0
		f.vx = minf(f.vx, 0.0)
	if f.y > floor_y + Stage.CLIFF_GRACE and prev_x <= map.floor[0] - 6.0 and f.x > map.floor[0] - 6.0:
		f.x = map.floor[0] - 6.0   # below the floor line, the cliff face under the open edge is a wall too
		f.vx = minf(f.vx, 0.0)
	var over := Stage.over_floor(map, f.x)
	if not f.ground and f.vy >= 0.0 and prev_y <= floor_y and f.y >= floor_y and over:
		_land(sim, f, floor_y)
	if f.ground and not over:
		f.ground = false
	if f.ground:
		f.jumps = T.AIR_JUMPS
		f.airdashes = T.AIR_DASHES
		f.wall_t = 0.0
		f.wall_slide = false
		f.fastfall = false
	elif f.vy < -100.0:
		f.fastfall = false

	f.run += absf(f.vx) * dt * (0.055 + 0.022 * _sprint_k(f))   # the legs turn over faster than the body travels


static func _air_control(f: Dictionary, dir: int, can_turn: bool) -> void:
	var dt := T.DT
	if dir != 0:
		var sp: float = f.vx * dir
		if sp < 0.0:
			f.carry = false   # pushing back against an air dash's carry breaks it
		if sp > T.AIR_SPEED:
			f.vx = dir * maxf(T.AIR_SPEED, sp - (T.CARRY_DRAG if f.carry else T.AIR_FRICTION) * dt)
		else:
			f.vx = dir * minf(T.AIR_SPEED, sp + T.AIR_ACCEL * dt)
		if can_turn:
			f.facing = dir
	else:
		f.vx = _toward(f.vx, 0.0, (T.CARRY_DRAG if f.carry else T.AIR_FRICTION) * dt)


static func _land(sim: Dictionary, f: Dictionary, floor_y: float) -> void:
	var impact: float = f.vy
	f.y = floor_y
	f.vy = 0.0
	f.ground = true
	f.flip = 0
	f.carry = false
	f.fastfall = false
	match f.st:
		"attack":
			var mv: Dictionary = Moves.MOVES[f.move]
			if mv.air:   # landing cuts an aerial short, with a little landing lag
				_set_state(f, "land")
				f.land_t = int(mv.get("land", 4))
		"airdash":   # an air dash into the floor carries on as a ground dash
			f.st = "dash"
			f.dash_v = Vector2(signf(f.vx) if absf(f.vx) > 1.0 else float(f.facing), 0.0)
			f.dash_t = mini(f.dash_t, F_DASH)
		"hitstun":
			f.stun = maxi(f.stun, 7)   # knocked down onto the floor: a beat before they can act
		"free":
			f.squash = LAND_SQUASH
	_event(sim, "land", f, { "v": impact })


static func _sprint_k(f: Dictionary) -> float:
	return clampf((absf(f.vx) - 150.0) / (T.RUN_SPEED - 150.0), 0.0, 1.0)


# ================================================================ the body: animation, rig, walls, hitboxes
static func _finish(sim: Dictionary, f: Dictionary, map: Dictionary) -> void:
	if f.st != "ragdoll":
		_animate(f)
	f.slide_k += ((1.0 if f.st == "slide" or f.slide_hold else 0.0) - f.slide_k) * (1.0 - exp(-22.0 * T.DT))
	f.R = build_rig(f)
	if f.st == "ragdoll":
		Ragdoll.collide(sim, f, map)
	else:
		_keep_off_walls(f, map)
	f.box = Rig.bounds(f.R)
	if f.st == "attack":
		_hitbox(f)
	if Stage.off_screen(map, Vector2(f.x, f.y - 50.0)):
		ko(sim, f)


static func build_rig(f: Dictionary) -> Dictionary:
	var hold := NAN
	if f.slide_hold and f.st != "slide":
		hold = f.slide_y
	var r := Rig.build(f.x, f.y, f.facing, f.pose, f.rot, f.slide_k, f.stretch, hold, f.push_arm)
	if f.st == "slide" and not is_nan(r.slide_y):
		f.slide_y = r.slide_y
	return r


## the wall is solid for the whole body: no fist, foot or head pokes into it. Pushed back out by however far the outline goes in.
## The cliff face under the open edge only counts for someone beside it (not for a body over the floor with a limb dipping below)
static func _keep_off_walls(f: Dictionary, map: Dictionary) -> void:
	var cliff: bool = not f.ground and f.x < map.floor[0] + 20.0
	var floor_y: float = map.floor[2]
	var over := -1e9
	var oy := 0.0
	var ox: float = map.wall
	for bone in Rig.BONE_PARTS:
		var m: Transform2D = f.R[bone]
		for p in Rig.PARTS[Rig.BONE_PARTS[bone]].hull:
			var w: Vector2 = m * p
			var wx: float = map.floor[0] if cliff and w.y > floor_y + Stage.CLIFF_GRACE else map.wall
			var d: float = w.x + WALL_PAD - wx
			if d > over:
				over = d
				oy = w.y
				ox = wx
	var same: bool = is_equal_approx(f.wall_x, ox)
	var glue: bool = over > 0.0 or (f.wall_slide and same and over > -40.0)   # sliding: stay glued while the pose settles
	if glue:
		f.x -= over
		f.vx = minf(f.vx, 0.0)
		f.R = build_rig(f)
	f.wall_touch = glue or over > -3.0
	f.wall_x = ox
	f.wall_y = oy


## the live hitbox this frame: capsules along the striking parts, plus the path each tip swept since the last frame
static func _hitbox(f: Dictionary) -> void:
	var mv: Dictionary = Moves.MOVES[f.move]
	if f.mt < mv.startup or f.mt >= mv.startup + mv.active:
		return
	var caps := []
	var r: float = mv.r
	for hb in mv.hitbox:
		var now := limb_chain(f.R, hb[0], hb[1])
		var before := limb_chain(f.R_prev, hb[0], hb[1]) if not f.R_prev.is_empty() else now
		for i in now.size() - 1:
			caps.append([now[i], now[i + 1], r])
		caps.append([before[0], now[0], r])   # the sweep
	f.hit = caps


## points along a limb, striking end first: fist > elbow > shoulder, or toe > ankle > knee > hip (n = how many)
static func limb_chain(R: Dictionary, limb: String, n: int) -> Array:
	var pts := []
	if limb[1] == "a":
		pts = [R[limb + "_lo"] * Vector2(0, 22), R[limb + "_lo"].origin, R[limb + "_up"].origin]
	else:
		var s := limb[0]
		pts = [R[s + "l_ft"] * Vector2(14, 6), R[s + "l_ft"].origin, R[s + "l_lo"].origin, R[s + "l_up"].origin]
	return pts.slice(0, n)


# ================================================================ animation
static func base_pose(f: Dictionary) -> Dictionary:
	var secs: float = f.time * T.DT
	if f.ground:
		var k := minf(1.0, absf(f.vx) / 90.0)
		var target := Poses.mix(Poses.idle(secs), Poses.mix(Poses.walk(f.run), Poses.sprint(f.run), _sprint_k(f)), k)
		if f.crouch_k > 0.01:
			var cw := minf(1.0, absf(f.vx) / T.CROUCH_SPEED)
			var cwalk := Poses.walk(f.run * 1.6)
			cwalk.tl = 0.55
			cwalk.hd = -0.38
			target = Poses.mix(target, Poses.mix(Poses.idle(secs, 1.0), cwalk, 0.28 * cw), f.crouch_k)
		return target
	return Poses.mix(Poses.JUMP, Poses.FALL, clampf((f.vy + 250.0) / 500.0, 0.0, 1.0))


static func _animate(f: Dictionary) -> void:
	var dt := T.DT
	var secs: float = f.time * T.DT
	var target := base_pose(f)
	var rate := 20.0 + 25.0 * _sprint_k(f)
	match f.st:
		"free":
			if f.fastfall and not f.ground:
				target = Poses.FASTFALL
			if f.wall_slide:   # the faster the slide, the more the trailing foot digs in and the head ducks
				var k := minf(1.0, f.vy / 600.0)
				target = Poses.WALLSLIDE.duplicate()
				target.hd += 0.25 * k
				target.tl += 0.08 * k
			if f.flip > 0:
				var e := 1.0 - float(f.flip) / T.F(T.FLIP_TIME)
				target = Poses.mix(target, Poses.TUCK, sin(PI * minf(1.0, e * 1.15)))
			if f.squash > 0 and f.ground:
				target = Poses.mix(target, Poses.idle(secs, 0.8), float(f.squash) / LAND_SQUASH)
		"dash":
			target = Poses.DASH
			rate = 40.0
		"airdash":
			target = Poses.AIRDASH
			rate = 40.0
		"slide":
			target = Poses.SLIDE
			rate = 30.0
		"land":
			target = Poses.mix(target, Poses.idle(secs, 0.8), minf(1.0, f.land_t / 4.0))
			rate = 30.0
		"parry":
			target = Poses.parry(target, f.st_t * T.DT)
			rate = 75.0
		"parrylock":
			target = Poses.over(target, Poses.XGUARD)
			target.tl = 0.02
			target.hd = 0.2
		"parried":
			target = Poses.parried(target, f.st_t * T.DT)
		"hitstun":
			if f.hurt > 0:
				var hk: Dictionary = Poses.LAUNCH if f.hurt_kind == 1 else Poses.RECOIL
				target = Poses.mix(target, Poses.over(target, hk), minf(1.0, f.hurt / 7.0))
				rate = 45.0
			else:
				target = Poses.mix(target, Poses.over(target, Poses.DAZED), 0.7)
		"attack":
			_animate_attack(f, target)
			_spin(f)
			return
	var k := 1.0 - exp(-rate * dt)
	for key in Rig.KEYS:
		var d: float = target[key] - f.pose[key]
		if key in ["fa1", "ba1", "fl1", "bl1"]:
			d = wrapf(d, -PI, PI)   # swing back the short way round after an over-the-top swing
		f.pose[key] += d * k
	f.stretch += (1.0 - f.stretch) * (1.0 - exp(-14.0 * dt))
	_spin(f)


## an attack's body: keyed exactly through the wind-up and the strike, then eased back to the stance through the recovery
static func _animate_attack(f: Dictionary, base: Dictionary) -> void:
	var mv: Dictionary = Moves.MOVES[f.move]
	var tracks: Dictionary = Moves.TRACKS[f.move]
	var t: int = f.mt
	if mv.get("crouch", false):
		base = Poses.idle(f.time * T.DT, 1.0)
	if mv.get("slide", false) and f.ground:
		base = Poses.SLIDE
	if t < Moves.keys_end(mv):
		for key in Rig.KEYS:
			if tracks.has(key):
				f.pose[key] = Moves.track_value(tracks[key], t, f.mfrom[key])
			else:
				f.pose[key] += (base[key] - f.pose[key]) * (1.0 - exp(-20.0 * T.DT))
		if tracks.has("st"):
			f.stretch = Moves.track_value(tracks.st, t, f.mfrom.st)
		return
	var k := 1.0 - exp(-float(mv.rec) * T.DT)
	for key in Rig.KEYS:
		var d: float = base[key] - f.pose[key]
		if key in ["fa1", "ba1", "fl1", "bl1"]:
			d = wrapf(d, -PI, PI)
		f.pose[key] += d * k
	f.stretch += (1.0 - f.stretch) * (1.0 - exp(-14.0 * T.DT))


## whole-body turns: the somersault on the double jump, lining up with an air dash; otherwise settling upright
static func _spin(f: Dictionary) -> void:
	var dt := T.DT
	if f.st == "free" and f.flip > 0:
		var e := 1.0 - float(f.flip) / T.F(T.FLIP_TIME)
		f.rot = TAU * (1.0 - pow(1.0 - e, 2.2))
	elif f.st == "airdash":
		var dv: Vector2 = f.dash_v
		var aim := atan2(dv.y, dv.x * f.facing if absf(dv.x) > 0.1 else 0.0001) + PI / 2.0
		f.rot += (aim - f.rot) * (1.0 - exp(-40.0 * dt))
	else:
		f.rot = wrapf(f.rot, -PI, PI) * exp(-14.0 * dt)
		if absf(f.rot) < 0.002:
			f.rot = 0.0


# ================================================================ KO and respawn
static func ko(sim: Dictionary, f: Dictionary) -> void:
	var c: Vector2 = f.R.centre if f.R.has("centre") else Vector2(f.x, f.y - 50.0)
	_event(sim, "ko", f, { "at": c, "damage": f.damage })
	f.st = "dead"
	f.dead = f.respawn
	f.rag = {}
	f.hit = []
	f.vx = 0.0
	f.vy = 0.0
	if f.dead <= 0:
		respawn(sim, f)


static func respawn(sim: Dictionary, f: Dictionary) -> void:
	f.merge({ "x": f.home[0], "y": f.home[1], "vx": 0.0, "vy": 0.0, "ground": false, "st": "free", "st_t": 0, "move": "",
		"rot": 0.0, "stretch": 1.0, "flip": 0, "wall_t": 0.0, "wall_slide": false, "wall_touch": false, "carry": false, "rag": {},
		"dead": 0, "damage": 0.0, "stun": 0, "hurt": 0, "parry_t": 0, "combo": 0, "knocked": false, "fastfall": false,
		"slide_hold": false, "slide_k": 0.0, "chain": 0, "jumps": T.AIR_JUMPS, "airdashes": T.AIR_DASHES }, true)
	f.pose = Poses.mix(Poses.JUMP, Poses.FALL, 0.5)
	f.R = build_rig(f)
	f.R_prev = f.R
	_event(sim, "respawn", f)


static func _event(sim: Dictionary, type: String, f: Dictionary, extra := {}) -> void:
	var e := { "type": type, "f": f.id, "x": f.x, "y": f.y }
	e.merge(extra)
	sim.events.append(e)
