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
const Skins = preload("res://characters/skins/skins.gd")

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

static var _rings := {}   # skin image -> ring source (built on first use)

var liq := []             # per INST entry: the liquid ring, relative to the fighter's position
var slosh := Vector2.ZERO
var slosh_v := Vector2.ZERO
var facing := 1
var ready := false
var t := 0.0
var inv_k := 0.0          # the can't-be-hit shimmer's strength (0..1): fades in fast, out faster
var _pieces := []         # the border as last drawn (for the shimmer)
# drips (prototype dripsUpdate): beads swell on the liquid's underside and let go, beads slip off the crest, ink flings off
# the leading side at speed; drops fall and splat into motes on the floor. The view's own randomness.
var forming := []         # swelling beads: { idx, i, t, dur, amp }
var drops := []           # falling: { p, v, r, red }
var motes := []           # splats: { p, v, life, max, r, red }
var _clock := 1.0
var _fling := 0.0
var _rng := RandomNumberGenerator.new()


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


## the ring round a part's painted outline (the skin image on that bone)
static func ring(part: String, bone := "") -> Dictionary:
	var img := Skins.image(bone, part)
	if not _rings.has(img):
		_rings[img] = _ring_src(Skins.outline(img), part == "head")
	return _rings[img]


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
		var g := ring(INST[idx][1], INST[idx][0])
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
			for fm in forming:   # a bead swelling here
				if fm.idx == idx:
					var d := absf(a - arc[fm.i])
					d = minf(d, g.perim - d)
					if d < 5.0:
						var uu := minf(1.0, fm.t / fm.dur)
						target += u * fm.amp * uu * uu * exp(-d * d / 4.2) * S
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
## (a small copy in the off-screen bubble), red: the damage share (0..1): red goo rises up the border from the feet to past the
## head along the body's own up axis (so it stays feet-first mid-tumble), slow to start and full only at max damage
func draw(ci: CanvasItem, B: Dictionary, pos: Vector2, col: Color, xf := Transform2D.IDENTITY, red := 0.0) -> void:
	ci.draw_set_transform_matrix(xf)
	var low := Vector2(LOW, LOW) * S
	var pieces := []
	if ready:
		for idx in INST.size():
			var pts := (liq[idx] as PackedVector2Array).duplicate()
			for i in pts.size():
				pts[i] += pos
			pieces.append_array(Geometry2D.offset_polygon(pts, LIQ_W * S, Geometry2D.JOIN_ROUND))
	for e in INST:
		var m: Transform2D = B[e[0]]
		var body := m * Skins.outline(Skins.image(e[0], e[1]))
		for i in body.size():
			body[i] += low
		pieces.append_array(Geometry2D.offset_polygon(body, (CORE + CORE_W) * S, Geometry2D.JOIN_MITER))
	for piece in pieces:
		Ink.fill(ci, piece, col, 1.2)   # (a hole would sit inside its own ink anyway)
	_pieces = pieces
	if red <= 0.0:
		return
	# the tide: heights along the body's up axis (hips to head), from the lowest point of the border to the highest
	var o: Vector2 = B.hips.origin
	var up: Vector2 = (B.head.origin - o).normalized()
	if up == Vector2.ZERO:
		up = Vector2.UP
	var h0 := INF
	var h1 := -INF
	for piece in pieces:
		for q: Vector2 in piece:
			var h: float = (q - o).dot(up)
			h0 = minf(h0, h)
			h1 = maxf(h1, h)
	var lev := h0 + (h1 - h0 + 14.0) * pow(clampf(red, 0.0, 1.0), 1.35) - 4.0
	if lev <= h0:
		return
	var side := Vector2(-up.y, up.x) * 400.0
	var line := o + up * lev
	var below := PackedVector2Array([line - side, line + side, line + side - up * 800.0, line - side - up * 800.0])
	for piece in pieces:
		for part in Geometry2D.intersect_polygons(piece, below):
			Ink.fill(ci, part, Ink.RED, 1.0)


## can't be hit (ragdolled, getting up): the border goes pale and flickers, two pale bands sweep across it and four-point star
## glints ride round it (call right after draw, before the parts, so only the rim shows). Hard-edged washes: no gradients.
func shimmer(ci: CanvasItem, pos: Vector2) -> void:
	var k := inv_k
	if k <= 0.01 or _pieces.is_empty():
		return
	var pale := Color(0.925, 0.941, 0.965, (0.38 + 0.22 * sin(t * 18.0)) * k)
	var x0 := INF
	var x1 := -INF
	for piece in _pieces:
		Ink.fill(ci, piece, pale, 1.0)
		for q: Vector2 in piece:
			x0 = minf(x0, q.x)
			x1 = maxf(x1, q.x)
	var w := x1 - x0 + 120.0
	for u in [0.0, 0.5]:   # a slanted band sweeping across the body, twice a turn
		var cx: float = x0 - 60.0 + fposmod(t * 1.6 + u, 1.0) * w
		var band := PackedVector2Array([Vector2(cx - 14.0 - 40.0, pos.y - 90.0), Vector2(cx + 14.0 - 40.0, pos.y - 90.0),
			Vector2(cx + 14.0 + 40.0, pos.y + 90.0), Vector2(cx - 14.0 + 40.0, pos.y + 90.0)])
		for piece in _pieces:
			for part in Geometry2D.intersect_polygons(piece, band):
				Ink.fill(ci, part, Color(1, 1, 1, 0.55 * k), 1.0)
	if not ready:
		return
	for idx in range(0, liq.size(), 3):   # glints riding round every third ring
		var r: PackedVector2Array = liq[idx]
		if r.is_empty():
			continue
		var u := fposmod(t * 2.6 + idx * 0.37, 1.0)
		var p: Vector2 = r[int(u * r.size()) % r.size()] + pos
		var a := sin(PI * u) * k
		var sz := 3.0 + 5.0 * a
		var th := sz * 0.2
		ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -sz), p + Vector2(th, -th), p + Vector2(sz, 0), p + Vector2(th, th),
			p + Vector2(0, sz), p + Vector2(-th, th), p + Vector2(-sz, 0), p + Vector2(-th, -th)]), Color(1, 1, 1, 0.95 * a))


## the drips, once per drawn frame (after update). B, pos, vel as for update; map: the stage (drops splat on its floors);
## red: the damage share (red goo drips too, more as it builds)
func drips(B: Dictionary, pos: Vector2, vel: Vector2, dt: float, map: Dictionary, red: float) -> void:
	if not ready:
		return
	var Stage = load("res://stages/stage.gd")
	_clock -= dt
	if _clock <= 0.0:
		_clock = _rng.randf_range(0.8, 2.3)
		if _rng.randf() < 0.3:
			_shed_crest(pos, vel, red)
		elif forming.size() < 2:
			_start_drip(B)
	for k in range(forming.size() - 1, -1, -1):
		var fm: Dictionary = forming[k]
		fm.t += dt
		if fm.t >= fm.dur:   # let go: the bead falls and the liquid snaps back
			forming.remove_at(k)
			var r: PackedVector2Array = liq[fm.idx]
			_drop(r[fm.i] + pos + Vector2(0, 0.6 * S), Vector2(vel.x * 0.5 + _rng.randf_range(-8, 8), vel.y * 0.3 + 30), 1.1 + fm.amp * 0.17, red)
	var sl := slosh.length()
	if sl > 1.4:
		_fling += dt * (sl - 1.4) * 0.6
		while _fling > 1.0:
			_fling -= 1.0
			_fling_drop(B, pos, vel, red)
	for k in range(drops.size() - 1, -1, -1):
		var d: Dictionary = drops[k]
		var y0: float = d.p.y
		d.v.y += 1500.0 * dt
		d.v.x *= pow(0.5, dt)
		d.p += d.v * dt
		var fy: float = Stage.landing(map, d.p.x, y0, d.p.y)
		if not is_nan(fy):
			for q in 2:
				motes.append({ "p": Vector2(d.p.x, fy - 2), "v": Vector2(_rng.randf_range(-45, 45), -60 - _rng.randf() * 70),
					"life": 0.0, "max": _rng.randf_range(0.22, 0.37), "r": _rng.randf_range(0.5, 1.0), "red": d.red })
			drops.remove_at(k)
		elif d.p.y > pos.y + 900.0:
			drops.remove_at(k)
	for k in range(motes.size() - 1, -1, -1):
		var m: Dictionary = motes[k]
		m.life += dt
		m.v.y += 900.0 * dt
		m.p += m.v * dt
		if m.life >= m.max:
			motes.remove_at(k)


func _drop(p: Vector2, v: Vector2, r: float, red: float) -> void:
	if drops.size() < 40:
		drops.append({ "p": p, "v": v, "r": r, "red": _rng.randf() < red * red })


## a bead starts swelling on the underside of a random body part (where the liquid faces down)
func _start_drip(B: Dictionary) -> void:
	var idx := _rng.randi() % INST.size()
	if INST[idx][1] == "hand":
		return
	for fm in forming:
		if fm.idx == idx:
			return
	var m: Transform2D = B[INST[idx][0]]
	var g := ring(INST[idx][1], INST[idx][0])
	var c := []
	for i in g.n:
		if m.basis_xform(g.soft[i]).normalized().y > 0.62:
			c.append(i)
	if c.is_empty():
		return
	forming.append({ "idx": idx, "i": c[_rng.randi() % c.size()], "t": 0.0, "dur": _rng.randf_range(0.5, 0.85),
		"amp": _rng.randf_range(3.2, 5.0) })


## a bead slips off the tip of the head's crest and falls behind
func _shed_crest(pos: Vector2, vel: Vector2, red: float) -> void:
	for idx in INST.size():
		if INST[idx][1] != "head":
			continue
		var g := ring("head")
		var best := 0
		for i in g.n:
			if g.crest[i] > g.crest[best]:
				best = i
		_drop(liq[idx][best] + pos, Vector2(vel.x * 0.4 - facing * _rng.randf_range(25, 55), vel.y * 0.3 - _rng.randf_range(40, 80)),
			_rng.randf_range(0.8, 1.15), red)


## moving fast, ink flings off the side the slosh drags toward
func _fling_drop(B: Dictionary, pos: Vector2, vel: Vector2, red: float) -> void:
	var u := slosh.normalized()
	var idx := _rng.randi() % INST.size()
	var m: Transform2D = B[INST[idx][0]]
	var g := ring(INST[idx][1], INST[idx][0])
	var c := []
	for i in g.n:
		if m.basis_xform(g.soft[i]).normalized().dot(u) > 0.72:
			c.append(i)
	if c.is_empty():
		return
	var i: int = c[_rng.randi() % c.size()]
	_drop(liq[idx][i] + pos, Vector2(vel.x * 0.3 + u.x * 70, minf(0.0, vel.y * 0.3) - _rng.randf_range(30, 80) + u.y * 40),
		_rng.randf_range(0.7, 1.2), red)


## the falling drops (teardrops stretched along their fall) and the splats
func draw_drops(ci: CanvasItem) -> void:
	for d in drops:
		var sp: float = maxf(1.0, d.v.length())
		var dir: Vector2 = d.v / sp
		var r: float = d.r * S
		var L := r * 1.8 + minf(14.0, sp * 0.016) * S
		var pts := PackedVector2Array()
		var ang := dir.angle()
		var b := acos(minf(0.98, r / L))
		pts.append(d.p - dir * L)
		for j in 9:
			var a := ang - PI + b + (TAU - 2.0 * b) * j / 8.0
			pts.append(d.p + Vector2(cos(a), sin(a)) * r)
		ci.draw_colored_polygon(pts, Ink.RED if d.red else Ink.INK)
	for m in motes:
		var k: float = 1.0 - m.life / m.max
		ci.draw_circle(m.p, m.r * S * (0.5 + 0.5 * k), Color(Ink.RED if m.red else Ink.INK, k))
