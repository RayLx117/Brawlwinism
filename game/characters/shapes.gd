extends RefCounted
## The fighter's part shapes in rig units (pivot at 0,0, limbs hang along +y), first carried over from the prototype (index.html SRC),
## then reworked for the jointed rig (v2).
##   fill  = the closed silhouette
##   ink   = the brush outline: [points, closed]; left open where parts flow into each other
##   deco  = solid ink marks (filled)
##   thin  = fine ink lines
##   shade = how far the dry-brush shadow band reaches in from the edge away from the light
##   hull  = points used for the bounding box

const FIST := "M-4.14,-0.23 L-5.98,2.53 L-5.98,8.05 L-3.68,10.81 L-2.3,10.81 L-1.26,13.57 L-0.34,10.81 L1.38,10.81 L2.42,13.57 L3.33,10.81 L4.14,10.81 L6.44,8.05 L6.26,2.07 L4.14,-0.23 Z"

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
		"deco": "M-10.4,-8.5 L-6,-6.5 L-9.4,-4.5 Z",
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
	"upper_arm": {   # a solid shoulder and bicep, tapering to the elbow; shoulder cap on top
		"fill": "M-4,0 L0,-4.4 L4,0 L4.6,6.5 L3.5,17 L-3.5,17 L-4.4,7 Z",
		"ink": "M-4,0 L0,-4.4 L4,0 M-4,0 L-4.4,7 L-3.5,17 M4,0 L4.6,6.5 L3.5,17",
		"deco": "M-4.3,7.5 L-1.4,10.5 L-3.9,12.5 Z",
		"shade": 3.2,
	},
	"forearm": {   # a little leaner than the upper arm, no spikes: elbow cap to the wrist (the hand hangs from 0,14)
		"fill": "M-3.4,0 L-1.9,-3.4 L1.9,-3.4 L3.4,0 L3.9,5.5 L2.9,15.5 L-2.9,15.5 L-3.8,6 Z",
		"ink": "M-3.4,0 L-1.9,-3.4 L1.9,-3.4 L3.4,0 M-3.4,0 L-3.8,6 L-2.9,15.5 M3.4,0 L3.9,5.5 L2.9,15.5",
		"deco": "M3.7,3 L1.1,6.5 L3.5,7.5 Z",
		"shade": 3.0,
	},
	"hand": {   # the fist, pivot at the wrist; its centre is HAND_C = (0, 5.75). Two little knuckle spikes on the striking face,
	            # the fingers' curl line across the fist, the gaps between the fingers, and the thumb
		"fill": "M-2.76,-2.3 L2.76,-2.3 L4.14,-0.23 L6.26,2.07 L6.44,8.05 L4.14,10.81 L3.33,10.81 L2.42,13.57 L1.38,10.81 L-0.34,10.81 L-1.26,13.57 L-2.3,10.81 L-3.68,10.81 L-5.98,8.05 L-5.98,2.53 L-4.14,-0.23 Z",
		"ink": FIST,
		"deco": "M-5.98,2.53 L-1.38,4.83 L-0.46,2.07 L-2.3,3.91 Z",
		"thin": "M-5.8,5.75 L-0.92,6.67 L0.46,3.45 M-5.52,7.59 L6.09,7.36 M-2.99,10.7 L-2.99,7.59 M0.52,10.7 L0.52,7.47 M3.79,10.7 L3.79,7.47",
		"thin_w": 1.4,
		"shade": 1.3,
	},
	"upper_leg": {
		"fill": "M-5.5,0 L0,-5.5 L5.5,0 L6.2,8 L4.3,17 L-4.3,17 L-6.4,8 Z",
		"ink": "M-5.5,0 L-6.4,8 L-4.3,17 M5.5,0 L6.2,8 L4.3,17",
		"deco": "M-6.2,6 L-2.4,9.5 L-5.8,11 Z",
		"shade": 3.4,
	},
	"lower_leg": {   # shin: knee cap on top, open at the ankle so it pours into the foot
		"fill": "M-4.4,0 L-2.4,-4 L2.4,-4 L4.4,0 L4.3,8 L3.4,13.5 L-3.4,13.5 L-4.8,8 Z",
		"ink": "M3.9,10.5 L4.3,8 L4.4,0 L2.4,-4 L-2.4,-4 L-4.4,0 L-4.8,8 L-4.2,10.5",
		"deco": "M4.1,4 L0.6,7.5 L4,8.5 Z",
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
