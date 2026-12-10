extends RefCounted
## The part shapes parse from the prototype's path strings exactly.

const Shapes = preload("res://characters/shapes.gd")
const Rig = preload("res://characters/rig.gd")
const Skins = preload("res://characters/skins/skins.gd")


func run(t) -> void:
	var p := Shapes.parse("M-5,1 L-6,-7 L13,-21 Z M1.5,2 L-0.5,3")
	t.check(p.size() == 2, "two subpaths")
	t.check(p[0][0] == PackedVector2Array([Vector2(-5, 1), Vector2(-6, -7), Vector2(13, -21)]), "first subpath points")
	t.check(p[0][1] == true and p[1][1] == false, "closed flags")
	t.check(p[1][0] == PackedVector2Array([Vector2(1.5, 2), Vector2(-0.5, 3)]), "decimals and minus signs")
	var counts := { "chest": 7, "abdomen": 10, "hips": 6, "head": 11, "upper_arm": 10, "forearm": 8, "hand": 17, "upper_leg": 7, "lower_leg": 8, "foot": 7 }
	for k in counts:
		t.check(Rig.PARTS[k].fill.size() == counts[k], "%s fill has %d points (got %d)" % [k, counts[k], Rig.PARTS[k].fill.size()])
		t.check(not Geometry2D.triangulate_polygon(Rig.PARTS[k].fill).is_empty(), "%s fill is a simple polygon" % k)

	# the skins: every colour has every painted part, each part's outline is found, and the limbs' pins put the image's joints
	# on the rig's
	var missing := 0
	for c in Skins.COLOURS:
		for img in Skins.PIN:
			if not ResourceLoader.exists("res://characters/skins/%s/%s.png" % [c[0], img]):
				missing += 1
	t.check(missing == 0, "every skin colour has all %d painted parts" % Skins.PIN.size())
	t.check(Skins.outline("head").size() >= 8 and Skins.outline("front_hand").size() >= 5, "the paint's outlines are found (the goo border hugs them)")
	var ua := Skins.local("front_upper_arm")
	var pad := Vector2(Skins.PAD, Skins.PAD)
	t.check((ua * (Skins.PIN.front_upper_arm[0] + pad)).is_equal_approx(Vector2.ZERO) and absf((ua * (Skins.PIN.front_upper_arm[2] + pad)).x) < 1e-4,
		"the upper arm's shoulder pixel sits on the shoulder and it hangs straight down the bone")
	t.near(ua.get_scale().x, 1.0 / Skins.PX, 1e-6, "every part at the one shared size (never stretched)")
	t.check(Skins.image("ba_hd", "hand") == "back_hand" and Skins.image("fa_hd", "hand") == "front_hand" and Skins.image("chest", "chest") == "chest",
		"back limbs use the back paint, front limbs the front")
