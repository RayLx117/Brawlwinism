extends RefCounted
## The menus: the title's random numbers match the prototype's (so the lettering is the same to the dot), the title builds
## every mark, and the home screen, pause menu and portraits build and step without errors.

const Title = preload("res://ui/home/title.gd")
const HomeView = preload("res://ui/home/home_view.gd")
const PauseView = preload("res://ui/pause_view.gd")


class Host:
	var acted := []
	var on := {}
	func act(id: String) -> void:
		acted.append(id)
	func toggle(id: String) -> bool:
		return on.get(id, false)
	func set_toggle(id: String, v: bool) -> void:
		on[id] = v


func run(t) -> void:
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
	host.acted.clear()
	pause.step({ "pause": true }, 0.016)
	t.check(host.acted == ["resume"], "pause: Esc resumes")
	pause.free()
