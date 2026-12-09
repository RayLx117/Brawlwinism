extends RefCounted
## Drawing helpers for the ink-on-paper look, shared by every view: colours, the tapered brush stroke (brush_path), Catmull-Rom
## smoothing, and antialiased fills. Cosmetic only: never used by the game sim.

const INK := Color(0.082, 0.071, 0.059)        # #15120f
const PAPER := Color(0.953, 0.925, 0.867)      # #f3ecdd
const PAPER_DEEP := Color(0.925, 0.894, 0.827) # #ece4d3, the stage's sheet
const RED := Color(0.588, 0.110, 0.086)        # damage goo
const PLAYER := [Color8(92, 128, 166), Color8(170, 98, 82), Color8(112, 150, 96), Color8(178, 148, 70)]


## Catmull-Rom through pts, n points per span
static func catmull(pts: PackedVector2Array, n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var m := pts.size()
	if m < 3:
		return pts
	for i in m - 1:
		var p0 := pts[maxi(0, i - 1)]
		var p1 := pts[i]
		var p2 := pts[i + 1]
		var p3 := pts[mini(m - 1, i + 2)]
		for j in n:
			var t := float(j) / n
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * (2.0 * p1 + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	out.append(pts[m - 1])
	return out


## A brush stroke along pts as a closed polygon: width w, tapering in over the first share a and out over the last share b,
## its edges wobbling by wob px (seeded, so the same stroke always looks the same)
static func brush_path(pts: PackedVector2Array, w: float, a := 0.1, b := 0.35, wob := 0.0, seed := 1) -> PackedVector2Array:
	var c := catmull(pts, 8) if pts.size() > 2 else pts
	var m := c.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in m:
		var d := c[mini(m - 1, i + 1)] - c[maxi(0, i - 1)]
		var n := Vector2(-d.y, d.x).normalized() if d.length() > 0.0 else Vector2(0, 1)
		var t := float(i) / maxf(1.0, m - 1)
		var ww := w / 2.0
		if t < a:
			ww *= pow(t / a, 0.7)
		if t > 1.0 - b:
			ww *= pow((1.0 - t) / b, 0.9)
		left.append(c[i] + n * (ww + (rng.randf() - 0.5) * wob))
		right.append(c[i] - n * (ww + (rng.randf() - 0.5) * wob))
	right.reverse()
	left.append_array(right)
	return left


## a filled polygon with an antialiased edge (2D MSAA isn't available in the Compatibility renderer). A brush stroke whose
## edges cross itself (a wobbly taper) is untangled first, the way a canvas fill would have filled it.
static func fill(ci: CanvasItem, poly: PackedVector2Array, col: Color, aa_w := 1.0) -> void:
	if poly.size() < 3:
		return
	var idx := Geometry2D.triangulate_polygon(poly)
	if idx.is_empty():
		for piece in Geometry2D.offset_polygon(poly, 0.01):
			if not Geometry2D.is_polygon_clockwise(piece) and Geometry2D.triangulate_polygon(piece).size() > 0:
				fill(ci, piece, col, aa_w)
		return
	var cols := PackedColorArray()
	cols.resize(poly.size())
	cols.fill(col)
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, poly, cols)
	if aa_w > 0.0:
		var ring := poly.duplicate()
		ring.append(poly[0])
		ci.draw_polyline(ring, col, aa_w, true)


## a brush stroke from brush_path (its left edge, then its right edge back) filled as a strip of quads, edges antialiased:
## safe for any stroke, whichever way it runs and even when it laps over itself (where fill() can drop or flood it)
static func fill_stroke(ci: CanvasItem, poly: PackedVector2Array, col: Color, aa_w := 0.9) -> void:
	var m := poly.size() / 2
	if m < 2:
		return
	if aa_w > 0.0:   # pull both sides in by half the soft edge, so the stroke ends up as wide as asked (as a canvas fill draws it)
		poly = poly.duplicate()
		var k := aa_w * 0.5
		for i in m:
			var j := 2 * m - 1 - i
			var d := poly[j] - poly[i]
			var l := d.length()
			var s := minf(k, l * 0.45)
			if l > 0.0:
				poly[i] += d / l * s
				poly[j] -= d / l * s
	var idx := PackedInt32Array()
	for i in m - 1:
		var r0 := 2 * m - 1 - i
		idx.append_array([i, i + 1, r0 - 1, i, r0 - 1, r0])
	var cols := PackedColorArray()
	cols.resize(poly.size())
	cols.fill(col)
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, poly, cols)
	if aa_w > 0.0:
		var edge := poly.duplicate()
		edge.append(poly[0])
		ci.draw_polyline(edge, col, aa_w, true)


## fill pieces of poly that fall inside clip (for marks drawn only on one face of the terrain)
static func fill_clipped(ci: CanvasItem, poly: PackedVector2Array, clip: PackedVector2Array, col: Color, aa_w := 0.8) -> void:
	for piece in Geometry2D.intersect_polygons(poly, clip):   # (strokes are thin: the pieces never have holes)
		fill(ci, piece, col, aa_w)


# ================================================================ the dry-brush edge (ground and platform edges)

const LANES := 6   # a dry-brush stroke's bristle lanes across its width

## A dry-brush ink line along pts, width w ("dry brush, bristle break" on reference/line-styles-round1.jpg). Across its width it
## is LANES bristle lanes: where the brush is loaded they merge into one solid line whose width swells and thins with ragged
## sides; where it runs dry the outer lanes break into dashes (one side stays solid); at a free end the lanes run out at
## different lengths, fanning apart past the end, with a few flecks flicked off beyond. Every piece is a strip it triangulates
## itself, so it can never fail to fill.
## o: col, swell (share the width varies), rough (px), wander (px off the line), dry (0..1 how often it runs dry),
##    taper_a / taper_b (px, for an end with no break), break_a / break_b (px of bristle break at the start / end, 0 = none),
##    break_in (share of a break that reaches back inside the line: 1 = all, less keeps a corner clean), flecks (bool),
##    out (an Array: each piece's outline is appended to it as well, for tests)
## A straight stroke's shape is built once and kept (DRY_CACHE): an edge that slides or stretches as the camera turns the blocks
## reuses it, moved and stretched onto the new line (its look rides along with its start), so redrawing is cheap.
## The whole stroke is one mesh, its edges softened by a transparent fringe (no separate outlines).
static func dry_stroke(ci: CanvasItem, pts: PackedVector2Array, w: float, seed: int, o := {}) -> void:
	if pts.size() != 2 or ci == null or o.has("out"):
		var m := _dry_mesh(pts, w, seed, o)
		if ci != null:
			_draw_mesh(ci, m)
		return
	var a := pts[0]
	var d := pts[1] - a
	var length := d.length()
	if length < 0.5:
		return
	var dir := d / length
	var q := maxf(4.0, pow(2.0, floorf(log(length * 0.03) / log(2.0))))   # lengths share a shape in steps of q (4, 8, 16 px)
	var lq := maxf(q, roundf(length / q) * q)                               # (stretched to fit: 1.5% at most)
	var key := [seed, w, lq, o].hash()
	var m: Dictionary = _dry_cache.get(key, {})
	if m.is_empty() and dry_budget <= 0:   # out of builds this redraw: a neighbouring length's shape, stretched, for now
		for nq in [lq - q, lq + q, lq - 2.0 * q, lq + 2.0 * q]:
			m = _dry_cache.get([seed, w, nq, o].hash(), {})
			if not m.is_empty():
				lq = nq
				break
	if m.is_empty():
		dry_budget -= 1
		if _dry_cache.size() > DRY_CACHE:
			_dry_cache.clear()
		m = _dry_mesh(PackedVector2Array([Vector2.ZERO, Vector2(lq, 0.0)]), w, seed, o)   # built lying along +x from 0
		_dry_cache[key] = m
	# turned onto the real line, stretched along it by length / lq, moved to its start (its look rides along with the start)
	var t := Transform2D(dir * (length / lq), Vector2(-dir.y, dir.x), a)
	var rid := ci.get_canvas_item()
	RenderingServer.canvas_item_add_set_transform(rid, t)
	_draw_mesh(ci, m)
	RenderingServer.canvas_item_add_set_transform(rid, Transform2D.IDENTITY)


const DRY_CACHE := 600   # kept stroke shapes
const DRY_BUILDS := 2    # new stroke shapes per redraw (others use a neighbouring length's for a frame or two)
static var _dry_cache := {}
static var dry_budget := 999   # stroke shapes that may still be built this redraw (ground_view sets it per redraw)


static func _draw_mesh(ci: CanvasItem, m: Dictionary) -> void:
	if m.idx.is_empty():
		return
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), m.idx, m.pts, m.cols)


## a dry-brush stroke's mesh: { pts, cols, idx }
static func _dry_mesh(pts: PackedVector2Array, w: float, seed: int, o: Dictionary) -> Dictionary:
	var mesh := { "pts": PackedVector2Array(), "cols": PackedColorArray(), "idx": PackedInt32Array() }
	var col: Color = o.get("col", INK)
	var ba: float = o.get("break_a", 0.0)
	var bb: float = o.get("break_b", 0.0)
	if pts.size() < 2:
		return mesh
	var ext := pts.duplicate()   # a break runs on past the end
	var oa := ba * 0.6
	var ob := bb * 0.6
	if oa > 0.0:
		ext.insert(0, pts[0] + (pts[0] - pts[1]).normalized() * oa)
	if ob > 0.0:
		var m := pts.size()
		ext.append(pts[m - 1] + (pts[m - 1] - pts[m - 2]).normalized() * ob)
	var path := _resample(ext, 4.0)
	var n := path.size()
	var cum := PackedFloat32Array([0.0])
	for i in range(1, n):
		cum.append(cum[i - 1] + path[i].distance_to(path[i - 1]))
	var total: float = cum[n - 1]
	if total < 0.5:
		return mesh
	var swell: float = o.get("swell", 0.22)
	var rough: float = o.get("rough", 0.5)
	var wander: float = o.get("wander", 0.6)
	var dry: float = o.get("dry", 0.4) * clampf(pts[0].distance_to(pts[pts.size() - 1]) / 160.0, 0.0, 1.0)   # a short line hardly runs dry
	var ta: float = minf(o.get("taper_a", w * 1.2), total * 0.4)
	var tb: float = minf(o.get("taper_b", w * 1.2), total * 0.4)
	var bin: float = o.get("break_in", 1.0)
	var out: Array = o.get("out", [])
	var ra := minf(ba * bin, total * 0.3) + oa   # how far in from each end its break reaches (a short line stays mostly line)
	var rb := minf(bb * bin, total * 0.3) + ob
	# the lanes: [low, high] across the width (-1..1), a small gap between neighbours; where each runs out in a break (0..1
	# of the break, outward); how much it fans
	var r := RandomNumberGenerator.new()
	r.seed = seed * 7 + 3
	var lanes := []
	var edges := [-1.0]
	for j in LANES - 1:
		edges.append(-1.0 + 2.0 * (j + 0.6 + r.randf() * 0.8) / LANES)
	edges.append(1.0)
	var ends := [0.25, 0.42, 0.58, 0.74, 0.9, 1.0]   # where the bristles run out: always a couple reach the tip
	var ends_a := ends.duplicate()
	var ends_b := ends.duplicate()
	for j in LANES:   # shuffled the same way every time for this seed
		var q := r.randi() % LANES
		var tmp = ends_a[j]
		ends_a[j] = ends_a[q]
		ends_a[q] = tmp
		q = r.randi() % LANES
		tmp = ends_b[j]
		ends_b[j] = ends_b[q]
		ends_b[q] = tmp
	for j in LANES:
		var gap := 0.06 + r.randf() * 0.06
		lanes.append({ "lo": edges[j] + (gap if j > 0 else 0.0), "hi": edges[j + 1] - (gap if j < LANES - 1 else 0.0),
			"end_a": ends_a[j] - r.randf() * 0.08, "end_b": ends_b[j] - r.randf() * 0.08, "fan": (r.randf() - 0.5) * 1.0 })
	# per sample: the line's middle, normal, half-width, ragged sides, dryness and how far out into a break
	var mids := PackedVector2Array()
	var norms := PackedVector2Array()
	var hw := PackedFloat32Array()
	var rl := PackedFloat32Array()
	var rr := PackedFloat32Array()
	var dk := PackedFloat32Array()
	var us := PackedFloat32Array()
	var bk := PackedFloat32Array()   # >0: out in the start's break (-) or the end's (+), 0..1 outward
	for i in n:
		var d := path[mini(n - 1, i + 1)] - path[maxi(0, i - 1)]
		var nv := Vector2(-d.y, d.x).normalized() if d.length() > 0.0 else Vector2(0, 1)
		var u: float = path[i].x if absf(d.x) >= absf(d.y) else path[i].y   # world position along the line
		var ww := w * 0.5 * (1.0 + swell * (0.55 * sin(u * 0.013 + seed) + 0.3 * sin(u * 0.041 + seed * 1.7) + 0.15 * sin(u * 0.11 + seed * 2.3)))
		var s: float = cum[i]
		if ba <= 0.0 and s < ta:
			ww *= lerpf(0.3, 1.0, smoothstep(0.0, 1.0, s / ta))
		if bb <= 0.0 and total - s < tb:
			ww *= lerpf(0.3, 1.0, smoothstep(0.0, 1.0, (total - s) / tb))
		var b := 0.0
		if ba > 0.0 and s < ra:
			b = -(1.0 - s / ra)
		elif bb > 0.0 and total - s < rb:
			b = 1.0 - (total - s) / rb
		mids.append(path[i] + nv * wander * (_vnoise(u / 60.0, seed + 5) - 0.5) * 2.0)
		norms.append(nv)
		hw.append(ww)
		rl.append(rough * (_vnoise(u / 5.0, seed + 21) - 0.5) * 2.0)
		rr.append(rough * (_vnoise(u / 5.0, seed + 31) - 0.5) * 2.0)
		dk.append(clampf((_vnoise(u / 70.0, seed + 11) - (1.0 - dry * 0.55)) * 4.0, 0.0, 1.0) if dry > 0.0 else 0.0)
		us.append(u)
		bk.append(b)
	# where every lane is inked the line is one solid strip; elsewhere each lane is drawn on its own
	var on := []
	var full := []
	for i in n:
		var row := []
		var all := true
		for j in LANES:
			var L: Dictionary = lanes[j]
			var ok := true
			var b: float = bk[i]
			if b < 0.0:
				ok = -b < L.end_a and _vnoise(us[i] / 8.0 + j * 17.0, seed + 51) > 0.32 * -b
			elif b > 0.0:
				ok = b < L.end_b and _vnoise(us[i] / 8.0 + j * 17.0, seed + 53) > 0.32 * b
			var k: float = dk[i]
			if ok and k > 0.0 and j >= 2:   # dry: the outer lanes break into dashes, lanes 0-1 stay as the solid side
				ok = _vnoise(us[i] / 16.0 + j * 29.0, seed + 61) > k * (0.35 + 0.65 * float(j) / (LANES - 1))
			row.append(ok)
			all = all and ok
		on.append(row)
		full.append(all and bk[i] == 0.0)
	var start := -1
	for i in n + 1:
		if i < n and full[i]:
			if start < 0:
				start = maxi(0, i - 1)
			continue
		if start >= 0:
			_lane_run(mesh, mids, norms, hw, rl, rr, bk, start, mini(n - 1, i), -1.0, 1.0, 0.0, col, out)
			start = -1
	for j in LANES:
		var L: Dictionary = lanes[j]
		start = -1
		for i in n + 1:
			var ok: bool = i < n and on[i][j] and not full[i]
			if ok:
				if start < 0:
					start = i
				continue
			if start >= 0:
				var a := maxi(0, start - 1) if start > 0 and full[start - 1] else start
				var e := mini(n - 1, i) if i < n and full[i] else i - 1
				if e > a:
					_lane_run(mesh, mids, norms, hw, rl, rr, bk, a, e, L.lo, L.hi, L.fan, col, out)
				start = -1
	if o.get("flecks", false):
		for end in ([0] if ba > 0.0 else []) + ([n - 1] if bb > 0.0 else []):
			var q := RandomNumberGenerator.new()
			q.seed = seed + 71 + end
			var into: int = mini(n - 1, end + 3) if end == 0 else maxi(0, end - 3)
			var dir := (mids[end] - mids[into]).normalized()
			var nv := dir.orthogonal()
			var reach: float = ba if end == 0 else bb
			for f in 1 + q.randi() % 2:   # just past the bristle tips
				var p := mids[end] + dir * reach * (0.05 + q.randf() * 0.2) + nv * (q.randf() - 0.5) * w
				_dot(mesh, p, 0.5 + q.randf() * 0.9, col)
	return mesh


## one lane of a dry-brush stroke from sample a to b, across [lo, hi] of the width: fanning apart and pinching off out in a break
static func _lane_run(mesh: Dictionary, mids: PackedVector2Array, norms: PackedVector2Array, hw: PackedFloat32Array, rl: PackedFloat32Array, rr: PackedFloat32Array, bk: PackedFloat32Array, a: int, b: int, lo: float, hi: float, fan: float, col: Color, out: Array) -> void:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in range(a, b + 1):
		var t: float = absf(bk[i])
		var shift: float = fan * t * t * 3.0 + (lo + hi) * 0.5 * t * t * 1.6   # out in a break the bristles spread apart...
		var pinch := 1.0 - 0.6 * t                                       # ...and thin out
		var c: float = (lo + hi) * 0.5 + shift
		var h: float = (hi - lo) * 0.5 * pinch
		var top := c + h
		var bot := c - h
		var edge_l: float = rl[i] if hi >= 1.0 else 0.0
		var edge_r: float = rr[i] if lo <= -1.0 else 0.0
		left.append(mids[i] + norms[i] * (hw[i] * top + edge_l))
		right.append(mids[i] + norms[i] * (hw[i] * bot - edge_r))
	if b - a >= 1:   # a lane's ends come to a point a little (the bristle tip)
		var tip := 0.35
		left[0] = left[0].lerp(right[0], tip)
		right[0] = right[0].lerp(left[0], tip)
		left[left.size() - 1] = left[left.size() - 1].lerp(right[right.size() - 1], tip)
		right[right.size() - 1] = right[right.size() - 1].lerp(left[left.size() - 1], tip)
	_strip(mesh, left, right, col)
	var outline := left.duplicate()
	var back := right.duplicate()
	back.reverse()
	outline.append_array(back)
	out.append(outline)


## pts re-sampled every `step` px (corners kept)
static func _resample(pts: PackedVector2Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if pts.is_empty():
		return out
	out.append(pts[0])
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var b := pts[i]
		var m := maxi(1, ceili(a.distance_to(b) / step))
		for j in range(1, m + 1):
			out.append(a.lerp(b, float(j) / m))
	return out


## a strip between two edges into the mesh (triangles pairwise, so it never fails), with a transparent fringe FRINGE px wide
## outside each long side (the antialiasing)
const FRINGE := 0.8
static func _strip(mesh: Dictionary, left: PackedVector2Array, right: PackedVector2Array, col: Color) -> void:
	var n := left.size()
	if n < 2:
		return
	var clear := Color(col, 0.0)
	var pts: PackedVector2Array = mesh.pts
	var cols: PackedColorArray = mesh.cols
	var idx: PackedInt32Array = mesh.idx
	var base := pts.size()
	for i in n:   # rows: left fringe, left, right, right fringe
		var tng := left[mini(n - 1, i + 1)] - left[maxi(0, i - 1)]
		var nv := tng.orthogonal().normalized()
		if nv.dot(left[i] - right[i]) < 0.0:
			nv = -nv
		pts.append(left[i] + nv * FRINGE)
		pts.append(left[i])
		pts.append(right[i])
		pts.append(right[i] - nv * FRINGE)
		cols.append(clear)
		cols.append(col)
		cols.append(col)
		cols.append(clear)
	for i in n - 1:
		var r0 := base + i * 4
		var r1 := r0 + 4
		for c in 3:
			idx.append_array([r0 + c, r1 + c, r0 + c + 1, r0 + c + 1, r1 + c, r1 + c + 1])
	mesh.pts = pts
	mesh.cols = cols
	mesh.idx = idx


## a small round fleck into the mesh
static func _dot(mesh: Dictionary, p: Vector2, r: float, col: Color) -> void:
	var pts: PackedVector2Array = mesh.pts
	var cols: PackedColorArray = mesh.cols
	var idx: PackedInt32Array = mesh.idx
	var base := pts.size()
	pts.append(p)
	cols.append(col)
	for j in 8:
		pts.append(p + Vector2.from_angle(TAU * j / 8.0) * (r + FRINGE * 0.5))
		cols.append(Color(col, 0.4))
	for j in 8:
		idx.append_array([base, base + 1 + j, base + 1 + (j + 1) % 8])
	mesh.pts = pts
	mesh.cols = cols
	mesh.idx = idx


## smooth 1D value noise in 0..1 (seeded, the same everywhere for the same x)
static func _vnoise(x: float, seed: int) -> float:
	var i := floorf(x)
	var t := x - i
	t = t * t * (3.0 - 2.0 * t)
	return lerpf(_hash(int(i), seed), _hash(int(i) + 1, seed), t)


static func _hash(i: int, seed: int) -> float:
	var h := (i * 374761393 + seed * 668265263) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float(h % 10007) / 10006.0
