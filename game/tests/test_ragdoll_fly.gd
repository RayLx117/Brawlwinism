extends RefCounted
## Ragdoll flight by damage (animations/ragdoll.gd RAG_FLY, Ray 2026-12-10): a max-damage body flies straighter, bounces off
## everything keeping its speed and always ends up knocked out, whatever it's launched into; a light one still lands and gets
## up; and it all replays exactly.

const Sim = preload("res://core/sim.gd")
const In = preload("res://netcode/input.gd")
const Ragdoll = preload("res://animations/ragdoll.gd")


func _launch(x: float, y: float, vx: float, vy: float, dmg: float) -> Dictionary:
	var s := Sim.create()
	s.fighters[0].x = 60.0 if x > 640.0 else 1100.0
	var b: Dictionary = s.fighters[1]
	b.x = x
	b.facing = -1
	Sim.step(s, [In.empty(), In.empty()])
	b.y = y
	b.damage = dmg
	Ragdoll.start(s, b, vx, vy, -7.5, Ragdoll.rag_time(dmg), false)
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


func run(t) -> void:
	# max damage: into the floor, the back wall, the platforms, straight up, straight down, gently: always out
	var saved := []
	var worst := 0
	for x in [300.0, 640.0, 1000.0]:
		for v in [Vector2(600, 900), Vector2(-600, 900), Vector2(1400, -200), Vector2(1400, 300), Vector2(0, -1400),
				Vector2(0, 1400), Vector2(200, -300), Vector2(-1200, -600), Vector2(80, 0)]:
			var s := _launch(x, 480.0, v.x, v.y, Ragdoll.MAX_DAMAGE)
			var k := _ko_in(s, 600)
			if k < 0:
				saved.append("%d,%d @ %d" % [v.x, v.y, x])
			worst = maxi(worst, k)
	t.check(saved.is_empty(), "at max damage no stage saves them: out within 10 s from 27 launches (worst %.1f s) %s" % [worst / 60.0, saved])
	# a light body launched into the floor still lands and gets up
	var s2 := _launch(640.0, 480.0, 500.0, -400.0, 0.0)
	var k2 := _ko_in(s2, 240)
	t.check(k2 < 0 and s2.fighters[1].st == "free", "at 0% a launched body lands and gets up")
	var s3 := _launch(500.0, 480.0, 600.0, -500.0, 60.0)
	t.check(_ko_in(s3, 300) < 0 and s3.fighters[1].st == "free", "at 60% a medium launch still lands and gets up")
	# straighter flight with damage
	var b0 := _bend(0.0)
	var b1 := _bend(Ragdoll.MAX_DAMAGE)
	t.check(b1 < b0 * 0.65, "the flight is straighter at max damage (bends %.0f px against %.0f at 0%%)" % [b1, b0])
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
