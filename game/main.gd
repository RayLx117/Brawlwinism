extends Node2D
## The game root. The launcher starts res://main.tscn after mounting the newest content pack.
## Runs the sim in fixed 1/60 s frames (core/sim.gd) from one input packet per fighter (yours from view/controls.gd, the bot's
## from core/bot.gd) and hands each frame's events to the views. On a 60 Hz screen it steps exactly once per drawn frame (lowest
## latency); on any other refresh rate it keeps time with an accumulator and the views interpolate between frames.

const Sim = preload("res://core/sim.gd")
const T = preload("res://core/tuning.gd")
const Bot = preload("res://characters/bot.gd")
const Controls = preload("res://ui/controls.gd")
const StageView = preload("res://stages/stage_view.gd")
const FighterView = preload("res://characters/fighter/fighter_view.gd")
const Skins = preload("res://characters/skins/skins.gd")
const HudView = preload("res://ui/hud_view.gd")
const CameraView = preload("res://stages/camera_view.gd")
const OffscreenView = preload("res://ui/offscreen_view.gd")
const PortraitView = preload("res://ui/portrait_view.gd")
const PauseView = preload("res://ui/pause_view.gd")
const CardsView = preload("res://ui/cards_view.gd")
const Cards = preload("res://cards/cards.gd")
const Mods = preload("res://cards/mods.gd")
const PracticeView = preload("res://ui/practice_view.gd")
const HomeView = preload("res://ui/home/home_view.gd")
const Stage = preload("res://stages/stage.gd")
const FxView = preload("res://fx/fx_view.gd")
const EffectsView = preload("res://cards/effects_view.gd")
const NoScopeView = preload("res://cards/no_scope_view.gd")
const AudioView = preload("res://audio/audio_view.gd")
const GeneralView = preload("res://companions/general/general_view.gd")
const Video = preload("res://ui/video.gd")

const MAX_STEPS := 6   # most sim frames run in one drawn frame (after a hitch the game slows rather than jumping)

var build := {}
var volume := 0.8   # the master volume (0..1), kept in user://settings.json (each build has its own user folder)
var colours := [0, 1]   # the player's and the bot's skin colour (Skins.COLOURS index; view only), kept with the volume
var video := Video.defaults()   # the video settings (ui/video.gd), kept with the volume
var hud_view: Node2D
var sim := {}
var bot := Bot.new()
var controls: Node
var world: Node2D
var stage_view: Node2D
var offscreen: Node2D
var fighter_view: Node2D
var fx_view: Node2D
var general_view: Node2D
var effects_view: Node2D
var no_scope_view: Node2D
var no_card_cd := false   # practice switch: your card cooldowns off
var audio_view: Node2D
var practice_view: Node2D
var pause_view: Node2D
var cards_view: Node2D
## each fighter's cards (Select Cards / Bot's Cards): card ids per slot, the weapon's rolled copy, the passives
var loadouts := [new_loadout(), new_loadout()]
var _sig := ""   # the loadouts when the menu opened (a change starts a fresh round on resume)
var home_view: Node2D
var start_map := "practice"   # the map a session starts on (the pause menu's Stage row changes it)
var start_home := true      # open on the home screen (the screenshot tools turn this off to go straight into practice)
var hud: CanvasLayer          # fixed on the screen, over the world
var camera: RefCounted        # the dynamic camera (stages/camera_view.gd): moves the world, never the sim
var acc := 0.0
var lockstep := false
var paused := false


func _ready() -> void:
	if FileAccess.file_exists("res://build.json"):
		var d = JSON.parse_string(FileAccess.get_file_as_string("res://build.json"))
		if typeof(d) == TYPE_DICTIONARY:
			build = d
	print("game: started build %d (%s)" % [int(build.get("version", 0)), build.get("channel", "?")])
	_load_settings()
	if DisplayServer.get_name() != "headless":   # the window / taskbar icon (the .exe file's own icon is baked in at export)
		DisplayServer.set_icon((load("res://icon.png") as Texture2D).get_image())
	_set_lockstep()
	sim = Sim.create(start_map)
	camera = CameraView.new(Stage.get_map(sim.map_id))
	camera.on_frame(sim)
	controls = Controls.new()
	add_child(controls)
	world = Node2D.new()
	add_child(world)
	stage_view = StageView.new()
	stage_view.map_id = sim.map_id
	world.add_child(stage_view)
	general_view = GeneralView.new()   # the Divine General: behind the fighters (companions/general/)
	general_view.sim = sim
	general_view.camera = camera
	world.add_child(general_view)
	fighter_view = FighterView.new()
	fighter_view.sim = sim
	for i in colours.size():
		fighter_view.colour[i] = colours[i]
	world.add_child(fighter_view)
	fx_view = FxView.new()
	fx_view.sim = sim
	fx_view.map = Stage.get_map(sim.map_id)
	fx_view.camera = camera
	world.add_child(fx_view)
	general_view.fx = fx_view
	effects_view = EffectsView.new()
	effects_view.sim = sim
	world.add_child(effects_view)
	no_scope_view = NoScopeView.new()
	no_scope_view.sim = sim
	world.add_child(no_scope_view)
	world.add_child(no_scope_view.line_layer)
	world.move_child(no_scope_view.line_layer, fighter_view.get_index())   # (the shot's line under the fighters)
	practice_view = PracticeView.new()
	practice_view.sim = sim
	world.add_child(practice_view)
	audio_view = AudioView.new()
	world.add_child(audio_view)
	hud = CanvasLayer.new()
	hud.layer = 10
	add_child(hud)
	hud_view = HudView.new()
	hud_view.map_id = sim.map_id
	hud.add_child(hud_view)
	_apply_video()
	offscreen = OffscreenView.new()
	offscreen.sim = sim
	offscreen.camera = camera
	offscreen.fighter_view = fighter_view
	offscreen.map = Stage.get_map(sim.map_id)
	hud.add_child(offscreen)
	var portraits := PortraitView.new()
	portraits.sim = sim
	portraits.fighter_view = fighter_view
	portraits.general_view = general_view
	hud.add_child(portraits)
	var menus := CanvasLayer.new()   # over the HUD
	menus.layer = 20
	add_child(menus)
	pause_view = PauseView.new()
	pause_view.host = self
	menus.add_child(pause_view)
	cards_view = CardsView.new()
	cards_view.host = self
	menus.add_child(cards_view)
	var home_layer := CanvasLayer.new()   # over everything
	home_layer.layer = 30
	add_child(home_layer)
	home_view = HomeView.new()
	home_view.host = self
	home_layer.add_child(home_view)
	if start_home:
		home_view.show_home(true)
	else:
		home_view.visible = false


func _process(delta: float) -> void:
	var ui: Dictionary = controls.take_ui()
	if ui.has("boxes"):
		set_toggle("boxes", not fighter_view.show_boxes)
	if ui.has("botmode"):
		set_toggle("botparry", bot.mode != "parry")
	for i in 2:   # practice: the sword card on or off (between sim frames, like a loadout change)
		if ui.has(["weapon", "botweapon"][i]) and not paused and sim.fighters.size() > i:
			var l: Dictionary = loadouts[i]
			if l.weapon == "sword":
				l.weapon = ""
			else:
				l.weapon = "sword"
				if (l.weapon_spec as Dictionary).get("id", "") != "sword":
					l.weapon_spec = Mods.roll("sword", "common", randf)
			apply_loadout(i)
	if ui.has("fullscreen"):   # F11: a window <-> windowed fullscreen (kept like the menu's Display mode)
		video.mode = 1 if video.mode == 2 else 2
		_apply_video()
		_save_settings()
	if home_view.visible:
		home_view.step(ui, delta)
		if home_view.is_active():
			return
	if cards_view.is_open:
		cards_view.step(ui, delta)
		return
	if pause_view.is_open:
		pause_view.step(ui, delta)
		return
	if ui.has("pause"):
		_pause(true)
		return
	acc += minf(delta, 0.25)
	var steps := 0
	if lockstep:   # one frame per drawn frame, absorbing small timing drift
		steps = 1
		acc -= T.DT
		if acc > T.DT * 0.75:
			steps = 2
			acc -= T.DT
		elif acc < -T.DT * 0.75:
			steps = 0
			acc += T.DT
	else:
		while acc >= T.DT and steps < MAX_STEPS:
			acc -= T.DT
			steps += 1
		if steps == MAX_STEPS:
			acc = 0.0
	for i in steps:
		_frame()
	fighter_view.alpha = 1.0 if lockstep else clampf(acc / T.DT, 0.0, 1.0)
	general_view.alpha = fighter_view.alpha
	_look(camera.update(delta, fighter_view.alpha))


## show this part of the world (the camera's view) on the screen
func _look(view: Rect2) -> void:
	var z: float = 1280.0 / view.size.x
	world.transform = Transform2D(0.0, Vector2(z, z), 0.0, -view.position * z)
	stage_view.look(view)


func _frame() -> void:
	var inputs := [controls.packet(), bot.think(sim, 1)]
	Sim.step(sim, inputs)
	camera.on_frame(sim)
	fighter_view.on_events(sim.events)
	fx_view.on_frame(sim.events)
	general_view.on_frame(sim.events)
	effects_view.on_frame(sim.events)
	no_scope_view.on_frame(sim.events)
	practice_view.on_frame(sim.events)
	audio_view.on_frame(sim)
	for e in sim.events:
		if e.type == "dg_round_over":   # the Divine General won: a fresh round
			restart_round()
			break


## pause or resume: the world stops (its views too, so effects freeze mid-air); the HUD keeps breathing
func _pause(on: bool) -> void:
	paused = on
	world.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	if on:
		_sig = var_to_str(loadouts)
		pause_view.open()
	else:
		pause_view.close()
		cards_view.close()
		controls.clear()
		acc = 0.0
		if _sig != "" and var_to_str(loadouts) != _sig:   # a changed loadout starts a fresh round
			restart_round()
		_sig = ""


static func new_loadout() -> Dictionary:
	return { "weapon": "", "weapon_spec": {}, "companion": "", "airDash": "", "parry": "", "ability": "", "passives": [] }


## put fighter i's loadout into the sim (at round start, or between frames in practice): the weapon card's weapon and its copy
## (damage and modifiers), and the other cards' ids
func apply_loadout(i: int) -> void:
	if i >= sim.fighters.size():
		return
	var f: Dictionary = sim.fighters[i]
	var l: Dictionary = loadouts[i]
	var c := Cards.by_id(l.weapon) if l.weapon != "" else {}
	var spec: Dictionary = l.weapon_spec if not c.is_empty() else {}
	f.wpn = c.get("weapon", "")
	f.wpn_spec = spec.duplicate(true)
	f.wst = Mods.stats(spec) if not spec.is_empty() else {}   # its totals: damage, stat %s, special modifiers (cards/effects.gd)
	f.wpn_dmg = f.wst.dmg if not spec.is_empty() else 10.0
	var ids := []
	for k in ["companion", "airDash", "parry", "ability"]:
		if l[k] != "":
			ids.append(l[k])
	ids.append_array(l.passives)
	f.cards = ids
	f.no_card_cd = no_card_cd and i == 0


## a fresh round on the same map, each fighter with its loadout
func restart_round() -> void:
	Sim.restore(sim, Sim.create(sim.map_id, sim.fighters.size()))
	for i in sim.fighters.size():
		apply_loadout(i)
	practice_view.clear()
	camera.on_frame(sim)
	camera.snap()


## play on another map: its views rebuilt, a fresh round
func set_map(id: String) -> void:
	start_map = id
	sim.map_id = id
	var map := Stage.get_map(id)
	var i := stage_view.get_index()
	stage_view.queue_free()
	stage_view = StageView.new()
	stage_view.map_id = id
	world.add_child(stage_view)
	world.move_child(stage_view, i)
	camera.box = Stage.camera_box(map)
	fx_view.map = map
	fx_view.debris.map = map
	offscreen.map = map
	hud_view.map_id = id
	hud_view.queue_redraw()
	restart_round()
	stage_view.look(camera.view)


# ---- the pause menu's rows (pause_view.gd calls these)

func act(id: String) -> void:
	match id:
		"resume":
			_pause(false)
		"restart":
			_pause(false)
			restart_round()
		"home":
			_pause(false)
			home_view.show_home(false)
		"practice":
			restart_round()
			controls.clear()
			home_view.leave()
		"quit":
			get_tree().quit()
		"cards", "botcards":
			pause_view.close()
			cards_view.open(1 if id == "botcards" else 0, loadouts[1 if id == "botcards" else 0])
		"cards_back":
			var at := "botcards" if cards_view.who == 1 else "cards"
			cards_view.close()
			pause_view.open()
			pause_view.focus_row(at)


func toggle(id: String) -> bool:
	match id:
		"botparry":
			return bot.mode == "parry"
		"boxes":
			return fighter_view.show_boxes
		"dmgnums":
			return practice_view.show_dmg
		"nocd":
			return no_card_cd
		"vsync":
			return video.vsync
		"showfps":
			return video.show_fps
	return false


## a choice row: its value's name, and stepping it (d = -1 / +1, wrapping)
func choice(id: String) -> String:
	if id == "stage":
		return Stage.get_map(sim.map_id).name
	if id.begins_with("v"):
		return Video.label(video, id)
	var i := 0 if id == "colour" else 1
	return Skins.COLOURS[colours[i]][1]


func choice_tint(id: String) -> Color:
	if id.begins_with("v") or id == "stage":
		return Color(0, 0, 0, 0)
	return Skins.COLOURS[colours[0 if id == "colour" else 1]][2]


func step_choice(id: String, d: int) -> void:
	if id == "stage":
		var ids := Stage.played()
		set_map(ids[posmod(ids.find(sim.map_id) + d, ids.size())])
		_save_settings()
		return
	if id.begins_with("v"):
		Video.step(video, id, d)
		_apply_video()
		_save_settings()
		return
	var i := 0 if id == "colour" else 1
	colours[i] = posmod(colours[i] + d, Skins.COLOURS.size())
	fighter_view.colour[i] = colours[i]
	_save_settings()


## a choice row's values for its drop-down: [[name, tint (alpha 0: none)], ...], the one it's on, and picking one
func choices(id: String) -> Array:
	if id == "stage":
		return Stage.played().map(func(m): return [Stage.get_map(m).name, Color(0, 0, 0, 0)])
	if id.begins_with("v"):
		return Video.options(video, id).map(func(n): return [n, Color(0, 0, 0, 0)])
	return Skins.COLOURS.map(func(c): return [c[1], c[2]])


func choice_index(id: String) -> int:
	if id == "stage":
		return maxi(0, Stage.played().find(sim.map_id))
	if id.begins_with("v"):
		return Video.index(video, id)
	return colours[0 if id == "colour" else 1]


func set_choice(id: String, i: int) -> void:
	if id == "stage":
		var ids := Stage.played()
		if ids[clampi(i, 0, ids.size() - 1)] != sim.map_id:
			set_map(ids[clampi(i, 0, ids.size() - 1)])
			_save_settings()
		return
	if id.begins_with("v"):
		Video.set_index(video, id, i)
		_apply_video()
		_save_settings()
		return
	var c := 0 if id == "colour" else 1
	colours[c] = clampi(i, 0, Skins.COLOURS.size() - 1)
	fighter_view.colour[c] = colours[c]
	_save_settings()


func level(id: String) -> float:
	match id:
		"volume":
			return volume
		"shake":
			return video.shake
	return 0.0


## whether a pause menu row can change now (the video rows that depend on the display mode / monitors)
func enabled(id: String) -> bool:
	return Video.enabled(video, id) if id.begins_with("v") else true


func set_level(id: String, v: float) -> void:
	if id == "volume":
		volume = clampf(snappedf(v, 0.1), 0.0, 1.0)
		_apply_volume()
		_save_settings()
	elif id == "shake":
		video.shake = clampf(snappedf(v, 0.1), 0.0, 1.0)
		_apply_video()
		_save_settings()


## put the video settings on the window, the camera and the HUD
func _apply_video() -> void:
	Video.apply(video)
	camera.shake = video.shake
	hud_view.show_fps = video.show_fps
	hud_view.queue_redraw()
	_set_lockstep()


## one sim frame per drawn frame on a 60 Hz screen (unless the frame rate cap is below that)
func _set_lockstep() -> void:
	var hz := DisplayServer.screen_get_refresh_rate()
	lockstep = hz > 58.0 and hz < 62.0 and (video.fps == 0 or video.fps >= 60)


func _apply_volume() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(volume) if volume > 0.0 else -80.0)
	AudioServer.set_bus_mute(0, volume <= 0.0)


func _load_settings() -> void:
	if FileAccess.file_exists("user://settings.json"):
		var d = JSON.parse_string(FileAccess.get_file_as_string("user://settings.json"))
		if typeof(d) == TYPE_DICTIONARY:
			volume = clampf(float(d.get("volume", volume)), 0.0, 1.0)
			var c = d.get("colours", colours)
			if typeof(c) == TYPE_ARRAY and c.size() == 2:
				colours = [posmod(int(c[0]), Skins.COLOURS.size()), posmod(int(c[1]), Skins.COLOURS.size())]
			video = Video.clean(d.get("video", {}))
			if Stage.played().has(d.get("stage", "")):
				start_map = d.stage
	_apply_volume()


func _save_settings() -> void:
	var f := FileAccess.open("user://settings.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({ "volume": volume, "colours": colours, "video": video, "stage": start_map }))


func set_toggle(id: String, on: bool) -> void:
	match id:
		"botparry":
			bot.mode = "parry" if on else "dummy"
			practice_view.say(1, "bot parries" if on else "bot stands still")
		"boxes":
			fighter_view.show_boxes = on
		"dmgnums":
			practice_view.show_dmg = on
		"nocd":
			no_card_cd = on
			apply_loadout(0)
		"vsync", "showfps":
			video["vsync" if id == "vsync" else "show_fps"] = on
			_apply_video()
			_save_settings()
