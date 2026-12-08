extends RefCounted
## The map a match is played on: its walkable floors, walls and blast zones (game px; 1280 × 720 screen, y down).
## Only "Practice" for now. A new map is another entry in MAPS with the same fields.
##   floor  = [x0, x1, y]: the walk line, open at an end unless a wall closes it
##   wall   = x of a wall on the right that runs from the floor up off the screen (the stage's back wall), or INF for none
##   solid  = the blocks of ground nothing can be inside: [x0, x1, y0, y1, open_left, open_right]
##   blast  = leaving past any of these KOs you
##   spawns = where each fighter starts: [x, facing]; home = where they drop back in from after a KO

const MAPS := {
	"practice": {
		"name": "Practice",
		"floor": [150.0, 1180.0, 540.0],
		"wall": 1180.0,
		"solid": [[150.0, 1780.0, 540.0, 2720.0, true, false]],
		"blast": { "left": -110.0, "right": 1390.0, "top": -150.0, "bottom": 880.0 },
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


static func off_screen(m: Dictionary, p: Vector2) -> bool:
	var b: Dictionary = m.blast
	return p.x < b.left or p.x > b.right or p.y < b.top or p.y > b.bottom
