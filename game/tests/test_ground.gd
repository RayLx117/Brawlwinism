extends RefCounted
## Ground movement numbers (core/tuning.gd), Brawlhalla-lean: a quick start into the run, a short stop, a near-instant turn,
## a slow guarded crouch walk. Ranges, so tuning can move them a little; a change that breaks the feel fails here.

const Sim = preload("res://core/sim.gd")
const T = preload("res://core/tuning.gd")
const In = preload("res://netcode/input.gd")

var report := false


func run(t) -> void:
	var m := measure()
	if report:
		print(m)
	t.check(m.to_run <= 12, "from a standstill to full run speed in 0.2 s or less (%d frames)" % m.to_run)
	t.check(m.walk_frames >= 4, "the first steps are a short walk (%d frames under run speed)" % m.walk_frames)
	t.check(m.stop >= 8.0 and m.stop <= 30.0, "letting go at a run stops in 8-30 px (%.1f)" % m.stop)
	t.check(m.stop_frames <= 8, "...and within 8 frames (%d)" % m.stop_frames)
	t.check(m.turn <= 12, "turning round at a run: full speed the other way within 12 frames (%d)" % m.turn)
	t.check(m.turn_drift <= 20.0, "...after sliding on at most 20 px (%.1f)" % m.turn_drift)
	t.check(absf(m.crouch - T.CROUCH_SPEED) < 0.5, "the crouch walk holds its speed (%.1f)" % m.crouch)
	t.check(m.boost_top >= T.SPRINT_BOOST_SPEED - 1.0, "dashing into a run bursts into the sprint (%.0f px/s)" % m.boost_top)
	t.check(m.boost_frames >= 20 and m.boost_frames <= 45, "...faster than the run for a few steps (%d frames)" % m.boost_frames)
	t.check(m.boost_lean > 0.85, "...leaning hard into it (%.2f)" % m.boost_lean)
	t.check(m.boost_end == T.RUN_SPEED, "...then exactly the run again (%.0f)" % m.boost_end)
	t.check(m.no_hold <= T.RUN_SPEED and m.no_hold_t == 0, "a dash without holding the way: no boost (%.0f px/s)" % m.no_hold)
	t.check(m.cut_t == 0, "letting go ends the boost")


func measure() -> Dictionary:
	var out := {}
	var sim := _fresh()
	var f: Dictionary = sim.fighters[0]
	var n := 0
	var walk := 0
	while f.vx < T.RUN_SPEED and n < 60:
		_step(sim, In.RIGHT, n == 0)
		n += 1
		if f.vx > 0.0 and f.vx <= T.WALK_SPEED:
			walk += 1
	out.to_run = n
	out.walk_frames = walk
	for i in 20:
		_step(sim, In.RIGHT, false)
	var x0: float = f.x
	n = 0
	while f.vx != 0.0 and n < 60:
		_step(sim, 0, false)
		n += 1
	out.stop = f.x - x0
	out.stop_frames = n
	for i in 40:
		_step(sim, In.RIGHT, i == 0)
	x0 = f.x
	n = 0
	var far: float = f.x
	while f.vx > -T.RUN_SPEED and n < 60:
		_step(sim, In.LEFT, n == 0)
		far = maxf(far, f.x)
		n += 1
	out.turn = n
	out.turn_drift = far - x0
	sim = _fresh()
	f = sim.fighters[0]
	for i in 60:
		_step(sim, In.DOWN | In.RIGHT, i == 0)
	out.crouch = f.vx
	# the sprint boost: dash right and keep holding right
	sim = _fresh()
	f = sim.fighters[0]
	for i in 30:
		_step(sim, 0, false)
	Sim.step(sim, [In.make(In.RIGHT | In.SHIFT, In.RIGHT | In.SHIFT), In.empty()])
	while f.st == "dash":
		_step(sim, In.RIGHT, false)
	out.boost_top = f.vx
	out.boost_frames = 0
	out.boost_lean = 0.0
	for i in 80:
		_step(sim, In.RIGHT, false)
		if f.vx > T.RUN_SPEED:
			out.boost_frames += 1
		out.boost_lean = maxf(out.boost_lean, f.pose.tl)
	out.boost_end = f.vx
	# a dash with nothing held after it
	sim = _fresh()
	f = sim.fighters[0]
	for i in 30:
		_step(sim, 0, false)
	Sim.step(sim, [In.make(In.RIGHT | In.SHIFT, In.RIGHT | In.SHIFT), In.empty()])
	while f.st == "dash":
		_step(sim, 0, false)
	out.no_hold = f.vx
	out.no_hold_t = f.boost_t
	# boosting, then let go
	sim = _fresh()
	f = sim.fighters[0]
	for i in 30:
		_step(sim, 0, false)
	Sim.step(sim, [In.make(In.RIGHT | In.SHIFT, In.RIGHT | In.SHIFT), In.empty()])
	while f.st == "dash":
		_step(sim, In.RIGHT, false)
	for i in 5:
		_step(sim, In.RIGHT, false)
	_step(sim, 0, false)
	out.cut_t = f.boost_t
	return out


func _fresh() -> Dictionary:
	var sim := Sim.create()
	sim.fighters[1].x = 1150.0
	sim.fighters[0].x = 250.0
	return sim


func _step(sim: Dictionary, held: int, press: bool) -> void:
	Sim.step(sim, [In.make(held, held if press else 0), In.empty()])
