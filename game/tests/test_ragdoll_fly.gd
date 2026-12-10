extends RefCounted
## The fling (animations/fling.gd, Ray 2026-12-10): at full damage (150%) and past it a body flies straight, bounces off
## everything keeping its speed and always ends up knocked out, whatever it's launched into (a sucker punch into the wall
## included); the last 50% (150-200%) launches far harder; a light body still lands and gets up; it all replays exactly.

const Sim = preload("res://core/sim.gd")
const In = preload("res://netcode/input.gd")
const Ragdoll = preload("res://animations/ragdoll.gd")
const Moves = preload("res://weapons/fists/moves.gd")


func _launch(x: float, y: float, vx: float, vy: float, dmg: float) -> Dictionary:
	var s := Sim.create()
	s.fighters[0].x = 60.0 if x > 640.0 else 1100.0
	var b: Dictionary = s.fighters[1]
	b.x = x
	b.facing = -1
	Sim.step(s, [In.empty(), In.empty()])
	b.y = y
	b.damage = dmg
	Ragdoll.start(s, b, vx, vy, -7.5, Ragdoll.rag_time(dmg, Ragdoll.cap(b)), false)
	return s


## frames until the body is knocked out (-1: never, within n)
func _ko_in(s: Dictionary, n: int) -> int:
	var b: Dictionary = s.fighters[1]
	for i in n:
		Sim.step(s, [In.empty(), In.empty()])
		if b.st == "dead":
			return i
	return -1


## how far the body's path bends off a straight line over its first 10 frames (px)
func _bend(dmg: float) -> float:
	var s := _launch(500.0, 400.0, 900.0, -900.0, dmg)
	var b: Dictionary = s.fighters[1]
	var p0 := Vector2(b.rag.p[Ragdoll.P])
	var v0 := Vector2(b.rag.v[Ragdoll.P])
	for i in 10:
		Sim.step(s, [In.empty(), In.empty()])
	var p1 := Vector2(b.rag.p[Ragdoll.P])
	var line := p0 + v0 * (10.0 / 60.0)
	return (p1 - line).length()


## jab > cross > sucker punch on a bot standing against the back wall: [frames to the KO (-1: none), the furthest left it got]
func _string_at_wall(dmg: float) -> Array:
	var s := Sim.create()
	s.fighters[0].x = 1060.0
	s.fighters[0].facing = 1
	var b: Dictionary = s.fighters[1]
	b.x = 1150.0
	b.facing = -1
	b.damage = dmg
	var p3: int = 2 + int(Moves.MOVES.jab.link) + 6
	var pr := { 2: In.ATTACK, 10: In.ATTACK, p3: In.ATTACK }
	var lo: float = b.x
	var ko := -1
	for i in 600:
		var p: int = pr.get(i, 0)
		Sim.step(s, [In.make(p | (In.RIGHT if i >= p3 - 2 else 0), p), In.empty()])
		if b.st == "dead":
			ko = i
			break
		lo = minf(lo, b.x)
	return [ko, lo]


func run(t) -> void:
	# max damage: into the floor, the back wall, the platforms, straight up, straight down, gently: always out
	var saved := []
	var worst := 0
	for x in [300.0, 640.0, 1000.0]:
		for v in [Vector2(600, 900), Vector2(-600, 900), Vector2(1400, -200), Vector2(1400, 300), Vector2(0, -1400),
				Vector2(0, 1400), Vector2(200, -300), Vector2(-1200, -600), Vector2(80, 0)]:
			var s := _launch(x, 480.0, v.x, v.y, 150.0)
			var k := _ko_in(s, 600)
			if k < 0:
				saved.append("%d,%d @ %d" % [v.x, v.y, x])
			worst = maxi(worst, k)
	t.check(saved.is_empty(), "at full damage (150%%) no stage saves them: out within 10 s from 27 launches (worst %.1f s) %s" % [worst / 60.0, saved])
	# a light body launched into the floor still lands and gets up
	var s2 := _launch(640.0, 480.0, 500.0, -400.0, 0.0)
	var k2 := _ko_in(s2, 240)
	t.check(k2 < 0 and s2.fighters[1].st == "free", "at 0% a launched body lands and gets up")
	var s3 := _launch(500.0, 480.0, 600.0, -500.0, 60.0)
	t.check(_ko_in(s3, 300) < 0 and s3.fighters[1].st == "free", "at 60% a medium launch still lands and gets up")
	# straighter flight with damage
	var b0 := _bend(0.0)
	var b1 := _bend(150.0)
	t.check(b1 < b0 * 0.65, "the flight is straighter at full damage (bends %.0f px against %.0f at 0%%)" % [b1, b0])
	# the last 50%: launches at full damage as before, then growing exponentially to the cap
	t.near(Ragdoll.launch_scale(150.0), 1.0 + Ragdoll.LAUNCH_GROW, 0.001, "launches at 150% are as strong as before")
	var l175 := Ragdoll.launch_scale(175.0) / Ragdoll.launch_scale(150.0)
	var l200 := Ragdoll.launch_scale(200.0) / Ragdoll.launch_scale(150.0)
	t.check(l175 > 1.05 and l175 < 1.5 and l200 > 2.4, "...and grow far more over the last 50%% (x%.2f at 175%%, x%.2f at 200%%)" % [l175, l200])
	t.check(Ragdoll.cap(Sim.create().fighters[0]) == 200.0, "damage goes up to 200%")
	# the real thing: jab > cross > sucker punch on someone against the back wall
	for d in [150.0, 200.0]:
		var sw := _string_at_wall(d)
		t.check(sw[0] >= 0 and sw[1] < 900.0, "a sucker punch into the wall at %d%%: bounced off it across the stage and out (KO after %.1f s, got to x %.0f)" % [d, sw[0] / 60.0, sw[1]])
	var s100 := _string_at_wall(100.0)
	t.check(s100[1] < 1000.0, "...at 100%% it still bounces well off the wall (to x %.0f)" % s100[1])
	# rollback
	var s4 := _launch(640.0, 480.0, 700.0, 900.0, Ragdoll.MAX_DAMAGE)
	for i in 20:
		Sim.step(s4, [In.empty(), In.empty()])
	var snap := Sim.save(s4)
	for i in 60:
		Sim.step(s4, [In.empty(), In.empty()])
	var end := Sim.checksum(s4)
	Sim.restore(s4, snap)
	for i in 60:
		Sim.step(s4, [In.empty(), In.empty()])
	t.check(Sim.checksum(s4) == end, "a max-damage bouncing flight replays exactly from a save")
