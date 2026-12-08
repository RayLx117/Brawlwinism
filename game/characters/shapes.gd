extends RefCounted
## The fighter's part shapes in rig units (pivot at 0,0, limbs hang along +y), first carried over from the prototype (index.html SRC),
## then slimmed down for the jointed rig.
##   fill  = the closed silhouette
##   ink   = the brush outline: [points, closed]; left open where parts flow into each other
##   deco  = solid ink marks (filled)
##   thin  = fine ink lines
##   shade = how far the dry-brush shadow band reaches in from the edge away from the light
##   hull  = points used for the bounding box

const FIST := "M-3.6,14.8 L-5.2,17.2 L-5.2,22 L-3.2,24.4 L3.6,24.4 L5.6,22 L5.44,16.8 L3.6,14.8 Z"

## Slimmer rig (2026-12-08, Ray's rule 16): limbs about 3/4 as thick, longer legs, a smaller helm and fists, and a pelvis joint.
const SRC := {
	"torso": {   # waist at (0, 0); a narrow V up to the shoulders
		"fill": "M-4,1 L-5,-8 L-8.5,-18 L-10,-27 L-6,-33 L5,-33 L11,-27.5 L8,-16 L4.5,-7 L4,1 Z",
		"ink": "M-4,1 L-5,-8 L-8.5,-18 L-10,-27 L-6,-33 L5,-33 L11,-27.5 L8,-16 L4.5,-7 L4,1",
		"deco": "M-8.8,-18.5 L-5,-16.5 L-8,-14.5 Z",
		"thin": "M11,-27.5 L3.5,-23 L4.5,-10",
		"shade": 2.8,
	},
	"pelvis": {   # hangs from the waist; the hips sit at (+-1.5, 3)
		"fill": "M-5,-2 L5,-2 L6.3,2.5 L3.2,7 L-3.2,7 L-6.3,2.5 Z",
		"ink": "M-5,-2 L-6.3,2.5 L-3.2,7 M5,-2 L6.3,2.5 L3.2,7",
		"shade": 2.0,
	},
	"head": {   # angular helm: visor blade at the front, notched jaw, swept spike rising off the top-back
		"fill": "M-1.68,0 L7.56,-0.84 L15.12,-5.88 L12.18,-9.24 L20.58,-14.7 L11.76,-23.1 L1.68,-27.72 L-7.98,-32.34 L-6.72,-24.36 L-10.92,-16.8 L-7.14,-6.72 Z",
		"ink": "M-1.68,0 L7.56,-0.84 L15.12,-5.88 L12.18,-9.24 L20.58,-14.7 L11.76,-23.1 L1.68,-27.72 L-7.98,-32.34 L-6.72,-24.36 L-10.92,-16.8 L-7.14,-6.72 Z",
		"thin": "M12.18,-9.24 L4.2,-12.18 M11.76,-23.1 L7.56,-14.7",
		"shade": 3.4,
	},
	"upper_arm": {   # shoulder cap on top
		"fill": "M-3,0 L0,-3.4 L3,0 L3.5,8 L2.7,18 L-2.7,18 L-3.5,8 Z",
		"ink": "M-3,0 L0,-3.4 L3,0 M-3,0 L-3.5,8 L-2.7,18 M3,0 L3.5,8 L2.7,18",
		"shade": 2.0,
	},
	"forearm": {   # elbow cap, a small guard fin, and the fist (its centre is FIST_C = 0,20)
		"fill": "M-2.8,0 L-1.6,-3 L1.6,-3 L2.8,0 L3.4,3 L7,2.5 L4.4,8 L4.6,13 L5.44,16.8 L5.6,22 L3.6,24.4 L-3.2,24.4 L-5.2,22 L-5.2,17.2 L-4.6,13 L-3.6,6 Z",
		"ink": "M-4.6,13 L-3.6,6 L-2.8,0 L-1.6,-3 L1.6,-3 L2.8,0 L3.4,3 L7,2.5 L4.4,8 L4.6,13 M-3.6,14.8 L-5.2,17.2 L-5.2,22 L-3.2,24.4 L3.6,24.4 L5.6,22 L5.44,16.8 L3.6,14.8 Z",
		"deco": "M-5.2,17.2 L-1.2,19.2 L-0.4,16.8 L-2,18.4 Z",
		"thin": "M-5.04,19.6 L-0.8,20.4 L0.4,17.6 M-2,24.24 L-2,22 M0.8,24.24 L0.8,22 M3.44,24.24 L3.44,22",
		"shade": 2.0,
	},
	"upper_leg": {   # hip cap on top
		"fill": "M-4.3,0 L0,-4.5 L4.3,0 L4.6,9 L3.4,21 L-3.4,21 L-4.8,9 Z",
		"ink": "M-4.3,0 L-4.8,9 L-3.4,21 M4.3,0 L4.6,9 L3.4,21",
		"deco": "M-4.6,7.5 L-1.8,11 L-4.3,12.5 Z",
		"shade": 2.2,
	},
	"lower_leg": {   # shin: knee cap on top, open at the ankle so it pours into the foot
		"fill": "M-3.4,0 L-1.8,-3.4 L1.8,-3.4 L3.4,0 L3.2,10 L2.5,18 L-2.5,18 L-3.6,10 Z",
		"ink": "M2.9,15 L3.2,10 L3.4,0 L1.8,-3.4 L-1.8,-3.4 L-3.4,0 L-3.6,10 L-3.1,15",
		"deco": "M3.1,5 L0.4,9 L3,10 Z",
		"shade": 2.0,
	},
	"foot": {   # pivot at the ankle so the sole can stay flat while the knee bends
		"fill": "M-3.65,-2.12 L3.31,-2.12 L4.5,0.85 L13.6,6.8 L-3.82,6.8 L-5.27,3.82 L-4.17,0.42 Z",
		"ink": "M-3.82,-1.27 L-4.17,0.42 L-5.27,3.82 L-3.82,6.8 L13.6,6.8 L4.5,0.85 L3.82,-0.85",
		"shade": 2.0,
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
