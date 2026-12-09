extends RefCounted
## The air: the air dodge (Shift + a direction in the air) can't be hit for the whole of it; the ground dash can.

const Sim = preload("res://core/sim.gd")
const T = preload("res://core/tuning.gd")
const In = preload("res://netcode/input.gd")
const State = preload("res://characters/fighter/state.gd")

var report := false


func run(t) -> void:
	t.check(not _jabbed("airdash"), "a jab passes straight through someone in the air dodge")
	t.check(_jabbed("free"), "...and lands on them in the air without it")
	t.check(_jabbed("dash"), "the ground dash is no dodge: a jab lands on it")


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
