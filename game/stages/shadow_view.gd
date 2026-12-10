extends RefCounted
## Shadows (looks only, never touches the sim): every map hangs a lamp over the stage (its `light`, else LAMP), and whatever is
## above a floor casts its silhouette onto that floor's top surface, thrown away from the lamp: short and straight back
## under it, long and raking further from it. Fighters (fighter_view.gd: their painted parts, the held
## sword) and platforms (ground_view.gd) cast them; a fighter standing in a platform's shade darkens a little.
##
## The projection is a pseudo-3D cheat that suits the depth rule (ground_view.gd): a point h px above a floor at fy lands at
##   x + (x - lamp x) * h / lamp height,   fy - h * BACK
## (out from the lamp, and a little back into the floor's top surface). Shapes are projected part by part, each linearised
## round its own middle, so a painted part stays a painted part.

const Stage = preload("res://stages/stage.gd")

const LAMP := Vector2(-140.0, 800.0)   # the default lamp: this far left of the camera edge, this high over the floor (the light
                                       # comes from the upper left, like the art's)
const BACK := 0.13            # how far back into the top surface a shadow climbs, per px of height
const INK := Color(0.12, 0.11, 0.16)   # a cool wash of ink
const FIGHTER_A := 0.4        # a fighter's shadow standing on the floor...
const FADE_H := 300.0         # ...fading out by this height (feet over the floor)
const SHADE := Color(0.82, 0.82, 0.88)   # a fighter in a platform's shade (multiplied over the paint)


## the map's lamp: [x, height over the floor]
static func lamp(map: Dictionary) -> Vector2:
	if map.has("light"):
		return Vector2(map.light[0], map.light[1])
	return Vector2(Stage.camera_box(map).position.x + LAMP.x, LAMP.y)


## where a point p lands on the floor at fy
static func project(map: Dictionary, p: Vector2, fy: float) -> Vector2:
	var L := lamp(map)
	var h := clampf(fy - p.y, 0.0, L.y * 0.8)
	return Vector2(p.x + (p.x - L.x) * h / L.y, fy - h * BACK)


## the projection linearised round world point c (an affine transform: put it in front of a part's own transform)
static func at(map: Dictionary, c: Vector2, fy: float) -> Transform2D:
	var L := lamp(map)
	var h := clampf(fy - c.y, 0.0, L.y * 0.8)
	var J := Transform2D(Vector2(1.0 + h / L.y, 0.0), Vector2(-(c.x - L.x) / L.y, BACK), Vector2.ZERO)
	J.origin = project(map, c, fy) - J.basis_xform(c)
	return J


## how far into a platform's shade a fighter with feet at (x, y) stands (0..1): under one, on the floor its shade falls on
static func shade(map: Dictionary, x: float, y: float) -> float:
	var k := 0.0
	for p in map.platforms:
		if p[2] >= y - 10.0:
			continue
		var fy := Stage.floor_below(map, (p[0] + p[1]) * 0.5, p[2] + 1.0, false)
		if is_nan(fy) or absf(fy - y) > 2.0:
			continue
		var a := project(map, Vector2(p[0], p[2]), fy).x
		var b := project(map, Vector2(p[1], p[2]), fy).x
		k = maxf(k, clampf(minf(x - a, b - x) / 18.0 + 0.5, 0.0, 1.0))   # a soft edge, 18 px across
	return k
