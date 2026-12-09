extends RefCounted
## A fighter's shared bits: the frame constants, switching state, and posting events for the view.

const T = preload("res://core/tuning.gd")


const ATTACK_BUFFER := 10     # frames an attack press waits to come out
const DASH_BUFFER := 8        # a dash pressed this soon before its cooldown ends still comes out
const COMBO_GAP := 18         # a press this soon after a string move ends still continues the string
const PARRY_READY := 18       # the parry-ready flash
const HURT_FRAMES := 14       # the flinch on being hit
const LAND_SQUASH := 10       # landing: the knees soak it up over this many frames (looks only: you can act at once)...
const LAND_SOFT := 250.0      # ...hardly at all landing at this speed (px/s)...
const LAND_HARD := 1400.0     # ...and right down into a crouch from a fast fall
const WALL_PAD := 2.0         # px kept between the outline and a wall
const WALL_SQUASH := 9        # catching a wall: the arms and knees soak it up over this many frames...
const WALL_HARD := 700.0      # ...all the way coming in at this speed (px/s, across or falling)
const WALL_KICK := 16         # frames the wall jump's push shows (looks only): both feet driving off, or a reach up the wall
static var F_DASH := T.F(T.DASH_TIME)
static var F_AIR_DASH := T.F(T.AIR_DASH_TIME)
static var F_AIR_DASH_CANCEL := T.F(T.AIR_DASH_CANCEL)
static var F_AIR_DASH_FLOAT := T.F(T.AIR_DASH_FLOAT)
static var F_CHASE := T.F(T.CHASE_TIME)
static var F_CHASE_CANCEL := T.F(T.CHASE_CANCEL)
static var F_HIT_FLOAT := T.F(T.HIT_FLOAT)
static var F_CONFIRM := T.F(T.CONFIRM_TIME)
static var AIR_DASH_UP_COMP := 1.0   # worked out below: see move.gd airdash_up


static func _static_init() -> void:
	# the vertical boost that makes an up / down dash as long as a sideways one: sum the frames both ways and compare
	var side := 0.0
	var fade := 0.0
	for k in range(1, F_AIR_DASH):
		var u := float(k) / F_AIR_DASH
		var sp := T.AIR_DASH_EXIT + (T.AIR_DASH_SPEED - T.AIR_DASH_EXIT) * pow(1.0 - u, T.AIR_DASH_EASE)
		side += sp
		fade += sp * (1.0 - u * u * u)
	# side = c * (fade-part + keep-part): c * (fade + keep/c * (side - fade)) = side  ->  c = (side - keep * (side - fade)) / fade
	var keep := T.AIR_DASH_UP_KEEP
	AIR_DASH_UP_COMP = (side - keep * (side - fade)) / fade
static var F_SLIDE := T.F(T.SLIDE_TIME)
static var F_DROP := T.F(T.DROP_TIME)
static var SLIDE_DECEL := (T.SLIDE_SPEED - T.SLIDE_END_SPEED) / T.SLIDE_TIME   # (the slide kick's slow-down)


static func set_state(f: Dictionary, st: String) -> void:
	if f.st == "attack" and st != "attack":
		var mvd: Dictionary = preload("res://weapons/fists/moves.gd").MOVES.get(f.move, {})
		var cd: int = maxi(int(mvd.get("cd", 0)), int(mvd.get("reuse", 0)))
		if cd > 0:   # a move with a cooldown (or a reuse delay): ready again this many frames after it ends, however it ended
			f.cds[String(mvd.get("group", f.move))] = cd
		f.since_atk = 0
		var win: int = preload("res://weapons/fists/moves.gd").chain_after(f.move)
		f.chain_win = win if win >= 0 else COMBO_GAP
		f.move = ""
		f.slide_hold = false
		f.push_arm = "fa"
	if f.st == "slide" and st != "slide":
		f.slide_hold = false
	f.st = st
	f.st_t = 0


static func event(sim: Dictionary, type: String, f: Dictionary, extra := {}) -> void:
	var e := { "type": type, "f": f.id, "x": f.x, "y": f.y }
	e.merge(extra)
	sim.events.append(e)
