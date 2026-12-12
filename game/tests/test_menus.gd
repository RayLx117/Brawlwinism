extends RefCounted
## The menus: the title's random numbers match the prototype's (so the lettering is the same to the dot), the title builds
## every mark, and the home screen, pause menu and portraits build and step without errors.

const Title = preload("res://ui/home/title.gd")
const HomeView = preload("res://ui/home/home_view.gd")
const PauseView = preload("res://ui/pause_view.gd")
const Video = preload("res://ui/video.gd")
const Controls = preload("res://ui/controls.gd")


class Host:
	var acted := []
	var on := {}
	func act(id: String) -> void:
		acted.append(id)
	func toggle(id: String) -> bool:
		return on.get(id, false)
	func set_toggle(id: String, v: bool) -> void:
		on[id] = v
	var picks := {}
	func choice(id: String) -> String:
		return str(picks.get(id, 0))
	func choice_tint(_id: String) -> Color:
		return Color.WHITE
	func step_choice(id: String, d: int) -> void:
		picks[id] = posmod(picks.get(id, 0) + d, 8)
	func choices(_id: String) -> Array:
		var out := []
		for i in 8:
			out.append([str(i), Color(0, 0, 0, 0)])
		return out
	func choice_index(id: String) -> int:
		return picks.get(id, 0)
	func set_choice(id: String, i: int) -> void:
		picks[id] = i
	var levels := {}
	func level(id: String) -> float:
		return levels.get(id, 0.5)
	func set_level(id: String, v: float) -> void:
		levels[id] = v
	func enabled(id: String) -> bool:
		return id != "vres"


## the controller stick reaches the menus with the fight stopped: one push down is one "down" for the menu
func _stick(t) -> void:
	var c = Controls.new()
	var e := InputEventJoypadMotion.new()
	e.device = 0
	e.axis = JOY_AXIS_LEFT_Y
	e.axis_value = 0.9
	c._input(e)
	c._process(1.0 / 60.0)
	var ui: Dictionary = c.take_ui()
	t.check(ui.has("down"), "a stick pushed down steps a menu down, with no packet asked for (paused)")
	c._process(1.0 / 60.0)
	t.check(not c.take_ui().has("down"), "holding it doesn't step again at once")
	e.axis_value = 0.0
	c._input(e)
	c._process(1.0 / 60.0)
	e.axis_value = -0.9
	c._input(e)
	c._process(1.0 / 60.0)
	t.check(c.take_ui().has("up"), "pushed up after letting go: up")
	c.free()


func run(t) -> void:
	_stick(t)
	var r := Title.Rng.new(1700)
	t.near(r.next(), 0.710135382, 1e-8, "title rng matches the prototype (1)")
	t.near(r.next(), 0.857591578, 1e-8, "title rng matches the prototype (2)")
	t.near(r.next(), 0.883796810, 1e-8, "title rng matches the prototype (3)")
	t.near(Title.Rng.new(-5).next(), 0.483847189, 1e-8, "title rng handles a negative seed")
	var title := Title.new()
	title.build(640.0, 270.0)
	t.check(title.marks.size() == 22, "the title has 22 marks (strokes, dots and spatter)")
	t.check(absf(title.w - 584.4) < 0.5, "the title is 584 px wide, as in the prototype")

	var host := Host.new()
	var home := HomeView.new()
	home.host = host
	home._ready()
	home.show_home(true)
	home.step({ "ok": true }, 0.1)   # during the intro a press only skips it
	t.check(host.acted.is_empty() and home.t >= home._paint_end + home.UNDER, "a press during the intro skips to the menu")
	home.step({ "down": true }, 0.1)
	home.step({ "ok": true }, 0.1)
	t.check(host.acted == ["quit"], "down then ok picks Quit")
	home.leave()
	for i in 20:
		home.step({}, 0.05)
	t.check(not home.visible, "leaving fades the home screen away")
	home.free()

	var pause := PauseView.new()
	pause.host = host
	pause.open()
	const D := 0.13   # (a step's time: past the menu's MOVE_GAP)
	t.check(pause.side.map(func(it): return it[0]) == ["Resume", "Practice Tools", "Settings", "Main Menu", "Exit Game"],
		"pause: the menu is Resume, Practice Tools, Settings, Main Menu, Exit Game")
	pause.step({ "down": true }, D)
	t.check(pause.tab == "practice" and not pause.in_tab, "pause: picking Practice Tools shows its rows, the menu keeps the focus")
	pause.step({ "right": true }, D)
	t.check(not pause.in_tab, "pause: right doesn't enter a section")
	pause.step({ "ok": true }, D)
	t.check(pause.in_tab and pause.rows()[pause.psel][1] == "restart", "pause: ok enters on Restart Round (the heading is skipped)")
	pause.step({ "down": true }, D)
	t.check(pause.rows()[pause.psel][1] == "stage", "pause: the Stage row sits under Restart Round")
	pause.step({ "down": true }, 0.016)
	t.check(pause.rows()[pause.psel][1] == "stage", "pause: a second down straight after is held back (the steady rate)")
	pause.step({ "down": true }, D)
	host.acted.clear()
	pause.step({ "ok": true }, D)
	t.check(host.acted == ["cards"], "pause: Select Cards is in Practice Tools")
	pause.step({ "down": true }, D)
	pause.step({ "down": true }, D)
	t.check(pause.rows()[pause.psel][1] == "botparry", "pause: down skips the Training heading to Bot parries")
	pause.step({ "ok": true }, D)
	t.check(host.on.get("botparry", false), "pause: the Bot parries row flips Bot parries")
	pause.step({ "left": true }, D)
	t.check(not pause.in_tab and host.on.get("botparry", false), "pause: left goes back to the menu (the switch stays)")
	pause.focus_row("colour")
	pause.step({ "ok": true }, D)
	t.check(not pause._drop.is_empty() and pause._drop.sel == 0, "pause: ok on Your colour opens its drop-down, on the colour it's on")
	pause.step({ "down": true }, D)
	pause.step({ "down": true }, D)
	pause.step({ "back": true }, D)
	t.check(pause._drop.is_empty() and pause.in_tab and host.picks.get("colour", 0) == 0, "pause: back closes the drop-down, nothing changed")
	pause.step({ "ok": true }, D)
	pause.step({ "down": true }, D)
	pause.step({ "down": true }, D)
	pause.step({ "ok": true }, D)
	t.check(pause._drop.is_empty() and host.picks.get("colour", 0) == 2, "pause: down, down, ok picks the third colour")
	pause.step({ "back": true }, D)
	t.check(not pause.in_tab, "pause: back leaves the section for the menu")
	pause.step({ "down": true }, D)
	pause.step({ "ok": true }, D)
	t.check(pause.tab == "settings" and pause.in_tab and pause.rows()[pause.psel][1] == "vmode", "pause: ok enters Settings on Display mode")
	pause.step({ "right": true }, D)
	t.check(host.picks.get("vmode", 0) == 0, "pause: right no longer steps a choice")
	pause.step({ "down": true }, D)
	t.check(pause.rows()[pause.psel][1] == "vscreen", "pause: a row that can't change now (Resolution) is skipped")
	pause.step({ "back": true }, D)
	pause.step({ "up": true }, D)
	pause.step({ "up": true }, D)
	t.check(pause.side[pause.sel][2] != "tab" and pause._row_at(Vector2(PauseView.PX + 20, PauseView.ROW0 + PauseView.PROW)) == -1,
		"pause: on Resume (no section) the right side is blank, nothing there to pick")
	pause._t = 1.0
	pause.queue_redraw()
	pause.focus_row("controls")
	pause.step({ "ok": true }, D)
	t.check(pause._controls, "pause: Controls (in Settings) opens the Controls card")
	pause.step({ "back": true }, 0.016)
	pause.step({ "back": true }, 0.016)
	pause.queue_redraw()
	host.acted.clear()
	pause._pick(4)
	pause.step({ "ok": true }, 0.016)
	t.check(pause._confirm and host.acted.is_empty(), "pause: Exit Game asks first")
	pause.step({ "ok": true }, 0.016)
	t.check(not pause._confirm and host.acted.is_empty(), "pause: No is picked first, so ok just closes the question")
	pause.step({ "ok": true }, 0.016)
	pause.step({ "right": true }, 0.016)
	pause.step({ "ok": true }, 0.016)
	t.check(host.acted == ["quit"], "pause: Yes exits the game")
	host.acted.clear()
	pause._pick(0)
	pause.step({ "pause": true }, 0.016)
	t.check(host.acted == ["resume"], "pause: Esc on the menu resumes")
	pause.free()

	var v := Video.clean({ "mode": 9, "res": "x", "fps": 77, "shake": 3.0, "vsync": false })
	t.check(v.mode == Video.MODES.size() - 1 and v.res == [1280, 720] and v.fps == 0 and v.shake == 1.0 and not v.vsync,
		"video: a damaged save is cleaned (mode clamped, bad resolution and cap reset, shake capped, vsync kept)")
	var back := Video.clean(JSON.parse_string(JSON.stringify(v)))
	t.check(back == v, "video: the settings survive a save and load")
	Video.step(v, "vfps", 1)
	t.check(Video.label(v, "vfps") == "30", "video: the frame rate cap steps Unlimited > 30")
	v.mode = 2
	Video.step(v, "vres", 1)
	t.check(v.res == [1366, 768] and Video.label(v, "vres") == "1366 × 768", "video: the resolution steps to the next size")
	t.check(Video.label(v, "vmode") == "Windowed" and Video.enabled(v, "vres"), "video: Windowed lets the resolution change")
	v.mode = 0
	t.check(not Video.enabled(v, "vres"), "video: in Fullscreen the resolution follows the screen")

