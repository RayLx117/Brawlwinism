extends RefCounted
## Walls (core/tuning.gd "wall slide"): a fast fall onto a wall is caught down to the slide speed, the catch squashes the
## body for a moment, and both work the same on a wall to either side.

const Sim = preload("res://core/sim.gd")
const T = preload("res://core/tuning.gd")
const In = preload("res://netcode/input.gd")
const State = preload("res://characters/fighter/state.gd")


func run(t) -> void:
	# Practice's back wall is to the right (x 1180); the lab pillar's right face is to the left (x 1100)
	for c in [["practice", 1110.0, In.RIGHT, "right"], ["lab", 1170.0, In.LEFT, "left"]]:
		var s := Sim.create(c[0])
		var f: Dictionary = s.fighters[0]
		s.fighters[1].x = 300.0 if c[0] == "practice" else 600.0
		f.x = c[1]
		f.y = 120.0
		f.ground = false
		f.vy = 900.0
		f.vx = 330.0 * (1.0 if c[2] == In.RIGHT else -1.0)
		var caught := -1
		var squash := false
		for i in 40:
			_step(s, c[2])
			squash = squash or f.wall_sq > 0
			if f.wall_slide and caught < 0:
				caught = i
			if caught >= 0 and f.vy <= T.WALL_SLIDE_V0 + T.WALL_SLIDE_ACC * f.wall_t + 1.0:
				break
		var took := float(s.frame - 1 - caught) * T.DT
		t.check(caught >= 0, "a fall onto the wall to the %s catches it" % c[3])
		t.check(f.wall_slide and took < 0.3, "...and slows to the slide speed in %.2f s (vy %.0f)" % [took, f.vy])
		t.check(squash and f.wall_k > 0.9, "...with a hard catch's squash (%.2f)" % f.wall_k)
		for i in 8:
			_step(s, c[2])
		var vmax := minf(T.WALL_SLIDE_MAX, T.WALL_SLIDE_V0 + T.WALL_SLIDE_ACC * f.wall_t)
		t.check(f.wall_slide and f.vy <= vmax + 0.5, "...then slides no faster than the wall allows (%.0f <= %.0f)" % [f.vy, vmax])


	# the wall jump: kicking off turns away from the wall, climbing stays facing it; both show the push
	for climb in [false, true]:
		var s := _sliding()
		var f: Dictionary = s.fighters[0]
		var held := In.RIGHT if climb else 0
		Sim.step(s, [In.make(held | In.JUMP, In.JUMP), In.empty()])
		t.check(f.wall_kick > 0 and f.wall_climb == climb, "a wall %s shows its push" % ("climb" if climb else "kick"))
		t.check(f.facing == (1 if climb else -1), "...facing %s the wall" % ("into" if climb else "away from"))
	# a climb that tops out just under a floor's corner pops up over it instead of snagging on the lip
	for y0 in [660.0, 680.0]:
		var s := Sim.create()
		var f: Dictionary = s.fighters[0]
		s.fighters[1].x = 900.0
		f.x = 90.0
		f.y = y0
		f.ground = false
		f.vx = 200.0
		f.vy = 50.0
		var popped := false
		for i in 70:
			var p := In.JUMP if i == 6 else 0
			Sim.step(s, [In.make(In.RIGHT | (In.JUMP if i >= 6 and i < 40 else 0) | p, p), In.empty()])
			for e in s.events:
				popped = popped or e.type == "ledgepop"
			if f.ground:
				break
		t.check(popped and f.ground and f.x > 150.0, "a climb from %.0f px under the cliff's top pops up onto the floor (x %.0f)" % [y0 - 540.0, f.x])
	# standing still at the open edge facing out: the balance pose; not at the foot of the back wall
	var s2 := Sim.create()
	var g: Dictionary = s2.fighters[0]
	s2.fighters[1].x = 900.0
	g.x = 160.0
	g.facing = -1
	for i in 20:
		Sim.step(s2, [In.empty(), In.empty()])
	t.check(g.teeter > 0.9, "standing at the open edge facing out over it: wheeling for balance (%.2f)" % g.teeter)
	g.facing = 1
	for i in 20:
		Sim.step(s2, [In.empty(), In.empty()])
	t.check(g.teeter < 0.1, "...not facing back in")
	g.x = 1170.0
	for i in 20:
		Sim.step(s2, [In.empty(), In.empty()])
	t.check(g.teeter < 0.1, "...and not against a wall")


## fighter 0 sliding down Practice's back wall
func _sliding() -> Dictionary:
	var s := Sim.create()
	var f: Dictionary = s.fighters[0]
	s.fighters[1].x = 300.0
	f.x = 1110.0
	f.y = 120.0
	f.ground = false
	f.vx = 300.0
	for i in 20:
		_step(s, In.RIGHT)
	return s


func _step(s: Dictionary, held: int) -> void:
	Sim.step(s, [In.make(held, 0), In.empty()])
