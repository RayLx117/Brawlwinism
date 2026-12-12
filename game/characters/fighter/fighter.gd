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
const State = preload("res://characters/fighter/state.gd")
const Dash = preload("res://characters/fighter/dash.gd")
const Attack = preload("res://characters/fighter/attack.gd")
const Jump = preload("res://characters/fighter/jump.gd")
const Move = preload("res://characters/fighter/move.gd")
const Body = preload("res://characters/fighter/body.gd")
const Anim = preload("res://animations/fighter_anim.gd")
const KO = preload("res://characters/fighter/ko.gd")
const Impale = preload("res://weapons/sword/impale.gd")
const Effects = preload("res://cards/effects.gd")
const NoScope = preload("res://cards/no_scope_shot.gd")

const RESPAWN := [0, 72]      # frames a KO keeps each fighter out (the player drops straight back in, the bot after 1.2 s)


static func create(id: int, map: Dictionary) -> Dictionary:
	var sp: Array = map.spawns[id]
	var f := {
		"id": id, "x": float(sp[0]), "y": float(sp[1]), "vx": 0.0, "vy": 0.0, "facing": int(sp[2]), "ground": true,
		"home": [float(map.homes[id][0]), float(map.homes[id][1])], "respawn": RESPAWN[mini(id, RESPAWN.size() - 1)],
		"st": "free", "st_t": 0, "time": 54 * id,
		# attacks
		"move": "", "mt": 0, "mhit": [], "mfrom": {}, "queued": false, "chain": 0, "chain_win": 0, "since_atk": 999, "lunged": false, "hopped": false,
		"floated": false, "cds": {}, "mgrip": [],
		# a weapon (weapons/): its id ("" = fists), per-hit damage; the sword's wrist turn and edge (sw, tw; and last frame's),
		# who's run through on your blade (pin) or whose blade you're run through on (pin_by)
		"wpn": "", "wpn_spec": {}, "wst": {}, "cards": [], "wpn_dmg": 10.0, "last_hit": -9999, "parry_at": -9999, "whits": 0, "bleed": 0,
		"gb_at": 0, "anchor_used": false, "qacc": 0.0, "snipe": {}, "card_cd": {}, "no_card_cd": false, "sw": 0.0, "tw": 1.0, "sw_prev": 0.0, "tw_prev": 1.0, "sl": 1.0, "sl_prev": 1.0, "fling": {}, "pin_off": Vector2.ZERO, "pin": -1, "pin_by": -1, "pin_at": Vector2.ZERO,
		# movement
		"walk_t": 0, "boost_t": 0, "jumps": T.AIR_JUMPS, "airdashes": T.AIR_DASHES, "coyote": 0, "jbuf": 0, "abuf": 0, "dbuf": 0, "dbuf_v": Vector2.ZERO,
		"dash_v": Vector2.ZERO, "dash_t": 0, "dash_cd": 0, "airdash_cd": 0, "airdash_ready": 0, "since_dash": 999, "carry": false,
		"slide_t": 0, "slide_n": 1, "slide_v0": 0.0, "slide_cd": 0, "carry_top": 0.0, "slide_k": 0.0, "slide_hold": false, "slide_y": 0.0, "crouch_k": 0.0, "fastfall": false, "flip": 0,
		"land_t": 0, "squash": 0, "arc": 0.0, "drift": 0.0, "leap": 99, "land_k": 0.0, "float_t": 0, "float_n": 1, "confirm": 0, "steer": 0, "parry_cd_was": 0,
		"wall_touch": false, "wall_slide": false, "wall_t": 0.0, "wall_coyote": 0, "wall_x": 0.0, "wall_y": 0.0, "wall_n": -1, "wall_in": 0.0, "wall_sq": 0, "wall_k": 0.0, "wall_kick": 0, "wall_climb": false, "wall_top": 0.0, "teeter": 0.0, "drop": 0,
		# defence and damage
		"parry_t": 0, "parry_ok": false, "parry_cd": 0, "parry_ready": 0,
		"stun": 0, "lock_by": -1, "lock_gap": 0.0, "lock_t": 0, "lock_v": 0.0, "hurt": 0, "hurt_n": 14, "hurt_kind": 0, "knocked": false, "damage": 0.0, "max_dmg": 200.0, "combo": 0, "rag": {}, "dead": 0,
		# body
		"pose": Poses.idle(54 * id * T.DT), "run": 0.0, "gait_s": 0.0, "turn_t": 0, "face_prev": int(sp[2]), "src": "", "off": Poses.make({}), "rot": 0.0, "stretch": 1.0, "push_arm": "fa", "feet": [],
		"R": {}, "R_prev": {}, "hit": [], "box": Rect2(),
	}
	f.R = Body.build_rig(f)
	f.R_prev = f.R
	return f

# ================================================================ the step
static func step(sim: Dictionary, f: Dictionary, inp: PackedInt32Array) -> void:
	var map := Stage.get_map(sim.map_id)
	f.R_prev = f.R
	f.sw_prev = f.sw
	f.tw_prev = f.tw
	f.sl_prev = f.sl
	f.hit = []
	f.time += 1
	if f.st == "dead":
		f.dead -= 1
		if f.dead > 0 or sim.get("dg", {}).get("owner", -1) == f.id:   # (his owner sits out while the Divine General fights)
			return
		KO.respawn(sim, f)
	_timers(sim, f)
	NoScope.tick_cds(f)   # card cooldowns
	if f.st == "ragdoll":
		Ragdoll.step(sim, f, map)
		_finish(sim, f, map)
		return
	if f.st == "pinned":   # run through on someone's blade: carried by them (Impale.carry places you), nothing else
		f.vx = 0.0
		f.vy = 0.0
		f.ground = false
		_finish(sim, f, map)
		return

	# Shift a moment before the direction: that was a dash, not a parry
	if f.st == "parry" and f.st_t <= T.SHIFT_GRACE and not f.parry_ok and In.held(inp, In.SHIFT):
		var a := In.aim(inp) if not f.ground else Vector2(In.dir_x(inp), 0)
		if a.length() > 0.1 and (f.ground or f.airdashes > 0):
			State.set_state(f, "free")
			f.parry_t = 0
			f.parry_cd = f.parry_cd_was
			State.event(sim, "parry_cancel", f)
			Dash.try_dash(sim, f, Dash.snap8(a) if not f.ground else a, true)
	var locked: bool = f.st in ["hitstun", "parried", "parry", "parrylock", "land"]
	var aiming: bool = f.st == "snipe"   # No Scope's rifle out: free to move and jump, but no attacks, dashes or parries
	var dir := 0 if locked else In.dir_x(inp)
	var down := not locked and In.held(inp, In.DOWN)
	var up := not locked and In.held(inp, In.UP)
	f.steer = In.dir_x(inp) if f.st == "hitstun" and not f.ground else 0   # bending your flight after a hit
	if f.knocked and dir != 0:
		f.knocked = false   # steering again after a hit
	if not locked:
		if In.pressed(inp, In.JUMP):
			f.jbuf = T.F(T.JUMP_BUFFER)
		if In.pressed(inp, In.ATTACK) and not aiming:
			f.abuf = State.ATTACK_BUFFER
	else:
		f.jbuf = 0
		f.abuf = 0
		f.dbuf = 0
	NoScope.try_fire(sim, f, inp)   # No Scope: X with the mark up whips out the rifle instead of attacking

	# ---- Shift: a dash with a direction, a parry without one. Both cancel a normal attack. Just after landing a hit, Shift
	# and a direction is the chase dash instead (any of 8 ways, even from the ground)
	var chase_aim := In.aim(inp) if not locked else Vector2.ZERO
	if aiming:
		pass
	elif not locked and In.pressed(inp, In.SHIFT) and chase_aim.length() > 0.1 and Dash.can_chase(f, Dash.snap8(chase_aim)):
		Dash.chase(sim, f, Dash.snap8(chase_aim))
	elif not locked and not (f.st in ["airdash", "chase"]) and In.pressed(inp, In.SHIFT):
		if f.ground:
			if dir != 0:
				Dash.try_dash(sim, f, Vector2(dir, 0))
			else:
				Dash.try_parry(sim, f)
		else:
			var a := In.aim(inp)
			if a.length() > 0.1:
				Dash.try_dash(sim, f, Dash.snap8(a))
			else:
				Dash.try_parry(sim, f)
	elif f.dbuf > 0 and f.st in ["free", "attack", "slide"]:
		Dash.try_dash(sim, f, f.dbuf_v, true)

	# ---- the state's own logic
	match f.st:
		"dash":
			f.dash_t -= 1
			if down and f.ground:
				Dash.start_slide(sim, f, int(signf(f.dash_v.x)))
			elif f.dash_t <= 0:
				State.set_state(f, "free")
				f.vx = f.dash_v.x * T.DASH_END_SPEED
				f.walk_t = T.F(T.WALK_TIME)   # you come out of it running
				if dir != 0 and dir == int(signf(f.dash_v.x)):   # ...or, still holding the way you dashed, sprinting
					f.boost_t = T.F(T.SPRINT_BOOST_TIME)
					f.vx = f.dash_v.x * T.SPRINT_BOOST_SPEED
		"airdash", "chase":
			f.dash_t -= 1
			if f.dash_t <= 0:
				var grounded: bool = f.ground
				Dash.end_airdash(f)
				f.vx = f.dash_v.x * T.AIR_DASH_EXIT
				f.vy = 0.0 if grounded else f.dash_v.y * T.AIR_DASH_EXIT * T.AIR_DASH_UP_KEEP
		"slide":
			f.slide_t -= 1
			if not f.ground:   # slid off a ledge: the speed carries on through the air
				State.set_state(f, "free")
				Dash.slide_carry(f)
				f.slide_cd = T.F(T.SLIDE_COOLDOWN)
			elif f.slide_t <= 0:
				State.set_state(f, "free")
				f.slide_cd = T.F(T.SLIDE_COOLDOWN)
				f.walk_t = T.F(T.WALK_TIME)   # up and running...
				if dir == f.facing:   # ...still holding the way you slid: straight into the sprint boost
					f.boost_t = T.F(T.SPRINT_BOOST_TIME)
					f.vx = f.facing * T.SPRINT_BOOST_SPEED
		"land":
			f.land_t -= 1
			if f.land_t <= 0:
				State.set_state(f, "free")
		"parry":
			f.parry_t -= 1
			if f.parry_t <= 0:
				if f.parry_ok:
					State.set_state(f, "free")
				else:
					State.set_state(f, "parrylock")
					f.land_t = T.F(T.PARRY_MISS_LOCK)
		"parrylock":
			f.land_t -= 1
			if f.land_t <= 0:
				State.set_state(f, "free")
		"parried", "hitstun":
			f.stun -= 1
			if f.lock_by >= 0:   # the combo lock (move.gd locker): once let go, it's over
				f.lock_t -= 1
				if Move.locker(sim, f).is_empty():
					f.lock_by = -1
			if f.stun <= 0:
				State.set_state(f, "free")
		"attack":
			Attack.tick(sim, f, dir, down, In.held(inp, In.ATTACK), up)
		"snipe":
			NoScope.step(sim, f)

	# ---- free: slides, crouching, attacks out of movement
	if f.st == "free" and f.ground:
		var running: bool = absf(f.vx) >= T.SLIDE_MIN_ENTRY * T.RUN_SPEED and dir == int(signf(f.vx))
		var out_of_dash: bool = f.since_dash <= T.F(T.DASH_GRACE) and absf(f.vx) > 200.0
		if f.slide_cd <= 0 and ((In.pressed(inp, In.DOWN) and running) or (down and out_of_dash)):
			Dash.start_slide(sim, f, int(signf(f.vx)))
	var crouching: bool = f.st == "free" and f.ground and down and absf(f.vx) < 200.0
	f.crouch_k += ((1.0 if crouching else 0.0) - f.crouch_k) * (1.0 - exp(-18.0 * T.DT))
	var dash_cancel: bool = (f.st == "airdash" and f.st_t >= State.F_AIR_DASH_CANCEL) or (f.st == "chase" and f.st_t >= State.F_CHASE_CANCEL)
	if f.abuf > 0 and (f.st in ["free", "dash", "slide"] or dash_cancel):
		if dash_cancel:   # attacking out of an air dash: the aerial comes out with the dash's speed behind it
			Dash.end_airdash(f)
		var ctx := {
			"ground": f.ground, "slide": f.st == "slide", "dir": dir, "up": up, "down": down,
			"dash": f.ground and (f.st == "dash" or f.since_dash <= T.F(T.DASH_GRACE)),
			"crouch": f.crouch_k > 0.5 and down,
			"chain": f.chain if f.since_atk <= f.chain_win else 0, "wpn": f.wpn,
		}
		var id := Moves.pick(ctx)
		var mvd: Dictionary = Moves.MOVES[id]
		var wait := int(f.cds.get(String(mvd.get("group", id)), 0))
		if ctx.chain > 0 and not mvd.has("cd") and not mvd.get("opener", false):
			wait = 0   # a chained string hit never waits a reuse delay (the true combo)
		if wait <= 0:   # a move on its cooldown waits (the press stays buffered)
			Attack.start(sim, f, id, dir)
		elif not mvd.has("cd"):
			f.abuf = maxi(f.abuf, 2)   # a reuse delay never drops the press: it comes out the frame the delay ends

	# ---- jumping
	Jump.jump(sim, f, inp, dir)

	# ---- fast fall: down in the air, once near the top of the jump or coming down; or a tap of down to cancel an aerial
	# that hit, once its hit frames are over
	if not f.ground and In.pressed(inp, In.DOWN) and not locked and not aiming and Attack.cancel_ok(f):
		State.set_state(f, "free")
		f.vy = maxf(f.vy, 0.0)
	# ---- drop-through platforms: standing on one, a press of down drops you through it; holding down in the air you fall
	# through them (the fast fall waits a moment, so a drop starts as a plain fall)
	if f.st in ["free", "snipe"] and f.ground and not locked and In.pressed(inp, In.DOWN) and Stage.is_platform(map, f.x, f.y):
		f.ground = false
		f.coyote = 0
		f.drop = State.F_DROP
		State.event(sim, "drop", f)
	elif not f.ground and down:
		f.drop = maxi(f.drop, 1)
	if f.st in ["free", "snipe"] and not f.ground and down and not f.fastfall and f.vy > T.FAST_FALL_FROM and f.drop <= State.F_DROP - T.F(T.DROP_FALL_WAIT):
		f.fastfall = true
		if f.float_t <= 0:   # (straight out of a dodge or a hit float it builds up from the speed you have: no snap)
			f.vy = maxf(f.vy, T.FAST_FALL_KICK)
		f.flip = 0
		State.event(sim, "fastfall", f)

	Move.move(sim, f, map, dir)
	_finish(sim, f, map)


# ================================================================ timers
static func _timers(sim: Dictionary, f: Dictionary) -> void:
	f.st_t += 1
	f.since_dash += 1
	f.leap = mini(99, f.leap + 1)
	f.float_t = maxi(0, f.float_t - 1)
	f.confirm = maxi(0, f.confirm - 1)
	f.since_atk += 1
	f.jbuf = maxi(0, f.jbuf - 1)
	f.abuf = maxi(0, f.abuf - 1)
	f.dbuf = maxi(0, f.dbuf - 1)
	f.dash_cd = maxi(0, f.dash_cd - 1)
	f.hurt = maxi(0, f.hurt - 1)
	f.squash = maxi(0, f.squash - 1)
	f.wall_sq = maxi(0, f.wall_sq - 1)
	f.wall_kick = 0 if f.ground or f.st != "free" else maxi(0, f.wall_kick - 1)
	f.coyote = T.F(T.COYOTE) if f.ground else maxi(0, f.coyote - 1)
	f.wall_coyote = maxi(0, f.wall_coyote - 1)
	f.drop = maxi(0, f.drop - 1)
	f.slide_cd = maxi(0, f.slide_cd - 1)
	f.parry_ready = maxi(0, f.parry_ready - 1)
	f.airdash_ready = maxi(0, f.airdash_ready - 1)
	if not f.cds.is_empty():
		for id in f.cds.keys():
			f.cds[id] -= 1
			if f.cds[id] <= 0:
				f.cds.erase(id)
	if f.parry_cd > 0 and f.st != "parry":
		f.parry_cd -= 1
		if f.parry_cd == 0:
			f.parry_ready = State.PARRY_READY
	if f.airdash_cd > 0:
		f.airdash_cd -= 1
		if f.airdash_cd == 0:
			f.airdash_ready = State.PARRY_READY

# ================================================================ the body: animation, rig, walls, hitboxes
static func _finish(sim: Dictionary, f: Dictionary, map: Dictionary) -> void:
	if f.st != "ragdoll":
		Anim.animate(f)
	f.slide_k += ((1.0 if f.slide_hold else Anim.slide_down(f)) - f.slide_k) * (1.0 - exp(-(30.0 if f.st == "slide" else 22.0) * T.DT))
	f.R = Body.build_rig(f)
	if f.st == "pinned":
		Impale.place(f)   # where the blade holds you
	if f.st == "ragdoll":
		Ragdoll.collide(sim, f, map)
	else:
		Body.keep_off_walls(f, map)
	f.box = Rig.bounds(f.R)
	if f.st == "attack":
		Attack.hitbox(f)
		Effects.on_swing(sim, f)   # (a weapon's Phantom keeps a copy of the strike)
	if f.pin >= 0:
		Impale.carry(sim, f)
	if Stage.off_screen(map, Vector2(f.x, f.y - 50.0)) and not Effects.anchor(sim, f, map):   # (a weapon's Anchor saves it once)
		KO.ko(sim, f)

## kept here for callers outside the fighter (combat, sim)
static func build_rig(f: Dictionary) -> Dictionary:
	return Body.build_rig(f)
