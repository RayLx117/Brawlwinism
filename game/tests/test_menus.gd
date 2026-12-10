extends RefCounted
## The menus: the title's random numbers match the prototype's (so the lettering is the same to the dot), the title builds
## every mark, and the home screen, pause menu and portraits build and step without errors.

const Title = preload("res://ui/home/title.gd")
const HomeView = preload("res://ui/home/home_view.gd")
const PauseView = preload("res://ui/pause_view.gd")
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
	t.check(host.acted.is_empty() and home.t > 2.0, "a press during the intro skips to the menu")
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
	for i in 4:   # past Resume, Restart Round, Select Cards, Bot's Cards
		pause.step({ "down": true }, 0.016)
	pause.step({ "ok": true }, 0.016)
	t.check(host.on.get("botparry", false), "pause: the Bot parries row flips Bot parries")
	pause.step({ "right": true }, 0.016)
	pause.step({ "left": true }, 0.016)
	t.check(not host.on.get("botparry", true), "pause: left turns a switch off")
	var row := -1
	for i in pause.items.size():
		if pause.items[i][1] == "colour":
			row = i
	pause._pick(row)
	pause.step({ "right": true }, 0.016)
	pause.step({ "ok": true }, 0.016)
	t.check(host.picks.get("colour", 0) == 2, "pause: right and ok each step Your colour on")
	pause.step({ "left": true }, 0.016)
	pause.step({ "left": true }, 0.016)
	pause.step({ "left": true }, 0.016)
	t.check(host.picks.get("colour", 0) == 7, "pause: left steps it back, wrapping round the colours")
	pause.queue_redraw()
	host.acted.clear()
	pause.step({ "pause": true }, 0.016)
	t.check(host.acted == ["resume"], "pause: Esc resumes")
	pause.free()
