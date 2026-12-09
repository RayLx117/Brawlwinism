extends RefCounted
## Drawing cards (cosmetic), from the prototype: a card's brushed frame (dashed when it's an empty slot), its face (the rarity's
## watercolour wash, its art, its name), and the full card (title, type, a banner of its art, a stat sheet, the description and
## the rarity along the foot). Ancient cards get gold brush strokes and a pulsing gold glow (Ray's one exception to no glows).

const Ink = preload("res://art/ink.gd")
const Tex = preload("res://art/textures.gd")
const Type = preload("res://ui/type.gd")
const MI = preload("res://ui/menu_ink.gd")
const Cards = preload("res://cards/cards.gd")
const Mods = preload("res://cards/mods.gd")

## each card's art, painted in the prototype: the image, where its anchor sits in it (px), and the anchor's place in the art
## area (share of its height). The images are 2 px per unit at size 200.
const ART := {
	"sword": [preload("res://cards/art/sword.png"), Vector2(154, 146), 0.52],
	"divineGeneral": [preload("res://cards/art/divineGeneral.png"), Vector2(104, 138), 0.66],
}
## No Scope's art is two layers (the rifle and the red crosshair), as the prototype keeps them a fixed 10 px apart on any card
## bigger than a badge: [image, its pivot]
const NO_SCOPE := [[preload("res://cards/art/noScopeRifle.png"), Vector2(148, 105)], [preload("res://cards/art/noScopeMark.png"), Vector2(101, 100)]]
const GOLD := Color8(196, 150, 52)
const GOLD_LINE := Color(150.0 / 255, 112.0 / 255, 40.0 / 255, 0.8)

static var _stains := {}


static func stain(rarity: String) -> Texture2D:
	if not _stains.has(rarity):
		var i := Cards.RARITY_ORDER.find(rarity)
		_stains[rarity] = Tex.stain(Cards.RARITIES.get(rarity, Cards.RARITIES.common).rgb, 140 + 3 * maxi(0, i))
	return _stains[rarity]


static func _line(ci: CanvasItem, a: Vector2, b: Vector2, w: float, seed: int, col: Color, wob := 0.4, mid_dy := 0.0) -> void:
	Ink.fill_stroke(ci, Ink.brush_path(PackedVector2Array([a, (a + b) * 0.5 + Vector2(0, mid_dy), b]), w, 0.05, 0.35, wob, seed), col)


## a card outline: four dry brush strokes, lifted and heavier when focused, broken into dashes when it's an empty slot
static func frame(ci: CanvasItem, r: Rect2, seed: int, focus: bool, empty: bool, a := 1.0) -> void:
	var x := r.position.x
	var y := r.position.y
	var w := r.size.x
	var h := r.size.y
	if focus:
		ci.draw_rect(Rect2(x + 5, y + 7, w, h), Color(40.0 / 255, 30.0 / 255, 20.0 / 255, 0.2 * a))
	ci.draw_rect(r, Color(Ink.PAPER, (0.75 if empty else 1.0) * a))
	var lw := 4.5 if focus else 3.0
	var ink := Color(Ink.INK, a)
	var edges := [[Vector2(x - 3, y), Vector2(x + w + 2, y)], [Vector2(x + w, y - 2), Vector2(x + w, y + h + 3)],
		[Vector2(x + w + 3, y + h), Vector2(x - 2, y + h)], [Vector2(x, y + h + 2), Vector2(x, y - 3)]]
	for i in 4:
		var p0: Vector2 = edges[i][0]
		var p1: Vector2 = edges[i][1]
		if not empty:
			_line(ci, p0, p1, lw, seed + i, ink, 0.4, 0.0 if i % 2 else 0.6)
			continue
		var n := maxi(3, roundi(p0.distance_to(p1) / 22.0))   # dashed: an empty slot
		for j in n:
			var t0 := float(j) / n + 0.06
			var t1 := (j + 0.62) / n
			Ink.fill_stroke(ci, Ink.brush_path(PackedVector2Array([p0.lerp(p1, t0), p0.lerp(p1, (t0 + t1) * 0.5), p0.lerp(p1, t1)]), lw * 0.85, 0.15, 0.4, 0.2, seed + i * 17 + j), ink)


## the pulsing gold glow round an Ancient card: soft washes stacked round it
static func glow(ci: CanvasItem, r: Rect2, t: float, big := false) -> void:
	var p := 0.5 + 0.5 * sin(t * 3.2)
	for wa in ([[26.0, 0.07], [16.0, 0.1], [8.0, 0.16]] if big else [[22.0, 0.07], [14.0, 0.1], [7.0, 0.16]]):
		var wd: float = wa[0] + 6.0 * p
		ci.draw_rect(r.grow(2.0), Color(1.0, 214.0 / 255, 80.0 / 255, wa[1] * (0.55 + 0.9 * p)), false, wd)


## a card's art centred on cx across the art area from y0, ch tall, at size s (the card's smaller side)
static func art(ci: CanvasItem, c: Dictionary, cx: float, y0: float, ch: float, s: float, a := 1.0) -> void:
	var k := s / 200.0 * 0.5   # image px -> screen px
	if c.get("art", "") == "noScope":   # the rifle low-left, the crosshair up-right of the middle
		var cy := y0 + ch * 0.5
		var o := 1.0 if s >= 60.0 else s / 120.0 / 0.8
		for j in 2:
			var tex: Texture2D = NO_SCOPE[j][0]
			var at := Vector2(cx - 4.0 * o, cy + 10.0 * o) if j == 0 else Vector2(cx + 4.0 * o, cy - 10.0 * o)
			ci.draw_texture_rect(tex, Rect2(at - (NO_SCOPE[j][1] as Vector2) * k, tex.get_size() * k), false, Color(1, 1, 1, a))
		return
	if not ART.has(c.get("art", "")):
		return
	var e: Array = ART[c.art]
	var tex: Texture2D = e[0]
	var anchor := Vector2(cx, y0 + ch * float(e[2]))
	ci.draw_texture_rect(tex, Rect2(anchor - (e[1] as Vector2) * k, tex.get_size() * k), false, Color(1, 1, 1, a))


## the wash: the rarity's stain over the rect, clipped to it
static func wash(ci: CanvasItem, r: Rect2, rarity: String, alpha: float) -> void:
	ci.draw_texture_rect(stain(rarity), r, true, Color(1, 1, 1, alpha))


## a card's face: the rarity's watercolour wash, the card art, its name
static func face(ci: CanvasItem, c: Dictionary, r: Rect2, focus: bool, seed: int, t: float, top := 16.0, a := 1.0) -> void:
	var ra: Dictionary = Cards.RARITIES.get(c.rarity, Cards.RARITIES.common)
	var gold: bool = ra.get("gold", false)
	if gold:
		glow(ci, r, t)
	frame(ci, r, seed, focus, false, a)
	var inner := r.grow(-2.0)
	wash(ci, inner, c.rarity, (0.32 if gold else 0.42) * a)
	art(ci, c, r.get_center().x, r.position.y + top, r.size.y - top - 26.0, minf(r.size.x, r.size.y), a)
	if gold:
		_gold_border(ci, r, seed)
	var fs := int(clampf(r.size.x / 7.8, 10.0, 14.0))
	var font := Type.italic(700)
	var words: PackedStringArray = String(c.name).split(" ")
	var lines := [c.name]
	if font.get_string_size(c.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > r.size.x - 10.0 and words.size() > 1:
		var half := ceili(words.size() / 2.0)
		lines = [" ".join(words.slice(0, half)), " ".join(words.slice(half))]
	for i in lines.size():
		var yy := r.end.y - 10.0 - (lines.size() - 1 - i) * (fs + 1)
		MI.text(ci, font, lines[i], Vector2(r.get_center().x, yy), fs, Color(Ink.INK, a), 0, 4, Color(Ink.PAPER, a))
	if c.get("soon", false):
		MI.text(ci, Type.italic(700), "soon", Vector2(r.get_center().x, r.position.y + 16.0), 11, Color(Ink.INK, 0.6 * a), 0, 3)


static func _gold_border(ci: CanvasItem, r: Rect2, seed: int) -> void:
	var x := r.position.x
	var y := r.position.y
	var w := r.size.x
	var h := r.size.y
	var e := [[Vector2(x - 2, y + 2), Vector2(x + w + 1, y + 2)], [Vector2(x + w - 2, y - 1), Vector2(x + w - 2, y + h + 2)],
		[Vector2(x + w + 2, y + h - 2), Vector2(x - 1, y + h - 2)], [Vector2(x + 2, y + h + 1), Vector2(x + 2, y - 2)]]
	for i in 4:
		Ink.fill_stroke(ci, Ink.brush_path(PackedVector2Array([e[i][0], (e[i][0] + e[i][1]) * 0.5, e[i][1]]), 3.4, 0.05, 0.3, 0.5, seed + 40 + i), GOLD)
	ci.draw_rect(Rect2(x + 5.5, y + 5.5, w - 11, h - 11), GOLD_LINE, false, 0.9)


## a card's stat sheet rows: [label, value]; spec = the equipped weapon copy (or {})
static func stat_rows(c: Dictionary, spec: Dictionary) -> Array:
	if c.id == "noScope":
		return [["CD:", Mods._num(c.cd) + " s"], ["DMG:", Mods._num(c.dmg) + "%"]]
	if c.type == "weapon":
		if not spec.is_empty():
			var st := Mods.stats(spec)
			var rows := [["DMG:", "%s%% kill hits · %s%% combo" % [Mods._num(st.dmg), Mods._num(st.dmg / 2.0)]]]
			if not spec.mods.is_empty():
				rows.append(["MODS:", ", ".join(spec.mods.map(func(x): return Mods.label(x)))])
			return rows
		var R: Dictionary = Mods.WEAPON_RARITY.get(c.rarity, Mods.WEAPON_RARITY.common)
		return [["DMG:", "%s–%s%% kill hits · %s–%s%% combo" % [Mods._num(R.dmg[0]), Mods._num(R.dmg[1]), Mods._num(R.dmg[0] / 2.0), Mods._num(R.dmg[1] / 2.0)]]]
	if c.get("soon", false):
		return [["DMG:", "—"], ["NOTE:", "not in this build yet"]]
	return [["DMG:", "—"]]


## the full card (the preview on the card screen)
static func full(ci: CanvasItem, c: Dictionary, r: Rect2, seed: int, t: float, spec := {}) -> void:
	var ra: Dictionary = Cards.RARITIES.get(c.rarity, Cards.RARITIES.common)
	var gold: bool = ra.get("gold", false)
	var x := r.position.x
	var y := r.position.y
	var w := r.size.x
	var h := r.size.y
	var cx := x + w * 0.5
	if gold:
		glow(ci, r, t, true)
	frame(ci, r, seed, false, false)
	wash(ci, r.grow(-2.0), c.rarity, 0.16)   # the whole card faintly in its rarity
	# the title, sized to fit, with a short brush underline
	var fs := 26
	var bold := Type.italic(700)
	while bold.get_string_size(c.name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w - 28.0 and fs > 14:
		fs -= 1
	var tw := MI.text(ci, bold, c.name, Vector2(cx, y + 40), fs, Ink.INK, 0)
	Ink.fill_stroke(ci, Ink.brush_path(PackedVector2Array([Vector2(cx - tw / 2 - 2, y + 47), Vector2(cx, y + 48), Vector2(cx + tw / 2 + 4, y + 46)]), 3, 0.05, 0.55, 0.3, seed + 1), Ink.INK)
	MI.text(ci, bold, Cards.type_label(c.type), Vector2(x + w - 11, y + 17), 12, Color(Ink.INK, 0.6), 1)
	# measure the stat sheet and the description first, so the banner gives up height when there's a lot to list
	var semi := Type.italic(600)
	var rows := []
	for kv in stat_rows(c, spec):
		var kw := maxf(54.0, bold.get_string_size(kv[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 10.0)
		var long: bool = kv[0] == "MODS:"
		var lines := MI.wrap(semi, kv[1], 13 if long else 16, w - 32.0 if long else w - 32.0 - kw)
		if not long:
			lines = lines.slice(0, 2)
		rows.append({ "k": kv[0], "kw": kw, "long": long, "lines": lines, "hgt": 26.0 + (lines.size() * 15.0 if long else (lines.size() - 1) * 18.0) })
	var dl := MI.wrap(Type.italic(500), c.get("desc", ""), 15, w - 26.0).slice(0, 3)
	var below := 27.0
	for rr in rows:
		below += rr.hgt
	below += dl.size() * 17.0 + 24.0
	var bx := x + 12.0
	var by := y + 57.0
	var bw := w - 24.0
	var bh := roundf(maxf(54.0, minf(h * 0.3, h - 57.0 - below)))
	# the banner: the card's art over its rarity wash, in a brushed ink box
	var banner := Rect2(bx, by, bw, bh)
	ci.draw_rect(banner, Ink.PAPER)
	wash(ci, banner, c.rarity, 0.34 if gold else 0.45)
	var fit: Array = { "noScope": [0.0, 1.0, minf(bw, bh * 1.6)], "sword": [0.06, 1.0, bh * 1.45], "divineGeneral": [-0.14, 1.0, bh * 1.35] }.get(c.get("art", ""), [0.0, 1.0, bh])
	art(ci, c, cx, by + bh * float(fit[0]), bh * float(fit[1]), float(fit[2]))
	var be := [[Vector2(bx - 2, by), Vector2(bx + bw + 2, by + 1)], [Vector2(bx + bw, by - 2), Vector2(bx + bw - 1, by + bh + 2)],
		[Vector2(bx + bw + 2, by + bh), Vector2(bx - 2, by + bh - 1)], [Vector2(bx, by + bh + 2), Vector2(bx + 1, by - 2)]]
	for i in 4:
		_line(ci, be[i][0], be[i][1], 2.6, seed + 10 + i, Ink.INK)
	if gold:
		ci.draw_rect(Rect2(bx + 4.5, by + 4.5, bw - 9, bh - 9), GOLD_LINE, false, 0.9)
	# the stat sheet: label, value, a faint brush rule under each row
	var ry := by + bh + 27.0
	for i in rows.size():
		var rr: Dictionary = rows[i]
		MI.text(ci, bold, rr.k, Vector2(x + 16, ry), 17, Ink.INK)
		for j in rr.lines.size():
			if rr.long:
				MI.text(ci, semi, rr.lines[j], Vector2(x + 16, ry + 17 + j * 15), 13, Color(Ink.INK, 0.8))
			else:
				MI.text(ci, semi, rr.lines[j], Vector2(x + 16 + rr.kw, ry + j * 18), 16, Color(Ink.INK, 0.8))
		var rb: float = ry + rr.hgt - 26.0
		Ink.fill_stroke(ci, Ink.brush_path(PackedVector2Array([Vector2(x + 14, rb + 8), Vector2(cx, rb + 9), Vector2(x + w - 14, rb + 7)]), 1.3, 0.05, 0.4, 0.3, seed + 20 + i), Color(Ink.INK, 0.3))
		ry += rr.hgt
	for j in dl.size():
		MI.text(ci, Type.italic(500), dl[j], Vector2(cx, ry + j * 17), 15, Color(Ink.INK, 0.78), 0)
	MI.text(ci, bold, ra.label, Vector2(cx, y + h - 13), 13, Cards.ink_of(c.rarity), 0)
