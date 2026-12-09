extends RefCounted
## The map a match is played on: its walkable floors, walls, camera edge and knock-out lines (game px, y down; the screen shows
## 1280 × 720 of it at zoom 1). Only "Practice" for now. A new map is another entry in MAPS with the same fields.
##   floor     = [x0, x1, y]: the walk line, open at an end unless a wall closes it
##   wall      = x of a wall on the right that runs from the floor up off the screen (the stage's back wall), or INF for none
##   solid     = the blocks of ground nothing can be inside: [x0, x1, y0, y1, open_left, open_right]
##   camera    = [x0, y0, x1, y1]: the hidden camera edge. The camera never shows anything past it
##   offscreen = [left, top, right, bottom]: room past the camera edge before the knock-out lines, where a fighter is off the
##               screen and can still recover (like Brawlhalla). Leaving past a knock-out line KOs you
##   spawns    = where each fighter starts: [x, facing]; homes = where they drop back in from after a KO
##
## THE RULE FOR EVERY STAGE (Ray, 2026-12-09): build it with a hidden camera edge, draw its art over that whole box (plus
## stage_view.EDGE past it), and keep the knock-out lines beyond it. The box must be at least the view at the closest zoom
## (camera_view.MAX_ZOOM), and the floors, spawns and homes sit inside it. tests/test_stage.gd checks every map.

const MAPS := {
	"practice": {
		"name": "Practice",
		"floor": [150.0, 1180.0, 540.0],
		"wall": 1180.0,
		"solid": [[150.0, 1780.0, 540.0, 2720.0, true, false]],
		"camera": [-160.0, -90.0, 1280.0, 720.0],   # 16:9, so fully zoomed out the camera shows exactly this box (zoom 0.89)
		"offscreen": [240.0, 240.0, 240.0, 240.0],
		"spawns": [[640.0, 1], [860.0, -1]],
		"homes": [[640.0, 160.0], [860.0, 120.0]],
	},
}

const CLIFF_GRACE := 4.0   # px under the floor line before a body counts as beside the cliff face (feet on the floor never do)


static func get_map(id: String) -> Dictionary:
	return MAPS[id]


## the x of whatever wall face a point at height y would run into going right (the back wall), or left (the cliff face under
## the open edge: only below the floor line)
static func wall_right(m: Dictionary) -> float:
	return m.wall


static func cliff_left(m: Dictionary) -> float:
	return m.floor[0]


static func over_floor(m: Dictionary, x: float) -> bool:
	return x >= m.floor[0] and x <= m.floor[1]


## the hidden camera edge as a rectangle
static func camera_box(m: Dictionary) -> Rect2:
	var c: Array = m.camera
	return Rect2(c[0], c[1], c[2] - c[0], c[3] - c[1])


## the knock-out lines as a rectangle: the camera edge pushed out by the off-screen room on each side
static func blast_box(m: Dictionary) -> Rect2:
	var o: Array = m.offscreen
	return camera_box(m).grow_individual(o[0], o[1], o[2], o[3])


## past a knock-out line
static func off_screen(m: Dictionary, p: Vector2) -> bool:
	var b := blast_box(m)
	return p.x < b.position.x or p.x > b.end.x or p.y < b.position.y or p.y > b.end.y
