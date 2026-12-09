extends Node2D
## The card screen (Select Cards / Bot's Cards, from the pause menu), as in the prototype: Equipped (the gear slots: Weapon,
## Companion, Air Dash, Parry, Ability) and a row of passive slots ending in "+", the full card of whatever is picked, then the
## category tabs and the gallery. Keyboard / controller: arrows move, A / Enter selects, B / Backspace back, LB / RB (or Q / E)
## flip categories, Start / Esc resumes. Mouse: hover picks, click selects (tabs lift under the mouse and switch on a click).
## Selecting a weapon card opens the forge (ui/forge_view.gd). The loadout is the host's: { weapon, weapon_spec, companion,
## airDash, parry, ability, passives: [] } (card ids; weapon_spec the rolled copy).

const Ink = preload("res://art/ink.gd")
const Type = preload("res://ui/type.gd")
const MI = preload("res://ui/menu_ink.gd")
const CI = preload("res://ui/card_ink.gd")
const Cards = preload("res://cards/cards.gd")
const ForgeView = preload("res://ui/forge_view.gd")

const GW := 1280.0
const GH := 720.0
const SHEET := Rect2(90, 20, 1100, 688)
const SLOT := { "x": 140.0, "y": 124.0, "w": 96.0, "h": 110.0, "gap": 22.0, "y2": 272.0 }
const GAL := { "x": 140.0, "y": 456.0, "w": 80.0, "h": 104.0, "gap": 14.0, "cols": 11, "rows": 2 }
const TAB_Y := 432.0
const DIV_Y := 398.0
const FULL := Rect2(770, 92, 212, 296)
const PASS_VIS := 8
enum { R_GEAR, R_PASS, R_TABS, R_GAL }

var host: Object
var is_open := false
var who := 0
var loadout: Dictionary
var row := 0
var col := 0
var tab := 0
var scroll := 0
var pass_scroll := 0
var pass_slot := -1
var pass_pick := false
var _t := 0.0
var _sel_t := 0.0
var _hits := []
var _hover_tab := -1
var _hk := []
var _last_mouse := Vector2(-999, -999)
var forge: Node2D


func _ready() -> void:
	visible = false
	forge = ForgeView.new()
	forge.cards = self
	add_child(forge)
	for i in Cards.TABS.size():
		_hk.append(0.0)


func open(n: int, l: Dictionary) -> void:
	who = n
	loadout = l
	is_open = true
	visible = true
	row = 0
	col = 0
	scroll = 0
	pass_scroll = 0
	pass_pick = false
	_t = 0.0
	_sel_t = 0.0
	_hover_tab = -1
	queue_redraw()


func close() -> void:
	is_open = false
	visible = false
	forge.close()


func gallery() -> Array:
	return Cards.of_type(Cards.TABS[tab][0])


func _focus(r: int, c: int) -> void:
	if r != row or c != col:
		row = r
		col = c
		_sel_t = 0.0


func _set_tab(i: int) -> void:
	tab = i
	scroll = 0
	if row == R_GAL:
		_focus(R_GAL, mini(col, maxi(0, gallery().size() - 1)))


func _tab_of(type: String) -> int:
	for i in Cards.TABS.size():
		if Cards.TABS[i][0] == type:
			return i
	return 0


func is_equipped(c: Dictionary) -> bool:
	if c.type == "passive":
		return (loadout.passives as Array).has(c.id)
	return loadout.get(c.type, "") == c.id


## the card as shown: an equipped weapon shows its copy's rarity
func shown(c: Dictionary) -> Dictionary:
	if c.type == "weapon" and loadout.weapon == c.id and not (loadout.weapon_spec as Dictionary).is_empty():
		var s := c.duplicate()
		s.rarity = loadout.weapon_spec.rarity
		return s
	return c


func spec_of(c: Dictionary) -> Dictionary:
	if c.type == "weapon" and loadout.weapon == c.id:
		return loadout.weapon_spec
	return {}


func _equip_toggle(c: Dictionary) -> void:
	if c.get("soon", false):
		return
	if c.type != "passive":
		if loadout.has(c.type):
			loadout[c.type] = "" if loadout[c.type] == c.id else c.id
		return
	var P: Array = loadout.passives
	var at := P.find(c.id)
	if at >= 0:   # already on: take it off, and its slot closes up
		P.remove_at(at)
		return
	if pass_pick and pass_slot >= 0 and pass_slot < P.size():   # came from a filled slot: swap it
		P[pass_slot] = c.id
	else:   # otherwise it takes a new slot at the end, and the "+" moves along
		P.append(c.id)
	pass_pick = false


func _keep_pass_in_view() -> void:
	var pass_n: int = loadout.passives.size() + 1
	if row == R_PASS:
		if col < pass_scroll:
			pass_scroll = col
		elif col >= pass_scroll + PASS_VIS:
			pass_scroll = col - PASS_VIS + 1
	pass_scroll = clampi(pass_scroll, 0, maxi(0, pass_n - PASS_VIS))


func _activate(r: int, c: int) -> void:
	if r == R_GEAR and loadout.get(Cards.SLOTS[c][0], "") != "":   # a filled slot: unequip it
		var k: String = Cards.SLOTS[c][0]
		loadout[k] = ""
		if k == "weapon":
			loadout.weapon_spec = {}
		return
	if r == R_PASS and c < loadout.passives.size():   # a filled passive slot: take it off (the row closes up)
		loadout.passives.remove_at(c)
		return
	if r == R_GEAR or r == R_PASS:   # an empty slot: show its cards in the gallery
		if r == R_PASS:
			pass_slot = c
			pass_pick = true
		_set_tab(_tab_of(Cards.SLOTS[c][0] if r == R_GEAR else "passive"))
		if not gallery().is_empty():
			_focus(R_GAL, 0)
		else:
			_focus(R_TABS, tab)
	elif r == R_TABS:
		_set_tab(c)
		_focus(R_TABS, c)
	else:
		var g := gallery()
		if c < g.size():
			var card: Dictionary = g[c]
			if card.type == "weapon":
				forge.open(card)
			else:
				_equip_toggle(card)


## one drawn frame of input
func step(ui: Dictionary, delta: float) -> void:
	_t += delta
	_sel_t += delta
	for i in _hk.size():
		_hk[i] += ((1.0 if i == _hover_tab else 0.0) - _hk[i]) * minf(1.0, delta * 16.0)
	queue_redraw()
	if forge.is_open:
		forge.step(ui, delta)
		return
	if ui.has("pause"):
		host.act("resume")
		return
	if ui.has("back"):
		host.act("cards_back")
		return
	var n := Cards.TABS.size()
	if ui.has("tabL") or ui.has("tabR"):
		_set_tab((tab + (1 if ui.has("tabR") else n - 1)) % n)
		if row == R_TABS:
			_focus(R_TABS, tab)
	var g := gallery()
	var pass_n: int = loadout.passives.size() + 1
	var row_len := [Cards.SLOTS.size(), pass_n, n, g.size()]
	var r := row
	var c := col
	if r == R_GAL and g.is_empty():
		r = R_TABS
		c = tab
	if ui.has("left"):
		c = maxi(0, c - 1)
	if ui.has("right"):
		c = mini(row_len[r] - 1, c + 1)
	if ui.has("down"):
		if r == R_GAL:
			if c + GAL.cols < g.size():
				c += GAL.cols
		elif r == R_GEAR:
			r = R_PASS
			c = mini(pass_scroll + c, pass_n - 1)
		elif r == R_PASS:
			r = R_TABS
			c = tab
		elif not g.is_empty():
			r = R_GAL
			c = 0
	if ui.has("up"):
		if r == R_GAL and c >= GAL.cols:
			c -= GAL.cols
		elif r == R_GAL:
			r = R_TABS
			c = tab
		elif r == R_TABS:
			r = R_PASS
			c = mini(pass_scroll + c, pass_n - 1)
		elif r == R_PASS:
			r = R_GEAR
			c = clampi(c - pass_scroll, 0, Cards.SLOTS.size() - 1)
	if r == R_PASS:
		c = mini(c, pass_n - 1)
	_focus(r, c)
	_keep_pass_in_view()
	if row == R_GAL:   # keep the focused card's row on screen
		var rr := col / int(GAL.cols)
		if rr < scroll:
			scroll = rr
		elif rr >= scroll + int(GAL.rows):
			scroll = rr - int(GAL.rows) + 1
	if ui.has("ok"):
		_activate(row, col)


func _hit(p: Vector2) -> Dictionary:
	for h in _hits:
		if (h.r as Rect2).has_point(p):
			return h
	return {}


func _input(e: InputEvent) -> void:
	if not is_open:
		return
	if forge.is_open:
		forge.on_input(e)
		return
	if e is InputEventMouseMotion:
		var p := get_local_mouse_position()
		var h := _hit(p)
		_hover_tab = h.col if not h.is_empty() and h.row == R_TABS else -1
		if p.distance_to(_last_mouse) > 3.0:
			_last_mouse = p
			if not h.is_empty() and h.row >= 0 and h.row != R_TABS:
				_focus(h.row, h.col)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		var h := _hit(get_local_mouse_position())
		if h.is_empty():
			return
		if h.row == -1:   # the back link
			host.act("cards_back")
			return
		_focus(h.row, h.col)
		_activate(h.row, h.col)


func _section(s: String, x: float, y: float) -> void:
	MI.text(self, Type.italic(700), s, Vector2(x, y), 19, Color(Ink.INK, 0.7))


## one equipped slot: its label at the top with a short brush underline, then the card (or "empty")
func _slot(x: float, y: float, label: String, c: Dictionary, f: bool, seed: int) -> void:
	var r := Rect2(x, y, SLOT.w, SLOT.h)
	if not c.is_empty():
		CI.face(self, c, r, f, seed, _t, 30.0)
	else:
		CI.frame(self, r, seed, f, true)
	var cx: float = x + SLOT.w * 0.5
	var lw := MI.text(self, Type.italic(700), label, Vector2(cx, y + 24), 16, Ink.INK, 0, 4)
	Ink.fill_stroke(self, Ink.brush_path(PackedVector2Array([Vector2(cx - lw / 2, y + 30), Vector2(cx, y + 31), Vector2(cx + lw / 2 + 2, y + 29)]), 2.2, 0.05, 0.55, 0.3, seed + 7), Ink.INK)
	if c.is_empty():
		MI.text(self, Type.italic(500), "empty", Vector2(cx, y + SLOT.h / 2 + 22), 14, Color(Ink.INK, 0.4), 0)
	if f:
		MI.tick(self, x - 20, y + SLOT.h / 2, seed + 8)


func _draw() -> void:
	if not is_open:
		return
	_hits = []
	draw_rect(Rect2(-20, -20, GW + 40, GH + 40), Color(236.0 / 255, 228.0 / 255, 211.0 / 255, 0.62))
	var g := gallery()
	MI.card(self, SHEET, 501)
	MI.title(self, "Bot’s Cards" if who == 1 else "Select Cards", Vector2(SLOT.x, 76), 34, 511, -1)
	MI.text(self, Type.italic(500), "A select  ·  B back  ·  LB / RB or Q / E category  ·  Start resume", Vector2(SHEET.end.x - 40, 74), 16, Color(Ink.INK, 0.55), 1)
	_hits.append({ "row": -1, "col": 0, "r": Rect2(SHEET.end.x - 520, 54, 490, 28) })
	# equipped: the gear slots, then the passives row
	_section("Equipped", SLOT.x, 112)
	for i in Cards.SLOTS.size():
		var x: float = SLOT.x + i * (SLOT.w + SLOT.gap)
		var f := row == R_GEAR and col == i
		var id: String = loadout.get(Cards.SLOTS[i][0], "")
		_slot(x, SLOT.y + (-4.0 if f else 0.0), Cards.SLOTS[i][1], shown(Cards.by_id(id)) if id != "" else {}, f, 520 + i * 9)
		_hits.append({ "row": R_GEAR, "col": i, "r": Rect2(x, SLOT.y, SLOT.w, SLOT.h) })
	_keep_pass_in_view()
	var PS: Array = loadout.passives
	var pass_n := PS.size() + 1
	var ps1 := mini(pass_n, pass_scroll + PASS_VIS)
	_section("Passives" + (" (%d)" % PS.size() if PS.size() > 0 else ""), SLOT.x, SLOT.y2 - 12)
	for i in range(pass_scroll, ps1):
		var x: float = SLOT.x + (i - pass_scroll) * (SLOT.w + SLOT.gap)
		var f := row == R_PASS and col == i
		var y: float = SLOT.y2 + (-4.0 if f else 0.0)
		if i < PS.size():
			_slot(x, y, "Passive %d" % (i + 1), Cards.by_id(PS[i]), f, 620 + i * 9)
		else:   # the "+" slot: a dashed card with a big brushed cross
			CI.frame(self, Rect2(x, y, SLOT.w, SLOT.h), 690, f, true)
			var cx: float = x + SLOT.w / 2
			var cy: float = y + SLOT.h / 2 - 6
			var col_ := Ink.INK if f else Color(Ink.INK, 0.55)
			Ink.fill_stroke(self, Ink.brush_path(PackedVector2Array([Vector2(cx - 19, cy + 1), Vector2(cx, cy), Vector2(cx + 19, cy - 1)]), 7, 0.12, 0.3, 0.4, 691), col_)
			Ink.fill_stroke(self, Ink.brush_path(PackedVector2Array([Vector2(cx + 1, cy - 19), Vector2(cx, cy), Vector2(cx - 1, cy + 19)]), 7, 0.12, 0.3, 0.4, 692), col_)
			MI.text(self, Type.italic(500), "add passive", Vector2(cx, y + SLOT.h - 14), 14, Color(Ink.INK, 0.5), 0)
			if f:
				MI.tick(self, x - 20, y + SLOT.h / 2, 693)
		_hits.append({ "row": R_PASS, "col": i, "r": Rect2(x, SLOT.y2, SLOT.w, SLOT.h) })
	if pass_scroll > 0:
		MI.text(self, Type.italic(600), "◀", Vector2(SLOT.x - 22, SLOT.y2 + SLOT.h / 2 + 5), 15, Color(Ink.INK, 0.5), 1)
	if ps1 < pass_n:
		MI.text(self, Type.italic(600), "▶ %d more" % (pass_n - ps1), Vector2(SLOT.x + PASS_VIS * (SLOT.w + SLOT.gap) - 8, SLOT.y2 + SLOT.h / 2 + 5), 15, Color(Ink.INK, 0.5))
	# details: the full card of the focused slot or card, or what the slot is
	var dx: float = SLOT.x + Cards.SLOTS.size() * (SLOT.w + SLOT.gap) + 30
	var dy: float = SLOT.y + 22
	var head := ""
	var body := []
	var card := {}
	if row == R_GEAR:
		var s: Array = Cards.SLOTS[col]
		var id: String = loadout.get(s[0], "")
		card = Cards.by_id(id) if id != "" else {}
		head = s[1] + " slot"
		if card.is_empty():
			body = ["One " + String(s[1]).to_lower() + " card at a time.", "Nothing equipped."]
	elif row == R_PASS:
		card = Cards.by_id(PS[col]) if col < PS.size() else {}
		head = "Add a passive"
		if card.is_empty():
			body = ["Pick a passive card to add it.", "A new slot opens after each one."]
	elif row == R_TABS:
		head = Cards.TABS[tab][1]
		body = ["%d %s" % [g.size(), "card" if g.size() == 1 else "cards"]]
	elif col < g.size():
		card = g[col]
	if not card.is_empty():
		CI.full(self, shown(card), FULL, 700, _t, spec_of(card))
		if not spec_of(card).is_empty():
			var lines := MI.wrap(Type.italic(500), "Select it in the gallery to open the forge.", 14, SHEET.end.x - 40 - (FULL.end.x + 18))
			for i in lines.size():
				MI.text(self, Type.italic(500), lines[i], Vector2(FULL.end.x + 18, FULL.end.y - 30 + i * 18), 14, Color(Ink.INK, 0.55))
	else:
		MI.text(self, Type.italic(700), head, Vector2(dx, dy), 22, Ink.INK)
		for i in mini(7, body.size()):
			MI.text(self, Type.italic(500), body[i], Vector2(dx, dy + 30 + i * 20), 17, Color(Ink.INK, 0.65))
	# the divider, then the category tabs with the bumper hints either side
	Ink.fill_stroke(self, Ink.brush_path(PackedVector2Array([Vector2(SLOT.x - 6, DIV_Y), Vector2(640, DIV_Y + 1), Vector2(SHEET.end.x - 44, DIV_Y - 1)]), 3, 0.03, 0.4, 0.4, 590), Ink.INK)
	MI.text(self, Type.italic(700), "LB", Vector2(SLOT.x - 22, TAB_Y - 2), 13, Color(Ink.INK, 0.45), 1)
	var tx: float = SLOT.x
	for i in Cards.TABS.size():
		var act := i == tab
		var f := row == R_TABS and col == i
		var hk: float = _hk[i]
		var font := Type.italic(700 if act else 600)
		var label: String = Cards.TABS[i][1]
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		var sc := 1.0 + 0.12 * hk   # hovered: grows a little about its middle and darkens toward full ink
		draw_set_transform(Vector2(tx + w / 2, TAB_Y - 7), 0.0, Vector2(sc, sc))
		MI.text(self, font, label, Vector2(-w / 2, 7), 22, Ink.INK if act else Color(Ink.INK, 0.55 + 0.4 * hk))
		draw_set_transform_matrix(Transform2D.IDENTITY)
		if act:
			var k := minf(1.0, _sel_t / 0.12) if f else 1.0
			Ink.fill_stroke(self, Ink.brush_path(PackedVector2Array([Vector2(tx - 3, TAB_Y + 8), Vector2(tx + w * 0.5 * k, TAB_Y + 9), Vector2(tx + (w + 5) * k, TAB_Y + 7)]), 3.5, 0.05, 0.55, 0.3, 600 + i), Ink.INK)
		if f:
			MI.tick(self, tx - 20, TAB_Y - 7, 610 + i)
		_hits.append({ "row": R_TABS, "col": i, "r": Rect2(tx - 6, TAB_Y - 24, w + 12, 38) })
		tx += w + 36.0
	MI.text(self, Type.italic(700), "RB", Vector2(tx - 22, TAB_Y - 2), 13, Color(Ink.INK, 0.45))
	# the gallery
	if g.is_empty():
		MI.text(self, Type.italic(600), "No cards yet", Vector2(SHEET.get_center().x, 560), 24, Color(Ink.INK, 0.45), 0)
		var sub: String = (Cards.TABS[tab][1] + " cards will show up here.") if tab > 0 else "Weapons, companions and augments will show up here."
		MI.text(self, Type.italic(500), sub, Vector2(SHEET.get_center().x, 590), 17, Color(Ink.INK, 0.38), 0)
	else:
		var first := scroll * int(GAL.cols)
		var rows_all := ceili(g.size() / float(GAL.cols))
		var mx := SHEET.end.x - 30
		if scroll > 0:
			MI.text(self, Type.italic(600), "▲ more", Vector2(mx, GAL.y + 14), 15, Color(Ink.INK, 0.5), 1)
		if scroll + int(GAL.rows) < rows_all:
			MI.text(self, Type.italic(600), "more ▼", Vector2(mx, GAL.y + 2 * GAL.h + GAL.gap - 4), 15, Color(Ink.INK, 0.5), 1)
		var shown_n := mini(g.size() - first, int(GAL.cols) * int(GAL.rows))
		for j in shown_n:
			var i := first + j
			var c: Dictionary = g[i]
			var x: float = GAL.x + (j % int(GAL.cols)) * (GAL.w + GAL.gap)
			var f := row == R_GAL and col == i
			var y: float = GAL.y + (j / int(GAL.cols)) * (GAL.h + GAL.gap) + (-4.0 if f else 0.0)
			CI.face(self, shown(c), Rect2(x, y, GAL.w, GAL.h), f, 700 + i * 5, _t)
			if is_equipped(c):
				MI.text(self, Type.italic(700), "equipped", Vector2(x + GAL.w / 2, y + 17), 12, Ink.INK, 0, 3)
			if f:
				MI.tick(self, x - 16, y + GAL.h / 2, 800 + i)
			_hits.append({ "row": R_GAL, "col": i, "r": Rect2(x, y, GAL.w, GAL.h) })
