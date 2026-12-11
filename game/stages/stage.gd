extends RefCounted
## The map a match is played on (game px, y down; the screen shows 1280 × 720 of it at zoom 1). A map is built from shapes, like a
## Brawlhalla stage: 2D fighters on pseudo-3D ground. A new map is another entry in MAPS with the same fields.
##   blocks    = solid ground: [x0, y0, x1, y1] boxes. A block's top is a floor, its sides are walls (wall slide, wall jump), its
##               underside is a ceiling. Blocks may touch: the faces where they meet are inside and don't count
##   platforms = drop-through platforms: [x0, x1, y]. Landed on from above only; jump up through them, press down to drop
##   backdrop  = the depth behind the stage (looks only): layers [kind, depth], back to front (stages/backdrop_view.gd)
##   camera    = [x0, y0, x1, y1]: the hidden camera edge. The camera never shows anything past it
##   offscreen = [left, top, right, bottom]: room past the camera edge before the knock-out lines, where a fighter is off the
##               screen and can still recover (like Brawlhalla). Leaving past a knock-out line KOs you
##   spawns    = where each fighter starts: [x, y, facing] (standing on a floor); homes = where they drop back in from after a KO
##   turn      = how strongly the blocks turn as the camera moves (looks only; 1 by default): the vanishing x leaves the
##               camera edge's middle this many times as fast as the camera, so a side face shows sooner on the side the
##               camera leans toward (a centred stage, whose edges the camera rarely passes)
##   dark      = a night map (looks only): the HUD's ink turns pale, the weather draws in light
##   tower     = night lighting and the tower's own details (looks only, optional; stages/tower_view.gd and light_view.gd):
##               lit = the painted front's windows that are lit, their middles [x, y]; beacon = [x, lamp height]: the painted
##               mast (art beacon.png) at the back of the roof, its red lamp blinking; uplight = the strength of the painted
##               city light rising from below (art light_city), bloom = the beacon's (art light_beacon)
##   weather   = background weather (looks only, optional): { rain, wind, lightning } (stages/weather_view.gd); lightning
##               uses the map art's painted bolts (bolt_0.png, bolt_1.png, ...)
##   paint     = the colours of its surfaces, [r, g, b] each: "top" (floors), "side" (walls), "front" (the faces towards us).
##               The ground is painted in them and debris knocked off a surface takes them (optional: PAINT otherwise)
##
## THE RULE FOR EVERY STAGE (Ray, 2026-12-09): build it with a hidden camera edge, draw its art over that whole box (plus
## stage_view.EDGE past it), and keep the knock-out lines beyond it. The box must be at least the view at the closest zoom
## (camera_view.MAX_ZOOM), and the floors, spawns and homes sit inside it. tests/test_stage.gd checks every map.

const MAPS := {
	"practice": {
		"name": "Practice",
		"blocks": [
			[150.0, 540.0, 1780.0, 2720.0],    # the ground: open at its left end, a cliff face down from there
			[1180.0, -1400.0, 1780.0, 540.0],  # the back wall, from the floor up off the screen
		],
		"platforms": [[280.0, 510.0, 400.0], [790.0, 1020.0, 400.0]],   # 140 px up: a full jump (188) lands on them
		"backdrop": [["image:bg_sky", 0.85], ["image:bg_far", 0.65, 0.6], ["image:bg_mid", 0.45, 0.55], ["image:bg_near", 0.25, 0.45]],
		# Ray's painted surfaces (stages/art/practice/, cut from the surface sheet by tests/stage_sheet.py): [file, x0, y0, x1, y1]
		# in the world; a side face's y0..y1 run along its front edge (its depth is unfolded across the image)
		"art": "res://stages/art/practice/",
		"surfaces": {
			"b0_top": ["ground_top", 150.0, 520.0, 1220.0, 560.0],
			"b0_front": ["ground_front", 150.0, 560.0, 1320.0, 760.0],
			"b1_front": ["wall_front", 1180.0, -130.0, 1320.0, 560.0],
			"b1_side_l": ["wall_side", 0.0, -130.0, 0.0, 560.0],
			"p0_top": ["plat1_top", 262.0, 389.0, 528.0, 411.0],
			"p0_front": ["plat1_front", 262.0, 411.0, 528.0, 425.0],
			"p0_side_r": ["plat1_side", 0.0, 411.0, 0.0, 425.0],
			"p1_top": ["plat2_top", 772.0, 389.0, 1038.0, 411.0],
			"p1_front": ["plat2_front", 772.0, 411.0, 1038.0, 425.0],
			"p1_side_l": ["plat2_side", 0.0, 411.0, 0.0, 425.0],
		},
		"camera": [-160.0, -90.0, 1280.0, 720.0],   # 16:9, so fully zoomed out the camera shows exactly this box (zoom 0.89)
		"offscreen": [240.0, 240.0, 240.0, 240.0],
		"spawns": [[640.0, 540.0, 1], [860.0, 540.0, -1]],
		"homes": [[600.0, 160.0], [700.0, 120.0]],   # (between the platforms: a respawn drops to the floor)
	},
	# Drowned Tower: the roof of a brutalist tower over a dark city in a storm. A wide block (1200 px) in the middle, its cliffs
	# running down off the screen; both sides are walls (wall slide, wall jump, ledge pop) and their faces turn into view on
	# the side the camera leans toward. Lower buildings stand behind it, seen only near its edges. Lit from below by the city,
	# by a blinking red beacon on its roof and by the lightning. Painted by Gemini (docs/stage-art/drowned.md), cut and keyed into
	# stages/art/drowned/ by tests/stage_art_drowned.py
	"drowned": {
		"name": "Drowned Tower",
		"blocks": [[40.0, 540.0, 1240.0, 3200.0]],
		"platforms": [],
		"turn": 5.0,
		"dark": true,
		"paint": { "top": [84, 88, 98], "side": [48, 52, 61], "front": [60, 64, 74] },
		"art": "res://stages/art/drowned/",
		"backdrop": [["image:sky", 0.9], ["image:city_lights", 0.8], ["image:city_far", 0.65], ["image:fog_far", 0.6, 0.8],
			["image:city_near", 0.45], ["image:fog_near", 0.4, 0.6], ["image:lowrise", 0.06]],
		"surfaces": {
			"b0_top": ["roof_top", 8.0, 520.0, 1272.0, 560.0],
			"b0_front": ["tower_front", 40.0, 560.0, 1240.0, 990.0],
			"b0_side_l": ["tower_side_l", 0.0, 560.0, 0.0, 990.0],
			"b0_side_r": ["tower_side_r", 0.0, 560.0, 0.0, 990.0],
		},
		"weather": { "rain": 1.0, "wind": 0.3, "lightning": true },
		"tower": { "lit": [[341.0, 652.0], [1138.0, 790.0]], "beacon": [900.0, 80.0], "uplight": 0.35, "bloom": 0.9 },
		"camera": [-480.0, -310.0, 1760.0, 950.0],   # 16:9, the block's middle under the box's middle
		"offscreen": [240.0, 240.0, 240.0, 240.0],
		"spawns": [[420.0, 540.0, 1], [860.0, 540.0, -1]],
		"homes": [[540.0, 160.0], [740.0, 120.0]],
	},
	# a test map (tests only, never played): every kind of shape, walls facing both ways, a floating block with a ceiling
	"lab": {
		"name": "Lab",
		"test": true,
		"blocks": [
			[100.0, 540.0, 1100.0, 2000.0],    # the ground, open at both ends
			[1000.0, 100.0, 1100.0, 540.0],    # a pillar on the right end of the ground (wall facing left)
			[460.0, 250.0, 640.0, 300.0],      # a floating block: top, two sides, a ceiling
		],
		"platforms": [[200.0, 380.0, 400.0], [700.0, 900.0, 400.0]],
		"camera": [-160.0, -90.0, 1280.0, 720.0],
		"offscreen": [240.0, 240.0, 240.0, 240.0],
		"spawns": [[300.0, 540.0, 1], [800.0, 540.0, -1]],
		"homes": [[300.0, 160.0], [800.0, 120.0]],
	},
}

## the default surface colours: board-formed concrete
const PAINT := { "top": [201, 200, 192], "side": [189, 188, 181], "front": [167, 167, 161] }

const CLIFF_GRACE := 4.0   # px under a floor before a body counts as beside the face below it (feet on the floor never do)
const BODY_H := 92.0       # a standing fighter's height above the feet, for ceilings and walls beside the body


static func get_map(id: String) -> Dictionary:
	return MAPS[id]


## the maps a player can pick (every map but the test-only ones), in MAPS order
static func played() -> Array:
	return MAPS.keys().filter(func(id): return not MAPS[id].get("test", false))


# ---------------------------------------------------------------- the shapes, worked out once per map
# (a cache of derived geometry: the same for everyone, never part of the game state)
static var _geo := {}


## tops: [x0, x1, y, soft] floors you can stand on (block tops not covered by another block, then the platforms).
## faces: [x, y0, y1, n] walls; n is the way the face looks (-1: the block is to its right, so it stops you going right).
## ceilings: [x0, x1, y] undersides of blocks.
static func geo(m: Dictionary) -> Dictionary:
	var key: String = m.name
	if _geo.has(key):
		return _geo[key]
	var blocks: Array = m.blocks
	var tops := []
	var faces := []
	var ceilings := []
	for i in blocks.size():
		var b: Array = blocks[i]
		for seg in _open_runs(blocks, i, b[0], b[2], func(o, x0, x1): return o[1] < b[1] and o[3] >= b[1] and o[0] < x1 and o[2] > x0, true):
			tops.append([seg[0], seg[1], b[1], false])
		for seg in _open_runs(blocks, i, b[0], b[2], func(o, x0, x1): return o[1] <= b[3] and o[3] > b[3] and o[0] < x1 and o[2] > x0, true):
			ceilings.append([seg[0], seg[1], b[3]])
		for seg in _open_runs(blocks, i, b[1], b[3], func(o, y0, y1): return o[0] < b[0] and o[2] >= b[0] and o[1] < y1 and o[3] > y0, false):
			faces.append([b[0], seg[0], seg[1], -1])
		for seg in _open_runs(blocks, i, b[1], b[3], func(o, y0, y1): return o[0] <= b[2] and o[2] > b[2] and o[1] < y1 and o[3] > y0, false):
			faces.append([b[2], seg[0], seg[1], 1])
	for p in m.platforms:
		tops.append([p[0], p[1], p[2], true])
	_geo[key] = { "tops": tops, "faces": faces, "ceilings": ceilings }
	return _geo[key]


## the parts of the span a..b on one side of block i that no other block covers (covers(o, a, b) says whether block o covers
## that side between a and b); horizontal = the span runs along x (a top or underside), else along y (a side)
static func _open_runs(blocks: Array, i: int, a: float, b: float, covers: Callable, horizontal: bool) -> Array:
	var runs := [[a, b]]
	for j in blocks.size():
		if j == i:
			continue
		var o: Array = blocks[j]
		var next := []
		for r in runs:
			if not covers.call(o, r[0], r[1]):
				next.append(r)
				continue
			var c0: float = o[0] if horizontal else o[1]
			var c1: float = o[2] if horizontal else o[3]
			if c0 > r[0]:
				next.append([r[0], c0])
			if c1 < r[1]:
				next.append([c1, r[1]])
		runs = next
	return runs


# ---------------------------------------------------------------- questions the sim asks

## the floor a fighter at (x, y) stands on (within tol px): its y, or NAN if there is none (soft = whether platforms count)
static func floor_at(m: Dictionary, x: float, y: float, tol := 0.5, soft := true) -> float:
	for t in geo(m).tops:
		if (soft or not t[3]) and x >= t[0] and x <= t[1] and absf(y - t[2]) <= tol:
			return t[2]
	return NAN


## the first floor below y at x (y itself counts), or NAN: where a falling body would come down
static func floor_below(m: Dictionary, x: float, y: float, soft := true) -> float:
	var best := INF
	for t in geo(m).tops:
		if (soft or not t[3]) and x >= t[0] and x <= t[1] and t[2] >= y and t[2] < best:
			best = t[2]
	return NAN if best == INF else best


## falling from y0 to y1 at x: the first floor crossed (its y), or NAN. Platforms only if soft
static func landing(m: Dictionary, x: float, y0: float, y1: float, soft := true) -> float:
	var best := INF
	for t in geo(m).tops:
		if (soft or not t[3]) and x >= t[0] and x <= t[1] and y0 <= t[2] and y1 >= t[2] and t[2] < best:
			best = t[2]
	return NAN if best == INF else best


## the floor under x at height y (within tol px): [x0, x1] of its open span, or [] if there is none
static func floor_span(m: Dictionary, x: float, y: float, tol := 0.5) -> Array:
	for t in geo(m).tops:
		if x >= t[0] and x <= t[1] and absf(y - t[2]) <= tol:
			return [t[0], t[1]]
	return []


## whether y is a platform's height at x (a floor you could drop through)
static func is_platform(m: Dictionary, x: float, y: float) -> bool:
	for t in geo(m).tops:
		if t[3] and x >= t[0] and x <= t[1] and absf(y - t[2]) <= 0.5:
			return true
	return false


## a body whose feet move from x0 to x1 at height y (feet), BODY_H tall: stopped by the first wall face in the way. Returns
## [x, n] (n = the face's way, 0 if nothing was hit). half = how far the feet keep from the face
static func sweep_x(m: Dictionary, x0: float, x1: float, y: float, half := 6.0) -> Array:
	var x := x1
	var hit := 0
	for fc in geo(m).faces:
		if not (y > fc[1] + CLIFF_GRACE and y - BODY_H < fc[2]):
			continue
		var fx: float = fc[0]
		if fc[3] < 0 and x0 < fx and x > fx - half:
			x = fx - half
			hit = -1
		elif fc[3] > 0 and x0 > fx and x < fx + half:
			x = fx + half
			hit = 1
	return [x, hit]


## rising from feet y0 to y1 at x: the first ceiling the head meets (its y), or NAN
static func ceiling(m: Dictionary, x: float, y0: float, y1: float) -> float:
	var best := -INF
	for c in geo(m).ceilings:
		if x >= c[0] and x <= c[1] and y0 - BODY_H >= c[2] and y1 - BODY_H < c[2] and c[2] > best:
			best = c[2]
	return NAN if best == -INF else best


## whether a point is inside solid ground
static func solid_at(m: Dictionary, p: Vector2) -> bool:
	for b in m.blocks:
		if p.x > b[0] and p.x < b[2] and p.y > b[1] and p.y < b[3]:
			return true
	return false


# ---------------------------------------------------------------- the camera edge and the knock-out lines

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


# ---------------------------------------------------------------- debris (a shared mechanic: Ray, 2026-12-09)
## Anything that hits the stage hard (a limp body, later weapons, projectiles, stage hazards) calls this: the view throws up
## chips and dust in the colours of the surface it hit (fx/debris_view.gd). Sim side it's an event only, so it never changes
## the game. at: the point on the surface; n: the way out of it; v: how hard (px/s into it); src: what hit it (for looks);
## vt: how fast it skidded along the surface (the debris sprays that way too)
static func debris(sim: Dictionary, at: Vector2, n: Vector2, v: float, src := "", vt := Vector2.ZERO) -> void:
	sim.events.append({ "type": "debris", "x": at.x, "y": at.y, "n": n, "v": v, "src": src, "vt": vt })


## Anything sliding along the stage (a limp body now; later weapons, skidding fighters) calls this every few frames while it
## slides: the view puffs small dust in the surface's colours, trailing behind. at: the point on the surface; n: the way out of
## it; vt: the slide's speed along it; src: what's sliding. An event only, like debris
static func skid(sim: Dictionary, at: Vector2, n: Vector2, vt: Vector2, src := "") -> void:
	sim.events.append({ "type": "skid", "x": at.x, "y": at.y, "n": n, "vt": vt, "src": src })


## a map's surface colours (its own paint, else the default)
static func paint(m: Dictionary) -> Dictionary:
	var p: Dictionary = m.get("paint", {})
	var out := {}
	for k in PAINT:
		var c: Array = p.get(k, PAINT[k])
		out[k] = Color8(int(c[0]), int(c[1]), int(c[2]))
	return out


## the colour of the surface facing out along n at a point: a floor's top, else a wall's side
static func surface_color(m: Dictionary, n: Vector2) -> Color:
	var p := paint(m)
	return p.top if n.y < -0.5 else p.side
