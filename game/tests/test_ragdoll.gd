extends RefCounted
## Ragdolls (animations/ragdoll.gd): the torso leads the flight, only the torso and head meet the stage (a limb never props
## the body up), a body lands flat, a fast hit into a wall smashes it flat there for a beat before it peels off (a slow one
## bounces), hard contacts throw debris off the surface (Stage.debris), and all of it replays exactly from a save.

const Sim = preload("res://core/sim.gd")
const In = preload("res://netcode/input.gd")
const Ragdoll = preload("res://animations/ragdoll.gd")
const Rig = preload("res://characters/rig.gd")
const Stage = preload("res://stages/stage.gd")

const FLOOR := 540.0
const WALL := 1180.0   # the practice map's back wall (its face looks left)


func _launch(x: float, vx: float, vy: float, down := false) -> Dictionary:
	var s := Sim.create()
	s.fighters[0].x = 200.0
	var b: Dictionary = s.fighters[1]
	b.x = x
	b.facing = -1   # (facing the hit: launched away from it, to the right)
	Sim.step(s, [In.empty(), In.empty()])
	Ragdoll.start(s, b, vx, vy, -7.5, 1.0, down)
	return s


func _step(s: Dictionary, n: int, watch := Callable()) -> void:
	for i in n:
		Sim.step(s, [In.empty(), In.empty()])
		if watch.is_valid():
			watch.call(s, i)


func run(t) -> void:
	# flying: the torso turns its back into the flight
	var s := _launch(500.0, 450.0, -650.0)
	var b: Dictionary = s.fighters[1]
	_step(s, 14)
	var err := absf(wrapf(Ragdoll.back_into(b, Vector2(b.vx, b.vy)) - b.rot, -PI, PI))
	t.check(err < 0.6, "in flight the back leads (%.2f rad off the flight)" % err)

	# landing: flat on the floor, the torso on it and no limb holding it up
	var landed := [-1]
	_step(s, 80, func(ss, i):
		if landed[0] < 0 and not ss.fighters[1].rag.is_empty() and ss.fighters[1].rag.phase == "ground":
			landed[0] = i)
	t.check(landed[0] >= 0, "the launched body comes down onto the floor")
	_step(s, 2)
	if not b.rag.is_empty() and b.rag.phase == "ground":
		var off := absf(wrapf(b.rot - PI / 2.0, -PI / 2.0, PI / 2.0))
		t.check(off < 0.25, "...and lies flat (%.2f rad from flat)" % off)
		var c := Ragdoll.core(b.R)
		t.check(absf(c.end.y - FLOOR) < 2.5, "...the torso on the floor (%.1f px off it)" % (c.end.y - FLOOR))
		t.check(Rig.bounds(b.R).end.y < FLOOR + 8.0, "...no limb pushed through it (%.1f px past)" % (Rig.bounds(b.R).end.y - FLOOR))

	# a hard hit into a wall: smashed flat against it a beat, never through it, then it peels off and drops
	s = _launch(1050.0, 1100.0, -80.0)
	b = s.fighters[1]
	var held := [0]
	var deepest := [-INF]
	var debris := []
	var peeled_vx := [0.0]
	_step(s, 70, func(ss, i):
		var g: Dictionary = ss.fighters[1].rag
		for e in ss.events:
			if e.type == "debris":
				debris.append(e)
		if not g.is_empty() and g.phase == "wall":
			held[0] += 1
		elif held[0] > 0 and peeled_vx[0] == 0.0:
			peeled_vx[0] = ss.fighters[1].vx
		if not ss.fighters[1].R.is_empty() and ss.fighters[1].st == "ragdoll":
			deepest[0] = maxf(deepest[0], Ragdoll.core(ss.fighters[1].R).end.x - WALL))
	t.check(held[0] >= Ragdoll.SPLAT_HOLD[0], "a hard hit into a wall sticks flat to it (%d frames)" % held[0])
	t.check(deepest[0] <= 0.5, "...never through it (%.1f px)" % deepest[0])
	t.check(peeled_vx[0] < 0.0, "...then peels off it, away from the wall (vx %.0f)" % peeled_vx[0])
	t.check(b.x > WALL - 260.0, "...and drops near it instead of rebounding across the stage (x %.0f)" % b.x)
	var wall_debris := debris.filter(func(e): return e.n.x < -0.5)
	t.check(not wall_debris.is_empty() and absf(wall_debris[0].x - WALL) < 1.0,
		"...throwing debris off the wall's face, outward (%d events)" % wall_debris.size())
	t.check(Stage.surface_color(Stage.get_map("practice"), Vector2(-1, 0)) == Stage.paint(Stage.get_map("practice")).side,
		"...in the wall's colour (a floor's debris takes the top's)")

	# a soft one bounces off it instead
	s = _launch(1080.0, 300.0, 0.0)
	var wall_phase := [false]
	_step(s, 30, func(ss, i):
		if not ss.fighters[1].rag.is_empty() and ss.fighters[1].rag.phase == "wall":
			wall_phase[0] = true)
	t.check(not wall_phase[0] and s.fighters[1].vx <= 0.0, "a soft hit into a wall bounces off, no smash")

	# a knockdown never bounces: swept flat, it stays down, then gets up
	s = _launch(500.0, 280.0, -230.0, true)
	b = s.fighters[1]
	var up_again := [false]
	_step(s, 40)
	var ys := []
	_step(s, 20, func(ss, i):
		ys.append(ss.fighters[1].vy))
	t.check(ys.all(func(v): return v <= 60.0) and not b.rag.is_empty() and b.rag.phase in ["ground", "getup"],
		"a knockdown lies flat on the floor, no bounce")
	_step(s, 120, func(ss, i):
		if ss.fighters[1].st == "free":
			up_again[0] = true)
	t.check(up_again[0], "...then gets up")

	# rollback: save mid-flight, run on, restore and replay: exactly the same
	s = _launch(1000.0, 1100.0, -400.0)
	_step(s, 6)
	var snap := Sim.save(s)
	_step(s, 60)
	var end := Sim.checksum(s)
	Sim.restore(s, snap)
	_step(s, 60)
	t.check(Sim.checksum(s) == end, "a ragdoll's flight, wall smash and landing replay exactly from a save")
