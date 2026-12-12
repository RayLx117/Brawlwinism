extends Node2D
## The pause menu (Esc / Start): a wash of paper over the frozen fight and one ink-bordered sheet split in two. On the left
## the menu: Resume, Practice Tools, Settings, Main Menu, Exit Game (asks yes / no first). On the right the picked section's
## rows (grouped under small headings), previewed while you browse the left and entered only with ok or a click (back with
## B / Esc / left); a menu row with no section leaves the right blank. A choice opens a drop-down of its values (up / down,
## ok picks, back closes). Up / down never step faster than MOVE_GAP. No bumper tabs, so it never clashes with the card
## screens' tabs. Keyboard, controller and mouse (hover picks, click activates). Cosmetic and UI only: what a row does is up
## to the host (main.gd), through act(id), toggle / set_toggle, level / set_level, choice / choice_tint / choices /
## choice_index / set_choice and enabled(id).

const Ink = preload("res://art/ink.gd")
const Type = preload("res://ui/type.gd")
const MI = preload("res://ui/menu_ink.gd")

const GW := 1280.0
const GH := 720.0
const X0 := 190.0          # the sheet
const X1 := 1090.0
const Y0 := 34.0
const Y1 := 690.0
const DIV_X := X0 + 296.0  # the brush line between the menu and the section
const SIDE_X := X0 + 56.0  # the menu's labels
const PX := DIV_X + 50.0   # the section's labels
const ROW0 := Y0 + 122.0   # the first row's middle (both sides)
const SROW := 46.0         # px between menu rows...
const PROW := 40.0         # ...and section rows
const CONFIRM := Rect2(450, 270, 380, 170)   # the Exit Game yes / no card
const VAL_X0 := 800.0      # a value's ‹ ... › span
const VAL_X1 := X1 - 30.0
const SWITCH_X := 880.0
const LEVEL_X := 872.0     # a level row's bar: ten ink dashes from here
const LEVEL_STEP := 16.0
const OPEN := 0.14         # s: the sheet drops in this fast
const SWEEP := 0.12        # s: the picked row's underline sweeps in this fast
const POP_RISE := 0.16     # s: the Controls pop-up rises this fast
const CPOP := Rect2(130, 330, 1020, 382)
const MOVE_GAP := 0.12     # s: the least time between two up / down steps (held or mashed), so the pick never races off
const DROP_X0 := VAL_X0 - 24.0   # a choice's drop-down: its card...
const DROP_X1 := VAL_X1 + 12.0
const DROW := 32.0         # ...its rows...
const DROP_MAX := 8        # ...at most this many shown (it scrolls)
const DROP_OPEN := 0.09    # s: it opens this fast
const CROW := 24.0
const CONTROLS := [   # [what it does, keyboard, controller]
	["Move", "A D  or  ← →", "Left stick / D-pad"],
	["Jump (again in the air to flip, or off a wall)", "W  ↑  Space", "A / Y"],
	["Crouch, slide, fast fall", "S  ↓", "Down"],
	["Attack (a direction changes the move)", "J  X  or  left click", "X / B"],
	["Ability (once you have one)", "Right click", "–"],
	["Dash with a direction, parry alone", "Shift", "Bumpers / Triggers"],
	["Bot parries on / off", "P", "Back"],
	["Hitboxes on / off", "H", "Pause menu"],
	["Sword on / off (you, the bot)", "G,  B", "Pause menu"],
	["Full screen", "F11", "–"],
	["Pause", "Esc", "Start"],
]

## the menu: [label, id, kind]; "act" runs host.act(id), "tab" shows a section, "exit" asks yes / no, then host.act("quit")
var side := [
	["Resume", "resume", "act"],
	["Practice Tools", "practice", "tab"],
	["Settings", "settings", "tab"],
	["Main Menu", "home", "act"],
	["Exit Game", "quit", "exit"],
]
## each section's rows: [label, id, kind]; "head" a small heading (never picked); "act" runs host.act(id) ("controls" opens the
## Controls pop-up); "toggle" flips host.toggle(id) (ok / a click); "level" steps host.level(id) (0..1) by a tenth with left /
## right (ok and a click step it up, wrapping; a click on the bar sets it there); "choice" opens its drop-down (host.choices)
const TABS := {
	"practice": [
		["Round", "", "head"],
		["Restart Round", "restart", "act"],
		["Stage", "stage", "choice"],
		["Select Cards", "cards", "act"],
		["Bot’s Cards", "botcards", "act"],
		["Training", "", "head"],
		["Bot parries", "botparry", "toggle"],
		["Hitboxes", "boxes", "toggle"],
		["No card cooldowns", "nocd", "toggle"],
		["Damage numbers", "dmgnums", "toggle"],
		["Your colour", "colour", "choice"],
		["Bot’s colour", "botcolour", "choice"],
	],
	"settings": [
		["Video", "", "head"],
		["Display mode", "vmode", "choice"],
		["Resolution", "vres", "choice"],
		["Monitor", "vscreen", "choice"],
		["VSync", "vsync", "toggle"],
		["Frame rate cap", "vfps", "choice"],
		["Screen shake", "shake", "level"],
		["Show FPS", "showfps", "toggle"],
		["Audio", "", "head"],
		["Volume", "volume", "level"],
		["Help", "", "head"],
		["Controls", "controls", "act"],
	],
}
var host: Object
var is_open := false
var sel := 0               # the picked menu row
var tab := "practice"      # the section shown on the right
var in_tab := false        # the section has the focus
var psel := 0              # the picked section row
var _t := 0.0              # s since it opened
var _sel_t := 0.0          # s since the pick last moved
var _k := {}               # each switch's eased position (by id), 0 off .. 1 on
var _controls := false
var _ct := 0.0
var _confirm := false      # the Exit Game yes / no card is up...
var _yes := false          # ...and Yes is picked (No is, by default)
var _last_mouse := Vector2(-999, -999)
var _gap := 0.0            # s until up / down may step again
var _drop := {}            # the open drop-down: { id, row, sel, top (first row shown), list: [[name, tint], ...], t }


func _ready() -> void:
	visible = false


func open() -> void:
	is_open = true
	visible = true
	sel = 0
	in_tab = false
	_t = 0.0
	_sel_t = 0.0
	_controls = false
	_confirm = false
	_drop = {}
	_gap = 0.0
	_k = {}
	for rows in TABS.values():
		for it in rows:
			if it[2] == "toggle":
				_k[it[1]] = 1.0 if host.toggle(it[1]) else 0.0
	queue_redraw()


func close() -> void:
	is_open = false
	visible = false
	_controls = false
	_confirm = false
	_drop = {}


## open with the focus on a section row (back from the card screens: on Select Cards / Bot's Cards)
func focus_row(id: String) -> void:
	for i in side.size():
		if side[i][2] != "tab":
			continue
		var rs: Array = TABS[side[i][1]]
		for j in rs.size():
			if rs[j][1] == id and rs[j][2] != "head":
				_pick(i)
				in_tab = true
				psel = j
				return


func rows() -> Array:
	return TABS[tab]


func _enabled(id: String) -> bool:
	return host.enabled(id) if host.has_method("enabled") else true


## a section row that can be picked now (not a heading, not greyed out)
func _pickable(it: Array) -> bool:
	return it[2] != "head" and _enabled(it[1])


## one drawn frame of menu input: ui = the presses since the last frame (controls.gd take_ui())
func step(ui: Dictionary, delta: float) -> void:
	ui = ui.duplicate()
	_gap -= delta
	for a in ["up", "down"]:   # a steady rate: a step only once MOVE_GAP has passed since the last
		if ui.has(a):
			if _gap > 0.0:
				ui.erase(a)
			else:
				_gap = MOVE_GAP
	if not _drop.is_empty():
		_drop.t += delta
	_t += delta
	_sel_t += delta
	_ct += delta
	for id in _k:
		var want := 1.0 if host.toggle(id) else 0.0
		_k[id] += (want - _k[id]) * minf(1.0, delta * 18.0)
	if _controls:
		if ui.has("back") or ui.has("pause") or ui.has("ok") or ui.has("attack"):
			_controls = false
	elif _confirm:
		if ui.has("left") or ui.has("right"):
			_yes = not _yes
		if ui.has("ok"):
			_answer(_yes)
		elif ui.has("back") or ui.has("pause"):
			_answer(false)
	elif not _drop.is_empty():
		_step_drop(ui)
	elif in_tab:
		_step_tab(ui)
	elif ui.has("pause") or ui.has("back"):
		host.act("resume")
	else:
		var n := side.size()
		if ui.has("up"):
			_pick((sel + n - 1) % n)
		if ui.has("down"):
			_pick((sel + 1) % n)
		if ui.has("ok"):   # (only ok enters a section: right does nothing here)
			_activate_side(sel)
	queue_redraw()


func _step_tab(ui: Dictionary) -> void:
	var rs := rows()
	var lvl: bool = rs[psel][2] == "level" and _pickable(rs[psel])
	if ui.has("pause") or ui.has("back") or (ui.has("left") and not lvl):   # (left goes back, except on a level's bar)
		in_tab = false
		_sel_t = 0.0
		return
	if ui.has("up"):
		_pick_row(_next_row(-1))
	if ui.has("down"):
		_pick_row(_next_row(1))
	var it: Array = rs[psel]
	if not _pickable(it):
		return
	if ui.has("ok"):
		_activate_row(psel)
	if it[2] == "level":
		for d in [-1, 1]:
			if ui.has("left" if d < 0 else "right"):
				host.set_level(it[1], host.level(it[1]) + 0.1 * d)


## the open drop-down: up / down pick, ok sets it, back / left closes it as it was
func _step_drop(ui: Dictionary) -> void:
	if ui.has("pause") or ui.has("back") or ui.has("left"):
		_drop = {}
		return
	if ui.has("up"):
		_drop_pick(_drop.sel - 1)
	if ui.has("down"):
		_drop_pick(_drop.sel + 1)
	if ui.has("ok"):
		_drop_set(_drop.sel)


func _drop_pick(i: int) -> void:
	var n: int = _drop.list.size()
	_drop.sel = clampi(i, 0, n - 1)
	_drop.top = clampi(_drop.top, _drop.sel - DROP_MAX + 1, _drop.sel)


func _drop_set(i: int) -> void:
	var id: String = _drop.id
	_drop = {}
	if i != host.choice_index(id):
		host.set_choice(id, i)


func _open_drop(i: int) -> void:
	var it: Array = rows()[i]
	if not host.has_method("choices"):   # (a host without lists: step it on)
		host.step_choice(it[1], 1)
		return
	var list: Array = host.choices(it[1])
	if list.is_empty():
		return
	var at := clampi(int(host.choice_index(it[1])), 0, list.size() - 1)
	_drop = { "id": it[1], "row": i, "sel": at, "top": clampi(at - DROP_MAX / 2, 0, maxi(0, list.size() - DROP_MAX)), "list": list,
		"t": 0.0 }


## the drop-down's card (under its row, or over it when there's no room below)
func _drop_rect() -> Rect2:
	var n := mini(DROP_MAX, _drop.list.size())
	var h := n * DROW + 16.0
	var y := ROW0 + float(_drop.row) * PROW
	var top := y + 18.0
	if top + h > Y1 - 12.0:
		top = y - 18.0 - h
	return Rect2(DROP_X0, top, DROP_X1 - DROP_X0, h)


## the drop-down row at p (its index in the list), -1 off the rows
func _drop_at(p: Vector2) -> int:
	var r := _drop_rect()
	if not r.has_point(p):
		return -1
	var k := int(floor((p.y - r.position.y - 8.0) / DROW))
	var i: int = _drop.top + k
	return i if k >= 0 and k < mini(DROP_MAX, _drop.list.size()) and i < _drop.list.size() else -1


## the next row that can change, d rows on (wrapping)
func _next_row(d: int) -> int:
	var rs := rows()
	var i := psel
	for _n in rs.size():
		i = posmod(i + d, rs.size())
		if _pickable(rs[i]):
			return i
	return psel


func _pick(i: int) -> void:
	if i != sel:
		sel = i
		_sel_t = 0.0
	if side[sel][2] == "tab" and tab != side[sel][1]:
		tab = side[sel][1]
		psel = _first_row()


func _first_row() -> int:
	var rs := rows()
	for i in rs.size():
		if _pickable(rs[i]):
			return i
	return 0


func _pick_row(i: int) -> void:
	if i != psel:
		psel = i
		_sel_t = 0.0


func _activate_side(i: int) -> void:
	var it: Array = side[i]
	match it[2]:
		"tab":
			_pick(i)
			in_tab = true
			psel = _first_row()
			_sel_t = 0.0
		"exit":
			_confirm = true
			_yes = false
			_ct = 0.0
		_:
			host.act(it[1])


## the Exit Game card's answer
func _answer(yes: bool) -> void:
	_confirm = false
	if yes:
		host.act("quit")


## run section row i: a switch flips, a choice steps on, a level steps up a tenth (wrapping)
func _activate_row(i: int) -> void:
	var it: Array = rows()[i]
	match it[2]:
		"act":
			if it[1] == "controls":
				_controls = true
				_ct = 0.0
			else:
				host.act(it[1])
		"toggle":
			host.set_toggle(it[1], not host.toggle(it[1]))
		"choice":
			_open_drop(i)
		"level":
			var lv: float = host.level(it[1]) + 0.1
			host.set_level(it[1], 0.0 if lv > 1.05 else lv)


func _side_at(p: Vector2) -> int:
	if p.x < X0 or p.x > DIV_X:
		return -1
	var i := roundi((p.y - ROW0) / SROW)
	return i if i >= 0 and i < side.size() and absf(p.y - (ROW0 + i * SROW)) < SROW * 0.5 else -1


func _row_at(p: Vector2) -> int:
	if p.x < DIV_X or p.x > X1 or side[sel][2] != "tab":
		return -1
	var i := roundi((p.y - ROW0) / PROW)
	return i if i >= 0 and i < rows().size() and absf(p.y - (ROW0 + i * PROW)) < PROW * 0.5 else -1


func _input(e: InputEvent) -> void:
	if not is_open:
		return
	if e is InputEventMouseMotion:
		var p := get_local_mouse_position()
		if p.distance_to(_last_mouse) > 3.0 and _confirm:
			_last_mouse = p
			var at := _confirm_at(p)
			if at >= 0:
				_yes = at == 1
		elif p.distance_to(_last_mouse) > 3.0 and not _drop.is_empty():
			_last_mouse = p
			var k := _drop_at(p)
			if k >= 0:
				_drop.sel = k
		elif p.distance_to(_last_mouse) > 3.0 and not _controls:   # only real movement picks, so a resting cursor can't fight the keys
			_last_mouse = p
			var i := _side_at(p) if not in_tab else -1   # (in a section the menu only answers a click)
			if i >= 0:
				_pick(i)
			elif in_tab:   # (outside a section its rows only answer a click)
				var j := _row_at(p)
				if j >= 0 and _pickable(rows()[j]):
					_pick_row(j)
	elif e is InputEventMouseButton and e.pressed and not _drop.is_empty() and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		get_viewport().set_input_as_handled()
		var n: int = _drop.list.size()
		_drop.top = clampi(_drop.top + (1 if e.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1), 0, maxi(0, n - DROP_MAX))
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		if _controls:
			_controls = false
			return
		var mp := get_local_mouse_position()
		if not _drop.is_empty():   # a value picks it; anywhere else closes the list as it was
			var k := _drop_at(mp)
			if k >= 0:
				_drop_set(k)
			elif not _drop_rect().has_point(mp):
				_drop = {}
			return
		if _confirm:
			var at := _confirm_at(mp)
			if at >= 0:
				_answer(at == 1)
			elif not CONFIRM.has_point(mp):
				_answer(false)
			return
		var i := _side_at(mp)
		if i >= 0:
			in_tab = false
			_pick(i)
			_activate_side(i)
			return
		if side[sel][2] != "tab":
			return
		var j := _row_at(mp)
		if j < 0 or not _pickable(rows()[j]):
			return
		in_tab = true
		_pick_row(j)
		var it: Array = rows()[j]
		if it[2] == "level" and mp.x >= LEVEL_X - 8.0:   # on the bar: set it there
			host.set_level(it[1], clampf((mp.x - LEVEL_X + 6.0) / (LEVEL_STEP * 10.0), 0.0, 1.0))
		else:
			_activate_row(j)


func _draw() -> void:
	if not is_open:
		return
	var e := minf(1.0, _t / OPEN)
	draw_rect(Rect2(-20, -20, GW + 40, GH + 40), Color(236.0 / 255, 228.0 / 255, 211.0 / 255, 0.62 * e))   # paper over the frozen fight
	var drop := (1.0 - (1.0 - pow(1.0 - e, 3.0))) * -22.0   # the sheet drops in, easing out
	draw_set_transform(Vector2(0, drop))
	MI.card(self, Rect2(X0, Y0, X1 - X0, Y1 - Y0), 401, e)
	MI.title(self, "Paused", Vector2(X0 + 44, Y0 + 62), 38, 411, -1, Color(Ink.INK, e))
	Ink.fill_stroke(self, Ink.brush_path(PackedVector2Array([Vector2(DIV_X, Y0 + 34), Vector2(DIV_X - 1, (Y0 + Y1) * 0.5),
		Vector2(DIV_X + 1, Y1 - 30)]), 3.0, 0.05, 0.5, 0.5, 405), Color(Ink.INK, 0.45 * e))
	_draw_side(e)
	_draw_tab(e)
	if not _drop.is_empty():
		_draw_drop(e)
	var hint := "B / Esc: close" if not _drop.is_empty() else ("B / Esc / ←: back" if in_tab else "Esc: resume")
	MI.text(self, Type.italic(500), hint, Vector2(X1 - 30, Y1 - 18), 15, Color(Ink.INK, 0.5 * e), 1)
	draw_set_transform(Vector2.ZERO)
	if _controls:
		_draw_controls()
	if _confirm:
		_draw_confirm()


## the Exit Game card's answers: 0 No, 1 Yes, -1 neither (at p)
func _confirm_at(p: Vector2) -> int:
	var y := CONFIRM.position.y + 118.0
	if absf(p.y - y) > 24.0:
		return -1
	for k in 2:
		if absf(p.x - (CONFIRM.get_center().x + (k * 2 - 1) * 70.0)) < 60.0:
			return k
	return -1


## the Exit Game card: "Exit the game?", No and Yes side by side (No picked first)
func _draw_confirm() -> void:
	var e := MI.pop(minf(1.0, _ct / POP_RISE))
	draw_rect(Rect2(-20, -20, GW + 40, GH + 40), Color(236.0 / 255, 228.0 / 255, 211.0 / 255, 0.45 * minf(1.0, _ct / POP_RISE)))
	var r := CONFIRM
	draw_set_transform(r.get_center() * (1.0 - e), 0.0, Vector2(e, e))
	MI.card(self, r, 481)
	MI.title(self, "Exit the game?", Vector2(r.get_center().x, r.position.y + 56), 30, 491)
	var y := r.position.y + 118.0
	for k in 2:
		var on := (k == 1) == _yes
		var x := r.get_center().x + (k * 2 - 1) * 70.0
		var col := Ink.INK if on else MI.DIM
		var w := MI.text(self, Type.italic(700 if on else 600), ["No", "Yes"][k], Vector2(x, y + 8), 26, col, 0)
		if on:
			MI.underline(self, x - w * 0.5, w, y, 1.0, 495 + k)
	draw_set_transform(Vector2.ZERO)


## the menu on the left
func _draw_side(e: float) -> void:
	for i in side.size():
		var it: Array = side[i]
		var y := ROW0 + i * SROW
		var on := i == sel and not _controls and not _confirm
		var lit := on and not in_tab
		var shown: bool = it[2] == "tab" and it[1] == tab   # the section on the right
		var col := Ink.INK if lit or (shown and in_tab) else MI.DIM
		var w := MI.text(self, Type.italic(700 if lit or shown else 600), it[0], Vector2(SIDE_X, y + 8), 25, Color(col, col.a * e))
		if lit:   # picked: a brush stroke swept in under the label, an ink tick in the margin
			MI.underline(self, SIDE_X, w, y, minf(1.0, _sel_t / SWEEP), 420 + i)
			MI.tick(self, X0 + 24, y, 430 + i)
		elif shown and in_tab:   # the section being changed: a faint tick
			MI.tick(self, X0 + 24, y, 430 + i, Color(Ink.INK, 0.35 * e))
		if it[2] == "tab":   # a section: a small ink chevron after it
			MI.text(self, Type.italic(600), "›", Vector2(DIV_X - 26, y + 8), 25, Color(col, col.a * e * 0.8), 1)


## the picked section on the right: its title and rows (faded while the menu has the focus)
func _draw_tab(e: float) -> void:
	if side[sel][2] != "tab":   # a menu row with no section: the right stays blank
		return
	var f := e * (1.0 if in_tab else 0.6)
	var name := ""
	for it in side:
		if it[1] == tab:
			name = it[0]
	MI.title(self, name, Vector2(PX, Y0 + 62), 30, 471 + name.length(), -1, Color(Ink.INK, f))
	var wash: Color = Ink.PLAYER[0]
	var rs := rows()
	for i in rs.size():
		var it: Array = rs[i]
		var y := ROW0 + i * PROW
		if it[2] == "head":   # a small heading over its rows, with a faint brush rule
			var hw := MI.text(self, Type.italic(700), it[0], Vector2(PX - 14, y + 8), 18, Color(Ink.INK, 0.55 * f))
			Ink.fill_stroke(self, Ink.brush_path(PackedVector2Array([Vector2(PX + hw + 2, y + 2), Vector2(VAL_X1, y + 1)]), 1.6, 0.1, 0.5, 0.3, 560 + i),
				Color(Ink.INK, 0.18 * f))
			continue
		var ok := _enabled(it[1])
		var a := f * (1.0 if ok else 0.35)
		var on := in_tab and i == psel and not _controls
		var col := Ink.INK if on else MI.DIM
		var w := MI.text(self, Type.italic(700 if on else 600), it[0], Vector2(PX, y + 8), 24, Color(col, col.a * a))
		if on:
			MI.underline(self, PX, w, y, minf(1.0, _sel_t / SWEEP), 480 + i)
			MI.tick(self, DIV_X + 18, y, 490 + i)
		match it[2]:
			"act":   # opens something: a chevron at the right
				MI.text(self, Type.italic(600), "›", Vector2(VAL_X1, y + 8), 25, Color(col, col.a * a), 1)
			"toggle":
				MI.switch(self, SWITCH_X, y, _k.get(it[1], 0.0), 500 + i * 3, wash, a)
			"level":
				_level_bar(y, host.level(it[1]), a)
			"choice":
				_choice(y, host.choice(it[1]), host.choice_tint(it[1]), on, a, 530 + i, not _drop.is_empty() and _drop.row == i)


## a choice: its value on a faint brush rule, with a small ink chevron at the right that opens the drop-down (and a dab of
## the colour before the name, for the skin colours)
func _choice(y: float, name: String, tint: Color, on: bool, e: float, seed: int, open := false) -> void:
	var col := Ink.INK if on else MI.DIM
	var font := Type.italic(600)
	Ink.fill_stroke(self, Ink.brush_path(PackedVector2Array([Vector2(VAL_X0 - 6, y + 14), Vector2(VAL_X1 + 4, y + 13)]), 1.4, 0.1, 0.5, 0.3, seed),
		Color(Ink.INK, (0.35 if on else 0.16) * e))
	var cx := VAL_X1 - 3.0   # the chevron: down (up while its list is open)
	var dy := -3.0 if open else 3.0
	Ink.fill_stroke(self, Ink.brush_path(PackedVector2Array([Vector2(cx - 6, y - dy), Vector2(cx, y + dy), Vector2(cx + 6, y - dy)]), 2.2, 0.15, 0.6, 0.6, seed + 7),
		Color(col, col.a * e))
	var mid := (VAL_X0 + VAL_X1 - 16.0) * 0.5
	_value(y, name, tint, mid, Color(col, col.a * e), seed)


## a value's name centred at mid (the colour's dab before it)
func _value(y: float, name: String, tint: Color, mid: float, col: Color, seed: int, size := 18) -> void:
	var font := Type.italic(600)
	if tint.a > 0.0:
		mid += 10.0
		var w := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var r := RandomNumberGenerator.new()   # the dab: a wobbly wash of the colour, before the name
		r.seed = seed
		var dab := PackedVector2Array()
		for j in 14:
			var ang := TAU * j / 14.0
			dab.append(Vector2(mid - w * 0.5 - 14.0, y) + Vector2(cos(ang), sin(ang)) * (6.5 + r.randf() * 1.6))
		draw_colored_polygon(dab, Color(tint, 0.85 * col.a))
	MI.text(self, font, name, Vector2(mid, y + 7), size, col, 0)


## the open drop-down: an ink card under its row, its values listed (the picked one underlined, the one it's on now
## ticked), faint marks over the top or bottom edge when it scrolls
func _draw_drop(e: float) -> void:
	var u := MI.pop(minf(1.0, _drop.t / DROP_OPEN))
	var r := _drop_rect()
	var a := e * minf(1.0, _drop.t / DROP_OPEN)
	draw_set_transform(Vector2(r.get_center().x * (1.0 - u), r.position.y * (1.0 - u)), 0.0, Vector2(u, u))
	MI.card(self, r, 601 + int(_drop.row), a)
	var now := int(host.choice_index(_drop.id))
	var n: int = _drop.list.size()
	var mid := r.get_center().x
	for k in mini(DROP_MAX, n):
		var i: int = _drop.top + k
		var y := r.position.y + 8.0 + (k + 0.5) * DROW
		var on: bool = i == _drop.sel
		var it: Array = _drop.list[i]
		var col := Ink.INK if on else MI.DIM
		_value(y, str(it[0]), it[1], mid, Color(col, col.a * a), 610 + i, 19)
		if on:
			var w := Type.italic(600).get_string_size(str(it[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
			MI.underline(self, mid - w * 0.5, w, y, 1.0, 640 + i)
		if i == now:
			MI.tick(self, r.position.x + 18.0, y, 680 + i, Color(Ink.INK, 0.7 * a))
	for edge in [[_drop.top > 0, r.position.y + 6.0], [_drop.top + DROP_MAX < n, r.end.y - 6.0]]:   # more above / below
		if edge[0]:
			MI.text(self, Type.italic(700), "· · ·", Vector2(mid, edge[1] + 5.0), 16, Color(Ink.INK, 0.45 * a), 0)
	draw_set_transform(Vector2.ZERO)


## a level: ten slanted ink dashes, solid up to the level and faint past it, growing taller to the right
func _level_bar(y: float, v: float, e: float) -> void:
	for j in 10:
		var x := LEVEL_X + j * LEVEL_STEP
		var h := 7.0 + j * 0.9
		var full := j < roundi(v * 10.0)
		var col := Color(Ink.INK, (0.95 if full else 0.16) * e)
		var dash := PackedVector2Array([Vector2(x - 2.0, y + h * 0.5 + 1.0), Vector2(x + 2.4, y - h * 0.5), Vector2(x + 6.0, y - h * 0.5 - 0.6),
			Vector2(x + 1.6, y + h * 0.5 + 1.4)])
		Ink.fill(self, dash, col, 0.8)


## the Controls pop-up: rises from the bottom
func _draw_controls() -> void:
	var rise := 1.0 - pow(1.0 - minf(1.0, _ct / POP_RISE), 3.0)
	draw_set_transform(Vector2(0, (1.0 - rise) * 60.0))
	MI.card(self, CPOP, 461, rise)
	var cx0 := CPOP.position.x + 50.0
	var ck := 640.0
	var cc := 860.0
	var top := CPOP.position.y + 54.0
	MI.title(self, "Controls", Vector2(cx0, top), 30, 471, -1, Color(Ink.INK, rise))
	var head := Type.italic(700)
	MI.text(self, head, "Keyboard", Vector2(ck, top), 18, Color(Ink.INK, 0.7 * rise))
	MI.text(self, head, "Controller", Vector2(cc, top), 18, Color(Ink.INK, 0.7 * rise))
	for i in CONTROLS.size():
		var row: Array = CONTROLS[i]
		var y := top + 36.0 + i * CROW
		if i % 2 == 0:
			draw_rect(Rect2(cx0 - 10, y - 17, CPOP.size.x - 80, CROW - 1), Color(Ink.PLAYER[0], 0.09 * rise))
		MI.text(self, Type.italic(500), row[0], Vector2(cx0, y), 18, Color(Ink.INK, rise))
		MI.text(self, Type.roman(700), row[1], Vector2(ck, y), 17, Color(Ink.INK, rise))
		MI.text(self, Type.roman(700), row[2], Vector2(cc, y), 17, Color(Ink.INK, rise))
	MI.text(self, Type.italic(500), "B, Esc or click to close", Vector2(CPOP.end.x - 30, CPOP.end.y - 14), 15, Color(Ink.INK, 0.55 * rise), 1)
	draw_set_transform(Vector2.ZERO)
