extends Node
## Reads the keyboard, mouse and controllers into one input packet per sim frame (see core/input.gd). Bindings live here in code
## (no project input map, so a content update can change them). Presses are caught as events, so a tap shorter than a frame
## still counts.
##   A/D or arrows: move · W/Up/Space: jump (W/Up also aim up) · S/Down: crouch, slide, fast fall · J/X or left click: attack
##   Shift: dash with a direction, parry without · right click: ability · H: hitboxes · P: bot parry · G / B: sword on or off (you / the bot) · Esc: pause
## Controller: left stick or d-pad move and aim · A/Y jump · X/B attack · bumpers and triggers = Shift · Back: bot parry · Start: pause

const In = preload("res://netcode/input.gd")

const KEYS := {
	KEY_A: ["left"], KEY_LEFT: ["left"], KEY_D: ["right"], KEY_RIGHT: ["right"], KEY_S: ["down"], KEY_DOWN: ["down"],
	KEY_W: ["jump", "up"], KEY_UP: ["jump", "up"], KEY_SPACE: ["jump", "ok"], KEY_J: ["attack"], KEY_X: ["attack", "snipe"],
	KEY_SHIFT: ["shift"], KEY_P: ["botmode"], KEY_H: ["boxes"], KEY_ESCAPE: ["pause"], KEY_ENTER: ["ok"], KEY_KP_ENTER: ["ok"],
	KEY_BACKSPACE: ["back"], KEY_F11: ["fullscreen"], KEY_G: ["weapon"], KEY_B: ["botweapon"],
	KEY_Q: ["tabL"], KEY_E: ["tabR"],
}
const PAD := {
	JOY_BUTTON_A: ["jump", "ok"], JOY_BUTTON_Y: ["jump"], JOY_BUTTON_X: ["attack", "snipe"], JOY_BUTTON_B: ["attack", "back"],
	JOY_BUTTON_LEFT_SHOULDER: ["shift", "tabL"], JOY_BUTTON_RIGHT_SHOULDER: ["shift", "tabR"], JOY_BUTTON_BACK: ["botmode"],
	JOY_BUTTON_START: ["pause"], JOY_BUTTON_DPAD_LEFT: ["left"], JOY_BUTTON_DPAD_RIGHT: ["right"], JOY_BUTTON_DPAD_UP: ["up"],
	JOY_BUTTON_DPAD_DOWN: ["down"],
}
const MOUSE := { MOUSE_BUTTON_LEFT: ["attack"], MOUSE_BUTTON_RIGHT: ["ability"] }
const BITS := { "left": In.LEFT, "right": In.RIGHT, "up": In.UP, "down": In.DOWN, "jump": In.JUMP, "attack": In.ATTACK,
	"shift": In.SHIFT, "ability": In.ABILITY, "snipe": In.SNIPE }
const STICK_DEAD := 0.35
const STICK_FALL := 0.15   # a held direction lets go only this far back inside its line
const TRIGGER := 0.4
const REPEAT := [0.4, 0.13]   # s: a stick held in a direction steps a menu again after the first, then this often

var _held := {}        # action -> how many sources hold it
var _pressed := {}     # actions pressed since the last packet
var _ui := {}          # menu / toggle presses since the last take_ui()
var _pad_axes := {}    # stick / trigger directions held last poll
var _rep := {}        # stick direction -> s left until a held stick steps the menu again
var _axes := {}       # device -> { axis: value } from the motion events
var stick := Vector2.ZERO
var mouse_enabled := true


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_held.clear()


func _input(e: InputEvent) -> void:
	if e is InputEventKey:
		if e.echo:
			return
		var k: int = e.physical_keycode if e.physical_keycode != KEY_NONE else e.keycode
		if KEYS.has(k):
			_set_actions(KEYS[k], e.pressed, "k%d" % k)
	elif e is InputEventJoypadMotion:   # the sticks and triggers, kept per device as they move (read in _poll_pads)
		if not _axes.has(e.device):
			_axes[e.device] = {}
		_axes[e.device][e.axis] = e.axis_value
	elif e is InputEventJoypadButton:
		if PAD.has(e.button_index):
			_set_actions(PAD[e.button_index], e.pressed, "j%d_%d" % [e.device, e.button_index])
	elif e is InputEventMouseButton and mouse_enabled:
		if MOUSE.has(e.button_index):
			_set_actions(MOUSE[e.button_index], e.pressed, "m%d" % e.button_index)


var _sources := {}   # source id -> actions it holds (so two keys bound to one action don't release each other)


func _set_actions(actions: Array, down: bool, src: String) -> void:
	if down:
		if _sources.has(src):
			return
		_sources[src] = actions
		for a in actions:
			if _held.get(a, 0) == 0:
				_pressed[a] = true
				_ui[a] = true
			_held[a] = _held.get(a, 0) + 1
	else:
		if not _sources.has(src):
			return
		_sources.erase(src)
		for a in actions:
			_held[a] = maxi(0, _held.get(a, 0) - 1)


func _poll_pads(dt := 0.0) -> void:
	stick = Vector2.ZERO
	var now := {}
	var devs := Input.get_connected_joypads()
	for d in _axes:
		if not d in devs:
			devs.append(d)
	for d in devs:
		var v := Vector2(_axis(d, JOY_AXIS_LEFT_X), _axis(d, JOY_AXIS_LEFT_Y))
		if v.length() > STICK_DEAD:
			stick = v
		# a direction held stays held until the stick comes back past a lower line (so a stick resting near the line can't
		# flicker into a run of presses and send a menu racing)
		var hx := STICK_DEAD - (STICK_FALL if _pad_axes.has("left") else 0.0)
		if v.x < -hx: now["left"] = true
		hx = STICK_DEAD - (STICK_FALL if _pad_axes.has("right") else 0.0)
		if v.x > hx: now["right"] = true
		var hy := 0.5 - (STICK_FALL if _pad_axes.has("up") else 0.0)
		if v.y < -hy: now["up"] = true
		hy = 0.5 - (STICK_FALL if _pad_axes.has("down") else 0.0)
		if v.y > hy: now["down"] = true
		if _axis(d, JOY_AXIS_TRIGGER_LEFT) > TRIGGER or _axis(d, JOY_AXIS_TRIGGER_RIGHT) > TRIGGER:
			now["shift"] = true
	for a in now:
		if not _pad_axes.has(a):
			_set_actions([a], true, "axis_" + a)
			_rep[a] = REPEAT[0]
		elif a in ["up", "down", "left", "right"]:   # held: the menus step again and again (the fight never sees these)
			_rep[a] = _rep.get(a, REPEAT[0]) - dt
			if _rep[a] <= 0.0:
				_ui[a] = true
				_rep[a] = REPEAT[1]
	for a in _pad_axes:
		if not now.has(a):
			_set_actions([a], false, "axis_" + a)
	_pad_axes = now


## an axis: from its last motion event, else what Input reports (whichever is further from rest)
func _axis(d: int, a: int) -> float:
	var ev: float = _axes.get(d, {}).get(a, 0.0)
	var polled := Input.get_joy_axis(d, a)
	return ev if absf(ev) > absf(polled) else polled


## the sticks and triggers are read every drawn frame, not only when the fight asks for a packet: the menus (pause, home,
## cards) run while the fight is stopped and need them too
func _process(delta: float) -> void:
	_poll_pads(delta)


func held(a: String) -> bool:
	return _held.get(a, 0) > 0


## this frame's packet for the local player (and clears the presses it reports)
func packet() -> PackedInt32Array:
	_poll_pads()
	var h := 0
	var p := 0
	for a in BITS:
		if held(a):
			h |= BITS[a]
		if _pressed.has(a):
			p |= BITS[a]
	_pressed.clear()
	return In.make(h, p, int(roundf(stick.x * 100.0)), int(roundf(stick.y * 100.0)))


## menu and toggle presses since the last call (pause, boxes, botmode, ok, back...)
func take_ui() -> Dictionary:
	var u := _ui
	_ui = {}
	return u


func clear() -> void:
	_pressed.clear()
	_ui.clear()
