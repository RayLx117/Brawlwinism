extends RefCounted
## The core sim is deterministic and rollback-ready: the same inputs always give the same game, and restoring a saved frame
## then replaying the same inputs lands on exactly the same state.

const Sim = preload("res://core/sim.gd")
const Drive = preload("res://tests/drive.gd")


func run(t) -> void:
	var n := 1500
	var a := Drive.mash(n, 11)
	var b := Drive.mash(n, 23)
	var s1 := Sim.create()
	Drive.run(s1, a, b)
	var s2 := Sim.create()
	Drive.run(s2, a, b)
	t.check(Sim.checksum(s1) == Sim.checksum(s2), "two runs with the same inputs end identical")
	# save / restore / replay
	var s3 := Sim.create()
	Drive.run(s3, a, b, 0, 700)
	var snap := Sim.save(s3)
	Drive.run(s3, a, b, 700, n)
	var end1 := Sim.checksum(s3)
	Sim.restore(s3, snap)
	Drive.run(s3, a, b, 700, n)
	t.check(Sim.checksum(s3) == end1, "restore + replay matches")
	t.check(end1 == Sim.checksum(s1), "the saved run matches the straight run")
	# nothing blew up
	for f in s1.fighters:
		t.check(is_finite(f.x) and is_finite(f.y) and is_finite(f.vx) and is_finite(f.vy), "fighter %d position is finite" % f.id)
		for k in f.pose:
			t.check(is_finite(f.pose[k]), "fighter %d pose %s is finite" % [f.id, k])
	# a different input stream gives a different game (the checksum sees the state)
	var s4 := Sim.create()
	Drive.run(s4, Drive.mash(n, 99), b)
	t.check(Sim.checksum(s4) != end1, "different inputs, different checksum")
