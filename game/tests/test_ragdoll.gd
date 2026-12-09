extends RefCounted
## Ragdolls (animations/ragdoll.gd): a skeleton of points. Bones keep their lengths and joints their range (never folding into
## itself), nothing passes through the stage, a glancing landing keeps most of its speed and friction brings it to rest flat
## on the floor, a hard hit into a wall pins it there a beat (a soft one doesn't), a knockdown stays down and gets up, hard
## contacts throw debris off the surface (Stage.debris), and all of it replays exactly from a save.

const Sim = preload("res://core/sim.gd")
const In = preload("res://netcode/input.gd")
const Ragdoll = preload("res://animations/ragdoll.gd")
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


## the body's centre of mass and its speed
static func _com(g: Dictionary) -> Array:
	var p := Vector2.ZERO
	var v := Vector2.ZERO
	var m := 0.0
	for i in Ragdoll.N_PTS:
		p += (g.p[i] as Vector2) * Ragdoll.MASS[i]
		v += (g.v[i] as Vector2) * Ragdoll.MASS[i]
		m += Ragdoll.MASS[i]
	return [p / m, v / m]


## the worst a skeleton strays: bone lengths (px), joints past their range (rad), points inside the stage (px)
static func _worst(f: Dictionary, w: Dictionary) -> void:
	var g: Dictionary = f.rag
	if g.is_empty() or not g.phase in ["air", "ground", "wall"]:
		return
	var c := Ragdoll.cal()
	var p: Array = g.p
	for b in [[Ragdoll.FE, Ragdoll.FW, c.fa], [Ragdoll.FK, Ragdoll.FA, c.ll], [Ragdoll.NK, Ragdoll.HD, c.hd],
			[Ragdoll.FA, Ragdoll.FT, c.ft], [Ragdoll.BK, Ragdoll.BA, c.ll]]:
		w.bone = maxf(w.bone, absf(((p[b[1]] as Vector2) - p[b[0]]).length() - float(b[2])))
	for pr in c.pairs:
		w.bone = maxf(w.bone, absf(((p[pr[1]] as Vector2) - p[pr[0]]).length() - float(pr[2])))
	for j in [["fa2", Ragdoll.ELBOW], ["ba2", Ragdoll.ELBOW], ["fl2", Ragdoll.KNEE], ["bl2", Ragdoll.KNEE],
			["hd", Ragdoll.NECK]]:
		var a := wrapf(float(f.pose[j[0]]), -PI, PI)
		w.joint = maxf(w.joint, maxf(j[1][0] - a, a - j[1][1]))
	for i in Ragdoll.N_PTS:
		var q: Vector2 = p[i]
		if q.x > 150.0 and q.x < 1780.0:
			w.floor = maxf(w.floor, q.y + Ragdoll.RAD[i] - FLOOR)
		if q.y > -1400.0 and q.y < FLOOR:
			w.wall = maxf(w.wall, q.x + Ragdoll.RAD[i] - WALL)


## the share of its speed a body keeps 6 frames into its landing, averaged over launches of different speeds and angles
## (one landing is chaotic: how it tumbles depends on what touches first)
func _landings() -> float:
	var tot := 0.0
	var n := 0
	for vx in [380.0, 520.0, 700.0, 900.0]:
		for vy in [-650.0, -400.0, -200.0]:
			var s := _launch(400.0, vx, vy)
			var b: Dictionary = s.fighters[1]
			var fly := false
			var before := 0.0
			var hit := -1
			for i in 120:
				Sim.step(s, [In.empty(), In.empty()])
				if b.rag.is_empty() or not b.rag.phase in ["air", "ground"]:
					break
				var cv: Vector2 = _com(b.rag)[1]
				if b.rag.touch == 0:
					fly = true
				if hit < 0:
					if b.rag.touch > 0 and fly:
						hit = i
					else:
						before = cv.x
				elif i == hit + 6:
					tot += cv.x / before
					n += 1
					break
	return tot / maxf(n, 1)


func run(t) -> void:
	# a launch: up, over, down onto the floor, tumbling to rest
	var s := _launch(500.0, 520.0, -650.0)
	var b: Dictionary = s.fighters[1]
	var w := { "bone": 0.0, "joint": 0.0, "floor": -INF, "wall": -INF }
	var before := [0.0]
	var after := [-1.0]
	var hit_at := [-1]
	var skids := []
	var flying := [false]   # (it starts on its feet: the landing is the first touch after leaving the floor)
	_step(s, 200, func(ss, i):
		var f: Dictionary = ss.fighters[1]
		_worst(f, w)
		for e in ss.events:
			if e.type == "skid":
				skids.append(e)
		if f.rag.is_empty() or not f.rag.phase in ["air", "ground"]:
			return
		var cv: Vector2 = _com(f.rag)[1]
		if f.rag.touch == 0:
			flying[0] = true
		if hit_at[0] < 0:
			if f.rag.touch > 0 and flying[0]:
				hit_at[0] = i
			else:
				before[0] = cv.x
		elif i == hit_at[0] + 6:
			after[0] = cv.x)
	t.check(w.bone < 2.5, "the bones keep their lengths (%.2f px off at worst)" % w.bone)
	t.check(w.joint < 0.12, "the joints keep to a body's range: elbows and knees one way, the neck only so far (%.2f rad past)" % w.joint)
	t.check(w.floor < 1.0, "nothing sinks into the floor (%.2f px)" % w.floor)
	t.check(hit_at[0] > 0, "the launched body lands")
	var kept := _landings()
	t.check(kept > 0.7, "a landing keeps most of its speed: %d%% on average over 12 launches (Ray: ~80%%)" % roundi(kept * 100.0))
	t.check(b.st == "free" and b.ground, "...friction brings it to rest, and it gets up")
	t.check(skids.size() >= 3 and skids.all(func(e): return e.n.y < -0.5 and absf(e.y - FLOOR) < 1.0),
		"...kicking up dust off the floor as it slides (%d puffs, Stage.skid)" % skids.size())

	# at rest: lying flat on the floor, the torso on it
	s = _launch(500.0, 380.0, -300.0)
	b = s.fighters[1]
	var rest := [{}]
	_step(s, 150, func(ss, i):
		var f: Dictionary = ss.fighters[1]
		if rest[0].is_empty() and not f.rag.is_empty() and f.rag.phase == "getup":
			rest[0] = { "rot": f.rot, "y": (f.rag.p[Ragdoll.P] as Vector2).y })
	t.check(not rest[0].is_empty(), "a launched body comes to rest on the floor")
	if not rest[0].is_empty():
		var off := absf(wrapf(float(rest[0].rot) - PI / 2.0, -PI / 2.0, PI / 2.0))
		t.check(off < 0.45, "...lying flat (%.2f rad from flat)" % off)
		t.check(absf(float(rest[0].y) + Ragdoll.RAD[Ragdoll.P] - FLOOR) < 4.0,
			"...on its back or front, nothing propping it up (%.1f px)" % (float(rest[0].y) + Ragdoll.RAD[Ragdoll.P] - FLOOR))

	# a hard hit into a wall: pinned to it a beat, never through it, debris off its face
	s = _launch(1050.0, 1300.0, -80.0)
	b = s.fighters[1]
	w = { "bone": 0.0, "joint": 0.0, "floor": -INF, "wall": -INF }
	var held := [0]
	var debris := []
	_step(s, 70, func(ss, i):
		var f: Dictionary = ss.fighters[1]
		_worst(f, w)
		for e in ss.events:
			if e.type == "debris":
				debris.append(e)
		if not f.rag.is_empty() and f.rag.phase == "wall":
			held[0] += 1)
	t.check(held[0] >= Ragdoll.PIN_HOLD[0], "a hard hit into a wall pins the body to it (%d frames)" % held[0])
	t.check(w.wall < 1.0, "...never through it (%.2f px)" % w.wall)
	t.check(b.x > WALL - 260.0, "...and it drops near it instead of rebounding across the stage (x %.0f)" % b.x)
	var wall_debris := debris.filter(func(e): return e.n.x < -0.5)
	t.check(not wall_debris.is_empty() and absf(wall_debris[0].x - WALL) < 1.0 and wall_debris[0].has("vt"),
		"...throwing debris off the wall's face, outward, with the skid along it (%d events)" % wall_debris.size())
	t.check(Stage.surface_color(Stage.get_map("practice"), Vector2(-1, 0)) == Stage.paint(Stage.get_map("practice")).side,
		"...in the wall's colour (a floor's debris takes the top's)")

	# a soft one just meets it
	s = _launch(1080.0, 300.0, 0.0)
	var pinned := [false]
	_step(s, 30, func(ss, i):
		if not ss.fighters[1].rag.is_empty() and ss.fighters[1].rag.phase == "wall":
			pinned[0] = true)
	t.check(not pinned[0], "a soft hit into a wall doesn't pin")

	# a knockdown: swept off its feet, it falls flat and stays down, then gets up
	s = _launch(500.0, 200.0, -150.0, true)
	b = s.fighters[1]
	var low := [INF]
	var rise := [0.0]
	var up_again := [false]
	_step(s, 200, func(ss, i):
		var f: Dictionary = ss.fighters[1]
		if f.st == "free":
			up_again[0] = true
		if f.rag.is_empty() or not f.rag.phase in ["air", "ground"]:
			return
		var cy: float = _com(f.rag)[0].y
		if f.rag.floor_n > 0:
			low[0] = cy if low[0] == INF else maxf(low[0], cy)
		if low[0] != INF:
			rise[0] = maxf(rise[0], low[0] - cy))
	t.check(low[0] != INF and rise[0] < 12.0, "a knockdown falls flat and stays down, no bounce (%.1f px up)" % rise[0])
	t.check(up_again[0], "...then gets up")

	# rollback: save mid-flight, run on, restore and replay: exactly the same
	s = _launch(1000.0, 1100.0, -400.0)
	_step(s, 6)
	var snap := Sim.save(s)
	_step(s, 60)
	var end := Sim.checksum(s)
	Sim.restore(s, snap)
	_step(s, 60)
	t.check(Sim.checksum(s) == end, "a ragdoll's flight, wall hit and landing replay exactly from a save")
