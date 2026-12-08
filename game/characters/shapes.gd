extends RefCounted
## The fighter's part shapes in rig units (pivot at 0,0, limbs hang along +y), carried over from the prototype (index.html SRC).
##   fill  = the closed silhouette
##   ink   = the brush outline: [points, closed]; left open where parts flow into each other
##   deco  = solid ink marks (filled)
##   thin  = fine ink lines
##   shade = how far the dry-brush shadow band reaches in from the edge away from the light
##   hull  = points used for the bounding box

const FIST := "M-4.5,12.5 L-6.5,15.5 L-6.5,21.5 L-4,24.5 L4.5,24.5 L7,21.5 L6.8,15 L4.5,12.5 Z"

const SRC := {
	"torso": {
		"fill": "M-5,1 L-6,-7 L-10,-15 L-12,-22.5 L-7,-27.5 L6,-27.5 L13,-21 L9.5,-12 L5.5,-6 L5,1 Z",
		"ink": "M-5,1 L-6,-7 L-10,-15 L-12,-22.5 L-7,-27.5 L6,-27.5 L13,-21 L9.5,-12 L5.5,-6 L5,1",
		"deco": "M-10.4,-15.5 L-6,-13.5 L-9.4,-11.5 Z",
		"thin": "M13,-21 L4,-17.5 L5.5,-7.5",
		"shade": 3.2,
	},
	"head": {   # angular helm: visor blade at the front, notched jaw, swept spike rising off the top-back
		"fill": "M-2,0 L9,-1 L18,-7 L14.5,-11 L24.5,-17.5 L14,-27.5 L2,-33 L-9.5,-38.5 L-8,-29 L-13,-20 L-8.5,-8 Z",
		"ink": "M-2,0 L9,-1 L18,-7 L14.5,-11 L24.5,-17.5 L14,-27.5 L2,-33 L-9.5,-38.5 L-8,-29 L-13,-20 L-8.5,-8 Z",
		"thin": "M14.5,-11 L5,-14.5 M14,-27.5 L9,-17.5",
		"shade": 3.8,
	},
	"upper_arm": {
		"fill": "M-3.8,0 L0,-4.6 L3.8,0 L4.6,8 L3.5,17 L-3.5,17 L-4.6,8 Z",
		"ink": "M-3.8,0 L-4.6,8 L-3.5,17 M3.8,0 L4.6,8 L3.5,17",
	},
	"forearm": {   # forearm and the big fist (the fist's centre is FIST_C = 0,19)
		"fill": "M-3.6,0 L-2,-3.6 L2,-3.6 L3.6,0 L4.6,3 L10.5,0.5 L6.4,6.5 L12,7 L6.8,12.5 L6.8,15 L7,21.5 L4.5,24.5 L-4,24.5 L-6.5,21.5 L-6.5,15.5 L-5.5,13 L-4.6,6 Z",
		"ink": "M-5.5,13 L-4.6,6 L-3.6,0 L-2,-3.6 L2,-3.6 L3.6,0 L4.6,3 L10.5,0.5 L6.4,6.5 L12,7 L6.8,12.5 " + FIST,
		"deco": "M-6.5,15.5 L-1.5,18 L-0.5,15 L-2.5,17 Z",
		"thin": "M-6.3,18.5 L-1,19.5 L0.5,16 M-2.5,24.3 L-2.5,21.5 M1,24.3 L1,21.5 M4.3,24.3 L4.3,21.5",
	},
	"upper_leg": {
		"fill": "M-5.5,0 L0,-5.5 L5.5,0 L6.2,8 L4.3,17 L-4.3,17 L-6.4,8 Z",
		"ink": "M-5.5,0 L-6.4,8 L-4.3,17 M5.5,0 L6.2,8 L4.3,17",
		"deco": "M-6.2,6 L-2.4,9.5 L-5.8,11 Z",
	},
	"lower_leg": {   # shin: knee cap on top, open at the ankle so it pours into the foot
		"fill": "M-4.4,0 L-2.4,-4 L2.4,-4 L4.4,0 L4.3,8 L3.4,13.5 L-3.4,13.5 L-4.8,8 Z",
		"ink": "M3.9,10.5 L4.3,8 L4.4,0 L2.4,-4 L-2.4,-4 L-4.4,0 L-4.8,8 L-4.2,10.5",
		"deco": "M4.1,4 L0.6,7.5 L4,8.5 Z",
	},
	"foot": {   # pivot at the ankle so the sole can stay flat while the knee bends
		"fill": "M-4.3,-2.5 L3.9,-2.5 L5.3,1 L16,8 L-4.5,8 L-6.2,4.5 L-4.9,0.5 Z",
		"ink": "M-4.5,-1.5 L-4.9,0.5 L-6.2,4.5 L-4.5,8 L16,8 L5.3,1 L4.5,-1",
		"shade": 2.2,
	},
}


static func build() -> Dictionary:
	var out := {}
	for k in SRC:
		var s: Dictionary = SRC[k]
		var fill: Array = parse(s.fill)
		var part := {
			"fill": fill[0][0] as PackedVector2Array,
			"ink": parse(s.get("ink", "")),
			"deco": parse(s.get("deco", "")).map(func(sp): return sp[0]),
			"thin": parse(s.get("thin", "")).map(func(sp): return sp[0]),
			"shade": float(s.get("shade", 2.5)),
		}
		part.hull = part.fill
		out[k] = part
	return out


## "M x,y L x,y ... [Z] M ..." -> [[PackedVector2Array, closed], ...] (the command letters may touch the numbers: "M-5,1")
static func parse(d: String) -> Array:
	var subs := []
	var pts := PackedVector2Array()
	var closed := false
	var nums := []
	var re := RegEx.new()
	re.compile("[MLZ]|-?[0-9]*\\.?[0-9]+")
	for m in re.search_all(d):
		var tok := m.get_string()
		if tok == "M":
			if pts.size() > 0:
				subs.append([pts, closed])
			pts = PackedVector2Array()
			closed = false
		elif tok == "Z":
			closed = true
		elif tok == "L":
			pass
		else:
			nums.append(float(tok))
			if nums.size() == 2:
				pts.append(Vector2(nums[0], nums[1]))
				nums.clear()
	if pts.size() > 0:
		subs.append([pts, closed])
	return subs
