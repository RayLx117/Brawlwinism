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
static var F_DASH := T.F(T.DASH_TIME)
static var F_AIR_DASH := T.F(T.AIR_DASH_TIME)
static var F_SLIDE := T.F(T.SLIDE_TIME)
static var SLIDE_DECEL := (T.SLIDE_SPEED - T.SLIDE_END_SPEED) / T.SLIDE_TIME


static func set_state(f: Dictionary, st: String) -> void:
	if f.st == "attack" and st != "attack":
		f.since_atk = 0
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
