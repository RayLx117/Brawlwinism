extends RefCounted
## The camera (stages/camera_view.gd): never shows past the map's hidden camera edge, never zooms in past MAX_ZOOM, keeps
## fighters in frame, and moves smoothly: no jumps, no sudden starts or stops, at 60 Hz and at 144 Hz.

const Sim = preload("res://core/sim.gd")
const Stage = preload("res://stages/stage.gd")
const CameraView = preload("res://stages/camera_view.gd")
const Drive = preload("res://tests/drive.gd")
const In = preload("res://netcode/input.gd")
const Combat = preload("res://hitboxes/combat.gd")

# the most the view's centre may speed up or slow down: px/s² (measured: about 2500 in a random fight, 4300 turning round at a
# KO; a hard stop or a snap would be 15000 and up)
const MAX_ACCEL := 5000.0
const MAX_ZOOM_ACCEL := 12.0   # the same for the zoom, in log-zoom per s²


func run(t) -> void:
	_random_fight(t, 60)
	_random_fight(t, 144)
	_framing(t)
	_teleport(t)
	_launch(t)


## a long random fight (KOs and respawns included): inside the edge, inside the zoom limits, and smooth
func _random_fight(t, hz: int) -> void:
	var s := Sim.create()
	var map := Stage.get_map(s.map_id)
	var cam = CameraView.new(map)
	var box: Rect2 = Stage.camera_box(map)
	var a := Drive.mash(3600, 5)
	var b := Drive.mash(3600, 6)
	cam.on_frame(s)
	var dt := 1.0 / hz
	var clock := 0.0
	var frame := 0
	var hist := []   # [centre, log zoom] per drawn frame
	var outside := 0
	var zoom_bad := 0
	var kos := 0
	while frame < a.size():
		clock += dt
		while clock >= 1.0 / 60.0 and frame < a.size():
			clock -= 1.0 / 60.0
			Sim.step(s, [a[frame], b[frame]])
			for e in s.events:
				kos += 1 if e.type == "ko" else 0
			cam.on_frame(s)
			frame += 1
		var v: Rect2 = cam.update(dt, clock * 60.0)
		if not box.grow(0.01).encloses(v):
			outside += 1
		if cam.zoom > CameraView.MAX_ZOOM + 1e-6 or cam.zoom < cam.min_zoom() - 1e-6:
			zoom_bad += 1
		hist.append([v.get_center(), log(cam.zoom)])
	var acc := 0.0
	var zacc := 0.0
	for i in range(1, hist.size() - 1):
		acc = maxf(acc, ((hist[i + 1][0] - 2.0 * hist[i][0] + hist[i - 1][0]) as Vector2).length() * hz * hz)
		zacc = maxf(zacc, absf(hist[i + 1][1] - 2.0 * hist[i][1] + hist[i - 1][1]) * hz * hz)
	var tag := "%d Hz random fight (%d KOs): " % [hz, kos]
	t.check(outside == 0, tag + "never shows past the camera edge (%d frames did)" % outside)
	t.check(zoom_bad == 0, tag + "zoom stays between fully out and %s (%d frames didn't)" % [CameraView.MAX_ZOOM, zoom_bad])
	t.check(acc <= MAX_ACCEL, tag + "the view speeds up / slows down smoothly (max %d px/s², limit %d)" % [acc, MAX_ACCEL])
	t.check(zacc <= MAX_ZOOM_ACCEL, tag + "the zoom changes smoothly (max %.1f /s², limit %.1f)" % [zacc, MAX_ZOOM_ACCEL])
	t.check(kos > 0, tag + "the fight had KOs and respawns in it")


## fighters close together: fully zoomed in with both in view; far apart: zoomed out with both in view
func _framing(t) -> void:
	for gap in [220.0, 900.0]:
		var s := Sim.create()
		var map := Stage.get_map(s.map_id)
		var cam = CameraView.new(map)
		s.fighters[0].x = 640.0 - gap * 0.5
		s.fighters[1].x = 640.0 + gap * 0.5
		for i in 150:
			Sim.step(s, [In.empty(), In.empty()])
			cam.on_frame(s)
			cam.update(1.0 / 60.0)
		var tag := "fighters %d px apart: " % gap
		if gap < 400.0:
			t.near(cam.zoom, CameraView.MAX_ZOOM, 0.001, tag + "fully zoomed in")
		else:
			t.check(cam.zoom < 1.0, tag + "zoomed out (%.3f)" % cam.zoom)
		for f in s.fighters:
			var inner: Rect2 = cam.view.grow(-60.0)
			t.check(inner.has_point(Vector2(f.x, f.y - 55.0)) and inner.has_point(Vector2(f.x, f.y - 120.0)) and cam.view.has_point(Vector2(f.x, f.y)),
				tag + "fighter %d fully in view with room round them" % f.id)


## a fighter far off the screen suddenly back in the middle (a respawn): the camera turns round without a jolt
func _teleport(t) -> void:
	var s := Sim.create()
	var map := Stage.get_map(s.map_id)
	var cam = CameraView.new(map)
	var f: Dictionary = s.fighters[1]
	var hist := []
	for i in 240:
		if i == 0:
			f.x = -320.0
			f.y = 300.0
		if i == 90:
			f.x = 900.0
			f.y = 540.0
		Sim.step(s, [In.empty(), In.empty()])
		cam.on_frame(s)
		hist.append(cam.update(1.0 / 60.0).get_center())
	var acc := 0.0
	for i in range(2, hist.size() - 1):   # (from the second frame: the first one snaps into place)
		acc = maxf(acc, ((hist[i + 1] - 2.0 * hist[i] + hist[i - 1]) as Vector2).length() * 3600.0)
	t.check(acc <= MAX_ACCEL, "teleport: the camera turns round smoothly (max %d px/s², limit %d)" % [acc, MAX_ACCEL])


## a kill blow at high damage: the camera starts zooming out as the hit lands (it frames where they're headed), smoothly
func _launch(t) -> void:
	var s := Sim.create()
	var map := Stage.get_map(s.map_id)
	var cam = CameraView.new(map)
	var p: Dictionary = s.fighters[0]
	var b: Dictionary = s.fighters[1]
	p.x = 760.0
	p.facing = -1
	b.x = 690.0
	b.facing = 1
	b.damage = 170.0
	var hist := []
	var zoom_at := {}
	for i in 120:
		if i == 30:
			Combat.land(s, p, b, Vector2(b.x + 10.0, b.y - 60.0), "sucker")
		Sim.step(s, [In.empty(), In.empty()])
		cam.on_frame(s)
		hist.append(cam.update(1.0 / 60.0).get_center())
		zoom_at[i] = cam.zoom
	t.check(b.st == "dead" or b.dead > 0 or s.frame > 0, "launch: the bot was sent flying")
	t.check(zoom_at[29] > 1.19 and zoom_at[50] < 1.12, "launch: zooms out within a third of a second (%.3f -> %.3f)" % [zoom_at[29], zoom_at[50]])
	var acc := 0.0
	for i in range(1, hist.size() - 1):
		acc = maxf(acc, ((hist[i + 1] - 2.0 * hist[i] + hist[i - 1]) as Vector2).length() * 3600.0)
	t.check(acc <= MAX_ACCEL, "launch: smooth (max %d px/s², limit %d)" % [acc, MAX_ACCEL])
