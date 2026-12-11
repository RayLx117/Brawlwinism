extends RefCounted
## The hit effects' ink drops (fx/fx_view.gd, view only): they splat only on a real surface (a floor or platform top, a wall,
## a ceiling), never in mid-air where the floor under the hit was. The impact splash is brief, and only kill blows crack
## lightning over it.

const Sim = preload("res://core/sim.gd")
const Stage = preload("res://stages/stage.gd")
const FxView = preload("res://fx/fx_view.gd")


func _on_surface(m: Dictionary, p: Vector2) -> bool:
	var g := Stage.geo(m)
	for t in g.tops:
		if absf(p.y - t[2]) < 0.01 and p.x >= t[0] - 0.01 and p.x <= t[1] + 0.01:
			return true
	for c in g.ceilings:
		if absf(p.y - c[2]) < 0.01 and p.x >= c[0] - 0.01 and p.x <= c[1] + 0.01:
			return true
	for f in g.faces:
		if absf(p.x - f[0]) < 0.01 and p.y >= f[1] - 0.01 and p.y <= f[2] + 0.01:
			return true
	return false


func run(t) -> void:
	for map_id in ["practice", "lab"]:
		var m := Stage.get_map(map_id)
		var fx = FxView.new()
		fx.sim = Sim.create()
		fx.map = m
		fx.set_process(false)
		var plat: Array = m.platforms[0]
		var splats := 0
		var bad := 0
		# hits on a platform's ends and middle, thrown both ways and up: many drops fly off the platform's side
		for x in [plat[0] + 6.0, (plat[0] + plat[1]) / 2.0, plat[1] - 6.0]:
			for dir in [Vector2.LEFT, Vector2.RIGHT, Vector2(0.3, -1.0).normalized()]:
				fx.burst(Vector2(x, plat[2] - 40.0), dir, 3)
		for i in 240:
			fx._process(1.0 / 60.0)
			for d in fx._drops:
				if d.splat == 0.0:
					splats += 1
					if not _on_surface(m, d.p):
						bad += 1
		t.check(splats > 20, "%s: drops splat (%d)" % [map_id, splats])
		t.check(bad == 0, "%s: every splat sits on a surface (%d off)" % [map_id, bad])
		fx._splashes = []
		fx.burst(Vector2(600, 400), Vector2.RIGHT, 0)
		fx.burst(Vector2(600, 400), Vector2.RIGHT, 3)
		t.check(fx._splashes.size() == 2 and fx._splashes[0].bolts.is_empty() and not fx._splashes[1].bolts.is_empty(),
			"%s: a splash per hit, lightning on the kill blow only" % map_id)
		for i in 12:
			fx._process(1.0 / 60.0)
		t.check(fx._splashes.is_empty(), "%s: splashes are gone within 0.2 s" % map_id)
		fx.free()
