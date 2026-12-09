extends RefCounted
## The Divine General's body parts, in his own units (front = +x, each part's pivot at 0,0), from the prototype's SVG paths:
## fill (the stained shape), ink (its outline, left open where parts grow out of each other), deco (solid ink bands), thin (fine
## pale lines), strokes (dry-brush muscle, cloth and bandage marks, built once as brush polygons) and shade (how far the dark
## edge reaches). View-only: the sim never reads these.

const Ink = preload("res://art/ink.gd")

const SRC := {
	# seen three-quarters from the front, like Ray's sketch: a broad, heavily muscled V of a torso
	"torso": { "fill": "M-20,0 C-22,-8 -26,-22 -31,-34 C-36,-44 -41,-52 -37,-60 C-32,-66 -22,-68 -14,-69 L16,-69 C24,-68 35,-66 39,-60 C43,-52 38,-44 33,-34 C28,-22 25,-8 21,0 Z",
		"ink": "M-20,0 C-22,-8 -26,-22 -31,-34 C-36,-44 -41,-52 -37,-60 C-32,-66 -22,-68 -14,-69 L16,-69 M33,-34 C28,-22 25,-8 21,0",     # open where the far (blade) arm joins
		"coreSkip": [22, -72, 48, -28],     # and no dark edge stroke there either
		"strokes": [[[[2, -50], [12, -42], [24, -43], [33, -52]], 2.6], [[[0, -50], [-10, -43], [-20, -44], [-28, -53]], 2.3], [[[1, -57], [1, -47]], 1.4],
		[[[-13, -62], [-4, -58.5]], 1.5], [[[6, -58.5], [18, -62]], 1.5], [[[-12, -68.5], [-7, -63]], 1.6], [[[16, -68.5], [11, -63]], 1.6],
		[[[1, -40], [1.6, -24], [1, -6]], 1.9], [[[-10, -33], [-4, -31], [0, -33.5]], 1.7], [[[2, -33.5], [7, -31], [13, -33]], 1.7],
		[[[-9, -24], [-4, -22.5], [0, -24.5]], 1.6], [[[2, -24.5], [7, -22.5], [12, -24]], 1.6], [[[-8, -15], [-4, -14], [0, -15.5]], 1.4], [[[2, -15.5], [6, -14], [11, -15]], 1.4],
		[[[25, -41], [21, -34]], 1.5], [[[27, -36], [22, -29]], 1.4], [[[27, -30], [20, -15], [17, -4]], 2.0],
		[[[-19, -41], [-16, -33]], 1.4], [[[-21, -29], [-15, -14], [-13, -4]], 1.8]], "brush": "torso", "shade": 9 },
	# blank and faceless, with a pointed chin; a faint brow and cheek plane like the sketch
	"head": { "fill": "M-9,0 C-3,4 6,6 15,4 L19,-7 C22,-15 22,-26 18,-34 C14,-41 6,-44 -2,-43 C-10,-42 -16,-36 -18,-28 C-19,-19 -17,-7 -10,2 Z",
		"ink": "M21.4,-17 C21.4,-14 21,-11 19,-7 L15,4 C6,6 -3,4 -9,0 C-14,-4 -17.5,-10 -18.6,-16.5 M-18.2,-29.5 C-16.5,-36 -10,-42 -2,-43 C6,-44 14,-41 18,-34 C19.5,-32 20.6,-30.5 21,-29.5",     # open where the blades grow out
		"strokes": [[[[-3, -27], [5, -24], [15, -27]], 1.6], [[[8, -21], [11, -12], [12, -3]], 1.3], [[[-12, -30], [-13, -18], [-9, -6]], 1.2]], "brush": "head", "shade": 7 },
	# four thin wing-like blades fanning out sideways from the eye line, two each side (Ray's sketch): the top one angled up
	# and out, the lower one running out almost flat. One shape, pointing out along +x, with a small barb near the tip.
	# The root sinks into the head and its ink line (`ink`) is left open there, so the blade grows out of the face
	"headWing": { "root": 0.5, "fill": "M-5,-3.4 C2,-3.2 9,-3.2 16,-4 C22,-4.8 26,-6 29,-7.4 L34,-11 L32.5,-7.4 C37,-8.4 41,-9.6 46,-11.5 C40,-7 34,-4.6 27,-3 C18,-1 6,1.4 -5,2.8 Z",
		"ink": "M0,-3.2 C9,-3.2 12,-3.5 16,-4 C22,-4.8 26,-6 29,-7.4 L34,-11 L32.5,-7.4 C37,-8.4 41,-9.6 46,-11.5 C40,-7 34,-4.6 27,-3 C18,-1 9,0.8 0,2.2",
		"strokes": [[[[8, -1], [22, -3], [36, -7.4]], 0.9]], "brush": "head", "shade": 3 },
	"upperArm": { "fill": "M-14,-4 C-12,-12 -4,-15 4,-14 C12,-12 17,-4 16,4 C16,14 13,24 10,32 L-9,32 C-12,24 -15,14 -15,4 Z",
		"ink": "M8,-13 C13,-10.5 17,-4 16,4 C16,14 13,24 10,32 L-9,32 C-11,26 -13,20 -14,14",     # the far arm: no line over the cap or the armpit, it grows out of the torso
		"strokes": [[[[-13, 6], [-4, 12], [6, 12.5], [14, 7]], 2.1], [[[-7, 16], [-9, 24], [-7, 30]], 1.6], [[[10, 14], [9.5, 24]], 1.4]], "brush": "limb", "shade": 6 },
	"upperArmN": { "fill": "M-14,-4 C-12,-12 -4,-15 4,-14 C12,-12 17,-4 16,4 C16,14 13,24 10,32 L-9,32 C-12,24 -15,14 -15,4 Z",
		"ink": "M-6,-14.4 C-10,-13 -13,-9 -14,-4 C-15,0 -15,2 -15,4 C-15,14 -12,24 -9,32 L10,32 C12,26 13.5,20 14.5,14",     # the near arm: open over the cap and the armpit on the torso side
		"strokes": [[[[-13, 6], [-4, 12], [6, 12.5], [14, 7]], 2.1], [[[-7, 16], [-9, 24], [-7, 30]], 1.6], [[[10, 14], [9.5, 24]], 1.4]], "brush": "limb", "shade": 6 },
	# the blade arm: bandaged from elbow to wrist, then a wrist band and the fist
	"lowerArmF": { "fill": "M-10,-2 L10,-2 C13,6 13,18 11,26 C14,30 14,40 12,45 C10,49 4,50 -2,49 C-8,49 -12,45 -12,39 C-13,34 -12,30 -11,26 C-13,18 -13,6 -10,-2 Z",
		"deco": "M-11.8,25 L11.8,25 L12.2,29 L-12.2,29 Z",
		"strokes": [[[[-11, 2], [11, 6]], 1.5], [[[-11, 7], [12, 10]], 1.3], [[[-11, 11], [12, 15.5]], 1.5], [[[-11, 16], [12, 19]], 1.2], [[[-11, 20], [11, 24]], 1.4], [[[11, 4], [-4, 14]], 1.1],
		[[[-12, 38], [-2, 39], [12, 37]], 1.6], [[[-4, 48], [-4, 42]], 1.3], [[[2, 48.5], [2, 42]], 1.3], [[[7, 47], [7, 41]], 1.2]], "brush": "limb", "shade": 6 },
	"lowerArmB": { "fill": "M-10,-2 L10,-2 C13,6 13,18 11,26 C14,30 14,40 12,45 C10,49 4,50 -2,49 C-8,49 -12,45 -12,39 C-13,34 -12,30 -11,26 C-13,18 -13,6 -10,-2 Z",
		"deco": "M-11.8,24 L11.8,24 L12.2,28.5 L-12.2,28.5 Z",
		"strokes": [[[[-6, 2], [-8, 12], [-7, 20]], 1.5], [[[-12, 38], [-2, 39], [12, 37]], 1.6], [[[-4, 48], [-4, 42]], 1.3], [[[2, 48.5], [2, 42]], 1.3]], "brush": "limb", "shade": 6 },
	# a long thin sword held point-down, with a small guard under the fist
	"blade": { "fill": "M5,46 L10,46 L10.4,74 L9.4,100 L7.6,120 L6,100 L5.4,74 Z", "guard": "M1,45 L14,45 L14,48.5 L1,48.5 Z", "thin": "M8.6,52 L8.9,78 L8,104" },
	"shin": { "fill": "M-10,-2 L10,-2 C12,6 11,20 8,30 L-7,30 C-11,22 -14,10 -10,-2 Z", "deco": "M-7.6,22 L8.6,22 L8.3,26 L-7.4,26 Z",
		"strokes": [[[[-8, 2], [-10, 12], [-7, 20]], 1.6]], "brush": "limb", "shade": 5 },
	# bare feet with toes
	"foot": { "fill": "M-9,-2 L7,-2 L11,3 L22,4 L25,8 L-10,8 L-11,3 Z",
		"strokes": [[[[13, 4.6], [12.6, 8]], 1.1], [[[16.4, 4.8], [16, 8]], 1.1], [[[19.6, 5], [19.4, 8]], 1.1], [[[22.6, 5.6], [22.8, 8]], 1]], "brush": "foot", "shade": 3 },
	# the long pale wrap skirt in two halves, each swinging with its leg, hanging in deep folds
	"skirtL": { "fill": "M-18,-6 L14,-6 L13,46 L3,49 L-7,46 L-17,49 L-25,46 L-22,20 Z",
		"strokes": [[[[-6, 0], [-8, 22], [-10, 45]], 2.4], [[[5, 2], [5.5, 24], [4, 46]], 1.7], [[[-15, 6], [-19, 26], [-21, 45]], 1.9], [[[-1, 20], [-2, 34], [-3, 47]], 1.2]], "brush": "torso", "shade": 8 },
	"skirtR": { "fill": "M-14,-6 L18,-6 L22,20 L25,46 L17,49 L7,46 L-3,49 L-13,46 Z",
		"strokes": [[[[-3, 2], [-3, 24], [-4, 46]], 1.8], [[[8, 2], [10, 24], [12, 46]], 2.4], [[[16, 6], [20, 26], [22, 45]], 1.8], [[[3, 18], [4, 32], [5, 47]], 1.2]], "brush": "torso", "shade": 8 },
	# the wide sash with a dark top band, a big knot at the front and a long tail hanging from it
	"sash": { "fill": "M-29,-12 C-10,-14 10,-14 29,-12 L30,4 C10,2 -10,2 -30,4 Z", "deco": "M-29,-12 C-10,-14 10,-14 29,-12 L29.3,-8 C10,-10 -10,-10 -29.3,-8 Z",
		"strokes": [[[[-26, -2], [-6, -3.5], [26, -1]], 1.3], [[[-22, 2], [0, 0.5], [22, 2.5]], 1.1]], "brush": "torso", "shade": 3 },
	"knot": { "fill": "M-5,-11 C1,-15 12,-14 15,-8 C17,-2 13,4 5,4.5 C-2,5 -7,0 -6.5,-5 Z",
		"strokes": [[[[-2, -8], [5, -6], [12, -9]], 1.4], [[[0, 1], [6, -2], [13, -1]], 1.3]], "brush": "limb", "shade": 3 },
	"sashTail": { "fill": "M-6,-2 L7,-2 L9,20 L10,40 L6.5,45 L3,40.5 L0,46 L-3,40.5 L-5,20 Z",
		"strokes": [[[[1, 2], [1.5, 22], [2, 40]], 1.5], [[[-3, 6], [-3.5, 24]], 1.1]], "brush": "limb", "shade": 3 },
}


static var _built := {}


## every part, parsed once: { fill, ink: [[pts, closed]...], deco: [polys], thin: [lines], strokes: [brush polys], shade, root }
static func parts() -> Dictionary:
	if not _built.is_empty():
		return _built
	for k in SRC:
		var s: Dictionary = SRC[k]
		var fill: Array = parse(s.fill)
		var strokes := []
		var i := 0
		for st in s.get("strokes", []):
			var pts := PackedVector2Array()
			for p in st[0]:
				pts.append(Vector2(p[0], p[1]))
			strokes.append(Ink.brush_path(pts, float(st[1]), 0.22, 0.45, 0.25, 900 + i))
			i += 1
		_built[k] = {
			"fill": fill[0][0] as PackedVector2Array,
			"ink": parse(s.get("ink", s.fill)),
			"deco": parse(s.get("deco", "")).map(func(sp): return sp[0]),
			"thin": parse(s.get("thin", "")).map(func(sp): return sp[0]),
			"guard": parse(s.get("guard", "")).map(func(sp): return sp[0]),
			"strokes": strokes,
			"shade": float(s.get("shade", 4)),
		}
	_built.necklace = _necklace()
	return _built


## the tasseled necklace on his chest: a cord with five rings, each with a small tassel (torso units), as polygons
static func _necklace() -> Array:
	var out := []
	var bz := func(t: float) -> Vector2:
		var u := 1.0 - t
		return Vector2(u * u * u * -26 + 3 * u * u * t * -12 + 3 * u * t * t * 14 + t * t * t * 30,
			u * u * u * -60 + 3 * u * u * t * -50 + 3 * u * t * t * -50 + t * t * t * -60)
	var cord := PackedVector2Array()
	for i in 17:
		cord.append(bz.call(i / 16.0))
	out.append(Ink.brush_path(cord, 2.4, 0.08, 0.08, 0.0, 950))
	var ts := [0.2, 0.36, 0.52, 0.68, 0.84]
	for i in ts.size():
		var p: Vector2 = bz.call(ts[i]) + Vector2(0, 2.6)
		var big := 1.25 if i == 2 else 1.0
		var ring := PackedVector2Array()
		for j in 13:
			ring.append(p + Vector2.from_angle(TAU * j / 12.0) * 2.4 * big)
		out.append(ring)
		out.append(PackedVector2Array([p + Vector2(-1.8, 2.2) * big, p + Vector2(1.8, 2.2) * big, p + Vector2(2.6, 9) * big, p + Vector2(-2.6, 9) * big]))
	return out


## SVG-style "M x,y L x,y C x,y x,y x,y ... [Z]" -> [[PackedVector2Array, closed], ...]; each curve sampled in 8 steps
static func parse(d: String) -> Array:
	var subs := []
	var pts := PackedVector2Array()
	var closed := false
	var nums := []
	var cmd := "M"
	var re := RegEx.new()
	re.compile("[MLCZ]|-?[0-9]*\\.?[0-9]+")
	for m in re.search_all(d):
		var tok := m.get_string()
		if tok == "M" or tok == "L" or tok == "C" or tok == "Z":
			if tok == "M" and pts.size() > 0:
				subs.append([pts, closed])
				pts = PackedVector2Array()
				closed = false
			if tok == "Z":
				closed = true
			cmd = tok
			nums.clear()
			continue
		nums.append(float(tok))
		if cmd == "C" and nums.size() == 6:
			var p0: Vector2 = pts[pts.size() - 1]
			var c1 := Vector2(nums[0], nums[1])
			var c2 := Vector2(nums[2], nums[3])
			var p3 := Vector2(nums[4], nums[5])
			for j in range(1, 9):
				var t := j / 8.0
				var u := 1.0 - t
				pts.append(u * u * u * p0 + 3.0 * u * u * t * c1 + 3.0 * u * t * t * c2 + t * t * t * p3)
			nums.clear()
		elif cmd != "C" and nums.size() == 2:
			pts.append(Vector2(nums[0], nums[1]))
			nums.clear()
	if pts.size() > 0:
		subs.append([pts, closed])
	return subs
