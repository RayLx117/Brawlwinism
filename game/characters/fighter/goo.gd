extends RefCounted
## The liquid-ink border round a fighter (cosmetic: view only, it never touches the sim), ported from the prototype's aura.
## Every part's silhouette is resampled into a ring of points once; each frame the rings are pushed out along their normals and
## drawn in ink under the parts, as two layers that together read as one rippling border:
##   core   - a crisp outline hugging the body, a touch heavier on the shadow side (down and right)
##   liquid - the same outline as wet ink: it ripples, lags behind fast limbs, sloshes away from the direction of travel and
##            rises into a swept crest off the top-back of the head
## One instance per fighter holds that fighter's lagging ink.

const Rig = preload("res://characters/rig.gd")
const Ink = preload("res://art/ink.gd")

const S := Rig.S
const CORE := 1.0       # rig units: the core's centre line, out from the silhouette
const CORE_W := 1.0     # the core's half-width
const LIQ := 0.2        # the liquid's centre line
const LIQ_W := 1.05     # the liquid's half-width
const LOW := 0.45       # both layers sit this far down and right of the body
const LAG := 17.0       # 1/s: how fast the liquid catches up with the limbs
const LAG_CAP := 5.0    # rig units the liquid may trail by, at most
const SLOSH_CAP := 6.0  # rig units the ink's weight may drift

# the parts in the border: [bone, part]
const INST := [["hips", "hips"], ["abdomen", "abdomen"], ["chest", "chest"], ["head", "head"], ["fa_up", "upper_arm"],
	["fa_lo", "forearm"], ["fa_hd", "hand"], ["ba_up", "upper_arm"], ["ba_lo", "forearm"], ["ba_hd", "hand"], ["fl_up", "upper_leg"], ["fl_lo", "lower_leg"], ["fl_ft", "foot"], ["bl_up", "upper_leg"],
	["bl_lo", "lower_leg"], ["bl_ft", "foot"]]

static var _rings := {}   # part -> ring source (built on first use)

var liq := []             # per INST entry: the liquid ring, relative to the fighter's position
var slosh := Vector2.ZERO
var slosh_v := Vector2.ZERO
var facing := 1
var ready := false
var t := 0.0


## a part's silhouette resampled every 1.8 rig units at most, with softened normals (so the liquid swells like a fluid rather
## than a scaled polygon), arc length, two ripple wave numbers that fit the ring a whole number of times, and (the head) how
## much each point belongs to the crest
static func _ring_src(poly_in: PackedVector2Array, crest: bool) -> Dictionary:
	var poly := poly_in.duplicate()
	var area := 0.0
	for i in poly.size():
		var p := poly[i]
		var q := poly[(i + 1) % poly.size()]
		area += p.x * q.y - q.x * p.y
	if area < 0.0:
		poly.reverse()
	var n0 := poly.size()
	var en := []   # per edge: [outward normal, length]
	for i in n0:
		var d := poly[(i + 1) % n0] - poly[i]
		en.append([Vector2(d.y, -d.x) / d.length(), d.length()])
	var pts := PackedVector2Array()
	var nrm := PackedVector2Array()
	var arc := PackedFloat32Array()
	var s := 0.0
	for i in n0:
		var p := poly[i]
		var q := poly[(i + 1) % n0]
		var e: Vector2 = en[i][0]
		var ep: Vector2 = en[(i - 1 + n0) % n0][0]
		pts.append(p)
		nrm.append((e + ep).normalized() if (e + ep).length() > 0.0001 else e)
		arc.append(s)
		var k := maxi(1, ceili(en[i][1] / 1.8))
		for j in range(1, k):
			pts.append(p.lerp(q, float(j) / k))
			nrm.append(e)
			arc.append(s + en[i][1] * j / k)
		s += en[i][1]
	var n := pts.size()
	var soft := PackedVector2Array()
	for i in n:
		var acc := Vector2.ZERO
		for j in n:
			var d := absf(arc[j] - arc[i])
			d = minf(d, s - d)
			if d < 3.6:
				acc += nrm[j] * (1.0 - d / 3.6)
		soft.append(acc.normalized() if acc.length() > 0.0001 else nrm[i])
	var cw := PackedFloat32Array()
	cw.resize(n)
	if crest:   # 1 at the top-back of the skull, falling to 0 toward the brow and the chin
		for i in n:
			var u := pts[i] - Vector2(5, -17)
			cw[i] = maxf(0.0, u.normalized().dot(Vector2(-0.62, -0.78))) if u.length() > 0.0001 else 0.0
	return { "n": n, "pts": pts, "soft": soft, "arc": arc, "perim": s, "crest": cw if crest else null,
		"k1": TAU * maxf(2.0, roundf(s / 13.0)) / s, "k2": TAU * maxf(3.0, roundf(s / 5.5)) / s }


static func ring(part: String) -> Dictionary:
	if _rings.is_empty():
		for p in Rig.PARTS:
			_rings[p] = _ring_src(Rig.PARTS[p].fill, p == "head")
	return _rings[part]


## advance the ink one drawn frame. B: the fighter's bones as drawn; pos, vel (px, px/s); dt in seconds
func update(B: Dictionary, pos: Vector2, vel: Vector2, face: int, dt: float) -> void:
	t += dt
	# the ink's weight trails the body on a soft spring, so it sloshes past when you stop
	var goal := Vector2(-vel.x * 0.011, -vel.y * 0.0062)
	slosh_v += (75.0 * (goal - slosh) - 8.5 * slosh_v) * dt
	slosh += slosh_v * dt
	if slosh.length() > SLOSH_CAP:
		slosh = slosh.normalized() * SLOSH_CAP
	if face != facing and ready:   # turning round: mirror the lagging ink with the body instead of dragging it across
		for idx in liq.size():
			var r: PackedVector2Array = liq[idx]
			for i in r.size():
				r[i].x = -r[i].x
			liq[idx] = r
	facing = face
	var k := 1.0 - exp(-LAG * dt)
	var cap := LAG_CAP * S
	var low := Vector2(LOW, LOW) * S
	var back := -float(face)
	if liq.size() != INST.size():
		liq.resize(INST.size())
		ready = false
	for idx in INST.size():
		var m: Transform2D = B[INST[idx][0]]
		var g := ring(INST[idx][1])
		var sd := idx * 1.93 + 0.4
		var n: int = g.n
		var out: PackedVector2Array = liq[idx] if liq[idx] is PackedVector2Array else PackedVector2Array()
		if out.size() != n:
			out.resize(n)
			ready = false
		var pts: PackedVector2Array = g.pts
		var soft: PackedVector2Array = g.soft
		var arc: PackedFloat32Array = g.arc
		var cw = g.crest
		for i in n:
			var p := m * pts[i]
			var u := m.basis_xform(soft[i]).normalized()
			var a := arc[i]
			var drag := maxf(0.0, u.dot(slosh))
			var cr := 0.0
			if cw != null:
				var w: float = cw[i]
				if w > 0.05:
					cr = 0.5 * w * w + 4.5 * pow(w, 18.0) * (1.0 + 0.16 * sin(3.1 * t)) + 0.7 * w * w * sin(0.8 * a - 4.4 * t)
			var rl := 0.6 * sin(g.k1 * a - 1.9 * t + sd * 1.7) + 0.3 * sin(g.k2 * a + 1.4 * t + sd)
			var target := p + u * (LIQ + rl + drag + cr) * S + low + Vector2(back * cr * 0.8, -cr * 0.1) * S - pos
			if not ready:
				out[i] = target
			else:
				var v := out[i].lerp(target, k)
				var off := v - target
				if off.length() > cap:
					v = target + off.normalized() * cap
				out[i] = v
		liq[idx] = out
	ready = true


## draw the border (call before the parts). B: the bones as drawn, pos: the fighter's position as drawn, xf: an extra transform
## (a small copy in the off-screen bubble)
func draw(ci: CanvasItem, B: Dictionary, pos: Vector2, col: Color, xf := Transform2D.IDENTITY) -> void:
	ci.draw_set_transform_matrix(xf)
	var low := Vector2(LOW, LOW) * S
	if ready:
		for idx in INST.size():
			var pts := (liq[idx] as PackedVector2Array).duplicate()
			for i in pts.size():
				pts[i] += pos
			for piece in Geometry2D.offset_polygon(pts, LIQ_W * S, Geometry2D.JOIN_ROUND):
				Ink.fill(ci, piece, col, 1.2)   # (a hole would sit inside its own ink anyway)
	for e in INST:
		var m: Transform2D = B[e[0]]
		var body := m * (Rig.PARTS[e[1]].fill as PackedVector2Array)
		for i in body.size():
			body[i] += low
		for piece in Geometry2D.offset_polygon(body, (CORE + CORE_W) * S, Geometry2D.JOIN_MITER):
			Ink.fill(ci, piece, col, 1.2)
