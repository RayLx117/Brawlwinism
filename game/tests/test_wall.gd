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


func _step(s: Dictionary, held: int) -> void:
	Sim.step(s, [In.make(held, 0), In.empty()])
