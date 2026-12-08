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


## fill pieces of poly that fall inside clip (for marks drawn only on one face of the terrain)
static func fill_clipped(ci: CanvasItem, poly: PackedVector2Array, clip: PackedVector2Array, col: Color, aa_w := 0.8) -> void:
	for piece in Geometry2D.intersect_polygons(poly, clip):   # (strokes are thin: the pieces never have holes)
		fill(ci, piece, col, aa_w)
