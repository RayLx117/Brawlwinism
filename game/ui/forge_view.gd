extends Node2D
## The forge (practice tool), from the prototype: opens on a weapon card from the card screen and sets the equipped copy by hand:
## its rarity, its damage (±0.5 or reroll in the rarity's range), a whole random copy, and each modifier slot (pick from a grid of
## four tier columns; common ones switch Normal / Cursed / Blessed (Ancient), and a cursed one picks which stat it takes away).
## Owned by ui/cards_view.gd, which holds the loadout. The rolls here are menu choices (made before the round), so they use their
## own RNG; the copy then goes into the sim as data.

const Ink = preload("res://art/ink.gd")
const Type = preload("res://ui/type.gd")
const MI = preload("res://ui/menu_ink.gd")
const Cards = preload("res://cards/cards.gd")
const Mods = preload("res://cards/mods.gd")

const GW := 1280.0
const GH := 720.0
const F := Rect2(170, 40, 940, 654)
const PICK := Rect2(210, 150, 860, 490)
const CURSE_COL := Color8(124, 32, 26)
const BLESS_COL := Color8(140, 104, 30)

var cards: Node2D   # the card screen (its loadout)
var is_open := false
var focus := "done"
var pick := -1
var pfocus := ""
var _t := 0.0
var _hits := []
var _last_mouse := Vector2(-999, -999)
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	visible = false
	_rng.randomize()


func spec() -> Dictionary:
	return cards.loadout.weapon_spec


func open(c: Dictionary) -> void:
	var l: Dictionary = cards.loadout
	if l.weapon != c.id or (l.weapon_spec as Dictionary).is_empty():
		l.weapon = c.id
		l.weapon_spec = Mods.roll(c.weapon, "common", _rng.randf)
	is_open = true
	visible = true
	focus = "r:" + String(l.weapon_spec.rarity)
	pick = -1
	_t = 0.0
	queue_redraw()


func close() -> void:
	is_open = false
	visible = false
	pick = -1


func _back() -> void:
	close()
	cards.queue_redraw()


## the focusable items, row by row, for the keys and the controller
func rows() -> Array:
	var w := spec()
	var n: int = Mods.WEAPON_RARITY[w.rarity].mods
	var out := [Mods.WEAPON_RARITY.keys().map(func(k): return "r:" + k), ["dmg-", "dmg+", "reroll"], ["rollall", "clear"]]
	for i in n:
		var r := ["m:%d" % i]
		if i < w.mods.size():
			var x: Dictionary = w.mods[i]
			if Mods.MOD[x.key].tier == "common":
				r.append("t:%d" % i)
				if x.has("curse"):
					r.append("p:%d" % i)
			r.append("x:%d" % i)
		out.append(r)
	out.append(["done", "unequip"])
	return out


func picker_cols() -> Array:
	var out := []
	for t in Mods.TIERS:
		out.append(Mods.MODS.filter(func(m): return m.tier == t[0]).map(func(m): return m.key))
	return out


## a non-common modifier can only be on a copy once
func taken(key: String, slot: int) -> bool:
	if Mods.MOD[key].tier == "common":
		return false
	var m: Array = spec().mods
	for i in m.size():
		if i != slot and m[i].key == key:
			return true
	return false


func _roll_base(rarity: String) -> float:
	var R: Dictionary = Mods.WEAPON_RARITY[rarity]
	return roundf((float(R.dmg[0]) + (float(R.dmg[1]) - float(R.dmg[0])) * _rng.randf()) * 2.0) / 2.0


func act(id: String) -> void:
	var w := spec()
	var parts := id.split(":")
	var kind := parts[0]
	var arg := parts[1] if parts.size() > 1 else ""
	var i := int(arg)
	var R: Dictionary = Mods.WEAPON_RARITY[w.rarity]
	if kind == "r":   # a new rarity: damage rolled again in its range, the slots resized (the ones that fit stay)
		w.rarity = arg
		w.base = _roll_base(arg)
		w.mods = (w.mods as Array).slice(0, int(Mods.WEAPON_RARITY[arg].mods))
		if arg != "ancient":
			for x in w.mods:
				x.erase("blessed")
	elif id == "dmg-" or id == "dmg+":
		w.base = clampf(float(w.base) + (0.5 if id == "dmg+" else -0.5), float(R.dmg[0]), float(R.dmg[1]))
	elif id == "reroll":
		w.base = _roll_base(w.rarity)
	elif id == "rollall":
		var nw := Mods.roll(w.id, w.rarity, _rng.randf)
		w.base = nw.base
		w.mods = nw.mods
	elif id == "clear":
		w.mods = []
	elif kind == "m":
		pick = i
		pfocus = w.mods[i].key if i < w.mods.size() else "keen"
	elif kind == "t":   # normal > cursed > blessed (Ancient only) > normal
		var x: Dictionary = w.mods[i]
		if x.get("blessed", false):
			x.erase("blessed")
		elif x.has("curse"):
			x.erase("curse")
			if w.rarity == "ancient":
				x["blessed"] = true
		else:
			x["curse"] = Mods.penalties(x.key)[0]
	elif kind == "p":   # which common modifier the curse takes away
		var x: Dictionary = w.mods[i]
		var opts := Mods.penalties(x.key)
		x["curse"] = opts[(opts.find(x.curse) + 1) % opts.size()]
	elif kind == "x":
		(w.mods as Array).remove_at(i)
		focus = "m:%d" % mini(i, maxi(0, w.mods.size()))
	elif id == "done":
		_back()
	elif id == "unequip":
		cards.loadout.weapon = ""
		cards.loadout.weapon_spec = {}
		_back()


func pick_act(key: String) -> void:
	var w := spec()
	if key == "" or taken(key, pick):
		return
	var x := { "key": key }
	if pick < w.mods.size():
		w.mods[pick] = x
	else:
		w.mods.append(x)
	focus = "m:%d" % mini(pick, w.mods.size() - 1)
	pick = -1


func step(ui: Dictionary, delta: float) -> void:
	_t += delta
	queue_redraw()
	if ui.has("pause"):
		cards.host.act("resume")
		return
	if pick >= 0:   # choosing a modifier: a grid, one column per tier
		if ui.has("back"):
			pick = -1
			return
		var cols := picker_cols()
		var ci := 0
		for k in cols.size():
			if (cols[k] as Array).has(pfocus):
				ci = k
		var ri: int = (cols[ci] as Array).find(pfocus)
		if ui.has("left"):
			ci = maxi(0, ci - 1)
		if ui.has("right"):
			ci = mini(cols.size() - 1, ci + 1)
		if ui.has("up"):
			ri -= 1
		if ui.has("down"):
			ri += 1
		ri = clampi(ri, 0, cols[ci].size() - 1)
		pfocus = cols[ci][ri]
		if ui.has("ok"):
			pick_act(pfocus)
		return
	if ui.has("back"):
		_back()
		return
	var rs := rows()
	var ri := 0
	for k in rs.size():
		if (rs[k] as Array).has(focus):
			ri = k
	var ci := maxi(0, (rs[ri] as Array).find(focus))
	if ui.has("up"):
		ri = maxi(0, ri - 1)
	if ui.has("down"):
		ri = mini(rs.size() - 1, ri + 1)
	if ui.has("left"):
		ci -= 1
	if ui.has("right"):
		ci += 1
	ci = clampi(ci, 0, rs[ri].size() - 1)
	focus = rs[ri][ci]
	if ui.has("ok"):
		act(focus)


func _hit(p: Vector2) -> Dictionary:
	for k in range(_hits.size() - 1, -1, -1):   # the picker's buttons (drawn last) first
		var h: Dictionary = _hits[k]
		if (h.r as Rect2).has_point(p):
			return h
	return {}


func on_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var p := get_local_mouse_position()
		if p.distance_to(_last_mouse) > 3.0:
			_last_mouse = p
			var h := _hit(p)
			if not h.is_empty():
				if h.pick:
					pfocus = h.id
				elif pick < 0:
					focus = h.id
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		var h := _hit(get_local_mouse_position())
		if h.is_empty():
			pick = -1
			return
		if h.pick:
			pfocus = h.id
			pick_act(h.id)
		elif pick < 0:
			focus = h.id
			act(h.id)


## one clickable label: bold and underlined with a brush stroke when focused (or on), with the margin tick
func _button(id: String, s: String, x: float, y: float, opt := {}) -> float:
	var is_pick: bool = opt.get("pick", false)
	var f := (focus == id) if pick < 0 else (is_pick and pfocus == id)
	var on: bool = opt.get("on", false)
	var size: int = opt.get("size", 19)
	var font := Type.italic(700 if f or on else 600)
	var col: Color = Color(Ink.INK, 0.25) if opt.get("off", false) else opt.get("col", Ink.INK if f or on else MI.DIM)
	var w := MI.text(self, font, s, Vector2(x, y), size, col)
	if on or f:
		Ink.fill_stroke(self, Ink.brush_path(PackedVector2Array([Vector2(x - 2, y + 7), Vector2(x + w / 2, y + 8), Vector2(x + w + 3, y + 6)]), 3.2 if f else 2.2, 0.05, 0.55, 0.3, 1500 + (id.length() * 7) % 50), opt.get("col", Ink.INK))
	if f:
		MI.tick(self, x - 20, y - 6, 1560)
	_hits.append({ "id": id, "pick": is_pick, "r": Rect2(x - 8, y - 22, w + 16, 32) })
	return w


func _label(s: String, x: float, y: float) -> void:
	MI.text(self, Type.italic(700), s, Vector2(x, y), 19, Color(Ink.INK, 0.7))


func _draw() -> void:
	if not is_open or spec().is_empty():
		return
	_hits = []
	var w := spec()
	var R: Dictionary = Mods.WEAPON_RARITY[w.rarity]
	var ra: Dictionary = Cards.RARITIES[w.rarity]
	var st := Mods.stats(w)
	var x0 := F.position.x + 56
	var y0 := F.position.y
	var x1 := F.end.x
	var y1 := F.end.y
	draw_rect(Rect2(-20, -20, GW + 40, GH + 40), Color(236.0 / 255, 228.0 / 255, 211.0 / 255, 0.55))
	MI.card(self, F, 1450)
	MI.title(self, Mods.WEAPONS.get(w.id, { "name": w.id }).name, Vector2(x0, y0 + 60), 32, 1451, -1)
	MI.text(self, Type.italic(500), "Forge (practice tool): set this copy by hand", Vector2(x1 - 44, y0 + 56), 16, Color(Ink.INK, 0.55), 1)
	# rarity
	_label("Rarity", x0, y0 + 112)
	var x := x0 + 96
	for k in Mods.WEAPON_RARITY.keys():
		x += _button("r:" + k, Cards.RARITIES[k].label, x, y0 + 112, { "on": w.rarity == k, "col": Cards.ink_of(k) }) + 26
	# damage
	_label("Damage", x0, y0 + 168)
	var big := Mods._num(st.dmg) + "%"
	var dw := MI.text(self, Type.italic(700), big, Vector2(x0 + 96, y0 + 170), 30, Ink.INK)
	var rng_s := Mods._num(R.dmg[0]) + ("–" + Mods._num(R.dmg[1]) if R.dmg[1] != R.dmg[0] else "")
	MI.text(self, Type.italic(500), "kill hits  ·  %s%% combo  ·  %s%% for %s" % [Mods._num(st.dmg / 2.0), rng_s, ra.label], Vector2(x0 + 96 + dw + 12, y0 + 168), 16, Color(Ink.INK, 0.55))
	x = x0 + 545
	x += _button("dmg-", "− 0.5", x, y0 + 168) + 24
	x += _button("dmg+", "+ 0.5", x, y0 + 168) + 24
	_button("reroll", "Reroll", x, y0 + 168)
	# roll a whole copy, or clear
	x = x0 + 96
	x += _button("rollall", "Roll a random %s copy" % String(ra.label).to_lower(), x, y0 + 214) + 34
	_button("clear", "Clear modifiers", x, y0 + 214)
	# the modifier slots
	_label("Modifiers (%d of %d)" % [w.mods.size(), R.mods], x0, y0 + 270)
	if int(R.mods) == 0:
		MI.text(self, Type.italic(500), "Common weapons have no modifiers. Uncommon gets 1, and one more each rarity up.", Vector2(x0 + 96, y0 + 306), 16, Color(Ink.INK, 0.5))
	for i in int(R.mods):
		var y := y0 + 310 + i * 46
		MI.text(self, Type.italic(600), str(i + 1), Vector2(x0 + 70, y), 15, Color(Ink.INK, 0.45), 1)
		if i >= w.mods.size():
			_button("m:%d" % i, "— choose a modifier —", x0 + 96, y)
			continue
		var m: Dictionary = w.mods[i]
		var M: Dictionary = Mods.MOD[m.key]
		var opt := {}
		if m.has("curse"):
			opt.col = CURSE_COL
		elif m.get("blessed", false):
			opt.col = BLESS_COL
		var bx: float = x0 + 96 + _button("m:%d" % i, Mods.label(m), x0 + 96, y, opt) + 18
		var desc := Mods.text(m.key, Mods.value(m)) if M.has("base") else Mods.text(m.key)
		if m.has("curse"):
			desc += ", and " + Mods.text(m.curse, -float(Mods.MOD[m.curse].base))
		var lines := MI.wrap(Type.italic(500), desc, 15, minf(420.0, x1 - 340 - bx))
		for j in mini(2, lines.size()):
			MI.text(self, Type.italic(500), lines[j], Vector2(bx, y + j * 17 - (7 if lines.size() > 1 else 0)), 15, Color(Ink.INK, 0.6))
		bx = x1 - 330
		if M.tier == "common":
			bx += _button("t:%d" % i, "Blessed" if m.get("blessed", false) else ("Cursed" if m.has("curse") else "Normal"), bx, y, { "size": 16 }) + 34
		if m.has("curse"):
			_button("p:%d" % i, "− " + String(Mods.MOD[m.curse].name), bx, y, { "size": 16 })
		_button("x:%d" % i, "✕", x1 - 70, y, { "size": 16 })
	# what it all adds up to
	var tot := []
	for k in Mods.COMMON:
		if st[k] != 0.0:
			tot.append(Mods.text(k, st[k]))
	for k in st.has:
		tot.append(Mods.MOD[k].name)
	var tl := MI.wrap(Type.italic(500), "Totals: " + ("  ·  ".join(tot) if not tot.is_empty() else "no modifiers"), 15, F.size.x - 120)
	for j in mini(2, tl.size()):
		MI.text(self, Type.italic(500), tl[j], Vector2(x0, y1 - 82 + j * 18), 15, Color(Ink.INK, 0.6))
	x = x0
	x += _button("done", "Done", x, y1 - 34, { "size": 21 }) + 40
	_button("unequip", "Unequip", x, y1 - 34, { "size": 21 })
	MI.text(self, Type.italic(500), "A select  ·  B back  ·  common modifiers: Normal / Cursed / Blessed (Ancient)", Vector2(x1 - 40, y1 - 34), 15, Color(Ink.INK, 0.45), 1)
	if pick >= 0:
		_draw_picker()


## the modifier list: four columns by tier; ones already on this copy (other than common) are greyed out
func _draw_picker() -> void:
	draw_rect(Rect2(-20, -20, GW + 40, GH + 40), Color(236.0 / 255, 228.0 / 255, 211.0 / 255, 0.5))
	MI.card(self, PICK, 1470)
	MI.title(self, "Modifier for slot %d" % (pick + 1), Vector2(PICK.position.x + 40, PICK.position.y + 50), 26, 1471, -1)
	var cols := picker_cols()
	var cw := (PICK.size.x - 80) / cols.size()
	for ci in cols.size():
		var cx := PICK.position.x + 40 + ci * cw
		MI.text(self, Type.italic(700), Mods.TIERS[ci][1], Vector2(cx, PICK.position.y + 92), 16, Color(Ink.INK, 0.5))
		for ri in cols[ci].size():
			var key: String = cols[ci][ri]
			_button(key, Mods.MOD[key].name, cx + 6, PICK.position.y + 128 + ri * 34, { "pick": true, "size": 17, "off": taken(key, pick) })
	if Mods.MOD.has(pfocus):
		var M: Dictionary = Mods.MOD[pfocus]
		var d := Mods.text(pfocus, M.base) if M.has("base") else Mods.text(pfocus)
		var lines := MI.wrap(Type.italic(500), M.name + ": " + d, 16, PICK.size.x - 80)
		for j in mini(2, lines.size()):
			MI.text(self, Type.italic(500), lines[j], Vector2(PICK.position.x + 40, PICK.end.y - 30 - (lines.size() - 1 - j) * 19), 16, Color(Ink.INK, 0.65))
