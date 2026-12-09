extends RefCounted
## The gait (animations/poses.gd): a foot on the floor stays put while the body runs over it (no sliding), at walk speed, at run
## speed, in between and crouch-walking, and in the real sim while running; the run has a moment in the air; the legs never
## over-reach; stopping and turning round.

const Sim = preload("res://core/sim.gd")
const Rig = preload("res://characters/rig.gd")
const Poses = preload("res://animations/poses.gd")
const T = preload("res://core/tuning.gd")
const Drive = preload("res://tests/drive.gd")
const In = preload("res://netcode/input.gd")

const PLANTED := 0.15   # px: a sole point this close to the floor counts as on it
var report := false     # print the numbers (debugging)


func run(t) -> void:
	for c in [[T.WALK_SPEED, 0.0, 0.0], [270.0, 0.5, 0.0], [T.RUN_SPEED, 1.0, 0.0], [T.CROUCH_SPEED, 0.0, 1.0], [60.0, 0.0, 1.0], [T.SPRINT_BOOST_SPEED, 1.0, 0.0, 1.0], [380.0, 1.0, 0.0, 0.4]]:
		var r := _pure(c[0], c[1], c[2], c[3] if c.size() > 3 else 0.0)
		if report:
			print("gait %s: %s" % [c, r])
		t.check(r.slip < 0.25, "a planted foot stays put at %d px/s (slid %.2f px)" % [c[0], r.slip])
		t.check(r.contacts >= 2, "both feet take turns on the floor at %d px/s" % c[0])
		t.check(r.reach_ok, "the legs reach their footholds at %d px/s" % c[0])
		if c[1] >= 1.0:
			t.check(r.air > 0, "the run has a moment in the air")
	var s := _sim_run()
	if report:
		print("sim run: %s" % s)
	t.check(s.slip < 1.0, "running in the sim, a planted foot slides under 1 px (%.2f)" % s.slip)
	t.check(s.contacts >= 6, "running in the sim, the feet take steps (%d)" % s.contacts)
	_stop_and_turn(t)


## letting go at a run skids to a stop and settles exactly into the stance; turning round at a run shows the pivot skid, then
## runs the other way
func _stop_and_turn(t) -> void:
	var sim := Sim.create()
	var f: Dictionary = sim.fighters[0]
	sim.fighters[1].x = 1100.0
	f.x = 300.0
	for i in 40:
		Sim.step(sim, [In.make(In.RIGHT, In.RIGHT if i == 0 else 0), In.empty()])
	var skid := false
	for i in 30:
		Sim.step(sim, [In.empty(), In.empty()])
		skid = skid or f.src == "free_g_skid"
	t.check(skid, "letting go at a run skids")
	var still: Dictionary = Poses.idle(f.time * T.DT)
	var worst := 0.0
	for k in Rig.KEYS:
		worst = maxf(worst, absf(f.pose[k] - still[k]))
	t.check(f.vx == 0.0 and worst < 0.01, "half a second after letting go, exactly in the stance (off by %.3f)" % worst)
	for i in 40:
		Sim.step(sim, [In.make(In.RIGHT, In.RIGHT if i == 0 else 0), In.empty()])
	Sim.step(sim, [In.make(In.LEFT, In.LEFT), In.empty()])
	t.check(f.facing == -1 and f.turn_t > 0 and f.src == "free_g_skid", "turning round at a run shows the pivot skid")
	for i in 30:
		Sim.step(sim, [In.make(In.LEFT, 0), In.empty()])
	t.check(f.vx <= -T.RUN_SPEED + 0.1 and f.src == "free_g", "then runs the other way")


## the gait on its own at a steady speed: 2 strides, every frame
func _pure(speed: float, s: float, cr: float, bs: float) -> Dictionary:
	var x := 0.0
	var p := 0.0
	var out := { "slip": 0.0, "contacts": 0, "air": 0, "reach_ok": true }
	var last := {}
	var stride := Poses.gait_stride(speed, s, cr, bs) * Rig.S
	var frames := int(2.0 * 60.0 * stride / speed)
	for i in frames:
		var q := Poses.gait(p, speed, s, cr, bs)
		var r := Rig.build(x, 0.0, 1, q)
		var down := _feet_down(r, 0.0)
		if down.is_empty():
			out.air += 1
		_compare(out, down, last)
		last = down
		for leg in ["fl", "bl"]:   # the IK stops 0.05 short of a straight leg: a leg that long ran out of reach
			var hip_to_ankle: float = (r[leg + "_ft"].origin - r[leg + "_up"].origin).length() / Rig.S
			if hip_to_ankle > Rig.LEN_UPPER_LEG + Rig.LEN_LOWER_LEG - 0.07:
				out.reach_ok = false
		x += speed * T.DT
		p += TAU * speed * T.DT / stride
	return out


## the real sim: hold right for 2 s (bot moved out of the way), measure from 0.5 s on
func _sim_run() -> Dictionary:
	var sim := Sim.create()
	var f: Dictionary = sim.fighters[0]
	sim.fighters[1].x = 1100.0
	f.x = 200.0
	var floor_y: float = f.y
	var out := { "slip": 0.0, "contacts": 0 }
	var last := {}
	for i in 120:
		Sim.step(sim, [In.make(In.RIGHT, In.RIGHT if i == 0 else 0), In.empty()])
		if i < 30:
			continue
		var down := _feet_down(f.R, floor_y)
		_compare(out, down, last)
		last = down
	return out


## slip: how far each sole point that stayed on the floor moved; contacts: feet that just came down
func _compare(out: Dictionary, down: Dictionary, last: Dictionary) -> void:
	for k in down:
		if last.has(k):
			out.slip = maxf(out.slip, absf(down[k] - last[k]))
	for leg in ["fl", "bl"]:
		var now: bool = down.has(leg + "_0") or down.has(leg + "_1")
		if now and not (last.has(leg + "_0") or last.has(leg + "_1")):
			out.contacts += 1


## { "fl_0": world x, ... } for each sole point (0 heel, 1 toe) on the floor (floor_y)
func _feet_down(r: Dictionary, floor_y: float) -> Dictionary:
	var out := {}
	for leg in ["fl", "bl"]:
		var m: Transform2D = r[leg + "_ft"]
		var ys := []
		for p in Rig.SOLE:
			ys.append(m * p)
		for i in 2:
			if absf(ys[i].y - floor_y) < PLANTED:
				out["%s_%d" % [leg, i]] = ys[i].x
	return out
