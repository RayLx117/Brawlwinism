extends RefCounted
## The ground's dry-brush edges (art/ink.gd dry_stroke): a stroke always fills (an edge never vanishes as the camera turns
## the blocks), and its bristle break really splits into separate bristles past the end.

const Ink = preload("res://art/ink.gd")


func run(t) -> void:
	# a wall's back corner moves with the camera: at every position it's a full line
	var worst := INF
	var x := 1150.0
	while x < 1180.0:
		var out := []
		Ink.dry_stroke(null, PackedVector2Array([Vector2(x, -150.0), Vector2(x, 520.0)]), 7.65, 300, { "dry": 0.5, "out": out })
		worst = minf(worst, _area(out) / (7.65 * 670.0))
		x += 0.37
	t.check(worst > 0.6, "a wall's back corner is a full line wherever the camera turns it (least ink %.2f of the line)" % worst)
	# every kind of edge, every seed: never empty
	var empty := 0
	for seed in 200:
		for c in [[Vector2(0, 0), Vector2(900, 0), 9.0, 26.0], [Vector2(0, 0), Vector2(0, 700), 9.0, 34.0], [Vector2(0, 0), Vector2(40, -30), 4.0, 12.0], [Vector2(0, 0), Vector2(230, 0), 2.4, 10.0]]:
			var out := []
			Ink.dry_stroke(null, PackedVector2Array([c[0], c[1]]), c[2], seed, { "dry": 0.6, "break_a": c[3], "break_b": c[3], "out": out })
			if _area(out) < 0.25 * c[2] * c[0].distance_to(c[1]):
				empty += 1
	t.check(empty == 0, "no edge stroke comes out thin or empty, over 800 strokes (%d did)" % empty)
	# the bristle break: past the end it's several separate bristles, reaching out beyond it
	var out := []
	Ink.dry_stroke(null, PackedVector2Array([Vector2(0, 0), Vector2(400, 0)]), 9.0, 7, { "dry": 0.0, "break_b": 30.0, "out": out })
	var past := 0
	var reach := 0.0
	for p in out:
		var far := 0.0
		for v in p:
			far = maxf(far, v.x)
		if far > 402.0:
			past += 1
			reach = maxf(reach, far - 400.0)
	t.check(past >= 2 and reach > 10.0, "the end breaks into %d bristles reaching %.0f px past it" % [past, reach])


func _area(polys: Array) -> float:
	var a := 0.0
	for p in polys:
		var s := 0.0
		for i in p.size():
			s += p[i].cross(p[(i + 1) % p.size()])
		a += absf(s) * 0.5
	return a
