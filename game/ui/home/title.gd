extends RefCounted
## The title lettering (from the prototype, the same shapes to the dot): "Brawlwinism" painted with a simulated bristle brush,
## not a font. Each stroke runs along a skeleton: a chisel-cut entry, a full body, then the brush lifts and runs dry, so its
## bristles give out one by one and the end splinters into streaks. The letters are built in stroke order, and every stroke
## keeps its samples, so the home screen can paint it on as if by hand: draw(ci, k) shows the first k strokes' worth (fractional).

const Ink = preload("res://art/ink.gd")

const WORD := "Brawlwinism"
const XH := 60.0            # the x-height (px)
const SLANT := 0.2
const GAP := 0.12
## the letters, in stroke order. Units: x-height 1, baseline 0, up negative, from the letter's left edge.
## [advance, [[points, weight], ...], dot]
const GLYPHS := {
	"B": [1.28, [
		[[[0.13, -2.44], [0.1, -1.7], [0.05, -0.8], [0.01, 0.1]], 1.38],
		[[[-0.22, -2.24], [0.28, -2.43], [0.76, -2.33], [0.93, -1.98], [0.68, -1.56], [0.2, -1.38]], 1.12],
		[[[0.1, -1.42], [0.62, -1.4], [1.0, -1.08], [1.04, -0.52], [0.74, -0.1], [0.22, 0.04], [-0.28, -0.02], [-0.66, -0.17]], 1.2]]],
	"r": [0.66, [[[[0.07, -1.0], [0.05, -0.5], [0.03, 0.02]], 1.0], [[[0.05, -0.52], [0.15, -0.83], [0.33, -1.0], [0.53, -1.0], [0.68, -0.88]], 0.86]]],
	"a": [0.86, [[[[0.6, -0.84], [0.42, -1.0], [0.16, -0.92], [0.02, -0.56], [0.06, -0.13], [0.26, 0.0], [0.48, -0.18], [0.6, -0.5]], 0.88],
		[[[0.65, -1.02], [0.61, -0.5], [0.61, -0.12], [0.71, 0.0], [0.9, -0.08]], 1.0]]],
	"w": [0.96, [[[[0.0, -1.0], [0.08, -0.5], [0.17, 0.0], [0.3, -0.48], [0.42, -0.76], [0.5, -0.42], [0.58, 0.0], [0.72, -0.5], [0.86, -0.95], [0.96, -1.12]], 0.95]]],
	"l": [0.4, [[[[0.22, -1.86], [0.13, -1.0], [0.07, -0.25], [0.15, 0.0], [0.38, -0.1]], 1.0]]],
	"i": [0.38, [[[[0.09, -0.98], [0.06, -0.4], [0.07, -0.04], [0.17, 0.02], [0.34, -0.1]], 1.0]], [0.14, -1.38]],
	"n": [0.84, [[[[0.07, -1.0], [0.05, -0.5], [0.03, 0.02]], 1.0],
		[[[0.05, -0.56], [0.19, -0.9], [0.39, -1.02], [0.55, -0.88], [0.59, -0.45], [0.61, -0.07], [0.73, 0.02], [0.88, -0.07]], 0.9]]],
	"s": [0.66, [[[[0.6, -0.88], [0.42, -1.02], [0.15, -0.95], [0.07, -0.72], [0.23, -0.52], [0.47, -0.38], [0.57, -0.16], [0.41, 0.0], [0.13, -0.02], [-0.05, -0.15]], 0.95]]],
	"m": [1.16, [[[[0.07, -1.0], [0.05, -0.5], [0.03, 0.02]], 1.0],
		[[[0.05, -0.58], [0.17, -0.92], [0.33, -1.02], [0.45, -0.85], [0.47, -0.4], [0.47, 0.02]], 0.9],
		[[[0.48, -0.62], [0.61, -0.95], [0.79, -1.02], [0.91, -0.85], [0.93, -0.4], [0.95, -0.04], [1.05, 0.02], [1.18, -0.08]], 0.9]]],
}

## each mark in painting order: { kind: "stroke" | "dot" | "spat", len (px, for timing), ... }
var marks := []
var w := 0.0               # the word's width
var x0 := 0.0              # its left edge


# ---- the prototype's seeded generator (mulberry32), so every stroke comes out exactly as it did there

class Rng:
	var a := 0
	func _init(seed: int) -> void:
		a = seed
	func next() -> float:
		a = Rng.i32(a + 0x6D2B79F5)
		var t := Rng.imul(a ^ (Rng.u32(a) >> 15), 1 | a)
		t = Rng.i32(t + Rng.imul(t ^ (Rng.u32(t) >> 7), 61 | t)) ^ t
		return float(Rng.u32(t ^ (Rng.u32(t) >> 14))) / 4294967296.0
	static func i32(x: int) -> int:
		x = x & 0xFFFFFFFF
		return x - 0x100000000 if x >= 0x80000000 else x
	static func u32(x: int) -> int:
		return x & 0xFFFFFFFF
	static func imul(x: int, y: int) -> int:
		return Rng.i32(Rng.u32(x) * Rng.u32(y))


static func catmull(pts: Array, n: int) -> Array:
	var p := [pts[0]]
	p.append_array(pts)
	p.append(pts[pts.size() - 1])
	var out := []
	for i in range(1, p.size() - 2):
		var p0: Vector2 = p[i - 1]
		var p1: Vector2 = p[i]
		var p2: Vector2 = p[i + 1]
		var p3: Vector2 = p[i + 2]
		for j in n:
			var t := float(j) / n
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * (2.0 * p1 + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	out.append(pts[pts.size() - 1])
	return out


## the prototype's brushPath (its own wobble sequence): [left edge..., right edge back...]
static func brush_path(pts: Array, bw: float, a := 0.1, b := 0.35, wob := 0.0, seed := 1) -> PackedVector2Array:
	var c: Array = catmull(pts, 8) if pts.size() > 2 else pts
	var m := c.size()
	var r := Rng.new(seed)
	var L := PackedVector2Array()
	var R := PackedVector2Array()
	for i in m:
		var d: Vector2 = c[mini(m - 1, i + 1)] - c[maxi(0, i - 1)]
		var l := d.length() if d.length() > 0.0 else 1.0
		var t := float(i) / (m - 1)
		var ww := bw / 2.0
		if t < a:
			ww *= pow(t / a, 0.7)
		if t > 1.0 - b:
			ww *= pow((1.0 - t) / b, 0.9)
		var j1 := (r.next() - 0.5) * wob
		var j2 := (r.next() - 0.5) * wob
		var cp: Vector2 = c[i]
		L.append(cp + Vector2(-d.y, d.x) / l * (ww + j1))
		R.append(cp + Vector2(d.y, -d.x) / l * (ww + j2))
	R.reverse()
	L.append_array(R)
	return L


## one bristle-brush stroke along pts, width bw: { n, lp, rp, cut, soft, hairs: [[i0, PackedVector2Array strip], ...], len }
static func bristle(pts: Array, bw: float, seed: int) -> Dictionary:
	var r := Rng.new(seed)
	var d0 := 0.58 + r.next() * 0.14   # where the brush starts running dry (share of the length)
	var c := catmull(pts, 12)
	var cum := [0.0]
	for i in range(1, c.size()):
		cum.append(cum[i - 1] + (c[i] as Vector2).distance_to(c[i - 1]))
	var L: float = cum[cum.size() - 1]
	var N := maxi(12, ceili(L / maxf(1.2, bw / 9.0)))
	var S := []
	var j := 0
	for i in N + 1:
		var d := L * i / N
		while j < c.size() - 2 and cum[j + 1] < d:
			j += 1
		var den: float = cum[j + 1] - cum[j]
		var k: float = (d - cum[j]) / (den if den != 0.0 else 1.0)
		S.append((c[j] as Vector2).lerp(c[j + 1], k))
	var nrm := []
	for i in N + 1:
		var dd: Vector2 = S[mini(N, i + 1)] - S[maxi(0, i - 1)]
		var l := dd.length() if dd.length() > 0.0 else 1.0
		nrm.append(Vector2(-dd.y / l, dd.x / l))
	# thick-thin: the brush presses on the way down and lightens going up, smoothed along the stroke
	var dk := []
	for q in nrm:
		dk.append(0.7 - 0.3 * (q as Vector2).x)
	for _pass in 3:
		for i in range(1, N):
			dk[i] = (dk[i - 1] + dk[i] * 2.0 + dk[i + 1]) / 4.0
	var te := minf(0.2, (bw * 1.6) / L)
	var press := func(t: float) -> float:
		if t < te:
			return 1.1 - 0.1 * (t / te)
		if t < d0:
			return 1.0 + 0.05 * sin(t * 9.0 + seed)
		return 1.0 - 0.38 * pow((t - d0) / (1.0 - d0), 1.3)
	# the loaded body: solid ink to a little past where it starts drying, closing in a ragged taper under the bristles
	var b_end := mini(N, roundi(N * (d0 + 0.06)))
	var lp := PackedVector2Array()
	var rp := PackedVector2Array()
	for i in b_end + 1:
		var t := float(i) / N
		var fade := float(b_end - i) / 4.0 if i > b_end - 4 else 1.0
		var hw: float = bw / 2.0 * press.call(t) * dk[i] * (0.55 + 0.45 * fade)
		lp.append(S[i] + nrm[i] * hw)
		rp.append(S[i] - nrm[i] * hw)
	# the chisel entry: one edge starts at the very beginning, the other a brush-width further on
	var cut := mini(rp.size() - 2, maxi(1, roundi(bw * 0.85 / (L / N))))
	var soft: Vector2 = lp[0] + (rp[cut] - lp[0]) * 0.12 - (nrm[0] as Vector2) * bw * 0.04
	# the bristles: each from inside the body to its own dry-out point, drawing in toward the middle as the brush lifts
	var K := maxi(9, mini(30, roundi(bw / 1.05)))
	var hairs := []
	for kk in K:
		var u := -1.0 + 2.0 * (kk + 0.5) / K + (r.next() - 0.5) * 0.6 / K
		var edge := absf(u)
		var end := d0 + (1.0 - d0) * (0.15 + 0.95 * pow(r.next(), 0.55)) - 0.22 * (1.0 - d0) * edge * edge   # edge bristles give out first
		end = minf(1.0, end)
		var i0 := maxi(0, roundi(N * (d0 - 0.12)))
		var i1 := roundi(N * end)
		if i1 - i0 < 3:
			continue
		var hb := bw / K * (1.25 + r.next() * 0.6)
		var ph := r.next() * 6.0
		var gap_at := d0 + (end - d0) * (0.3 + r.next() * 0.5) if r.next() < 0.35 else 2.0
		var gap_len := 0.02 + r.next() * 0.04
		var seg := []
		for i in range(i0, i1 + 1):
			var t := float(i) / N
			if t > gap_at and t < gap_at + gap_len:   # a skip where the bristle lifted off the paper
				_flush(seg, hairs)
				seg = []
				continue
			var dry := maxf(0.0, (t - d0) / (1.0 - d0))
			var off: float = u * (bw / 2.0) * press.call(t) * dk[i] * (1.0 - 0.18 * dry) + sin(t * 23.0 + ph) * bw * 0.035 * dry
			seg.append([i, S[i] + nrm[i] * off, nrm[i], hb / 2.0 * (1.0 - 0.35 * dry)])
		_flush(seg, hairs)
	return { "n": N, "lp": lp, "rp": rp, "cut": cut, "soft": soft, "hairs": hairs, "len": L }


## one run of bristle, tapering off at its end: [first sample index, strip (left edge, then right edge back)]
static func _flush(seg: Array, hairs: Array) -> void:
	if seg.size() < 3:
		return
	var m := seg.size()
	var A := PackedVector2Array()
	var B := PackedVector2Array()
	for i in m:
		var s: Array = seg[i]
		var tp := pow(minf(1.0, (m - 1 - i) / maxf(2.0, m * 0.35)), 0.8)
		A.append(s[1] + s[2] * s[3] * tp)
		B.append(s[1] - s[2] * s[3] * tp)
	B.reverse()
	A.append_array(B)
	hairs.append([int(seg[0][0]), A])


## lays the word out centred on cx with its baseline at base, and builds every mark
func build(cx: float, base: float) -> void:
	var r := Rng.new(1700)
	var W0 := 0.25 * XH
	var adv := 0.0
	for ch in WORD:
		adv += float(GLYPHS[ch][0]) + GAP
	w = (adv - GAP) * XH
	x0 = cx - w / 2.0 + 0.2 * XH
	var pen := 0.0
	var seed := 1710
	marks = []
	for n in WORD.length():
		var ch := WORD[n]
		var g: Array = GLYPHS[ch]
		var aw: float = g[0]
		var big := ch == "B"
		# each letter knocked a touch off the line: a small tilt and bounce, the B tipped back harder
		var rot := -0.07 if big else (r.next() - 0.5) * 0.09
		var bob := 0.02 if big else (r.next() - 0.5) * 0.1
		var sc := 1.0 if big else 0.96 + r.next() * 0.08
		var o := Vector2(x0 + pen * XH, base + bob * XH)
		var cr := cos(rot)
		var sr := sin(rot)
		var mid := aw / 2.0
		var P := func(q: Array) -> Vector2:
			var x: float = (float(q[0]) - mid) * sc
			var y: float = float(q[1]) * sc
			var xs := x - y * SLANT
			return o + Vector2((mid + xs * cr - y * sr) * XH, (xs * sr + y * cr) * XH)
		for st in g[1]:
			var pts := []
			for q in st[0]:
				pts.append(P.call(q))
			var b := bristle(pts, W0 * float(st[1]), seed)
			seed += 1
			b.kind = "stroke"
			marks.append(b)
		if g.size() > 2:   # the i's dot: a dropped dab of ink, slightly egg-shaped, with a hair flicked off its top
			var dp: Vector2 = P.call(g[2])
			var hair := brush_path([dp + Vector2(0.06, -0.08) * XH, dp + Vector2(0.16, -0.17) * XH, dp + Vector2(0.25, -0.2) * XH], 0.06 * XH, 0.1, 0.85, 0.0, seed)
			seed += 1
			marks.append({ "kind": "dot", "at": dp, "r": Vector2(0.15, 0.12) * XH, "rot": -0.6, "hair": hair, "len": 14.0 })
		if big or n == WORD.length() - 1:   # spatter thrown off the B, and a little off the end of the word
			var bp: Vector2 = P.call([0.45, -1.25] if big else [1.0, -0.6])
			var drops := []
			for k in (14 if big else 7):
				var a := PI * (0.6 + r.next() * 0.85) if big else -PI * (0.05 + r.next() * 0.45)
				var d := XH * (1.25 + r.next() * 0.9 if big else 0.75 + r.next() * 0.7)
				var r1 := r.next()
				var rr := 1.2 + r1 * r.next() * (6.0 if big else 4.0)
				var p := bp + Vector2(cos(a), sin(a)) * d
				var tail := PackedVector2Array()
				if rr > 2.5:
					tail = brush_path([p - Vector2(cos(a), sin(a)) * rr * 0.5, p - Vector2(cos(a), sin(a)) * rr * 3.0], rr * 1.1, 0.05, 0.9, 0.0, seed)
					seed += 1
				drops.append({ "at": p, "r": rr, "a": a, "tail": tail })
			marks.append({ "kind": "spat", "drops": drops, "from": bp, "len": 0.0 })
		pen += aw + GAP


## draw the marks up to k (fractional: the stroke at floor(k) is painted that far along). k >= marks.size() draws it all.
func draw(ci: CanvasItem, k: float, col: Color) -> void:
	for mi in marks.size():
		var u := clampf(k - mi, 0.0, 1.0)
		if u <= 0.0:
			break
		var m: Dictionary = marks[mi]
		match m.kind:
			"stroke":
				_draw_stroke(ci, m, u, col)
			"dot":
				var e := minf(1.0, u * 1.6)
				_ellipse(ci, m.at, m.r * (0.4 + 0.6 * e), m.rot, col)
				if u > 0.5:
					Ink.fill_stroke(ci, m.hair, col, 0.6)
			"spat":   # thrown off the brush: the drops fly out from where it left the paper and land
				for d in m.drops:
					var at: Vector2 = (m.from as Vector2).lerp(d.at, 1.0 - pow(1.0 - u, 3.0))
					var rr: float = d.r * (0.5 + 0.5 * u)
					ci.draw_set_transform(at, float(d.a), Vector2(1.15, 1.0))
					ci.draw_circle(Vector2.ZERO, rr, col, true, -1.0, true)
					ci.draw_set_transform_matrix(Transform2D.IDENTITY)
					if u >= 1.0 and d.tail.size() > 0:
						Ink.fill_stroke(ci, d.tail, col, 0.6)


## a stroke painted u of the way along: the body as a strip up to there, and every bristle run that has started
func _draw_stroke(ci: CanvasItem, m: Dictionary, u: float, col: Color) -> void:
	var lp: PackedVector2Array = m.lp
	var rp: PackedVector2Array = m.rp
	var cut: int = m.cut
	var at: float = u * float(m.n)   # the brush's place (sample index)
	var last := mini(lp.size() - 1, int(at))
	var pts := PackedVector2Array([m.soft])
	var cols := PackedColorArray([col])
	var idx := PackedInt32Array()
	# vertices: soft, then pairs (lp[i], rp[max(i, cut)]) for i in 0..last
	for i in last + 1:
		pts.append(lp[i])
		pts.append(rp[maxi(i, cut)])
		cols.append(col)
		cols.append(col)
	if pts.size() >= 3:
		idx.append_array([0, 1, 2])
		for i in last:
			var a := 1 + 2 * i
			idx.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
		RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, pts, cols)
		var edge := PackedVector2Array([m.soft])
		for i in last + 1:
			edge.append(lp[i])
		for i in range(last, cut - 1, -1):
			edge.append(rp[i])
		edge.append(m.soft)
		ci.draw_polyline(edge, col, 0.8, true)
	for h in m.hairs:
		var i0: int = h[0]
		if at <= i0:
			continue
		var strip: PackedVector2Array = h[1]
		var half := strip.size() / 2
		var shown := mini(half, int(at) - i0 + 1)
		if shown < 2:
			continue
		if shown == half:
			Ink.fill_stroke(ci, strip, col, 0.5)
		else:
			var part := strip.slice(0, shown)
			part.append_array(strip.slice(strip.size() - shown))
			Ink.fill_stroke(ci, part, col, 0.5)


static func _ellipse(ci: CanvasItem, at: Vector2, r: Vector2, rot: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for j in 20:
		var a := TAU * j / 20.0
		pts.append(at + Vector2(cos(a) * r.x, sin(a) * r.y).rotated(rot))
	ci.draw_colored_polygon(pts, col)
