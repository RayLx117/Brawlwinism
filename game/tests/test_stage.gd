extends RefCounted
## The rule for every stage (Ray, 2026-12-09): a hidden camera edge the camera never looks past, art drawn over all of it, and
## knock-out lines beyond it so a fighter can be off the screen and still recover. Checked for every map in stages/stage.gd.

const Stage = preload("res://stages/stage.gd")
const StageView = preload("res://stages/stage_view.gd")
const Sim = preload("res://core/sim.gd")
const Drive = preload("res://tests/drive.gd")
const In = preload("res://netcode/input.gd")

const MAX_ZOOM := 1.2   # the closest the camera gets (camera_view.gd)


func run(t) -> void:
	_shapes(t)
	t.check(Stage.played().has("practice") and Stage.played().has("drowned") and not Stage.played().has("lab"),
		"the Stage row offers every map but the test-only ones (got %s)" % [Stage.played()])
	for id in Stage.MAPS:
		var m: Dictionary = Stage.get_map(id)
		var tag := "map %s: " % id
		t.check(m.has("camera") and m.camera.size() == 4, tag + "has a camera edge [x0, y0, x1, y1]")
		t.check(m.has("offscreen") and m.offscreen.size() == 4, tag + "has off-screen room [left, top, right, bottom]")
		if not (m.has("camera") and m.has("offscreen")):
			continue
		var cam := Stage.camera_box(m)
		var ko := Stage.blast_box(m)
		t.check(cam.size.x >= 1280.0 / MAX_ZOOM and cam.size.y >= 720.0 / MAX_ZOOM,
			tag + "the camera edge holds the view at the closest zoom (%s)" % cam.size)
		for o in m.offscreen:
			t.check(float(o) >= 120.0, tag + "at least 120 px of off-screen room past each camera edge (got %s)" % o)
		t.check(ko.encloses(cam), tag + "the knock-out lines are outside the camera edge")
		t.check(StageView.area(m).encloses(cam.grow(StageView.EDGE - 0.01)), tag + "the art covers the camera edge and EDGE past it")
		for top in Stage.geo(m).tops:
			if top[2] < cam.position.y:
				continue   # (the top of a wall running up off the screen)
			t.check(cam.has_point(Vector2(top[0], top[2])) and cam.has_point(Vector2(minf(top[1], cam.end.x - 1.0), top[2])),
				tag + "the floor %s is inside the camera edge" % [top])
		for sp in m.spawns:
			t.check(cam.has_point(Vector2(sp[0], sp[1] - 60.0)), tag + "spawn %s inside the camera edge" % [sp])
			t.check(not is_nan(Stage.floor_at(m, sp[0], sp[1])), tag + "spawn %s stands on a floor" % [sp])
		var bd = StageView.BackdropView.new()
		for layer in m.get("backdrop", []):
			var k: String = layer[0]
			var known := ResourceLoader.exists(m.get("art", "") + k.substr(6) + ".png") if k.begins_with("image:") else bd.has_method("_paint_" + k)
			t.check(known and float(layer[1]) >= 0.0 and float(layer[1]) < 1.0,
				tag + "backdrop layer %s is a known kind (or painted image) at a depth in 0..1" % [layer])
		for key in m.get("surfaces", {}):
			t.check(ResourceLoader.exists(m.art + m.surfaces[key][0] + ".png"), tag + "painted surface %s has its image" % key)
		bd.free()
		for h in m.homes:
			t.check(cam.has_point(Vector2(h[0], h[1])), tag + "home %s inside the camera edge" % [h])
		t.check(not Stage.off_screen(m, cam.position) and not Stage.off_screen(m, cam.end), tag + "the camera edge itself is safe")
		t.check(Stage.off_screen(m, ko.position - Vector2(1, 0)) and Stage.off_screen(m, ko.end + Vector2(0, 1)),
			tag + "just past a knock-out line KOs")
	# off the screen is not a KO: a fighter just past the left camera edge, falling, is still alive and can recover
	var s := Sim.create()
	var m: Dictionary = Stage.get_map(s.map_id)
	var f: Dictionary = s.fighters[0]
	f.x = Stage.camera_box(m).position.x - 60.0
	f.y = 400.0
	f.ground = false
	Drive.run(s, Drive.idle(3), Drive.idle(3))
	t.check(f.st != "dead", "a fighter just off the screen is not knocked out")
	var kos := 0
	for i in 400:
		Sim.step(s, [Drive.In.empty(), Drive.In.empty()])
		for e in s.events:
			kos += 1 if e.type == "ko" and e.f == 0 else 0
	t.check(kos == 1, "falling on past the knock-out line KOs them (got %d KOs)" % kos)


## the shapes: tops, faces and ceilings worked out from the blocks; walls both ways; ceilings; drop-through platforms
func _shapes(t) -> void:
	var g := Stage.geo(Stage.get_map("practice"))
	t.check(is_equal_approx(g.tops[0][1], 1180.0) and g.tops.filter(func(q): return q[3]).size() == 2, "practice: the floor runs to the back wall; two drop-through platforms (%s)" % [g.tops])
	t.check(g.faces.any(func(fc): return fc[0] == 1180.0 and fc[3] == -1 and fc[2] == 540.0), "practice: the back wall faces left, down to the floor")
	t.check(g.faces.any(func(fc): return fc[0] == 150.0 and fc[3] == -1 and fc[1] == 540.0), "practice: the cliff face under the open edge")
	t.check(g.ceilings.size() == 1 and g.ceilings[0][2] == 2720.0, "practice: where the blocks meet doesn't count as a ceiling")
	# a run to the right stops at the pillar, a run to the left off the ground's open end falls
	var s := Sim.create("lab")
	var f: Dictionary = s.fighters[0]
	f.x = 900.0
	s.fighters[1].x = 200.0
	_hold(s, In.RIGHT, 60)
	t.check(f.ground and f.x <= 1000.0 - 6.0 + 0.01 and f.x > 930.0 and f.wall_touch, "lab: running right stops at the pillar, the guard against its face (x %.1f)" % f.x)
	# the pillar's right side: a wall facing right. Slide down it pressing left, and jump off it to the right
	s = Sim.create("lab")
	f = s.fighters[0]
	f.x = 1180.0
	f.y = 200.0
	f.ground = false
	var slid := false
	for i in 40:
		_hold(s, In.LEFT, 1)
		slid = slid or f.wall_slide
	t.check(slid and f.wall_n == 1 and f.facing == -1 and f.x >= 1100.0, "lab: a wall facing right: wall slide on it, facing it (x %.1f n %d)" % [f.x, f.wall_n])
	Sim.step(s, [In.make(In.JUMP, In.JUMP), In.empty()])
	_hold(s, In.JUMP, 3)
	t.check(f.vx > 200.0 and f.vy < 0.0 and f.facing == 1, "lab: the wall jump kicks off to the right (vx %.0f)" % f.vx)
	# the floating block: jumping up under it, the head stops at its ceiling; standing on it works
	s = Sim.create("lab")
	f = s.fighters[0]
	f.x = 550.0
	Sim.step(s, [In.make(In.JUMP, In.JUMP), In.empty()])
	var top_y := 999.0
	for i in 40:
		_hold(s, In.JUMP, 1)
		top_y = minf(top_y, f.y)
	t.check(top_y >= 300.0 + Stage.BODY_H - 0.01 and top_y < 300.0 + Stage.BODY_H + 20.0, "lab: the head stops at the floating block's ceiling (feet %.1f)" % top_y)
	f.x = 550.0
	f.y = 200.0
	f.vy = 0.0
	f.ground = false
	_hold(s, 0, 40)
	t.check(f.ground and is_equal_approx(f.y, 250.0), "lab: landing on top of the floating block (y %.1f)" % f.y)
	# drop-through platforms: jump up through one, land on it, drop through it with down
	s = Sim.create("lab")
	f = s.fighters[0]
	f.x = 290.0
	Sim.step(s, [In.make(In.JUMP, In.JUMP), In.empty()])
	_hold(s, In.JUMP, 70)
	t.check(f.ground and is_equal_approx(f.y, 400.0), "lab: jump up through a platform and land on it (y %.1f)" % f.y)
	Sim.step(s, [In.make(In.DOWN, In.DOWN), In.empty()])
	_hold(s, 0, 40)
	t.check(f.ground and is_equal_approx(f.y, 540.0), "lab: down drops through the platform to the ground (y %.1f)" % f.y)
	f.x = 290.0
	f.y = 300.0
	f.ground = false
	_hold(s, In.DOWN, 40)
	t.check(f.ground and is_equal_approx(f.y, 540.0), "lab: holding down, you fall through platforms (y %.1f)" % f.y)
	# random fights on the lab never end up inside a block, and stay deterministic
	for seed in [11, 12]:
		s = Sim.create("lab")
		var a := Drive.mash(1500, seed)
		var b := Drive.mash(1500, seed + 50)
		var inside := 0
		for i in 1500:
			Sim.step(s, [a[i], b[i]])
			for q in s.fighters:
				if q.st != "dead" and q.st != "ragdoll" and Stage.solid_at(Stage.get_map("lab"), Vector2(q.x, q.y - 3.0)):
					inside += 1
		t.check(inside == 0, "lab: a random fight never leaves feet inside a block (seed %d: %d frames)" % [seed, inside])


func _hold(s: Dictionary, bits: int, frames: int) -> void:
	for i in frames:
		Sim.step(s, [In.make(bits, 0), In.empty()])
