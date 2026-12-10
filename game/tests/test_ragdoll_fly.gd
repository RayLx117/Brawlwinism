extends RefCounted
## The fling (animations/fling.gd, Ray 2026-12-10): with damage a body flies straighter and bounces off everything keeping
## its speed (a sucker punch into the wall sends it back across the stage); kill blows spread widely from 0% to 150% and grow
## far harder over the last 50%; a ragdoll lasts by damage alone, never longer for bouncing; a light body still lands and
## gets up; it all replays exactly.

const Sim = preload("res://core/sim.gd")
const In = preload("res://netcode/input.gd")
const Ragdoll = preload("res://animations/ragdoll.gd")
const Moves = preload("res://weapons/fists/moves.gd")
const T = preload("res://core/tuning.gd")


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


## how far the body's path turns off its launch line over its first 10 frames (degrees)
func _bend(dmg: float) -> float:
	var k := Ragdoll.kill_scale(dmg)   # (a kill blow's launch at that damage)
	var s := _launch(500.0, 400.0, 560.0 * k, -400.0 * k, dmg)
	var b: Dictionary = s.fighters[1]
	var p0 := Vector2(b.rag.p[Ragdoll.P])
	var v0 := Vector2(b.rag.v[Ragdoll.P])
	for i in 10:
		Sim.step(s, [In.empty(), In.empty()])
	var p1 := Vector2(b.rag.p[Ragdoll.P])
	return absf(rad_to_deg(v0.angle_to(p1 - p0)))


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
	# the ragdoll lasts by damage alone: bounces, walls and sliding never make it longer
	var off := []
	for d in [0.0, 60.0, 100.0, 150.0, 200.0]:
		for v in [Vector2(1500, -300), Vector2(900, 900), Vector2(-700, -900)]:
			var s := _launch(1000.0, 480.0, v.x, v.y, d)
			var b: Dictionary = s.fighters[1]
			var want := T.F(Ragdoll.rag_time(d, 200.0))
			var ended := -1
			for i in 400:
				Sim.step(s, [In.empty(), In.empty()])
				if b.st == "dead":
					break
				if b.rag.is_empty() or not b.rag.phase in ["air", "ground", "wall"]:
					ended = i + 1
					break
			if ended >= 0 and ended != want:
				off.append("%d%% %d,%d: %d not %d" % [d, v.x, v.y, ended, want])
	t.check(off.is_empty(), "a ragdoll lasts exactly its time by damage, however it bounces %s" % [off])
	# a light body launched into the floor still lands and gets up
	var s2 := _launch(640.0, 480.0, 500.0, -400.0, 0.0)
	var k2 := _ko_in(s2, 240)
	t.check(k2 < 0 and s2.fighters[1].st == "free", "at 0% a launched body lands and gets up")
	var s3 := _launch(500.0, 480.0, 600.0, -500.0, 60.0)
	t.check(_ko_in(s3, 300) < 0 and s3.fighters[1].st == "free", "at 60% a medium launch still lands and gets up")
	# straighter flight with damage
	var b0 := _bend(0.0)
	var b1 := _bend(150.0)
	t.check(b1 < b0 * 0.65, "the flight is straighter at full damage (turns %.1f° against %.1f° at 0%%)" % [b1, b0])
	# kill blows: a wide spread up to full damage, as strong as before there, then growing exponentially to the cap
	var k0 := Ragdoll.kill_scale(0.0)
	var k75 := Ragdoll.kill_scale(75.0)
	var k150 := Ragdoll.kill_scale(150.0)
	t.near(k150, 1.0 + Ragdoll.LAUNCH_GROW, 0.001, "kill blows at 150% launch as hard as before")
	t.check(k0 < 0.6 and k75 > 1.0 and k75 < 1.4 and k150 > 4.5 * k0, "...and far softer below it (x%.2f at 0%%, x%.2f at 75%%)" % [k0, k75])
	var l175 := Ragdoll.kill_scale(175.0) / k150
	var l200 := Ragdoll.kill_scale(200.0) / k150
	t.check(l175 > 1.05 and l175 < 1.5 and l200 > 2.4, "...and grow far more over the last 50%% (x%.2f at 175%%, x%.2f at 200%%)" % [l175, l200])
	t.check(Ragdoll.cap(Sim.create().fighters[0]) == 200.0, "damage goes up to 200%")
	# the real thing: jab > cross > sucker punch on someone against the back wall
	var sw := _string_at_wall(200.0)
	t.check(sw[0] >= 0, "a sucker punch into the wall at 200%%: bounced off it across the stage and out (KO after %.1f s)" % [sw[0] / 60.0])
	for d in [100.0, 150.0]:
		var sd := _string_at_wall(d)
		t.check(sd[1] < 700.0, "...at %d%% it bounces off the wall back across the stage (to x %.0f)" % [d, sd[1]])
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
