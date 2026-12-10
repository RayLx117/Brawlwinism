extends Node2D
## The pause menu (Esc / Start), as in the prototype: a wash of paper over the frozen fight, an ink-bordered sheet titled
## "Paused" with the practice switches, and a Controls pop-up that rises from the bottom. Keyboard, controller and mouse
## (hover picks, click activates). Cosmetic and UI only: what a row does is up to the host (main.gd), through act(id),
## toggle(id) and set_toggle(id, on).

const Ink = preload("res://art/ink.gd")
const Type = preload("res://ui/type.gd")
const MI = preload("res://ui/menu_ink.gd")

const GW := 1280.0
const GH := 720.0
const X0 := 410.0          # the sheet's sides
const X1 := 870.0
const Y0 := 18.0           # its top
const ROW0 := 114.0        # the first row's middle
const ROW := 35.0          # px between rows
const OPEN := 0.14         # s: the sheet drops in this fast
const SWEEP := 0.12        # s: the picked row's underline sweeps in this fast
const POP_RISE := 0.16     # s: the Controls pop-up rises this fast
const CPOP := Rect2(130, 330, 1020, 382)
const CROW := 24.0
const LEVEL_X := X1 - 196.0   # a level row's bar: ten ink dashes from here
const LEVEL_STEP := 16.0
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

## [label, id, kind]: kind "act" runs host.act(id); "toggle" flips host.toggle(id); "level" steps host.level(id) (0..1) by a
## tenth with left / right (ok and a click step it up, wrapping; a click on the bar sets it there)
var items := [
	["Resume", "resume", "act"],
	["Restart Round", "restart", "act"],
	["Select Cards", "cards", "act"],
	["Bot’s Cards", "botcards", "act"],
	["Bot parries", "botparry", "toggle"],
	["Hitboxes", "boxes", "toggle"],
	["No card cooldowns", "nocd", "toggle"],
	["Damage numbers", "dmgnums", "toggle"],
	["Volume", "volume", "level"],
	["Your colour", "colour", "choice"],
	["Bot’s colour", "botcolour", "choice"],
	["Controls", "controls", "act"],
	["Main Menu", "home", "act"],
]
var host: Object
var is_open := false
var sel := 0
var _t := 0.0              # s since it opened
var _sel_t := 0.0          # s since the pick last moved
var _k := []               # each switch's eased position, 0 off .. 1 on
var _controls := false
var _ct := 0.0
var _last_mouse := Vector2(-999, -999)


func _ready() -> void:
	visible = false


func open() -> void:
	is_open = true
	visible = true
	sel = 0
	_t = 0.0
	_sel_t = 0.0
	_controls = false
	_k = []
	for it in items:
		_k.append(1.0 if it[2] == "toggle" and host.toggle(it[1]) else 0.0)
	queue_redraw()


func close() -> void:
	is_open = false
	visible = false
	_controls = false


## one drawn frame of menu input: ui = the presses since the last frame (controls.gd take_ui())
func step(ui: Dictionary, delta: float) -> void:
	_t += delta
	_sel_t += delta
	_ct += delta
	for i in items.size():
		if items[i][2] == "toggle":
			var want := 1.0 if host.toggle(items[i][1]) else 0.0
			_k[i] += (want - _k[i]) * minf(1.0, delta * 18.0)
	if _controls:
		if ui.has("back") or ui.has("pause") or ui.has("ok") or ui.has("attack"):
			_controls = false
	elif ui.has("pause") or ui.has("back"):
		host.act("resume")
	else:
		var n := items.size()
		if ui.has("up"):
			_pick((sel + n - 1) % n)
		if ui.has("down"):
			_pick((sel + 1) % n)
		if ui.has("ok"):
			_activate(sel)
		if items[sel][2] == "toggle":
			if ui.has("left"):
				_activate(sel, 0)
			if ui.has("right"):
				_activate(sel, 1)
		elif items[sel][2] == "choice":
			if ui.has("left"):
				host.step_choice(items[sel][1], -1)
			if ui.has("right"):
				host.step_choice(items[sel][1], 1)
		elif items[sel][2] == "level":
			if ui.has("left"):
				host.set_level(items[sel][1], host.level(items[sel][1]) - 0.1)
			if ui.has("right"):
				host.set_level(items[sel][1], host.level(items[sel][1]) + 0.1)
	queue_redraw()


func _pick(i: int) -> void:
	if i != sel:
		sel = i
		_sel_t = 0.0


## run row i; v: -1 flips a switch, 0 / 1 sets it
func _activate(i: int, v := -1) -> void:
	var it: Array = items[i]
	if it[2] == "toggle":
		var on: bool = not host.toggle(it[1]) if v < 0 else v == 1
		host.set_toggle(it[1], on)
	elif it[2] == "choice":
		host.step_choice(it[1], 1)
	elif it[2] == "level":
		var lv: float = host.level(it[1]) + 0.1
		host.set_level(it[1], 0.0 if lv > 1.05 else lv)
	elif it[1] == "controls":
		_controls = true
		_ct = 0.0
	else:
		host.act(it[1])


func _row_at(p: Vector2) -> int:
	if p.x < X0 or p.x > X1:
		return -1
	var i := roundi((p.y - ROW0) / ROW)
	return i if i >= 0 and i < items.size() and absf(p.y - (ROW0 + i * ROW)) < ROW * 0.5 else -1


func _input(e: InputEvent) -> void:
	if not is_open:
		return
	if e is InputEventMouseMotion:
		var p := get_local_mouse_position()
		if p.distance_to(_last_mouse) > 3.0:   # only real movement picks, so a resting cursor can't fight the keys
			_last_mouse = p
			if not _controls:
				var i := _row_at(p)
				if i >= 0:
					_pick(i)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		if _controls:
			_controls = false
			return
		var mp := get_local_mouse_position()
		var i := _row_at(mp)
		if i >= 0:
			_pick(i)
			if items[i][2] == "choice" and mp.x >= LEVEL_X - 24.0 and mp.x < LEVEL_X - 2.0:   # the left arrow steps back
				host.step_choice(items[i][1], -1)
			elif items[i][2] == "level" and mp.x >= LEVEL_X - 8.0:   # on the bar: set it there
				host.set_level(items[i][1], clampf((mp.x - LEVEL_X + 6.0) / (LEVEL_STEP * 10.0), 0.0, 1.0))
			else:
				_activate(i)


func _draw() -> void:
	if not is_open:
		return
	var e := minf(1.0, _t / OPEN)
	draw_rect(Rect2(-20, -20, GW + 40, GH + 40), Color(236.0 / 255, 228.0 / 255, 211.0 / 255, 0.62 * e))   # paper over the frozen fight
	var drop := (1.0 - (1.0 - pow(1.0 - e, 3.0))) * -22.0   # the sheet drops in, easing out
	draw_set_transform(Vector2(0, drop))
	var y1 := ROW0 + (items.size() - 1) * ROW + 26.0
	MI.card(self, Rect2(X0, Y0, X1 - X0, y1 - Y0), 401, e)
	MI.title(self, "Paused", Vector2((X0 + X1) * 0.5, Y0 + 56), 38, 411, 0, Color(Ink.INK, e))
	var wash: Color = Ink.PLAYER[0]
	for i in items.size():
		var it: Array = items[i]
		var y := ROW0 + i * ROW
		var on := i == sel and not _controls
		var sw: bool = it[2] == "toggle" or it[2] == "level" or it[2] == "choice"
		var lx := X0 + 56.0 if sw else (X0 + X1) * 0.5
		var col := Ink.INK if on else MI.DIM
		var w := MI.text(self, Type.italic(700 if on else 600), it[0], Vector2(lx, y + 8), 25, Color(col, col.a * e), -1 if sw else 0)
		if on:   # picked: a brush stroke swept in under the label, an ink tick in the margin
			var l := lx if sw else lx - w * 0.5
			MI.underline(self, l, w, y, minf(1.0, _sel_t / SWEEP), 420 + i)
			MI.tick(self, X0 + 24, y, 430 + i)
		if it[2] == "toggle":
			MI.switch(self, X1 - 116.0, y, _k[i], 440 + i * 3, wash, e)
		elif it[2] == "level":
			_level_bar(y, host.level(it[1]), e)
		elif it[2] == "choice":
			_choice(y, host.choice(it[1]), host.choice_tint(it[1]), on, e, 450 + i)
	draw_set_transform(Vector2.ZERO)
	if _controls:
		_draw_controls()


## a choice: ‹ a dab of the colour, its name › (the skin colour rows)
func _choice(y: float, name: String, tint: Color, on: bool, e: float, seed: int) -> void:
	var col := Ink.INK if on else MI.DIM
	var font := Type.italic(600)
	MI.text(self, font, "‹", Vector2(LEVEL_X - 16.0, y + 8), 25, Color(col, col.a * e))
	MI.text(self, font, "›", Vector2(X1 - 18.0, y + 8), 25, Color(col, col.a * e), 1)
	MI.text(self, font, name, Vector2((LEVEL_X + 12.0 + X1 - 30.0) * 0.5, y + 7), 18, Color(col, col.a * e), 0)
	var r := RandomNumberGenerator.new()   # the dab: a wobbly wash of the colour, beside the name
	r.seed = seed
	var dab := PackedVector2Array()
	for j in 14:
		var a := TAU * j / 14.0
		dab.append(Vector2(LEVEL_X + 5.0, y) + Vector2(cos(a), sin(a)) * (6.5 + r.randf() * 1.6))
	draw_colored_polygon(dab, Color(tint, 0.85 * e))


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
