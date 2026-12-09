extends Node2D
## Draws the fighters from the sim (never changes it): every part as a brush outline, a watercolour stain fill nudged toward the
## light, and dry-brush shading on the side away from the light, in the prototype's order (back arm, legs, hips > abdomen > chest, head, front arm).
## Between sim frames the bones are interpolated, so motion stays smooth on any refresh rate.

const Rig = preload("res://characters/rig.gd")
const Moves = preload("res://weapons/fists/moves.gd")
const Ink = preload("res://art/ink.gd")
const Tex = preload("res://art/textures.gd")
const Goo = preload("res://characters/fighter/goo.gd")
const Stage = preload("res://stages/stage.gd")

const S := Rig.S
const STROKE := 3.0          # the outline's width (rig units)
const LIGHT := Vector2(-0.8, -0.8) * S   # the fill is nudged this way (world px): toward the light, up and left
const TILE := 82.0           # rig units per tile of the stain texture
const BACK_TINT := Color(0.8, 0.77, 0.74)   # parts on the far side of the body are a shade darker
const FLASH_FRAMES := 5      # a hit: the body flashes...
const SHAKE_FRAMES := 9      # ...and shudders
const BRUSH_ANGLE := { "chest": -62.0, "abdomen": -62.0, "hips": -62.0, "head": 24.0, "foot": 4.0 }   # degrees: the bristles' direction in each part (limbs 90)
const BRUSH_TILE := 38.4     # rig units per tile of the dry-brush texture
const WASH := 0.22           # the soft ink wash under the bristles

var sim: Dictionary
var alpha := 1.0             # how far between the last two sim frames to draw
var show_boxes := false

var _stain := []             # per fighter: [body, head]
var _brush: CanvasTexture    # sampled without mipmaps, so the bristles stay crisp and gritty instead of blurring grey
var _goo := {}               # per fighter id: its liquid-ink border
var _drawn := {}             # per fighter id: [bones, centre] as drawn this frame
var _fx := {}                # per fighter id: cosmetic timers { flash, shake, shake_dir, parry_flash }
var _trail := {}             # per fighter id: the air dash's ink streak, [[centre, age in sim frames], ...] oldest first


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_brush = CanvasTexture.new()
	_brush.diffuse_texture = Tex.dry_brush(5)
	_brush.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_brush.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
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
	for f in sim.fighters:   # the air dash's streak: a point a frame while it lasts; they dry out a few frames later
		var tr: Array = _trail.get(f.id, [])
		for pt in tr:
			pt[1] += 1
		while not tr.is_empty() and tr[0][1] > TRAIL_LIFE:
			tr.pop_front()
		if f.st == "airdash" and not f.R.is_empty():
			tr.append([f.R.centre, 0])
		if tr.is_empty():
			_trail.erase(f.id)
		else:
			_trail[f.id] = tr
	for id in _fx:
		var fx: Dictionary = _fx[id]
		for k in ["flash", "shake", "parry_flash"]:
			fx[k] = maxi(0, fx[k] - 1)


func _fx_of(id: int) -> Dictionary:
	if not _fx.has(id):
		_fx[id] = { "flash": 0, "shake": 0, "shake_dir": Vector2.ZERO, "parry_flash": 0 }
	return _fx[id]


func _process(delta: float) -> void:
	_drawn.clear()
	if not sim.is_empty():
		for f in sim.fighters:
			if f.st == "dead" or f.R.is_empty():
				_goo.erase(f.id)   # back from a KO with fresh ink
				continue
			var B := _bones(f)
			var c: Vector2 = f.R.centre
			if alpha < 0.999 and f.R_prev.has("centre"):
				c = (f.R_prev.centre as Vector2).lerp(c, alpha)
			if not _goo.has(f.id):
				_goo[f.id] = Goo.new()
			_goo[f.id].update(B, c, Vector2(f.vx, f.vy), f.facing, minf(delta, 0.05))
			_drawn[f.id] = [B, c]
	queue_redraw()


func _draw() -> void:
	if sim.is_empty():
		return
	for f in sim.fighters:
		if _drawn.has(f.id):
			_contact_shadow(f)
	for f in sim.fighters:
		if _trail.has(f.id):
			_draw_trail(f)
	for f in sim.fighters:
		if _drawn.has(f.id):
			draw_fighter(self, f)
	if show_boxes:
		for f in sim.fighters:
			if f.st != "dead":
				_draw_boxes(f)
	draw_set_transform_matrix(Transform2D.IDENTITY)


# ---------------------------------------------------------------- the air dash's streak
## a dry-brush stroke laid down behind the dash: thick and dark at the fighter, splitting into hairs and thinning to nothing at
## the tail, and drying out from the tail once the dash is over
const TRAIL_LIFE := 14       # sim frames a point of the streak lasts
const TRAIL_W := 14.0        # half-width at its fullest (px)

func _draw_trail(f: Dictionary) -> void:
	var tr: Array = _trail[f.id]
	var pts := PackedVector2Array()
	var life := PackedFloat32Array()
	for pt in tr:
		pts.append(pt[0])
		life.append(1.0 - float(pt[1]) / TRAIL_LIFE)
	if f.st == "airdash" and _drawn.has(f.id):   # the head of the stroke stays with the fighter as drawn this frame
		pts.append(_drawn[f.id][1])
		life.append(1.0)
	if pts.size() < 2:
		return
	pts = Ink.catmull(pts, 4)
	var n := pts.size()
	var lk := PackedFloat32Array()
	lk.resize(n)
	for i in n:   # life along the smoothed line
		var t := float(i) / (n - 1) * (life.size() - 1)
		lk[i] = lerpf(life[int(floor(t))], life[mini(life.size() - 1, int(floor(t)) + 1)], t - floor(t))
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var along := PackedFloat32Array()
	var widths := PackedFloat32Array()
	var run := 0.0
	for i in n:
		var d := (pts[mini(n - 1, i + 1)] - pts[maxi(0, i - 1)]).normalized()
		var nrm := Vector2(-d.y, d.x)
		var s := float(i) / (n - 1)                 # 0 at the tail, 1 at the fighter
		var w := TRAIL_W * pow(s, 0.35) * smoothstep(0.0, 0.6, lk[i]) * (1.0 - 0.3 * smoothstep(0.9, 1.0, s))
		if i > 0:
			run += pts[i].distance_to(pts[i - 1])
		widths.append(w)
		along.append(run)
		left.append(pts[i] + nrm * w)
		right.append(pts[i] - nrm * w)
	# a quad per step (no triangulating a whole outline, which a pointed tail or a sharp turn can break); the dry-brush grain
	# runs along the stroke at the same scale as the body's shading
	var grain := BRUSH_TILE * S
	for i in n - 1:
		if widths[i] + widths[i + 1] < 0.4:
			continue
		var q := PackedVector2Array([left[i], left[i + 1], right[i + 1], right[i]])
		var uv := PackedVector2Array([Vector2(along[i], widths[i]) / grain, Vector2(along[i + 1], widths[i + 1]) / grain,
			Vector2(along[i + 1], -widths[i + 1]) / grain, Vector2(along[i], -widths[i]) / grain])
		var core := PackedVector2Array([pts[i].lerp(left[i], 0.4), pts[i + 1].lerp(left[i + 1], 0.4),
			pts[i + 1].lerp(right[i + 1], 0.4), pts[i].lerp(right[i], 0.4)])
		# (draw_primitive takes a quad as it is: a pointed end or a zero-length step can't break it)
		draw_primitive(q, PackedColorArray([Color(Ink.INK, 0.16)]), PackedVector2Array())        # the wash
		draw_primitive(q, PackedColorArray([Color(Ink.INK, 0.95)]), uv, _brush)                   # the bristles' grit
		draw_primitive(core, PackedColorArray([Color(Ink.INK, 0.9 * lk[i + 1])]), PackedVector2Array())   # the loaded middle
	# the hairs: fine dry strokes along it at fixed offsets, each ending a little short of the last so the tail splinters
	for h in TRAIL_HAIRS:
		var line := PackedVector2Array()
		var from := int(float(h[1]) * (n - 1))
		for i in range(from, n):
			var d := (pts[mini(n - 1, i + 1)] - pts[maxi(0, i - 1)]).normalized()
			line.append(pts[i] + Vector2(-d.y, d.x) * widths[i] * float(h[0]))
		if line.size() >= 2:
			draw_polyline(line, Color(Ink.INK, 0.8 * lk[n - 1]), float(h[2]), true)

const TRAIL_HAIRS := [[1.3, 0.35, 1.3], [0.75, 0.12, 1.0], [-0.2, 0.05, 1.2], [-0.8, 0.2, 1.0], [-1.25, 0.45, 1.5]]   # [side, start, width]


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


## a soft shadow on the floor under a fighter, shrinking and fading as they rise
func _contact_shadow(f: Dictionary) -> void:
	var map := Stage.get_map(sim.map_id)
	var fy: float = map.floor[2]
	if f.x < map.floor[0] - 10.0 or f.x > map.floor[1] + 10.0 or f.y > fy + 1.0:
		return
	var sc := maxf(0.35, 1.0 - (fy - f.y) / 420.0)
	draw_set_transform(Vector2(f.x, fy + 3.0), 0.0, Vector2(30.0 * sc, 4.5 * sc))
	draw_circle(Vector2.ZERO, 1.0, Color8(40, 30, 20, int(56.0 * sc)))
	draw_set_transform_matrix(Transform2D.IDENTITY)


## draw fighter f as drawn this frame onto ci (this node, or the off-screen bubble), through the extra transform xf; k = how big
## that transform makes it (keeps the lit edge and the shading in proportion on a small copy)
func draw_fighter(ci: CanvasItem, f: Dictionary, xf := Transform2D.IDENTITY, k := 1.0) -> void:
	if not _drawn.has(f.id):
		return
	var B: Dictionary = _drawn[f.id][0]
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
		order.append_array([["ba_up", "upper_arm", true], ["ba_lo", "forearm", true], ["ba_hd", "hand", true]])
	if not kick_front:
		order.append_array([["bl_up", "upper_leg", true], ["bl_ft", "foot", true], ["bl_lo", "lower_leg", true]])
	order.append_array([["hips", "hips", false], ["abdomen", "abdomen", false], ["chest", "chest", false]])
	# the front leg sits in front of the hips: its thigh overlaps the abdomen's lower edge
	order.append_array([["fl_up", "upper_leg", false], ["fl_ft", "foot", false], ["fl_lo", "lower_leg", false]])
	if kick_front:
		order.append_array([["bl_up", "upper_leg", false], ["bl_ft", "foot", false], ["bl_lo", "lower_leg", false]])
	order.append(["head", "head", false])
	if cross_front:
		order.append_array([["ba_up", "upper_arm", false], ["ba_lo", "forearm", false], ["ba_hd", "hand", false]])
	order.append_array([["fa_up", "upper_arm", false], ["fa_lo", "forearm", false], ["fa_hd", "hand", false]])
	_goo[f.id].draw(ci, B, _drawn[f.id][1], ink, xf)   # the liquid-ink border, under the parts
	for o in order:
		var tex: Texture2D = st[1] if o[1] == "head" else st[0]
		_draw_part(ci, Rig.PARTS[o[1]], o[1], xf * B[o[0]], o[2], tex, ink, wash, k)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


## fill nudged toward the light over the brush outline (so the outline reads thick on the shadow side, thin on the lit side),
## then dry-brush shading on the side away from the light with a solid ink core hugging that edge
func _draw_part(ci: CanvasItem, part: Dictionary, part_id: String, m: Transform2D, back: bool, tex: Texture2D, ink: Color,
		wash: float, k := 1.0) -> void:
	ci.draw_set_transform_matrix(m)
	var inv := m.affine_inverse()
	var o := inv.basis_xform(LIGHT * k)
	var h := inv.basis_xform(Vector2(-part.shade * 0.8, -part.shade) * S * k)
	for sp in part.ink:
		var pts: PackedVector2Array = sp[0]
		if sp[1]:
			pts = pts.duplicate()
			pts.append(pts[0])
		ci.draw_polyline(pts, ink, STROKE, true)
		for p in [pts[0], pts[pts.size() - 1]]:   # round caps
			ci.draw_circle(p, STROKE * 0.5, ink)
	var fill: PackedVector2Array = part.fill
	var lit := PackedVector2Array()
	var uvs := PackedVector2Array()
	for p in fill:
		lit.append(p + o)
		uvs.append((p + o) / TILE)
	var tint := BACK_TINT if back else Color.WHITE
	ci.draw_colored_polygon(lit, tint, uvs, tex)
	var shade_band := Geometry2D.clip_polygons(lit, _shift(lit, h))
	var core_band := Geometry2D.clip_polygons(lit, _shift(lit, h * 0.32))
	var turn := -deg_to_rad(BRUSH_ANGLE.get(part_id, 90.0))   # the bristles run the same way through the part as it moves
	# (a shape minus a shifted copy of itself never has holes, so every piece is filled; the pieces' winding says nothing)
	for piece in shade_band:
		ci.draw_colored_polygon(piece, Color(ink, WASH))
		var buv := PackedVector2Array()
		for p in piece:
			buv.append((p - o).rotated(turn) / BRUSH_TILE)
		ci.draw_colored_polygon(piece, ink, buv, _brush)
	for piece in core_band:
		ci.draw_colored_polygon(piece, ink)
	for d in part.deco:
		ci.draw_colored_polygon(d, ink)
	for t in part.thin:
		ci.draw_polyline(t, ink, part.thin_w, true)
	for b in part.bristle:
		_bristle(ci, b, ink)
	if wash > 0.0:
		var w := lit.duplicate()
		ci.draw_colored_polygon(w, Color(1, 1, 1, wash))


## one dry-brush shading stroke: a few fine hairs side by side, each a little shorter than the last, so the tail splinters
## (fixed offsets, so the stroke never flickers)
const HAIRS := [   # [side offset, start cut, tail cut, width] in rig units
	[-1.35, 0.1, 0.0, 0.34], [-0.7, 0.0, 0.18, 0.3], [0.0, 0.05, 0.02, 0.36], [0.7, 0.0, 0.3, 0.28], [1.35, 0.15, 0.5, 0.24]]


func _bristle(ci: CanvasItem, pts: PackedVector2Array, ink: Color) -> void:
	var a := pts[0]
	var b := pts[pts.size() - 1]
	var d := b - a
	var n := Vector2(-d.y, d.x).normalized()
	var c := Color(ink, 0.85)
	for h in HAIRS:
		var o: Vector2 = n * float(h[0])
		ci.draw_line(a.lerp(b, float(h[1])) + o * 0.6, a.lerp(b, 1.0 - float(h[2])) + o, c, float(h[3]), true)


static func _shift(poly: PackedVector2Array, d: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(poly.size())
	for i in poly.size():
		out[i] = poly[i] + d
	return out


# ---------------------------------------------------------------- debug: hurtboxes and live hitboxes (H)
func _draw_boxes(f: Dictionary) -> void:
	var hurt := Color(0.2, 0.45, 0.85, 0.8) if f.st != "airdash" else Color(0.5, 0.5, 0.5, 0.25)   # greyed out: can't be hit
	for s in Rig.hurt_shapes(f.R):
		var m: Transform2D = (s[0] as Transform2D).affine_inverse()
		var e: Array = s[1]
		draw_set_transform_matrix(m)
		var pts := PackedVector2Array()
		for i in 25:
			var a := TAU * i / 24.0
			pts.append(Vector2(e[0] + cos(a) * e[2], e[1] + sin(a) * e[3]))
		draw_polyline(pts, hurt, 1.0, true)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	for c in f.hit:
		var a: Vector2 = c[0]
		var b: Vector2 = c[1]
		var r: float = c[2]
		draw_line(a, b, Color(0.85, 0.15, 0.1, 0.45), r * 2.0, true)
		draw_circle(a, r, Color(0.85, 0.15, 0.1, 0.45))
		draw_circle(b, r, Color(0.85, 0.15, 0.1, 0.45))
