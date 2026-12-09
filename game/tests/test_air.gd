extends RefCounted
## The air: the air dodge (Shift + a direction in the air) can't be hit for the whole of it; the ground dash can. The combo
## tools (Air 6): the chase dash after a hit, cancelling an aerial that hit, the hit float.

const Sim = preload("res://core/sim.gd")
const T = preload("res://core/tuning.gd")
const In = preload("res://netcode/input.gd")
const State = preload("res://characters/fighter/state.gd")
const Moves = preload("res://weapons/fists/moves.gd")
const Combat = preload("res://hitboxes/combat.gd")

var report := false


func run(t) -> void:
	t.check(not _jabbed("airdash"), "a jab passes straight through someone in the air dodge")
	t.check(_jabbed("free"), "...and lands on them in the air without it")
	t.check(_jabbed("dash"), "the ground dash is no dodge: a jab lands on it")
	t.check(_jabbed("chase"), "the chase dash is no dodge either: a jab lands on it")
	var r := _jab_then_chase(true)
	t.check(r.st == "chase", "a jab that hits, then Shift + up-forward: the chase dash, with the air dash spent and on cooldown")
	t.check(not r.ground and r.confirm == 0, "...it leaves the floor, and it's used up (one per hit)")
	t.check(r.travel > 70.0 and r.travel < 130.0, "...and covers about 95 px (%d)" % int(r.travel))
	t.check(_jab_then_chase(false).st != "chase", "a jab that misses: no chase dash")
	var a := _aerial_hit()
	t.check(a.vy <= T.HIT_FLOAT_VY and a.float_t == State.F_HIT_FLOAT, "an aerial that hits cuts the attacker's fall and holds them up")
	t.check(a.confirm == State.F_CONFIRM, "...and opens the chase window")
	t.check(_down_cancel(), "a tap of down after an aerial's hit frames cancels it into a fast fall")


## the bot jabs at the player, who stands (or hangs in the air) right in front of it in state st the whole time
func _jabbed(st: String) -> bool:
	var sim := Sim.create()
	var p: Dictionary = sim.fighters[0]
	var b: Dictionary = sim.fighters[1]
	b.x = 640.0
	b.facing = -1
	p.facing = 1
	var floor_y: float = b.y
	var got := false
	for i in 24:
		p.x = 575.0   # in reach of the jab (any closer and the fist starts past them)
		p.vx = 0.0
		p.vy = 0.0
		p.st = st
		if st == "dash":
			p.y = floor_y
			p.ground = true
			p.dash_v = Vector2.ZERO
			p.dash_t = 5
		else:
			p.y = floor_y - 30.0
			p.ground = false
			p.dash_v = Vector2.ZERO
			p.dash_t = State.F_AIR_DASH
		Sim.step(sim, [In.empty(), In.make(In.ATTACK, In.ATTACK) if i == 0 else In.empty()])
		for e in sim.events:
			if e.type == "hit" and e.f == p.id:
				got = true
	return got


## the player jabs the bot (or the air, if hit is false), then once the jab's hit frames are over presses Shift + up-forward
func _jab_then_chase(hit: bool) -> Dictionary:
	var sim := Sim.create()
	var p: Dictionary = sim.fighters[0]
	var b: Dictionary = sim.fighters[1]
	p.x = 575.0
	p.facing = 1
	b.x = 640.0 if hit else 1100.0
	b.facing = -1
	var jab: Dictionary = Moves.MOVES.jab
	for i in jab.startup + jab.active + 1:
		Sim.step(sim, [In.make(In.ATTACK, In.ATTACK) if i == 0 else In.empty(), In.empty()])
	p.airdashes = 0
	p.airdash_cd = 60
	var from := Vector2(p.x, p.y)
	Sim.step(sim, [In.make(In.SHIFT | In.UP | In.RIGHT, In.SHIFT | In.UP | In.RIGHT), In.empty()])
	var out := { "st": p.st, "ground": p.ground, "confirm": p.confirm }
	for i in State.F_CHASE:
		Sim.step(sim, [In.make(In.UP | In.RIGHT, 0), In.empty()])
	out.travel = Vector2(p.x, p.y).distance_to(from)
	return out


## an aerial (the split kick) lands on the bot while the player is falling
func _aerial_hit() -> Dictionary:
	var sim := Sim.create()
	var p: Dictionary = sim.fighters[0]
	var b: Dictionary = sim.fighters[1]
	p.st = "attack"
	p.move = "nair"
	p.mt = Moves.MOVES.nair.startup
	p.ground = false
	p.vy = 500.0
	b.ground = false
	Combat.land(sim, p, b, Vector2(b.x, b.y - 40.0), "nair")
	return p


func _down_cancel() -> bool:
	var sim := Sim.create()
	var p: Dictionary = sim.fighters[0]
	var b: Dictionary = sim.fighters[1]
	var mv: Dictionary = Moves.MOVES.nair
	p.y -= 200.0
	p.ground = false
	p.st = "attack"
	p.move = "nair"
	p.mt = mv.startup
	b.ground = false
	Combat.land(sim, p, b, Vector2(b.x, b.y - 40.0), "nair")
	p.mt = mv.startup + mv.active
	Sim.step(sim, [In.make(In.DOWN, In.DOWN), In.empty()])
	return p.st == "free" and p.fastfall
