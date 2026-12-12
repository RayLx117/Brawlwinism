extends RefCounted
## Jumping: ground jump, double jump, wall jump, jump-cancels and the short hop.

const T = preload("res://core/tuning.gd")
const In = preload("res://netcode/input.gd")
const Moves = preload("res://weapons/fists/moves.gd")
const State = preload("res://characters/fighter/state.gd")
const Dash = preload("res://characters/fighter/dash.gd")
const Attack = preload("res://characters/fighter/attack.gd")
const NoScope = preload("res://cards/no_scope_shot.gd")


static func jump(sim: Dictionary, f: Dictionary, inp: PackedInt32Array, dir: int) -> void:
	# slid too long without landing: the wall won't give you a jump any more (not even the double jump while you're on it)
	var wall_locked: bool = T.WALL_SLIDE_V0 + T.WALL_SLIDE_ACC * f.wall_t >= T.WALL_LOCK and not f.ground and f.wall_coyote > 0
	if f.jbuf > 0 and wall_locked:
		f.jbuf = 0
	if f.jbuf <= 0:
		short_hop(f, inp)
		return
	var can := false
	match f.st:
		"free", "dash", "slide", "snipe":   # (No Scope: jumping with the rifle out)
			can = true
		"airdash":   # a double jump out of an air dash, once it's under way
			can = f.st_t >= State.F_AIR_DASH_CANCEL
		"chase":
			can = f.st_t >= State.F_CHASE_CANCEL
		"attack":   # jump-cancel: an attack that hit lets you jump out once its hit frames are over
			can = Attack.cancel_ok(f)
	if not can:
		short_hop(f, inp)
		return
	var grounded: bool = f.ground or f.coyote > 0
	var wall: bool = not f.ground and f.coyote <= 0 and f.wall_coyote > 0
	if not grounded and not wall and f.jumps <= 0:
		return
	if f.st == "snipe" and not grounded and not wall and int(f.snipe.get("t", 0)) > NoScope.TRICK_BY:
		return   # No Scope: the 360 only early in the shot (its somersault comes round before the shot); none after
	f.jbuf = 0
	if f.st == "dash":
		f.vx = f.dash_v.x * T.DASH_END_SPEED   # a dash-jump keeps the run
	elif f.st == "slide":
		Dash.slide_carry(f)   # a slide jump keeps the slide's speed
		f.slide_cd = T.F(T.SLIDE_COOLDOWN)
	elif f.st in ["airdash", "chase"]:
		Dash.end_airdash(f)   # keeps the dash's sideways speed
		f.float_t = 0
	if f.st != "snipe":
		State.set_state(f, "free")
	f.fastfall = false
	if wall:   # wall jump: holding toward the wall climbs it, anything else kicks off it
		var wd: int = -f.wall_n   # the way the wall is
		var climb := In.held(inp, In.RIGHT if wd > 0 else In.LEFT)
		f.vy = -T.WALL_JUMP_V
		f.vx = -wd * (T.WALL_JUMP_UP if climb else T.WALL_JUMP_OFF)
		f.facing = wd if climb else -wd   # a climb stays facing the wall, a kick turns away from it
		f.wall_kick = State.WALL_KICK
		f.wall_climb = climb
		f.wall_coyote = 0
		f.wall_slide = false
		f.carry = false
		f.flip = 0
		State.event(sim, "walljump", f, { "at": Vector2(f.wall_x, f.wall_y) })
	elif grounded:
		f.vy = -T.JUMP_V
		f.ground = false
		f.coyote = 0
		f.leap = 0
		State.event(sim, "jump", f)
	else:
		f.jumps -= 1
		f.vy = -T.DOUBLE_JUMP_V
		f.flip = T.F(T.FLIP_TIME)
		if f.st == "snipe" and not f.snipe.fired:
			f.snipe.trick = true   # the 360 no scope: a double jump before the shot hits harder (cards/no_scope_shot.gd)
		State.event(sim, "djump", f)


## let go of jump while rising: the rise is cut short (not the somersault double jump, a hop out of an attack or a hit)
static func short_hop(f: Dictionary, inp: PackedInt32Array) -> void:
	if f.st == "free" and not f.knocked and not In.held(inp, In.JUMP) and f.vy < -T.SHORT_HOP_V and f.flip <= 0 and not f.ground:
		f.vy = -T.SHORT_HOP_V
		f.leap = maxi(f.leap, 5)   # the push-off gives way at once
