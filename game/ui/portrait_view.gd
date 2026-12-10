extends Node2D
## The bottom HUD (cosmetic, fixed on the screen; never touches the sim): a round ink portrait of every fighter in play, with
## their damage % over it, as in the prototype. Each portrait: a paper disc washed in the fighter's colour, their head and
## shoulders (the same parts as the body, breathing, turned to face the other portrait), red goo rising up the bust with
## damage, a dry-brush ring laid round it that splinters into hairlines, and the number cut out of the bottom with a paper halo.
## A hit jolts the portrait and swells the number; a knock-out slams Ray's red ink skull onto it, throwing red ink.

const Ink = preload("res://art/ink.gd")
const Rig = preload("res://characters/rig.gd")
const Skins = preload("res://characters/skins/skins.gd")
const Ragdoll = preload("res://animations/ragdoll.gd")
const SKULL := preload("res://ui/skull.png")
const Cards = preload("res://cards/cards.gd")
const CardInk = preload("res://ui/card_ink.gd")

const GW := 1280.0
const R := 38.0            # the disc's radius
const Y := 652.0           # its centre's height
const GAP := 200.0         # between portraits' centres
const BUST := 0.9          # the bust's size against the fighter in the world (1.12 px per rig unit, as in the prototype)
const BUST_AT := Vector2(-5.0, 22.0)   # where the chest's pivot sits, from the disc's centre (before the facing flip)
const LEAN := 0.08         # the chest's lean toward the other portrait
const POP := 0.35          # s: a hit's jolt and swell die out over this long
const REDINK := [Color8(21, 18, 15), Color8(150, 28, 22)]   # the number's ink, undamaged to max damage
const REDWASH := Color(1.0, 0.55, 0.5)   # the bust's paint, reddened as the goo climbs past it
const DEATH := { "slam": 0.15, "from": 1.8, "hold": 1.1, "fade": 0.35, "drops": 30, "w": 112.0 }   # the skull, w px across
const SKULL_RED := Color8(170, 26, 20)
## card cooldown badges (prototype drawCdBadges): a small round card portrait per card on cooldown, orbiting the portrait from the
## top round to the outside; a brush ring round it unwinds back to the top as the time runs out, then it pops and the rest slide up
const CDB := { "r": 16.0, "orbit": R + 29.0, "a0": 0.5, "gap": 5.0, "ring": 4.2, "pop_in": 0.14, "pop_out": 0.24 }

var sim: Dictionary
var fighter_view: Node2D
var general_view: Node2D   # the Divine General takes his owner's slot while he fights (companions/general/)
var font: Font
var _p := {}               # fighter id -> { node, mask, bust, top, ring, last, pop, death, fade, burst, ... }
var _drops := []           # red ink thrown off a portrait by a knock-out: [pos, vel, r, life, t]
var _clock := 0.0


func _ready() -> void:
	font = load("res://fonts/Gelasio-Italic.ttf")


func _process(delta: float) -> void:
	if sim.is_empty():
		return
	_clock += delta
	var n: int = sim.fighters.size()
	for f in sim.fighters:
		var p := _portrait(f.id)
		var i: int = f.id
		var x := GW * 0.5 + (i - (n - 1) * 0.5) * GAP
		p.face = 1.0 if x < GW * 0.5 or (n == 1) else -1.0
		var gen := _general_for(f.id)
		var d: float = gen.damage if not gen.is_empty() else float(f.damage)
		if gen.is_empty() != (not p.get("gen", false)):   # he's arrived (or fallen): the slot changes hands
			p.gen = not gen.is_empty()
			p.last = d
			p.swap = 0.0
		p.swap = p.get("swap", 1.0) + delta
		if d > p.last + 0.01:
			p.pop = POP   # took a hit: the portrait jolts and the number swells
		p.last = d
		p.pop = maxf(0.0, p.pop - delta)
		var dead: bool = f.st == "dead" and gen.is_empty()
		if dead and not p.dead:   # knocked out: the skull slams on
			p.death = 0.0
			p.burst = false
			p.fade = 0.0
		p.dead = dead
		if p.death >= 0.0:
			p.death += delta
			if not (dead or p.death < DEATH.hold):
				p.fade += delta / DEATH.fade
				if p.fade >= 1.0:
					p.death = -1.0
		var u: float = p.pop / POP
		var sh: float = 6.0 * u * u
		var node: Node2D = p.node
		var fly := 0.0   # his portrait flies in from the outside edge, accelerating into the slot
		if p.get("gen", false) and p.swap < 0.22:
			var e: float = p.swap / 0.22
			fly = (1.0 if x > GW * 0.5 else -1.0) * 560.0 * (1.0 - e * e)
		node.position = Vector2(x + fly, Y) + Vector2(randf_range(-0.5, 0.5), randf_range(-0.5, 0.5)) * sh
		if p.death >= DEATH.slam and not p.burst:
			p.burst = true
			for j in DEATH.drops:
				var a := randf() * TAU
				var v := randf_range(160.0, 440.0)
				var r0 := randf_range(26.0, 46.0)
				var dir := Vector2.from_angle(a)
				_drops.append([node.position + Vector2(0, -7) + dir * r0, dir * v + Vector2(0, -120), randf_range(1.0, 3.4), randf_range(0.5, 1.0), 0.0])
		for k in ["mask", "bust", "top"]:
			(p[k] as CanvasItem).queue_redraw()
		_badges(p, f, delta, true)
	for j in range(_drops.size() - 1, -1, -1):
		var dr: Array = _drops[j]
		dr[4] += delta
		if dr[4] >= dr[3]:
			_drops.remove_at(j)
			continue
		dr[1] += Vector2(0, 900.0 * delta)
		dr[0] += dr[1] * delta
	queue_redraw()


func _portrait(id: int) -> Dictionary:
	if _p.has(id):
		return _p[id]
	var p := { "last": 0.0, "pop": 0.0, "dead": false, "death": -1.0, "fade": 0.0, "burst": false, "face": 1.0, "seed": 41 + 16 * id, "badges": {} }
	var node := Node2D.new()
	var mask := Node2D.new()
	mask.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW   # the bust is cut to the disc
	var bust := Node2D.new()
	bust.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED   # (the stain and brush textures tile, as on the fighter_view)
	bust.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var top := Node2D.new()
	mask.add_child(bust)
	node.add_child(mask)
	node.add_child(top)
	add_child(node)
	p.merge({ "node": node, "mask": mask, "bust": bust, "top": top, "ring": _ring(p.seed) })
	mask.draw.connect(func(): _draw_disc(mask, id))
	bust.draw.connect(func(): _draw_bust(bust, id, p))
	top.draw.connect(func(): _draw_top(top, id, p))
	_p[id] = p
	return p


## the card cooldown badges round a portrait: kept in step with f.card_cd (id -> [frames left, full length])
func _badges(p: Dictionary, f: Dictionary, dt: float, show: bool) -> void:
	var B: Dictionary = p.badges
	var ids: Array = (f.card_cd as Dictionary).keys() if show else []
	var step: float = (2.0 * CDB.r + CDB.gap) / CDB.orbit
	var side: float = -1.0 if p.face > 0 else 1.0   # round the outside, away from the other portrait
	for i in ids.size():
		var id: String = ids[i]
		if not B.has(id):
			var c := Cards.by_id(id)
			if c.is_empty():
				continue
			var mask := Node2D.new()
			mask.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
			var art := Node2D.new()
			var ring := Node2D.new()
			mask.add_child(art)
			p.node.add_child(mask)
			p.node.add_child(ring)
			var b := { "pos": float(i), "k": 0.0, "out": 0.0, "frac": 1.0, "mask": mask, "art": art, "ring": ring, "card": c }
			mask.draw.connect(func(): mask.draw_colored_polygon(_circle(CDB.r, 32), Ink.PAPER))
			art.draw.connect(_draw_badge_art.bind(art, c))
			ring.draw.connect(_draw_badge_ring.bind(ring, b, id))
			B[id] = b
		var b: Dictionary = B[id]
		b.out = 0.0
		b.pos += (i - b.pos) * minf(1.0, dt * 14.0)
		b.k = minf(1.0, b.k + dt / CDB.pop_in)
		b.frac = float(f.card_cd[id][0]) / maxf(1.0, float(f.card_cd[id][1]))
	for id in B.keys():
		var b: Dictionary = B[id]
		var live := ids.has(id)
		if not live:
			b.out += dt / CDB.pop_out
			if b.out >= 1.0:
				(b.mask as Node).queue_free()
				(b.ring as Node).queue_free()
				B.erase(id)
				continue
		var a: float = -PI / 2 + side * (CDB.a0 + b.pos * step)
		var e: float = b.k
		var sc: float = (1.0 + 2.7 * pow(e - 1.0, 3) + 1.7 * pow(e - 1.0, 2)) if live else 1.0 + 0.35 * b.out
		var al: float = minf(1.0, e * 1.5) if live else 1.0 - b.out * b.out
		b.live = live
		for k in ["mask", "ring"]:
			var n: Node2D = b[k]
			n.position = Vector2(cos(a), sin(a)) * CDB.orbit
			n.scale = Vector2.ONE * maxf(0.01, sc)
			n.modulate.a = al
			n.queue_redraw()
		(b.art as Node2D).queue_redraw()


## a badge's face: the card's rarity wash and its art, cut to the disc by the mask over it
func _draw_badge_art(ci: CanvasItem, c: Dictionary) -> void:
	var r: float = CDB.r
	CardInk.wash(ci, Rect2(-r, -r, 2 * r, 2 * r), String(c.get("rarity", "common")), 0.42)
	CardInk.art(ci, c, 0.0, -r * 1.05, r * 2.1, r * 2.9)


## a badge's edge, its faint track, and what's left of the cooldown as a loaded brush stroke from the top, clockwise
func _draw_badge_ring(ci: CanvasItem, b: Dictionary, id: String) -> void:
	var r: float = CDB.r
	ci.draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, Color(Ink.INK, 0.85), 1.5, true)
	var r2: float = r + CDB.ring * 0.5 + 1.2
	ci.draw_arc(Vector2.ZERO, r2, 0.0, TAU, 40, Color(Ink.INK, 0.14), 2.0, true)
	var fr: float = b.frac if b.get("live", true) else 0.0
	if fr > 0.004:
		var n := maxi(3, ceili(28 * fr) + 1)
		var pts := PackedVector2Array()
		for j in n:
			var aa := -PI / 2 + TAU * fr * j / (n - 1)
			pts.append(Vector2(cos(aa), sin(aa)) * r2)
		Ink.fill_stroke(ci, Ink.brush_path(pts, CDB.ring, 0.03, minf(0.3, 0.06 / fr), 0.25, 1601 + id.length()), Ink.INK)


## the Divine General, if he's fighting for fighter id (else {})
func _general_for(id: int) -> Dictionary:
	var g: Dictionary = sim.get("dg", {})
	if g.is_empty() or int(g.owner) != id or (g.st == "atk" and g.atk.k == "drop" and not g.atk.struck):
		return {}   # (not until he's landed)
	return g


func _fighter(id: int) -> Dictionary:
	for f in sim.fighters:
		if f.id == id:
			return f
	return {}


static func dmg_share(f: Dictionary) -> float:
	return clampf(float(f.damage) / Ragdoll.cap(f), 0.0, 1.0)


## the paper disc, washed in the fighter's colour
func _draw_disc(ci: CanvasItem, id: int) -> void:
	var pts := _circle(R + 0.5, 48)
	ci.draw_colored_polygon(pts, Ink.PAPER)
	if not _general_for(id).is_empty():
		ci.draw_colored_polygon(pts, Color8(200, 152, 46, 76))
		return
	ci.draw_colored_polygon(pts, Color(fighter_view.tint(id) if fighter_view != null else Ink.PLAYER[id % 4], 0.3))


## the head and shoulders: the fighter's own parts in a breathing idle, a wet goo edge round them that runs red from the
## bottom up with damage, and the ink pooled round the inside of the frame
func _draw_bust(ci: CanvasItem, id: int, p: Dictionary) -> void:
	var f := _fighter(id)
	if f.is_empty() or fighter_view == null:
		return
	var gen := _general_for(id)
	if not gen.is_empty() and general_view != null:
		general_view.draw_bust(ci, Vector2(0, -2), 0.5, _clock, p.face, clampf(float(gen.damage) / 500.0, 0.0, 1.0))
		ci.draw_arc(Vector2.ZERO, R, 0.0, TAU, 64, Color(Ink.INK, 0.13), 9.0, true)
		return
	var t: float = _clock + float(p.seed)
	var face: float = p.face
	var br := sin(t * 1.9)   # breathing: the chest lifts and the head nods a touch
	var rig := {}
	rig.abdomen = Transform2D(0.02, Vector2(Rig.S, Rig.S), 0.0, Vector2.ZERO)
	rig.chest = (rig.abdomen as Transform2D) * Transform2D(LEAN + 0.015 * br, Rig.RIBS + Vector2(0, -0.35 * br))
	rig.head = (rig.chest as Transform2D) * Transform2D(-LEAN - 0.06 + 0.02 * sin(t * 1.9 - 0.7), Rig.NECK)
	var xf := Transform2D(0.0, Vector2(face * BUST, BUST), 0.0, Vector2(BUST_AT.x * face, BUST_AT.y)) \
		* Transform2D(0.0, -(rig.chest as Transform2D).origin)
	var parts := [["abdomen", "abdomen"], ["chest", "chest"], ["head", "head"]]
	var d01 := dmg_share(f)
	var lev := R - 2.0 * R * d01   # the red's level (disc space): it rises up the bust with damage
	# the goo: a fat wet edge round the parts, and a lagging second layer that wobbles
	var w := 1.6 * sin(t * 2.3)
	var lag := Vector2(0.5 * sin(t * 1.7), 0.4 * cos(t * 1.3))
	var goo := []
	for pr in parts:
		var poly: PackedVector2Array = (xf * (rig[pr[0]] as Transform2D)) * Skins.outline(pr[1])
		goo.append_array(Geometry2D.offset_polygon(poly, 3.3))
		goo.append_array(Geometry2D.offset_polygon(_shift(poly, lag), 4.0 + w * 0.5))
	if not fighter_view.GOO_BORDER:   # (the goo border is off for now: the bust goes without it too)
		goo.clear()
	var below := PackedVector2Array([Vector2(-R - 10, lev), Vector2(R + 10, lev), Vector2(R + 10, R + 10), Vector2(-R - 10, R + 10)])
	for g in goo:
		Ink.fill(ci, g, Ink.INK)
	if d01 > 0.0:
		for g in goo:
			for piece in Geometry2D.intersect_polygons(g, below):
				Ink.fill(ci, piece, Ink.RED)
	if fighter_view.GOO_BORDER:
		_drip(ci, xf * (rig.head as Transform2D), t, d01 > 0.0 and lev < 0.0)
	var skin: String = Skins.COLOURS[fighter_view.colour_of(id)][0]
	for pr in parts:
		var m: Transform2D = xf * rig[pr[0]]
		var y := (m * Vector2(0, -8)).y   # the part's ink reddens as the goo climbs past it
		var k := clampf((y - lev) / 22.0, 0.0, 1.0) if d01 > 0.0 else 0.0
		fighter_view.draw_skin(ci, skin, pr[1], m, 0.0, Color.WHITE.lerp(REDWASH, k))
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	ci.draw_arc(Vector2.ZERO, R, 0.0, TAU, 64, Color(Ink.INK, 0.13), 9.0, true)


## a drip gathers under the visor and falls, now and then (red once the goo is past the head)
func _drip(ci: CanvasItem, head: Transform2D, t: float, red: bool) -> void:
	var ph := fmod(t, 3.4)
	if ph <= 1.1:
		return
	var v := head * Vector2(13.0, -5.0)
	var k := minf(1.0, (ph - 1.1) / 1.7)
	var fall := maxf(0.0, ph - 2.8)
	var rd := 0.8 + 2.0 * k
	var yd := v.y + 1.5 + 5.0 * k + 420.0 * fall * fall
	var col := Ink.RED if red else Ink.INK
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	if fall <= 0.0:
		ci.draw_colored_polygon(PackedVector2Array([Vector2(v.x - 2.2, v.y - 1), Vector2(v.x + 2.2, v.y - 1), Vector2(v.x + rd * 0.45, yd), Vector2(v.x - rd * 0.45, yd)]), col)
	var e := PackedVector2Array()
	for j in 14:
		var a := TAU * j / 14.0
		e.append(Vector2(v.x + cos(a) * rd * 0.85, yd + sin(a) * rd * (1.0 + 0.3 * k)))
	ci.draw_colored_polygon(e, col)


## over the disc: the brushed ring, the damage number and the knock-out skull
func _draw_top(ci: CanvasItem, id: int, p: Dictionary) -> void:
	var f := _fighter(id)
	if f.is_empty():
		return
	for g in p.ring:
		Ink.fill_stroke(ci, g[0], Color(Ink.INK, g[1]))
	var u: float = p.pop / POP
	var d01 := dmg_share(f)
	var gen := _general_for(id)
	if not gen.is_empty():   # his damage (out of 500)
		f = { "damage": gen.damage }
		d01 = clampf(float(gen.damage) / 500.0, 0.0, 1.0)
	if not p.dead:   # the number sits over the bottom of the portrait, cut out of it with a paper halo
		var big := 30.0 * (1.0 + 0.35 * u * u)
		if d01 >= 1.0:
			big *= 1.0 + 0.05 * sin(_clock * 9.0)
		var num := str(roundi(float(f.damage)))
		var sn := int(round(big))
		var sp := int(round(big * 0.55))
		var wn := font.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, sn).x
		var wp := font.get_string_size("%", HORIZONTAL_ALIGNMENT_LEFT, -1, sp).x
		var x0 := -(wn + wp + 2.0) * 0.5
		var by := R + 9.0
		var col: Color = REDINK[0].lerp(REDINK[1], d01)
		ci.draw_string_outline(font, Vector2(x0, by), num, HORIZONTAL_ALIGNMENT_LEFT, -1, sn, 7, Ink.PAPER)
		ci.draw_string(font, Vector2(x0, by), num, HORIZONTAL_ALIGNMENT_LEFT, -1, sn, col)
		_bold(ci, Vector2(x0, by), num, sn, col)
		ci.draw_string_outline(font, Vector2(x0 + wn + 2.0, by), "%", HORIZONTAL_ALIGNMENT_LEFT, -1, sp, 5, Ink.PAPER)
		ci.draw_string(font, Vector2(x0 + wn + 2.0, by), "%", HORIZONTAL_ALIGNMENT_LEFT, -1, sp, col)
	_draw_skull(ci, p)


## the number's weight: the italic drawn again a hair to the right (Gelasio ships no bold italic here)
func _bold(ci: CanvasItem, at: Vector2, s: String, size: int, col: Color) -> void:
	ci.draw_string(font, at + Vector2(0.9, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


## Ray's red ink skull, slammed on from big and faint, a squash on the hit, then a little wobble settling out; it stays while
## they're out (at least DEATH.hold), then fades as they come back
func _draw_skull(ci: CanvasItem, p: Dictionary) -> void:
	var el: float = p.death
	if el < 0.0:
		return
	var e := minf(1.0, el / DEATH.slam)
	var sc: float
	if el < DEATH.slam:
		sc = DEATH.from + (1.0 - DEATH.from) * e * e
	else:
		sc = 1.0 + 0.14 * exp(-(el - DEATH.slam) * 14.0) * cos((el - DEATH.slam) * 40.0)
	var al: float = minf(1.0, el / 0.05) * (1.0 - p.fade)
	var size: Vector2 = SKULL.get_size() * (float(DEATH.w) / SKULL.get_width()) * sc
	ci.draw_set_transform(Vector2(0, -7), -0.04)
	ci.draw_texture_rect(SKULL, Rect2(-size * 0.5, size), false, Color(1, 1, 1, al))
	# flecks flicked off it as it lands
	var rng := RandomNumberGenerator.new()
	rng.seed = 1711
	for i in 12:
		var a := rng.randf() * TAU
		var dd := 52.0 + rng.randf() * 22.0
		var rr := 1.4 + rng.randf() * 3.0
		var c := Vector2(cos(a) * dd * 0.85, sin(a) * dd) * sc
		var pts := PackedVector2Array()
		for j in 10:
			var b := TAU * j / 10.0
			pts.append(c + Vector2(cos(b) * rr * 1.8, sin(b) * rr).rotated(a))
		ci.draw_colored_polygon(pts, Color(SKULL_RED, al))
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


## the red ink thrown off a portrait: drops that fly, fall and shrink away, stretched along their flight
func _draw() -> void:
	for dr in _drops:
		var k: float = 1.0 - dr[4] / dr[3]
		var v: Vector2 = dr[1]
		var st := 1.0 + minf(2.2, v.length() / 260.0)
		var r: float = dr[2] * k
		draw_set_transform(dr[0], v.angle(), Vector2(st, 1.0))
		draw_circle(Vector2.ZERO, r, SKULL_RED)
	draw_set_transform_matrix(Transform2D.IDENTITY)


## the frame: one loaded dry-brush stroke laid round the portrait, a bold start, the tail lapping over it, then the brush runs
## dry and splinters into broken hairlines with a few flecks flicked off the end. [[polygon, alpha], ...] (built once)
static func _ring(seed: int) -> Array:
	var rr := RandomNumberGenerator.new()
	rr.seed = seed
	var out := []
	var a0 := -2.6 + rr.randf() * 0.5
	var sweep := TAU + 0.5
	var pts := PackedVector2Array()
	for i in 33:
		var t := i / 32.0
		var a := a0 + sweep * t
		var rad := R + sin(t * 9.0 + seed) * 0.6 + t * 1.4
		pts.append(Vector2(cos(a), sin(a)) * rad)
	out.append([Ink.brush_path(pts, 7.5, 0.04, 0.4, 0.9, seed), 1.0])
	var inner := PackedVector2Array()   # a pale second pass just inside, like the brush dragged round twice
	for i in 25:
		var a := a0 + 1.4 + 3.6 * i / 24.0
		inner.append(Vector2(cos(a), sin(a)) * (R - 4.5))
	out.append([Ink.brush_path(inner, 2.6, 0.2, 0.5, 0.4, seed + 3), 0.22])
	var at := a0 + sweep
	for k in 7:
		var off := (k - 3) * 1.1 + (rr.randf() - 0.5) * 0.6
		var s0 := at - 0.7 - rr.randf() * 0.35
		var e0 := at + 0.05 + rr.randf() * 0.32
		var a := s0
		while a < e0:
			var e := minf(e0, a + 0.1 + rr.randf() * 0.3)
			var q := PackedVector2Array()
			for j in 5:
				var aa := a + (e - a) * j / 4.0
				var fan := 0.5 + maxf(0.0, aa - (at - 0.3)) * 1.1   # the hairlines fan out as the stroke dies
				q.append(Vector2(cos(aa), sin(aa)) * (R + 1.4 + off * fan))
			out.append([Ink.brush_path(q, 0.8 + rr.randf() * 0.9, 0.15, 0.5, 0.2, seed + k * 13 + roundi(a * 100.0)), 0.92])
			a = e + 0.03 + rr.randf() * 0.13
	for k in 3:   # flecks flicked off the end
		var a := at + 0.25 + rr.randf() * 0.3
		var rad := R + 1.4 + (rr.randf() - 0.5) * 4.0
		var c := Vector2(cos(a), sin(a)) * rad
		out.append([_circle(0.7 + rr.randf() * 0.9, 8, c), 0.85])
	return out


static func _circle(r: float, n: int, c := Vector2.ZERO) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


static func _shift(poly: PackedVector2Array, d: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in poly:
		out.append(q + d)
	return out
