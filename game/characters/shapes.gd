extends RefCounted
## The fighter's part shapes in rig units (pivot at 0,0, limbs hang along +y), first carried over from the prototype (index.html SRC),
## then reworked for the jointed rig (v2).
##   fill  = the closed silhouette
##   ink   = the brush outline: [points, closed]; left open where parts flow into each other
##   deco  = solid ink marks (filled)
##   thin  = fine ink lines
##   bristle = dry-brush shading strokes: each is drawn as a few hairlines that splinter at the tail (no solid blocks)
##   shade = how far the dry-brush shadow band reaches in from the edge away from the light
##   hull  = points used for the bounding box

const FIST := "M-4.2,-0.4 L-5.4,2.4 L-5.4,8.4 L-4.4,10.2 L-2.6,11 L-1.6,14.6 L-0.4,11.4 L0.6,11.4 L2.2,11.2 L3.6,14.8 L4.4,10.6 L4.8,10.2 L5.5,8 L5.4,2.4 L4.2,-0.4"

## Rig v2 (2026-12-08): the original bulky chibi body and legs, slim arms, and more joints: a wrist (the hand is its own part)
## and a three-piece spine (chest > abdomen > hips). The chest has its own ink edge; the abdomen flows into the hips with no seam.
const SRC := {
	"chest": {   # pivot at the top of the abdomen; shoulders at (1, -3), neck at (0, -7); the V edge at the bottom is the ribcage line
		"fill": "M-7,-9.5 L6,-9.5 L13,-3 L10.2,4 L1,1.5 L-9.6,4 L-12,-4.5 Z",
		"ink": "M-7,-9.5 L6,-9.5 L13,-3 L10.2,4 L1,1.5 L-9.6,4 L-12,-4.5 Z",
		"thin": "M13,-3 L4,0.5",
		"shade": 3.0,
	},
	"abdomen": {   # pivot at the waist (on the hips), reaching down to the crotch so the hips flow on with no seam
		"fill": "M-11,-12 L11.6,-11 L9.5,-5 L5.5,1 L5.1,8 L3,10.5 L-3,10.5 L-5.1,8 L-6.2,-0.5 L-10,-8 Z",
		"ink": "M-11,-12 L-10,-8 L-6.2,-0.5 L-5.1,8 M11.6,-11 L9.5,-5 L5.5,1 L5.1,8",
		"bristle": "M-10.8,-10 L-5.6,-5.4",
		"thin": "M4,-10.5 L5.5,-0.5",
		"shade": 3.0,
	},
	"hips": {   # the body's root; the legs hang from (+-1.5, -1). A small core hidden under the abdomen and the thighs: it only
	            # moves the legs (a hip tilt), so the abdomen and hips read as one piece
		"fill": "M-4.6,-6 L4.6,-6 L4.4,1 L2.6,3 L-2.6,3 L-4.4,1 Z",
		"shade": 1.5,
	},
	"head": {   # angular helm: visor blade at the front, notched jaw, swept spike rising off the top-back
		"fill": "M-2,0 L9,-1 L18,-7 L14.5,-11 L24.5,-17.5 L14,-27.5 L2,-33 L-9.5,-38.5 L-8,-29 L-13,-20 L-8.5,-8 Z",
		"ink": "M-2,0 L9,-1 L18,-7 L14.5,-11 L24.5,-17.5 L14,-27.5 L2,-33 L-9.5,-38.5 L-8,-29 L-13,-20 L-8.5,-8 Z",
		"thin": "M14.5,-11 L5,-14.5 M14,-27.5 L9,-17.5",
		"shade": 3.8,
	},
	"upper_arm": {   # a fighter's arm: a broad, rounded shoulder (deltoid) swelling out, tapering to the elbow
		"fill": "M-5,0 L-1.8,-5.2 L2.6,-5.2 L5.8,-1.2 L6.2,4.5 L4.6,10.5 L3.5,17 L-3.5,17 L-4.5,10.5 L-5.6,4 Z",
		"ink": "M-5,0 L-1.8,-5.2 L2.6,-5.2 L5.8,-1.2 L6.2,4.5 L4.6,10.5 L3.5,17 M-5,0 L-5.6,4 L-4.5,10.5 L-3.5,17",
		"bristle": "M-5.1,4.6 L-2.6,11.6",
		"thin": "M5.2,6.8 L1.6,7.6",
		"shade": 3.2,
	},
	"forearm": {   # a little leaner than the upper arm, no spikes: elbow cap to the wrist (the hand hangs from 0,14)
		"fill": "M-3.4,0 L-1.9,-3.4 L1.9,-3.4 L3.4,0 L3.9,5.5 L2.9,15.5 L-2.9,15.5 L-3.8,6 Z",
		"ink": "M-3.4,0 L-1.9,-3.4 L1.9,-3.4 L3.4,0 M-3.4,0 L-3.8,6 L-2.9,15.5 M3.4,0 L3.9,5.5 L2.9,15.5",
		"bristle": "M3.4,1.6 L1.6,8.8",
		"shade": 3.0,
	},
	"hand": {   # the fist, pivot at the wrist; its centre is HAND_C = (0, 5.75). A compact, squared-off fist, dry-brush shading strokes, and
	            # two sharp solid-ink knuckle spikes on the striking face (Knuckles-inspired)
		"fill": "M-2.4,-2.3 L2.4,-2.3 L4.2,-0.4 L5.4,2.4 L5.5,8 L4.8,10.2 L4.4,10.6 L3.6,14.8 L2.2,11.2 L0.6,11.4 L-0.4,11.4 L-1.6,14.6 L-2.6,11 L-4.4,10.2 L-5.4,8.4 L-5.4,2.4 L-4.2,-0.4 Z",
		"ink": FIST,
		"deco": "M4.7,10.3 L3.6,14.8 L1.9,11.1 Z M0,11.4 L-1.6,14.6 L-2.9,10.9 Z",
		"bristle": "M-4.4,2.4 L-3.2,8.4",
		"shade": 1.3,
	},
	"upper_leg": {
		"fill": "M-5.5,0 L0,-5.5 L5.5,0 L6.2,8 L4.3,17 L-4.3,17 L-6.4,8 Z",
		"ink": "M-5.5,0 L-6.4,8 L-4.3,17 M5.5,0 L6.2,8 L4.3,17",
		"bristle": "M-6,4.6 L-3.4,12.4",
		"shade": 3.4,
	},
	"lower_leg": {   # shin: knee cap on top, open at the ankle so it pours into the foot
		"fill": "M-4.4,0 L-2.4,-4 L2.4,-4 L4.4,0 L4.3,8 L3.4,13.5 L-3.4,13.5 L-4.8,8 Z",
		"ink": "M3.9,10.5 L4.3,8 L4.4,0 L2.4,-4 L-2.4,-4 L-4.4,0 L-4.8,8 L-4.2,10.5",
		"bristle": "M3.9,2.6 L2,9.6",
		"shade": 3.2,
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
			"bristle": parse(s.get("bristle", "")).map(func(sp): return sp[0]),
			"shade": float(s.get("shade", 2.5)),
			"thin_w": float(s.get("thin_w", 1.5)),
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
