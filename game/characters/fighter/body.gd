extends RefCounted
## The body in the world: building the rig from the pose, and keeping every part out of walls.

const Rig = preload("res://characters/rig.gd")
const Stage = preload("res://stages/stage.gd")
const State = preload("res://characters/fighter/state.gd")
const Moves = preload("res://weapons/fists/moves.gd")


static func build_rig(f: Dictionary) -> Dictionary:
	var hold := NAN
	if f.slide_hold and f.st != "slide":
		hold = f.slide_y
	var twist := 0.0
	if f.st == "attack" and f.move != "":
		twist = float(Moves.MOVES[f.move].get("twist", 0.0))
	var r := Rig.build(f.x, f.y, f.facing, f.pose, f.rot, f.slide_k, f.stretch, hold, f.push_arm, twist)
	if f.st == "slide" and not is_nan(r.slide_y):
		f.slide_y = r.slide_y
	return r


## walls are solid for the whole body: no fist, foot or head pokes into one. Pushed back out by however far the outline goes
## in. A wall face counts for a body part beside it (below the floor on top of it, by Stage.CLIFF_GRACE) when the fighter is on
## its open side; standing on a floor, the faces hanging down from that floor's edges don't count (a toe over the edge is fine)
static func keep_off_walls(f: Dictionary, map: Dictionary) -> void:
	var faces: Array = Stage.geo(map).faces
	var over := -1e9
	var oy := 0.0
	var best := []
	for fc in faces:
		var fx: float = fc[0]
		var n: int = fc[3]
		if (n < 0 and f.x >= fx + 20.0) or (n > 0 and f.x <= fx - 20.0):
			continue   # the fighter is on the inside of it
		if f.ground and absf(fc[1] - f.y) < 0.5:
			continue
		var top: float = fc[1] + Stage.CLIFF_GRACE
		for bone in Rig.BONE_PARTS:
			var m: Transform2D = f.R[bone]
			for p in Rig.PARTS[Rig.BONE_PARTS[bone]].hull:
				var w: Vector2 = m * p
				if w.y <= top or w.y >= fc[2]:
					continue
				var d: float = (w.x + State.WALL_PAD - fx) if n < 0 else (fx - (w.x - State.WALL_PAD))
				if d > over:
					over = d
					oy = w.y
					best = fc
	if best.is_empty():
		f.wall_touch = false
		return
	var same: bool = is_equal_approx(f.wall_x, best[0]) and f.wall_n == best[3]
	var glue: bool = over > 0.0 or (f.wall_slide and same and over > -40.0)   # sliding: stay glued while the pose settles
	if glue:
		if not (f.wall_touch and same):
			f.wall_in = maxf(0.0, -f.vx * best[3])   # how fast you came in (the wall catch's squash)
		f.x += over * best[3]
		f.vx = minf(f.vx, 0.0) if best[3] < 0 else maxf(f.vx, 0.0)
		f.R = build_rig(f)
	f.wall_touch = glue or over > -3.0
	f.wall_x = best[0]
	f.wall_top = best[1]
	f.wall_y = oy
	f.wall_n = best[3]
