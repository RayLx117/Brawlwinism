extends Node2D
## Draws the fighters from the sim (never changes it): every part is Ray's painted image for that bone in the fighter's colour
## (characters/skins/), in the prototype's order (back arm, legs, hips > abdomen > chest, head, front arm).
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
const SWORD_TEX := preload("res://weapons/sword/sword.png")
const NoScopeView = preload("res://cards/no_scope_view.gd")
const Tuning = preload("res://core/tuning.gd")
const Skins = preload("res://characters/skins/skins.gd")
const Shadow = preload("res://stages/shadow_view.gd")
const Ground = preload("res://stages/ground_view.gd")
const T_F_PARRY := float(Tuning.PARRY_COOLDOWN * 60.0)
const T_F_AIR := float(Tuning.AIR_DASH_COOLDOWN * 60.0)

const S := Rig.S
const GOO_BORDER := false   # the liquid-ink border (and its drips, red tide, shimmer): off for now (Ray, 2026-12-10)
const FLASH_FRAMES := 5      # a hit: the body flashes...
const SHAKE_FRAMES := 9      # ...and shudders
const BRUSH_TILE := 38.4     # rig units per tile of the dry-brush texture

var sim: Dictionary
var alpha := 1.0             # how far between the last two sim frames to draw
var show_boxes := false

var colour := {}             # fighter id -> skin colour index (Skins.COLOURS); unset = the player slot's own
var _brush: CanvasTexture    # sampled without mipmaps, so the bristles stay crisp and gritty instead of blurring grey
var _goo := {}               # per fighter id: its liquid-ink border
var _drawn := {}             # per fighter id: [bones, centre] as drawn this frame
var _ghosts := {}            # per fighter id: the air dodge's ink ghosts { hist: [[bones, centre], ...], live, dry }
var _ghost_layers := {}      # per fighter id: one CanvasGroup per ghost (so each fades as one wash, not limb by limb)
var _fx := {}                # per fighter id: cosmetic timers { flash, shake, shake_dir, parry_flash }
var _shadows := {}           # per fighter id: its cast shadow (a CanvasGroup behind everything, clipped to the floor's top)
var _shade := {}             # per fighter id: how far into a platform's shade (eased)


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_brush = CanvasTexture.new()
	_brush.diffuse_texture = Tex.dry_brush(5)
	_brush.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_brush.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED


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
			_fit_arms(snap)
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
			goo.drips(B, c, Vector2(f.vx, f.vy), minf(delta, 0.05), Stage.get_map(sim.map_id), clampf(float(f.damage) / Ragdoll.cap(f), 0.0, 1.0))
			var inv := 1.0 if f.st == "ragdoll" else 0.0   # can't be hit: the shimmer fades in fast and out faster
			goo.inv_k = move_toward(goo.inv_k, inv, minf(delta, 0.05) * (8.0 if inv > goo.inv_k else 14.0))
			_drawn[f.id] = [B, c]
			var sh := Shadow.shade(Stage.get_map(sim.map_id), f.x, f.y) if f.st != "ragdoll" else 0.0
			_shade[f.id] = move_toward(_shade.get(f.id, sh), sh, minf(delta, 0.05) * 6.0)
		_update_ghost_layers()
		_update_shadows()
	queue_redraw()


func _draw() -> void:
	if sim.is_empty():
		return
	for id in _goo:
		if GOO_BORDER:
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
	for q in _slash_queue:   # side swipes' near halves and streaks, over the bodies they pass through
		_draw_slash(self, q[0], q[1])
	_slash_queue.clear()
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


# ---------------------------------------------------------------- cast shadows (stages/shadow_view.gd: the stage's lamp)
## Each fighter's painted silhouette, thrown onto the top of the floor under them away from the lamp. Drawn into its own
## CanvasGroup behind everything (one flat wash, no darker overlaps where limbs cross), each part clipped to that floor's top
## surface, fading as they rise. Ragdolls and the held sword cast them too.
class ShadowParts extends Node2D:
	var view
	var id := 0
	var fy := 0.0
	var clip := PackedVector2Array()
	func _draw() -> void:
		view._draw_shadow(self, id)


func _update_shadows() -> void:
	var map := Stage.get_map(sim.map_id)
	for f in sim.fighters:
		if not _shadows.has(f.id):
			var grp := CanvasGroup.new()
			grp.show_behind_parent = true
			var parts := ShadowParts.new()
			parts.view = self
			parts.id = f.id
			grp.add_child(parts)
			add_child(grp)
			move_child(grp, 0)   # under the dodge's ghosts
			_shadows[f.id] = grp
		var grp: CanvasGroup = _shadows[f.id]
		var fy := Stage.floor_below(map, f.x, f.y - 1.0) if _drawn.has(f.id) else NAN
		var hf: float = fy - f.y if not is_nan(fy) else INF
		grp.visible = hf < Shadow.FADE_H
		if not grp.visible:
			continue
		var span := Stage.floor_span(map, f.x, fy)
		var d := Ground.PD if Stage.is_platform(map, f.x, fy) else Ground.D
		var k: float = 1.0 - hf / Shadow.FADE_H
		grp.self_modulate = Color(Shadow.INK, Shadow.FIGHTER_A * k * k)
		var parts: ShadowParts = grp.get_child(0)
		parts.fy = fy
		parts.clip = PackedVector2Array() if span.size() != 2 else PackedVector2Array([Vector2(span[0], fy - d),
			Vector2(span[1], fy - d), Vector2(span[1], fy + d), Vector2(span[0], fy + d)])
		parts.queue_redraw()


func _draw_shadow(ci: CanvasItem, id: int) -> void:
	if not _drawn.has(id):
		return
	var f: Dictionary
	for g in sim.fighters:
		if g.id == id:
			f = g
	var B: Dictionary = _drawn[id][0]
	var fy: float = ci.fy
	var clip: PackedVector2Array = ci.clip
	if clip.is_empty():
		return
	var map := Stage.get_map(sim.map_id)
	var skin: String = Skins.COLOURS[colour_of(id)][0]
	for o in _order(f):
		if o[0] == "rifle":
			continue
		if o[0] == "sword":
			var w: float = f.sw
			var tw: float = f.tw
			var sl: float = f.sl
			if alpha < 0.999:
				w = lerp_angle(float(f.sw_prev), w, alpha)
				tw = lerpf(float(f.tw_prev), tw, alpha)
				sl = lerpf(float(f.sl_prev), sl, alpha)
			var sm := Sword.frame(B.fa_hd, w, tw, Effects.reach(f) * sl)
			var sr := Sword.TEX_RECT
			_clipped_tex(ci, SWORD_TEX, Shadow.at(map, sm * sr.get_center(), fy) * sm * Transform2D(0.0, sr.size, 0.0, sr.position), clip)
			continue
		var img := Skins.image(o[0], o[1])
		var m: Transform2D = B[o[0]] * Skins.local(img)
		var tex := Skins.tex(skin, img)
		var sz := tex.get_size()
		_clipped_tex(ci, Skins.white(img), Shadow.at(map, m * (sz * 0.5), fy) * m * Transform2D(0.0, sz, 0.0, Vector2.ZERO), clip)


## texture t drawn over the unit square through m (world space), only where it lies inside the polygon clip
static func _clipped_tex(ci: CanvasItem, t: Texture2D, m: Transform2D, clip: PackedVector2Array) -> void:
	var quad := PackedVector2Array([m * Vector2(0, 0), m * Vector2(1, 0), m * Vector2(1, 1), m * Vector2(0, 1)])
	var inv := m.affine_inverse()
	for poly in Geometry2D.intersect_polygons(quad, clip):
		if Geometry2D.triangulate_polygon(poly).is_empty():
			continue   # a sliver where the shadow is cut at a floor's end: nothing to draw (and draw_polygon would error)
		var uv := PackedVector2Array()
		for p in poly:
			uv.append(inv * p)
		ci.draw_polygon(poly, PackedColorArray([Color.WHITE]), uv, t)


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
	_fit_arms(out)
	return out


## the painted body is stockier than the sim's skeleton: on screen the arms hang from higher up the chest (the shoulder at the
## top of the painted chest, not low in it) and a little shorter, keeping every angle. View only: hitboxes stay on the sim's
## bones. (Ray 2026-12-10: the cross looked long and came out of the lower torso.)
const ARM_RAISE := 4.0   # rig units up the chest
const ARM_LEN := 0.88    # share of the sim's arm lengths

static func _fit_arms(b: Dictionary) -> void:
	if not b.has("chest"):
		return
	var up_chest: Vector2 = (b.chest as Transform2D).basis_xform(Vector2(0, -ARM_RAISE))
	for a in ["fa", "ba"]:
		var up: Transform2D = b[a + "_up"]
		var lo: Transform2D = b[a + "_lo"]
		var hd: Transform2D = b[a + "_hd"]
		up.origin += up_chest
		lo.origin = up.origin + up.basis_xform(Vector2(0, Rig.LEN_UPPER_ARM * ARM_LEN))
		hd.origin = lo.origin + lo.basis_xform(Vector2(0, Rig.LEN_FOREARM * ARM_LEN))
		b[a + "_up"] = up
		b[a + "_lo"] = lo
		b[a + "_hd"] = hd


## draw fighter f as drawn this frame onto ci (this node, or the off-screen bubble), through the extra transform xf; k = how big
## that transform makes it (keeps the lit edge and the shading in proportion on a small copy)
func draw_fighter(ci: CanvasItem, f: Dictionary, xf := Transform2D.IDENTITY, k := 1.0, ghost := false) -> void:
	if not _drawn.has(f.id):
		return
	var B: Dictionary = _drawn[f.id][0]
	var skin: String = Skins.COLOURS[colour_of(f.id)][0]
	var fx := _fx_of(f.id)
	var ink := Ink.INK
	var wash := 0.0   # white wash over the body (the parry), or the hit flash
	if f.st == "parry":
		wash = 0.55
	if fx.flash > 0:
		wash = maxf(wash, 0.85 * fx.flash / FLASH_FRAMES)
	var shade_mod := Color.WHITE.lerp(Shadow.SHADE, _shade.get(f.id, 0.0)) if not ghost and ci == self else Color.WHITE
	var order := _order(f)
	if not ghost and GOO_BORDER:
		_goo[f.id].draw(ci, B, _drawn[f.id][1], ink, xf, clampf(float(f.damage) / Ragdoll.cap(f), 0.0, 1.0))   # the liquid-ink border, under the parts; red with damage
		_goo[f.id].shimmer(ci, _drawn[f.id][1])   # can't be hit: the border shimmers
	if f.wpn != "" and f.st != "snipe":
		_draw_slash(ci, f, xf * B.fa_hd, true)   # (a side swipe's turn behind the body)
	for o in order:
		if o[0] == "sword":
			_draw_sword(ci, f, xf * B.fa_hd)
			continue
		if o[0] == "rifle":
			NoScopeView.draw_rifle(ci, f, B, xf)
			continue
		draw_skin(ci, skin, Skins.image(o[0], o[1]), xf * B[o[0]], wash, shade_mod)
	if f.wpn != "" and f.st != "snipe":
		if ci == self and not ghost:   # over everyone it cuts through: drawn once all the fighters are down
			_slash_queue.append([f, xf * B.fa_hd])
		else:
			_draw_slash(ci, f, xf * B.fa_hd)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


## the parts back to front: [bone, part image, back]
func _order(f: Dictionary) -> Array:
	var parry: bool = (f.st == "parry" or f.st == "parrylock") and f.wpn == ""   # (with a sword the off arm stays behind)
	var cross_front: bool = parry   # (the back hand's punches stay behind the body, Ray 2026-12-10)
	var order := []
	var behind: bool = f.wpn != "" and f.st != "snipe" and Sword.far(f)
	if behind:   # a swing wrapping round past you: the blade is on the far side of the body
		order.append(["sword", "", false])
	if not cross_front:
		order.append_array([["ba_up", "upper_arm", true], ["ba_lo", "forearm", true], ["ba_hd", "hand", true]])
	order.append_array([["bl_up", "upper_leg", true], ["bl_ft", "foot", true], ["bl_lo", "lower_leg", true]])
	order.append_array([["hips", "hips", false], ["abdomen", "abdomen", false], ["chest", "chest", false]])
	# the front leg sits in front of the hips: its thigh overlaps the abdomen's lower edge
	order.append_array([["fl_up", "upper_leg", false], ["fl_ft", "foot", false], ["fl_lo", "lower_leg", false]])
	var arm_back: bool = behind and Sword.key_flag(f, "far_arm")   # the lead forearm goes behind the head with the blade
	if arm_back:
		order.append_array([["fa_lo", "forearm", false], ["fa_hd", "hand", false]])
	order.append(["head", "head", false])
	if cross_front:
		order.append_array([["ba_up", "upper_arm", false], ["ba_lo", "forearm", false], ["ba_hd", "hand", false]])
	if f.st == "snipe":
		order.append(["rifle", "", false])   # No Scope's rifle, between the arms
	order.append(["fa_up", "upper_arm", false])
	if arm_back:
		return order
	order.append(["fa_lo", "forearm", false])
	if f.wpn != "" and f.st != "snipe" and not behind:   # (the sword is put away while the rifle is out)
		order.append(["sword", "", false])   # held in the lead fist: drawn under it, so the fingers wrap the grip
	order.append(["fa_hd", "hand", false])
	return order


## the held sword (Ray's traced ink katana) in the lead hand. A swing that dips low is cut off at the floor line: the blade
## never shows through a floor
func _draw_sword(ci: CanvasItem, f: Dictionary, hand: Transform2D) -> void:
	var w: float = f.sw
	var tw: float = f.tw
	var sl: float = f.sl
	if alpha < 0.999:
		w = lerp_angle(float(f.sw_prev), w, alpha)
		tw = lerpf(float(f.tw_prev), tw, alpha)
		sl = lerpf(float(f.sl_prev), sl, alpha)
	if _slash_e(f) >= 0.0:   # a side swipe: the blade turned edge-on under its grey slash
		tw *= 0.3
	var m := Sword.frame(hand, w, tw, Effects.reach(f) * sl)
	var cut := NAN   # the floor line under the blade (world y)
	if f.st != "ragdoll" and f.st != "dead":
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


## a side swipe's cut (moves with `slash`): a grey crescent (the blade's blur) swept round the body on a flat ellipse (a level cut seen from
## a little above), its leading end on the blade, fading toward its tail; and the blade itself turned edge-on and covered
## from the hilt to the tip by a grey streak. The ellipse is set on the first frame (the blade's line, the pivot behind
## the hands) and rides with the hand; the leading end follows the blade's drawn length (side-on: cos of its turn).
const SLASH_COL := Color8(110, 108, 103)   # the blade blurred: halfway between its ink and its grey
const SLASH_K := 0.3          # the ellipse's flatness (its short axis over its long one)
const SLASH_PIVOT := 0.55      # the pivot sits this many blade lengths behind the hilt
const SLASH_SWEEP := [0.9, 2.0]  # the crescent's length (radians of the turn), first frame to last
const SLASH_N := 22            # points along it
const SLASH_CORE := 4.2        # the streak over the blade: half its width at the widest (px)
var _slash_queue := []        # [fighter, lead hand] drawn after all the fighters this frame
var _slash := {}               # fighter id -> [the blade's line (unit), its length, the pivot against the hand] (view only)


## how far through its slash a fighter is (0..1), or -1 when there's none
func _slash_e(f: Dictionary) -> float:
	var mv: Dictionary = Moves.MOVES.get(f.move, {}) if f.st == "attack" else {}
	if not mv.get("slash", false):
		return -1.0
	var t := float(f.mt) - 1.0 + alpha   # (the drawn pose is between the last two frames)
	var t0 := float(mv.startup) - 0.5
	var dur := float(mv.active) + 2.0
	if t < t0 or t > t0 + dur:
		return -1.0
	return (t - t0) / dur


## far: the part of the turn behind the body (drawn before the body), else the near part and the streak (drawn over it)
func _draw_slash(ci: CanvasItem, f: Dictionary, hand: Transform2D, far := false) -> void:
	var e := _slash_e(f)
	if e < 0.0:
		if not far and (f.st != "attack" or float(f.mt) < float(Moves.MOVES.get(f.move, {}).get("startup", 0))):
			_slash.erase(f.id)
		return
	var mv: Dictionary = Moves.MOVES[f.move]
	var w: float = f.sw if alpha >= 0.999 else lerp_angle(float(f.sw_prev), float(f.sw), alpha)
	var sl: float = f.sl if alpha >= 0.999 else lerpf(float(f.sl_prev), float(f.sl), alpha)
	var reach := Effects.reach(f)
	if not _slash.has(f.id):
		var mf := Sword.frame(hand, w, 1.0, reach)
		var hilt := mf * Sword.centre(0.0)
		var tip := mf * Sword.centre(1.0)
		var lb := (tip - hilt).length()
		var fwd := (tip - hilt) / maxf(0.001, lb)
		_slash[f.id] = [fwd, lb, hilt - fwd * SLASH_PIVOT * lb - hand.origin]
	var fwd: Vector2 = _slash[f.id][0]
	var lb: float = _slash[f.id][1]
	var c: Vector2 = hand.origin + _slash[f.id][2]
	var nrm := Vector2(-fwd.y, fwd.x)
	if nrm.y < 0.0:
		nrm = -nrm   # (toward the screen's bottom: the near side of the turn)
	var t := float(f.mt) - 1.0 + alpha
	var lead := acos(clampf(sl, 0.0, 1.0)) * (-1.0 if t < float(mv.startup) else 1.0)
	var late := maxf(0.0, (e - 0.45) / 0.55)
	var sweep := lerpf(SLASH_SWEEP[0], SLASH_SWEEP[1], minf(1.0, e * 3.0)) * (1.0 - 0.85 * pow(late, 1.3))
	var a := 1.0 - pow(late, 1.5)
	var r_out := (SLASH_PIVOT + 1.06) * lb
	c -= nrm * 2.0   # (the band sits a touch over the blade's line, so its leading end covers it)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	# the tip's crescent: a band along the outer ellipse, as wide as SLASH_BAND blade lengths at the lead and sharp at the
	# tail, white fading toward the tail and toward its inner edge; split where the turn crosses behind the body (th > 0)
	var tail := lead - sweep
	var cuts := [maxf(tail, 0.0), lead] if far else [tail, minf(lead, 0.0)]
	if cuts[1] > cuts[0]:
		var outer := PackedVector2Array()
		var inner := PackedVector2Array()
		var cols_o := PackedColorArray()
		var cols_i := PackedColorArray()
		for i in SLASH_N + 1:
			var th: float = lerpf(cuts[0], cuts[1], float(i) / SLASH_N)
			var u := (th - tail) / maxf(0.001, sweep)   # tail 0 > lead 1
			var ri := lerpf(r_out, SLASH_PIVOT * lb, smoothstep(0.0, 1.0, u))
			outer.append(c + fwd * (r_out * cos(th)) - nrm * (r_out * SLASH_K * sin(th)))
			inner.append(c + fwd * (ri * cos(th)) - nrm * (ri * SLASH_K * sin(th)))
			var al := a * pow(u, 1.1)
			cols_o.append(Color(SLASH_COL, al))
			cols_i.append(Color(SLASH_COL, al * 0.3))
		inner.reverse()
		cols_i.reverse()
		var band := outer + inner
		if Geometry2D.triangulate_polygon(band).size() > 0:
			ci.draw_polygon(band, cols_o + cols_i)
		var edge := PackedColorArray()   # a faint ink hairline along the outer edge, strongest at the lead
		for i in outer.size():
			edge.append(Color(Ink.INK, 0.6 * cols_o[i].a))
		ci.draw_polyline_colors(outer, edge, 1.2, true)
	if far or Sword.far(f):
		return
	# the streak over the blade, hilt to tip: along the blade exactly as it's drawn (edge-on), its width in screen pixels
	var tw: float = f.tw if alpha >= 0.999 else lerpf(float(f.tw_prev), float(f.tw), alpha)
	var m := Sword.frame(hand, w, tw * 0.3, reach * sl)
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in 15:
		var u := lerpf(-0.14, 1.12, float(i) / 14.0)
		var p: Vector2 = m * Sword.centre(u)
		var d: Vector2 = m * Sword.centre(u + 0.01) - p
		var n := Vector2(-d.y, d.x).normalized()
		var h := SLASH_CORE * pow(clampf(minf(0.55 + (u + 0.14) / 0.6, (1.12 - u) / 0.55), 0.0, 1.0), 0.7)
		left.append(p + n * h)
		right.append(p - n * h)
	right.reverse()
	Ink.fill(ci, left + right, Color(SLASH_COL, a * smoothstep(0.04, 0.3, sl)), 0.8)   # (gone as it turns into the screen)


## the fighter's skin colour index (the pause menu's colour switch sets it; view only)
func colour_of(id: int) -> int:
	return colour.get(id, id % 4)


## the fighter's colour as a single ink (the HUD disc, the off-screen bubble)
func tint(id: int) -> Color:
	return Skins.COLOURS[colour_of(id)][2]


## one painted part on its bone (m: the bone, world space), with the white wash on top (the parry, the hit flash)
## (mod: a colour cast over the paint, e.g. the HUD bust reddening with damage)
static func draw_skin(ci: CanvasItem, skin: String, img: String, m: Transform2D, wash := 0.0, mod := Color.WHITE) -> void:
	ci.draw_set_transform_matrix(m * Skins.local(img))
	ci.draw_texture(Skins.tex(skin, img), Vector2.ZERO, mod)
	if wash > 0.0:
		ci.draw_texture(Skins.white(img), Vector2.ZERO, Color(1, 1, 1, wash))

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
