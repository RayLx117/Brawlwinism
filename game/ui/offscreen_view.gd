extends Node2D
## Off-screen bubbles (cosmetic, fixed on the screen; never touches the sim). When a fighter is out of the camera's view
## (recovering past the hidden camera edge, or launched), a bubble at the edge of the screen shows a small copy of them, live,
## with an ink point aimed at where they are, like Brawlhalla's. It shrinks the further out they are, and its ink runs red as
## they near the knock-out line. Each bubble: a paper disc washed in the fighter's colour that clips the small copy, then a
## thick-thin brush ring with the point on top.

const Ink = preload("res://art/ink.gd")
const Stage = preload("res://stages/stage.gd")

const GW := 1280.0
const GH := 720.0
const R_NEAR := 44.0     # bubble radius (screen px) just off the screen...
const R_FAR := 30.0      # ...and right at the knock-out line
const MARGIN := 16.0     # px between the bubble (with its point) and the screen's edge
const MINI := 0.56       # the small copy's size at R_NEAR (it shrinks with the bubble)
const POINT := 13.0      # how far the point sticks out past the ring
const POP := 0.14        # s: a new bubble pops up this fast (and away as fast)
const RING := 3.2        # the ring's width on the lit side (up-left)...
const RING_HEAVY := 6.0  # ...and on the shadow side (down-right), like the fighters' outlines

var sim: Dictionary
var camera: RefCounted        # stages/camera_view.gd
var fighter_view: Node2D
var map: Dictionary
var _slots := {}              # fighter id -> { node, mask, mini, ring, t, at, r, sm, dir, k, c }


func _process(delta: float) -> void:
	if sim.is_empty():
		return
	for f in sim.fighters:
		var slot := _slot(f.id)
		var b := _place(f)
		if b.is_empty():
			slot.t = maxf(0.0, slot.t - delta)
		else:
			slot.merge(b, true)
			slot.t = minf(POP, slot.t + delta)
		var node: Node2D = slot.node
		node.visible = slot.t > 0.0 and slot.has("at")
		if not node.visible:
			continue
		var u: float = slot.t / POP
		var pop := 1.0 + 2.2 * pow(u - 1.0, 3.0) + 1.2 * pow(u - 1.0, 2.0)   # an ease that overshoots a touch, then settles
		node.position = slot.at
		node.scale = Vector2.ONE * maxf(0.01, pop)
		for k in ["mask", "mini", "ring"]:
			(slot[k] as CanvasItem).queue_redraw()


## where fighter f's bubble goes this frame, or {} if they're in view (or out of the match)
func _place(f: Dictionary) -> Dictionary:
	if not fighter_view._drawn.has(f.id):
		return {}
	var c: Vector2 = fighter_view._drawn[f.id][1]
	var view: Rect2 = camera.view
	var body: Rect2 = f.box   # the body's bounds (sim frame), moved to where it's drawn this frame
	if body.size.x < 10.0 or body.size.y < 10.0:   # (not built yet: before the first frame)
		return {}
	if f.R.has("centre"):
		body.position += c - (f.R.centre as Vector2)
	if view.intersects(body.grow(-4.0)):   # some of them still shows
		return {}
	# how far out: 0 at the camera edge, 1 at the knock-out line (whichever side they're nearest to leaving by)
	var box := Stage.camera_box(map)
	var ko := Stage.blast_box(map)
	var k := 0.0
	if c.x < box.position.x:
		k = maxf(k, (box.position.x - c.x) / (box.position.x - ko.position.x))
	if c.x > box.end.x:
		k = maxf(k, (c.x - box.end.x) / (ko.end.x - box.end.x))
	if c.y < box.position.y:
		k = maxf(k, (box.position.y - c.y) / (box.position.y - ko.position.y))
	if c.y > box.end.y:
		k = maxf(k, (c.y - box.end.y) / (ko.end.y - box.end.y))
	k = clampf(k, 0.0, 1.0)
	var r := lerpf(R_NEAR, R_FAR, k)
	var z := GW / view.size.x
	var s := (c - view.position) * z   # where they are, in screen px (off the screen)
	var room := r + POINT * 0.5 + MARGIN
	var at := Vector2(clampf(s.x, room, GW - room), clampf(s.y, room, GH - room))
	return { "at": at, "r": r, "sm": MINI * r / R_NEAR, "dir": (s - at).normalized(), "k": k, "c": c }


func _slot(id: int) -> Dictionary:
	if _slots.has(id):
		return _slots[id]
	var slot := { "t": 0.0 }
	var node := Node2D.new()
	var mask := Node2D.new()
	mask.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW   # the small copy is cut to the disc
	var mini := Node2D.new()
	mini.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED   # (the stain and brush textures tile, as on the fighter_view)
	mini.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var ring := Node2D.new()
	mask.add_child(mini)
	node.add_child(mask)
	node.add_child(ring)
	add_child(node)
	node.visible = false
	slot.merge({ "node": node, "mask": mask, "mini": mini, "ring": ring })
	mask.draw.connect(func(): _draw_disc(mask, id, slot))
	mini.draw.connect(func(): _draw_mini(mini, id, slot))
	ring.draw.connect(func(): _draw_ring(ring, slot))
	_slots[id] = slot
	return slot


## the paper disc, washed in the fighter's colour
func _draw_disc(ci: CanvasItem, id: int, slot: Dictionary) -> void:
	if not slot.has("r"):
		return
	var r: float = slot.r
	var pts := _circle(r + 0.5, 40)
	ci.draw_colored_polygon(pts, Ink.PAPER)
	var col: Color = fighter_view.tint(id) if fighter_view != null else Ink.PLAYER[id % 4]
	ci.draw_colored_polygon(pts, Color(col, 0.22))


## the small copy of the fighter, live, centred in the disc
func _draw_mini(ci: CanvasItem, id: int, slot: Dictionary) -> void:
	if not slot.has("c"):
		return
	for f in sim.fighters:
		if f.id == id:
			var sm: float = slot.sm
			var c: Vector2 = slot.c
			fighter_view.draw_fighter(ci, f, Transform2D(0.0, Vector2(sm, sm), 0.0, -c * sm + Vector2(0, 6.0 * sm)), sm)


## the ring: one hand-brushed stroke round the disc (an ensō), heavy on the shadow side, tapering in where it starts and
## splintering into bristle hairs where it ends, with a gap on the lit side (up-left); then a brush flick aimed at the fighter.
## The ink runs red near the knock-out line.
func _draw_ring(ci: CanvasItem, slot: Dictionary) -> void:
	if not slot.has("r"):
		return
	var r: float = slot.r
	var dir: Vector2 = slot.dir
	var ink := Ink.INK.lerp(Ink.RED, smoothstep(0.45, 1.0, slot.k))
	var n := 56
	var a0 := -2.45            # the stroke starts just past the top-left...
	var sweep := TAU * 0.93    # ...and runs clockwise almost all the way round
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in n + 1:
		var t := float(i) / n
		var u := Vector2.from_angle(a0 + sweep * t)
		var heavy := 0.5 + 0.5 * u.dot(Vector2(0.71, 0.71))   # 1 down-right, 0 up-left
		var w := lerpf(RING, RING_HEAVY, heavy * heavy)
		w *= minf(1.0, pow(t / 0.1, 0.6)) * minf(1.0, pow((1.0 - t) / 0.2, 0.8) + 0.12)   # taper in, thin out to the tail
		var wob := 0.35 * sin(t * 37.0) + 0.25 * sin(t * 83.0 + 1.3)                   # a hand's wobble (fixed: no flicker)
		outer.append(u * (r + w * 0.55 + wob))
		inner.append(u * (r - w * 0.45 + wob * 0.5))
	var band := outer.duplicate()
	for i in range(n, -1, -1):
		band.append(inner[i])
	Ink.fill(ci, band, ink)
	# the tail splinters: a few fine hairs run on past the end of the stroke, each a little shorter
	for h in [[-1.2, 0.07, 0.9], [0.0, 0.11, 0.8], [1.3, 0.05, 0.7], [2.2, 0.035, 0.6]]:
		var pts := PackedVector2Array()
		for j in 7:
			var t2: float = 0.9 + (float(h[1]) / 0.93 + 0.1) * j / 6.0
			pts.append(Vector2.from_angle(a0 + sweep * t2) * (r + float(h[0]) * 0.7))
		ci.draw_polyline(pts, Color(ink, float(h[2])), 0.8, true)
	# the point: a brush flick leaving the ring toward the fighter, its sides curving in to a sharp tip
	var side := dir.orthogonal()
	var base := 0.42 * r
	var tip := dir * (r + POINT)
	var flick := PackedVector2Array()
	for j in 9:
		var t3 := float(j) / 8.0
		flick.append(dir * lerpf(r * 0.9, r + POINT, t3) + side * base * pow(1.0 - t3, 1.7))
	for j in range(7, -1, -1):
		var t3 := float(j) / 8.0
		flick.append(dir * lerpf(r * 0.9, r + POINT, t3) - side * base * pow(1.0 - t3, 1.7))
	Ink.fill(ci, flick, ink)


static func _circle(r: float, n: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		pts.append(Vector2(cos(a), sin(a)) * r)
	return pts
