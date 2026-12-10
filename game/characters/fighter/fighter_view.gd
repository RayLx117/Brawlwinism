extends Node2D
## Draws the fighters from the sim (never changes it): every part as a brush outline, a watercolour stain fill nudged toward the
## light, and dry-brush shading on the side away from the light, in the prototype's order (back arm, legs, hips > abdomen > chest, head, front arm).
## Between sim frames the bones are interpolated, so motion stays smooth on any refresh rate.

const Rig = preload("res://characters/rig.gd")
const Moves = preload("res://weapons/fists/moves.gd")
const Ink = preload("res://art/ink.gd")
const Tex = preload("res://art/textures.gd")
const Goo = preload("res://characters/fighter/goo.gd")
const Ragdoll = preload("res://animations/ragdoll.gd")
const Stage = preload("res://stages/stage.gd")
const Anim = preload("res://animations/fighter_anim.gd")
const State = preload("res://characters/fighter/state.gd")
const Sword = preload("res://weapons/sword/sword.gd")
const Effects = preload("res://cards/effects.gd")
const Plunge = preload("res://weapons/sword/plunge.gd")
const SWORD_TEX := preload("res://weapons/sword/sword.png")
const NoScopeView = preload("res://cards/no_scope_view.gd")
const Tuning = preload("res://core/tuning.gd")
const T_F_PARRY := float(Tuning.PARRY_COOLDOWN * 60.0)
const T_F_AIR := float(Tuning.AIR_DASH_COOLDOWN * 60.0)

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
var _ghosts := {}            # per fighter id: the air dodge's ink ghosts { hist: [[bones, centre], ...], live, dry }
var _ghost_layers := {}      # per fighter id: one CanvasGroup per ghost (so each fades as one wash, not limb by limb)
var _fx := {}                # per fighter id: cosmetic timers { flash, shake, shake_dir, parry_flash }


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
	for f in sim.fighters:   # the dodge's ink ghosts: a snapshot of the body each frame of the dodge; they dry out after it
		var g: Dictionary = _ghosts.get(f.id, {})
		if f.st == "airdash" and not f.R.is_empty():
			if g.is_empty() or not g.live:
				g = { "hist": [], "live": true, "dry": 0 }
			var snap := {}
			for bone in Rig.BONE_PARTS:
				snap[bone] = f.R[bone]
			g.hist.append([snap, f.R.centre])
			if g.hist.size() > GHOST_LAG[-1] + 1:
				g.hist.pop_front()
			_ghosts[f.id] = g
		elif not g.is_empty():
			g.live = false
			g.dry += 1
			if g.dry > GHOST_DRY:
				_ghosts.erase(f.id)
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
			var goo = _goo[f.id]
			goo.update(B, c, Vector2(f.vx, f.vy), f.facing, minf(delta, 0.05))
			goo.drips(B, c, Vector2(f.vx, f.vy), minf(delta, 0.05), Stage.get_map(sim.map_id), clampf(float(f.damage) / Ragdoll.MAX_DAMAGE, 0.0, 1.0))
			var inv := 1.0 if f.st == "ragdoll" else 0.0   # can't be hit: the shimmer fades in fast and out faster
			goo.inv_k = move_toward(goo.inv_k, inv, minf(delta, 0.05) * (8.0 if inv > goo.inv_k else 14.0))
			_drawn[f.id] = [B, c]
		_update_ghost_layers()
	queue_redraw()


func _draw() -> void:
	if sim.is_empty():
		return
	for f in sim.fighters:
		if _drawn.has(f.id):
			_contact_shadow(f)
	for id in _goo:
		_goo[id].draw_drops(self)   # ink dripped and flung off the goo border
	for f in sim.fighters:
		if _drawn.has(f.id) and f.st == "airdash":
			_ink_wheel(f)
		elif _drawn.has(f.id) and f.st == "chase":
			_chase_hairs(f)
	for pass_pinned in [true, false]:   # anyone run through on a blade first: the blade shows through them
		for f in sim.fighters:
			if _drawn.has(f.id) and (f.st == "pinned") == pass_pinned:
				draw_fighter(self, f)
	for f in sim.fighters:
		if _drawn.has(f.id):
			_cooldowns(f)
	if show_boxes:
		for f in sim.fighters:
			if f.st != "dead":
				_draw_boxes(f)
	draw_set_transform_matrix(Transform2D.IDENTITY)


# ---------------------------------------------------------------- cooldowns over the head (prototype drawCooldown)
## The parry's cooldown: a small ink ring over the head that closes clockwise from the top as it recharges, and a pop (the
## ring swelling out and fading) when it's ready. The air dash's: a thin ring round it the same way.
const CD_UP := 30.0          # rig units over the head's centre (straight up on the screen, whatever the head is doing)
const CD_PARRY_R := 7.0      # px
const DAZE_UP := 16.0        # rig units over the head's centre: the dazed dots
const CD_AIR_R := 11.5       # px

func _cooldowns(f: Dictionary) -> void:
	var B: Dictionary = _drawn[f.id][0]
	var c: Vector2 = (B.head as Transform2D) * Vector2(2, -20) + Vector2(0, -CD_UP * S)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	if f.st in ["parried", "hitstun"] and f.stun > 0:   # dazed: three ink dots circling the head (prototype)
		var hc: Vector2 = (B.head as Transform2D) * Vector2(2, -20) + Vector2(0, -DAZE_UP * S)
		var k := minf(1.0, float(f.stun) / 6.0)
		var t := float(sim.frame) / 60.0
		for i in 3:
			var a := t * 9.0 + i * TAU / 3.0
			draw_circle(hc + Vector2(cos(a) * 17.0, sin(a) * 5.0), 3.2 * (0.7 + 0.3 * sin(a)), Color(Ink.INK, 0.85 * k), true, -1.0, true)
	if f.airdash_cd > 0:
		var p := 1.0 - float(f.airdash_cd) / T_F_AIR
		draw_arc(c, CD_AIR_R, 0.0, TAU, 32, Color(Ink.INK, 0.14), 1.6, true)
		draw_arc(c, CD_AIR_R, -PI / 2, -PI / 2 + p * TAU, maxi(4, int(32 * p)), Color(Ink.INK, 0.7), 1.6, true)
	elif f.airdash_ready > 0:
		var q := float(f.airdash_ready) / State.PARRY_READY
		draw_arc(c, CD_AIR_R + 7.0 * (1.0 - q), 0.0, TAU, 32, Color(Ink.INK, 0.8 * q), 1.6 * q + 0.4, true)
	if f.parry_cd > 0 and f.st != "parry":
		var p := 1.0 - float(f.parry_cd) / T_F_PARRY
		draw_arc(c, CD_PARRY_R, 0.0, TAU, 24, Color(Ink.INK, 0.18), 3.0, true)
		draw_arc(c, CD_PARRY_R, -PI / 2, -PI / 2 + p * TAU, maxi(4, int(24 * p)), Color(Ink.INK, 0.8), 3.0, true)
	elif f.parry_ready > 0:
		var q := float(f.parry_ready) / State.PARRY_READY
		draw_arc(c, CD_PARRY_R + 6.0 * (1.0 - q), 0.0, TAU, 24, Color(Ink.INK, q), 3.0 * q + 0.5, true)


# ---------------------------------------------------------------- the air dodge's ink wheel
## The ink roll (fighter_anim.gd ROLL_*) wheels a crescent of wet ink round the balled-up body: fat at its leading tip, just
## ahead of the turn, tapering back round behind it, with a thinner echo inside; speed hairs stream back along the dodge.
## It whips out at once and dries away as the body opens out of the roll.
const WHEEL_R := 36.0        # px from the body's centre to the crescent
const WHEEL_W := 19.0        # px across at its fattest
const WHEEL_SPAN := 230.0    # degrees it reaches back round from the tip
const WHEEL_LEAD := 0.15     # half-turns the tip runs ahead of the body's turn
const WHEEL_HAIRS := [[-14.0, 70.0, 4.0], [2.0, 95.0, 5.0], [16.0, 60.0, 3.0]]   # speed hairs: [px off the line, length, width]

func _ink_wheel(f: Dictionary) -> void:
	var n := float(State.F_AIR_DASH)
	var u := clampf(1.0 - (f.dash_t + 1.0 - alpha) / n, 0.0, 1.0)
	var grow := smoothstep(0.0, 0.25, u)
	var dry := 1.0 - smoothstep(Anim.ROLL_OPEN[0], 1.0, u)
	if dry <= 0.0:
		return
	var c: Vector2 = _drawn[f.id][1]
	var face := float(f.facing)
	var turn := TAU * Anim.roll_turn(u)
	var head := turn - PI / 2.0 + PI * WHEEL_LEAD   # facing right; mirrored below when facing left
	var span := deg_to_rad(WHEEL_SPAN) * (0.35 + 0.65 * grow)
	for ring in [[WHEEL_R, WHEEL_W, 0.0, 1.0, 0.95, 0.45], [WHEEL_R - 11.0, WHEEL_W * 0.32, 0.6, 0.75, 0.7, 0.3]]:
		var pts := PackedVector2Array()
		var ws := []
		var m := 26
		var a0: float = head - float(ring[2])
		var a1: float = head - span * float(ring[3])
		for j in m + 1:
			var t := float(j) / m
			var v := Vector2.from_angle(lerpf(a0, a1, t)) * float(ring[0])
			pts.append(c + Vector2(v.x * face, v.y))
			var w: float = ring[1] * pow(1.0 - t, 0.75) * sin(PI * 0.5 * minf(1.0, t * 7.0 + 0.2))
			if ring[2] > 0.0:
				w = ring[1] * sin(PI * t)
			ws.append(w * dry)
		_stroke(self, pts, ws, float(ring[4]) * dry, float(ring[5]))
	var d := (f.dash_v as Vector2).normalized()
	var side := Vector2(-d.y, d.x)
	var reach := sqrt(1.0 - u) * dry
	for h in WHEEL_HAIRS:
		var a: Vector2 = c - d * (WHEEL_R - 2.0) + side * float(h[0])
		var l: float = float(h[1]) * reach
		_stroke(self, PackedVector2Array([a, a - d * l * 0.5, a - d * l]), [h[2] * dry, h[2] * 0.7 * dry, 0.0], 0.8 * dry, 0.0)


## the chase dash: only speed hairs streaming back along it (no wheel, no ghosts: those mean the dodge, and this can be hit)
func _chase_hairs(f: Dictionary) -> void:
	var n := float(State.F_CHASE)
	var u := clampf(1.0 - (f.dash_t + 1.0 - alpha) / n, 0.0, 1.0)
	var k := sqrt(1.0 - u) * smoothstep(0.0, 0.15, u + 0.05)
	var c: Vector2 = _drawn[f.id][1]
	var d := (f.dash_v as Vector2).normalized()
	var side := Vector2(-d.y, d.x)
	for h in WHEEL_HAIRS:
		var a: Vector2 = c - d * 26.0 + side * float(h[0]) * 1.2
		var l: float = float(h[1]) * 1.1 * k
		_stroke(self, PackedVector2Array([a, a - d * l * 0.5, a - d * l]), [h[2] * k, h[2] * 0.7 * k, 0.0], 0.85 * k, 0.0)


## a dry-brush stroke along pts with a width per point (px): a pale wash, the bristles' grit and a loaded core (core = its
## share of the width). Quads through draw_primitive, which never needs to triangulate, so a stroke may curl or cross itself.
func _stroke(ci: CanvasItem, pts: PackedVector2Array, ws: Array, a := 1.0, core := 0.45) -> void:
	var n := pts.size()
	if n < 2:
		return
	var l := PackedVector2Array()
	var r := PackedVector2Array()
	var cl := PackedVector2Array()
	var cr := PackedVector2Array()
	var run := [0.0]
	for j in n:
		var d := (pts[mini(n - 1, j + 1)] - pts[maxi(0, j - 1)]).normalized()
		var nr := Vector2(-d.y, d.x) * 0.5 * float(ws[j])
		l.append(pts[j] + nr)
		r.append(pts[j] - nr)
		cl.append(pts[j] + nr * core)
		cr.append(pts[j] - nr * core)
		if j > 0:
			run.append(run[j - 1] + pts[j].distance_to(pts[j - 1]))
	var grain := BRUSH_TILE * S
	for j in n - 1:
		var q := PackedVector2Array([l[j], l[j + 1], r[j + 1], r[j]])
		var uv := PackedVector2Array([Vector2(run[j], 0.0) / grain, Vector2(run[j + 1], 0.0) / grain,
			Vector2(run[j + 1], float(ws[j + 1])) / grain, Vector2(run[j], float(ws[j])) / grain])
		ci.draw_primitive(q, PackedColorArray([Color(Ink.INK, 0.2 * a)]), PackedVector2Array())   # the wash
		ci.draw_primitive(q, PackedColorArray([Color(Ink.INK, a)]), uv, _brush)                     # the bristles' grit
		if core > 0.0:   # the loaded middle
			ci.draw_primitive(PackedVector2Array([cl[j], cl[j + 1], cr[j + 1], cr[j]]), PackedColorArray([Color(Ink.INK, 0.92 * a)]),
				PackedVector2Array())


# ---------------------------------------------------------------- the air dodge's ink ghosts
## Pale wash copies of the body trail the roll a few frames behind it, and dry out to paper once the dodge is over. Each is
## drawn into its own CanvasGroup behind the fighter, so it fades as one flat wash (no darker overlaps where limbs cross).
const GHOST_LAG := [2, 5]                  # sim frames behind the body (the last is the furthest back)
const GHOST_A := [0.6, 0.36]               # how strong each is while the dodge lasts
const GHOST_DRY := 8                       # sim frames to dry out after the dodge
const GHOST_TINT := Color(0.78, 0.84, 1.0) # a cool, watery cast

class GhostLayer extends Node2D:
	var view
	var id := 0
	var g := 0
	func _draw() -> void:
		view._draw_ghost(self, id, g)


func _update_ghost_layers() -> void:
	for f in sim.fighters:
		if not _ghost_layers.has(f.id):
			var pair := []
			for g in GHOST_LAG.size():
				var grp := CanvasGroup.new()
				grp.show_behind_parent = true
				var layer := GhostLayer.new()
				layer.view = self
				layer.id = f.id
				layer.g = g
				grp.add_child(layer)
				add_child(grp)
				pair.append(grp)
			_ghost_layers[f.id] = pair
		var gh: Dictionary = _ghosts.get(f.id, {})
		for g in GHOST_LAG.size():
			var grp: CanvasGroup = _ghost_layers[f.id][g]
			var idx: int = gh.hist.size() - 1 - GHOST_LAG[g] if not gh.is_empty() else -1
			grp.visible = idx >= 0 and f.st != "dead"
			if grp.visible:
				var dry := 1.0 - (float(gh.dry) - 1.0 + alpha) / GHOST_DRY if gh.dry > 0 else 1.0
				grp.self_modulate = Color(GHOST_TINT, GHOST_A[g] * clampf(dry, 0.0, 1.0))
				grp.get_child(0).queue_redraw()


func _draw_ghost(ci: CanvasItem, id: int, g: int) -> void:
	var gh: Dictionary = _ghosts.get(id, {})
	if gh.is_empty() or not _drawn.has(id):
		return
	var idx: int = gh.hist.size() - 1 - GHOST_LAG[g]
	if idx < 0:
		return
	for f in sim.fighters:
		if f.id == id:
			var keep: Array = _drawn[id]
			_drawn[id] = gh.hist[idx]
			draw_fighter(ci, f, Transform2D.IDENTITY, 1.0, true)
			_drawn[id] = keep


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


## a soft shadow on the floor under a fighter, on its top surface: shrinking and fading as they rise, and cut off where that
## floor ends (never hanging over the drop)
func _contact_shadow(f: Dictionary) -> void:
	var map := Stage.get_map(sim.map_id)
	var fy := Stage.floor_below(map, f.x, f.y - 1.0)
	if is_nan(fy) or fy - f.y > 420.0:
		return
	var span := Stage.floor_span(map, f.x, fy)
	var sc := maxf(0.35, 1.0 - (fy - f.y) / 420.0)
	var e := PackedVector2Array()
	for j in 24:
		var a := TAU * j / 24.0
		e.append(Vector2(f.x + cos(a) * 30.0 * sc, fy + 3.0 + sin(a) * 4.5 * sc))
	var keep := PackedVector2Array([Vector2(span[0], fy - 20.0), Vector2(span[1], fy - 20.0), Vector2(span[1], fy + 20.0), Vector2(span[0], fy + 20.0)])
	for piece in Geometry2D.intersect_polygons(e, keep):
		draw_colored_polygon(piece, Color8(40, 30, 20, int(56.0 * sc)))


## draw fighter f as drawn this frame onto ci (this node, or the off-screen bubble), through the extra transform xf; k = how big
## that transform makes it (keeps the lit edge and the shading in proportion on a small copy)
func draw_fighter(ci: CanvasItem, f: Dictionary, xf := Transform2D.IDENTITY, k := 1.0, ghost := false) -> void:
	if not _drawn.has(f.id):
		return
	var B: Dictionary = _drawn[f.id][0]
	var st: Array = _stain[f.id % _stain.size()]
	var mv: Dictionary = Moves.MOVES.get(f.move, {}) if f.st == "attack" else {}
	var parry: bool = (f.st == "parry" or f.st == "parrylock") and f.wpn == ""   # (with a sword the off arm stays behind)
	var cross_front: bool = parry or (not mv.is_empty() and mv.hitbox[0][0] == "ba" and f.mt >= 2 and f.mt < Moves.total(mv) - 3)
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
	order.append_array([["bl_up", "upper_leg", true], ["bl_ft", "foot", true], ["bl_lo", "lower_leg", true]])
	order.append_array([["hips", "hips", false], ["abdomen", "abdomen", false], ["chest", "chest", false]])
	# the front leg sits in front of the hips: its thigh overlaps the abdomen's lower edge
	order.append_array([["fl_up", "upper_leg", false], ["fl_ft", "foot", false], ["fl_lo", "lower_leg", false]])
	order.append(["head", "head", false])
	if cross_front:
		order.append_array([["ba_up", "upper_arm", false], ["ba_lo", "forearm", false], ["ba_hd", "hand", false]])
	if f.st == "snipe":
		order.append(["rifle", "", false])   # No Scope's rifle, between the arms
	order.append_array([["fa_up", "upper_arm", false], ["fa_lo", "forearm", false]])
	if f.wpn != "" and f.st != "snipe":   # (the sword is put away while the rifle is out)
		order.append(["sword", "", false])   # held in the lead fist: drawn under it, so the fingers wrap the grip
	order.append(["fa_hd", "hand", false])
	if not ghost:
		_goo[f.id].draw(ci, B, _drawn[f.id][1], ink, xf, clampf(float(f.damage) / Ragdoll.MAX_DAMAGE, 0.0, 1.0))   # the liquid-ink border, under the parts; red with damage
		_goo[f.id].shimmer(ci, _drawn[f.id][1])   # can't be hit: the border shimmers
	for o in order:
		if o[0] == "sword":
			_draw_sword(ci, f, xf * B.fa_hd)
			continue
		if o[0] == "rifle":
			NoScopeView.draw_rifle(ci, f, B, xf)
			continue
		var tex: Texture2D = st[1] if o[1] == "head" else st[0]
		_draw_part(ci, Rig.PARTS[o[1]], o[1], xf * B[o[0]], o[2], tex, ink, wash, k)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


## the held sword (Ray's traced ink katana) in the lead hand. While the plunge stab's point is in the floor it's cut off at the
## floor line, with a dark slit where it went in
func _draw_sword(ci: CanvasItem, f: Dictionary, hand: Transform2D) -> void:
	var w: float = f.sw
	var tw: float = f.tw
	if alpha < 0.999:
		w = lerp_angle(float(f.sw_prev), w, alpha)
		tw = lerpf(float(f.tw_prev), tw, alpha)
	var m := Sword.frame(hand, w, tw, Effects.reach(f))
	var cut := NAN   # the floor line the blade goes into (world y): it never shows through a floor (the plunge stab's point goes
	if Plunge.in_floor(f):   # in; a swing that dips low just grazes it)
		cut = f.stuck_y
	elif f.st != "ragdoll" and f.st != "dead":
		var tip: Vector2 = m * Sword.centre(1.0)
		var fy := Stage.floor_below(Stage.get_map(sim.map_id), tip.x, (m * Sword.centre(0.0)).y)
		if not is_nan(fy) and tip.y > fy:
			cut = fy
	var r := Sword.TEX_RECT
	if is_nan(cut):
		ci.draw_set_transform_matrix(m)
		ci.draw_texture_rect(SWORD_TEX, r, false)
		return
	# cut at the floor: the texture's quad in the world, clipped to above the line, drawn with its own UVs
	var quad := PackedVector2Array([m * r.position, m * Vector2(r.end.x, r.position.y), m * r.end, m * Vector2(r.position.x, r.end.y)])
	var x0 := quad[0].x - 400.0
	var above := PackedVector2Array([Vector2(x0, cut - 1000.0), Vector2(x0 + 800.0, cut - 1000.0), Vector2(x0 + 800.0, cut + 1.0), Vector2(x0, cut + 1.0)])
	var inv := m.affine_inverse()
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	for poly in Geometry2D.intersect_polygons(quad, above):
		var uv := PackedVector2Array()
		for p in poly:
			uv.append(((inv * p) - r.position) / r.size)
		ci.draw_polygon(poly, PackedColorArray([Color.WHITE]), uv, SWORD_TEX)
	if Plunge.in_floor(f):   # the slit round the blade, and two little cracks off it
		var x: float = f.stuck_x
		var ink := Ink.INK
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x - 10, cut + 1), Vector2(x - 4, cut + 2.2), Vector2(x, cut + 3.4),
			Vector2(x + 5, cut + 2.4), Vector2(x + 10, cut + 1), Vector2(x + 4, cut + 0.2), Vector2(x - 4, cut + 0.2)]), ink)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x - 6, cut + 1.6), Vector2(x - 13, cut + 4.6), Vector2(x - 18, cut + 6.2),
			Vector2(x - 12.5, cut + 5.2), Vector2(x - 6, cut + 2.6)]), ink)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x + 6, cut + 1.6), Vector2(x + 11, cut + 6), Vector2(x + 10.4, cut + 6.2),
			Vector2(x + 5.5, cut + 2.5)]), ink)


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
