extends RefCounted
## The part shapes parse from the prototype's path strings exactly.

const Shapes = preload("res://characters/shapes.gd")
const Rig = preload("res://characters/rig.gd")


func run(t) -> void:
	var p := Shapes.parse("M-5,1 L-6,-7 L13,-21 Z M1.5,2 L-0.5,3")
	t.check(p.size() == 2, "two subpaths")
	t.check(p[0][0] == PackedVector2Array([Vector2(-5, 1), Vector2(-6, -7), Vector2(13, -21)]), "first subpath points")
	t.check(p[0][1] == true and p[1][1] == false, "closed flags")
	t.check(p[1][0] == PackedVector2Array([Vector2(1.5, 2), Vector2(-0.5, 3)]), "decimals and minus signs")
	var counts := { "chest": 7, "abdomen": 10, "hips": 6, "head": 11, "upper_arm": 10, "forearm": 8, "hand": 13, "upper_leg": 7, "lower_leg": 8, "foot": 7 }
	for k in counts:
		t.check(Rig.PARTS[k].fill.size() == counts[k], "%s fill has %d points (got %d)" % [k, counts[k], Rig.PARTS[k].fill.size()])
		t.check(not Geometry2D.triangulate_polygon(Rig.PARTS[k].fill).is_empty(), "%s fill is a simple polygon" % k)
