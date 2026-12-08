extends RefCounted
## The body in the world: building the rig from the pose, and keeping every part out of walls.

const Rig = preload("res://characters/rig.gd")
const Stage = preload("res://stages/stage.gd")
const State = preload("res://characters/fighter/state.gd")


static func build_rig(f: Dictionary) -> Dictionary:
	var hold := NAN
	if f.slide_hold and f.st != "slide":
		hold = f.slide_y
	var r := Rig.build(f.x, f.y, f.facing, f.pose, f.rot, f.slide_k, f.stretch, hold, f.push_arm)
	if f.st == "slide" and not is_nan(r.slide_y):
		f.slide_y = r.slide_y
	return r


## the wall is solid for the whole body: no fist, foot or head pokes into it. Pushed back out by however far the outline goes in.
## The cliff face under the open edge only counts for someone beside it (not for a body over the floor with a limb dipping below)
static func keep_off_walls(f: Dictionary, map: Dictionary) -> void:
	var cliff: bool = not f.ground and f.x < map.floor[0] + 20.0
	var floor_y: float = map.floor[2]
	var over := -1e9
	var oy := 0.0
	var ox: float = map.wall
	for bone in Rig.BONE_PARTS:
		var m: Transform2D = f.R[bone]
		for p in Rig.PARTS[Rig.BONE_PARTS[bone]].hull:
			var w: Vector2 = m * p
			var wx: float = map.floor[0] if cliff and w.y > floor_y + Stage.CLIFF_GRACE else map.wall
			var d: float = w.x + State.WALL_PAD - wx
			if d > over:
				over = d
				oy = w.y
				ox = wx
	var same: bool = is_equal_approx(f.wall_x, ox)
	var glue: bool = over > 0.0 or (f.wall_slide and same and over > -40.0)   # sliding: stay glued while the pose settles
	if glue:
		f.x -= over
		f.vx = minf(f.vx, 0.0)
		f.R = build_rig(f)
	f.wall_touch = glue or over > -3.0
	f.wall_x = ox
	f.wall_y = oy
