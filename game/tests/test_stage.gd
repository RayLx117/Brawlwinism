extends RefCounted
## The rule for every stage (Ray, 2026-12-09): a hidden camera edge the camera never looks past, art drawn over all of it, and
## knock-out lines beyond it so a fighter can be off the screen and still recover. Checked for every map in stages/stage.gd.

const Stage = preload("res://stages/stage.gd")
const StageView = preload("res://stages/stage_view.gd")
const Sim = preload("res://core/sim.gd")
const Drive = preload("res://tests/drive.gd")

const MAX_ZOOM := 1.2   # the closest the camera gets (camera_view.gd)


func run(t) -> void:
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
		var fl: Array = m.floor
		t.check(cam.has_point(Vector2(fl[0], fl[2])) and cam.has_point(Vector2(minf(fl[1], cam.end.x - 1.0), fl[2])),
			tag + "the floor's walkable part is inside the camera edge")
		for sp in m.spawns:
			t.check(cam.has_point(Vector2(sp[0], fl[2] - 60.0)), tag + "spawn %s inside the camera edge" % [sp])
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
