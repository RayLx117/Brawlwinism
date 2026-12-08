extends Node2D
## Draws the fighters from the sim (never changes it): every part as a brush outline, a watercolour stain fill nudged toward the
## light, and dry-brush shading on the side away from the light, in the prototype's order (back arm, legs, torso, head, front arm).
## Between sim frames the bones are interpolated, so motion stays smooth on any refresh rate.

const Rig = preload("res://core/rig.gd")
const Moves = preload("res://core/moves.gd")
const Ink = preload("res://view/ink.gd")
const Tex = preload("res://view/textures.gd")

const S := Rig.S
const STROKE := 3.0          # the outline's width (rig units)
const LIGHT := Vector2(-0.8, -0.8) * S   # the fill is nudged this way (world px): toward the light, up and left
const TILE := 82.0           # rig units per tile of the stain texture
const BACK_TINT := Color(0.8, 0.77, 0.74)   # parts on the far side of the body are a shade darker
const FLASH_FRAMES := 5      # a hit: the body flashes...
const SHAKE_FRAMES := 9      # ...and shudders
const BORDER := 3.2          # px: the solid ink border round the whole silhouette

var sim: Dictionary
var alpha := 1.0             # how far between the last two sim frames to draw
var show_boxes := false

var _stain := []             # per fighter: [body, head]
var _brush: ImageTexture
var _fx := {}                # per fighter id: cosmetic timers { flash, shake, shake_dir, parry_flash }


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_brush = Tex.dry_brush(5)
	for i in 4:
		_stain.append([Tex.stain(Ink.PLAYER[i], 7 + 13 * i), Tex.stain(Ink.PLAYER[i], 11 + 13 * i, true)])


## called once per sim frame with that frame's events
func on_events(events: Array) -> void:
	for e in events:
		match e.type:
			"hit":
				var fx := _fx_of(e.f)
				fx.flash = FLASH_FRAMES
				fx.shake = SHAKE_FRAMES + (6 if e.kill else 0)
				fx.shake_dir = Vector2(e.dir, 0)
			"parried":
				_fx_of(e.f).parry_flash = 10
	for id in _fx:
		var fx: Dictionary = _fx[id]
		for k in ["flash", "shake", "parry_flash"]:
			fx[k] = maxi(0, fx[k] - 1)


func _fx_of(id: int) -> Dictionary:
	if not _fx.has(id):
		_fx[id] = { "flash": 0, "shake": 0, "shake_dir": Vector2.ZERO, "parry_flash": 0 }
	return _fx[id]


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if sim.is_empty():
		return
	for f in sim.fighters:
		if f.st == "dead" or f.R.is_empty():
			continue
		_draw_fighter(f)
	if show_boxes:
		for f in sim.fighters:
			if f.st != "dead":
				_draw_boxes(f)
	draw_set_transform_matrix(Transform2D.IDENTITY)


# ---------------------------------------------------------------- a fighter
func _bones(f: Dictionary) -> Dictionary:
	var R: Dictionary = f.R
	var P: Dictionary = f.R_prev
	var out := {}
	var shake := Vector2.ZERO
	var fx := _fx_of(f.id)
	if fx.shake > 0:   # a hit shudders the body along the hit, dying away
		var k := float(fx.shake) / SHAKE_FRAMES
		shake = Vector2(fx.shake_dir.x * 3.5 * k * (1.0 if fx.shake % 2 == 0 else -1.0), 0.8 * k * (1.0 if fx.shake % 4 < 2 else -1.0))
	for bone in Rig.BONE_PARTS:
		var m: Transform2D = R[bone]
		if alpha < 0.999 and P.has(bone) and signf(P[bone].determinant()) == signf(m.determinant()):
			m = (P[bone] as Transform2D).interpolate_with(m, alpha)
		m.origin += shake
		out[bone] = m
	return out


func _draw_fighter(f: Dictionary) -> void:
	var B := _bones(f)
	var st: Array = _stain[f.id % _stain.size()]
	var mv: Dictionary = Moves.MOVES.get(f.move, {}) if f.st == "attack" else {}
	var parry: bool = f.st == "parry" or f.st == "parrylock"
	var cross_front: bool = parry or (not mv.is_empty() and mv.hitbox[0][0] == "ba" and f.mt >= 2 and f.mt < Moves.total(mv) - 3)
	var kick_front: bool = not mv.is_empty() and mv.get("rear_front", false) and f.mt >= 5 and f.mt < Moves.total(mv) - 7
	var fx := _fx_of(f.id)
	var ink := Ink.INK
	var wash := 0.0   # white wash over the body (the parry), or the hit flash
	if f.st == "parry":
		wash = 0.55
	if fx.flash > 0:
		wash = maxf(wash, 0.85 * fx.flash / FLASH_FRAMES)
	var order := []   # [bone, part, back]
	if not cross_front:
		order.append_array([["ba_up", "upper_arm", true], ["ba_lo", "forearm", true]])
	for side in [["b", true], ["f", false]]:
		if side[0] == "b" and kick_front:
			continue
		order.append_array([[side[0] + "l_up", "upper_leg", side[1]], [side[0] + "l_ft", "foot", side[1]], [side[0] + "l_lo", "lower_leg", side[1]]])
	order.append(["torso", "torso", false])
	if kick_front:
		order.append_array([["bl_up", "upper_leg", false], ["bl_ft", "foot", false], ["bl_lo", "lower_leg", false]])
	order.append(["head", "head", false])
	if cross_front:
		order.append_array([["ba_up", "upper_arm", false], ["ba_lo", "forearm", false]])
	order.append_array([["fa_up", "upper_arm", false], ["fa_lo", "forearm", false]])
	# the ink border: every part's silhouette grown a little and filled with ink, under the parts, so together they outline
	# the whole body in one unbroken line
	draw_set_transform_matrix(Transform2D.IDENTITY)
	for o in order:
		var m: Transform2D = B[o[0]]
		for piece in Geometry2D.offset_polygon(m * (Rig.PARTS[o[1]].fill as PackedVector2Array), BORDER, Geometry2D.JOIN_ROUND):
			Ink.fill(self, piece, ink, 1.2)
	for o in order:
		var tex: Texture2D = st[1] if o[1] == "head" else st[0]
		_draw_part(Rig.PARTS[o[1]], B[o[0]], o[2], tex, ink, wash)
	draw_set_transform_matrix(Transform2D.IDENTITY)


## fill nudged toward the light over the brush outline (so the outline reads thick on the shadow side, thin on the lit side),
## then dry-brush shading on the side away from the light with a solid ink core hugging that edge
func _draw_part(part: Dictionary, m: Transform2D, back: bool, tex: Texture2D, ink: Color, wash: float) -> void:
	draw_set_transform_matrix(m)
	var inv := m.affine_inverse()
	var o := inv.basis_xform(LIGHT)
	var h := inv.basis_xform(Vector2(-part.shade * 0.8, -part.shade) * S)
	for sp in part.ink:
		var pts: PackedVector2Array = sp[0]
		if sp[1]:
			pts = pts.duplicate()
			pts.append(pts[0])
		draw_polyline(pts, ink, STROKE, true)
		for p in [pts[0], pts[pts.size() - 1]]:   # round caps
			draw_circle(p, STROKE * 0.5, ink)
	var fill: PackedVector2Array = part.fill
	var lit := PackedVector2Array()
	var uvs := PackedVector2Array()
	for p in fill:
		lit.append(p + o)
		uvs.append((p + o) / TILE)
	var tint := BACK_TINT if back else Color.WHITE
	draw_colored_polygon(lit, tint, uvs, tex)
	var shade_band := Geometry2D.clip_polygons(lit, _shift(lit, h))
	var core_band := Geometry2D.clip_polygons(lit, _shift(lit, h * 0.32))
	var bt := Transform2D(0.0, Vector2.ZERO)
	for piece in shade_band:
		if Geometry2D.is_polygon_clockwise(piece) != Geometry2D.is_polygon_clockwise(lit):
			continue   # (a hole: never for these shapes, but never fill one)
		draw_colored_polygon(piece, Color(ink, 0.2))
		var buv := PackedVector2Array()
		for p in piece:
			buv.append(bt * (p / 40.0))
		draw_colored_polygon(piece, Color(ink, 0.55), buv, _brush)
	for piece in core_band:
		if Geometry2D.is_polygon_clockwise(piece) != Geometry2D.is_polygon_clockwise(lit):
			continue
		draw_colored_polygon(piece, ink)
	for d in part.deco:
		draw_colored_polygon(d, ink)
	for t in part.thin:
		draw_polyline(t, ink, 1.5, true)
	if wash > 0.0:
		var w := lit.duplicate()
		draw_colored_polygon(w, Color(1, 1, 1, wash))


static func _shift(poly: PackedVector2Array, d: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(poly.size())
	for i in poly.size():
		out[i] = poly[i] + d
	return out


# ---------------------------------------------------------------- debug: hurtboxes and live hitboxes (H)
func _draw_boxes(f: Dictionary) -> void:
	for s in Rig.hurt_shapes(f.R):
		var m: Transform2D = (s[0] as Transform2D).affine_inverse()
		var e: Array = s[1]
		draw_set_transform_matrix(m)
		var pts := PackedVector2Array()
		for i in 25:
			var a := TAU * i / 24.0
			pts.append(Vector2(e[0] + cos(a) * e[2], e[1] + sin(a) * e[3]))
		draw_polyline(pts, Color(0.2, 0.45, 0.85, 0.8), 1.0, true)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	for c in f.hit:
		var a: Vector2 = c[0]
		var b: Vector2 = c[1]
		var r: float = c[2]
		draw_line(a, b, Color(0.85, 0.15, 0.1, 0.45), r * 2.0, true)
		draw_circle(a, r, Color(0.85, 0.15, 0.1, 0.45))
		draw_circle(b, r, Color(0.85, 0.15, 0.1, 0.45))
