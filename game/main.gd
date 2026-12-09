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
const HudView = preload("res://ui/hud_view.gd")
const CameraView = preload("res://stages/camera_view.gd")
const OffscreenView = preload("res://ui/offscreen_view.gd")
const PortraitView = preload("res://ui/portrait_view.gd")
const Stage = preload("res://stages/stage.gd")
const FxView = preload("res://fx/fx_view.gd")
const AudioView = preload("res://audio/audio_view.gd")

const MAX_STEPS := 6   # most sim frames run in one drawn frame (after a hitch the game slows rather than jumping)

var build := {}
var sim := {}
var bot := Bot.new()
var controls: Node
var world: Node2D
var stage_view: Node2D
var fighter_view: Node2D
var fx_view: Node2D
var audio_view: Node2D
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
	var hz := DisplayServer.screen_get_refresh_rate()
	lockstep = hz > 58.0 and hz < 62.0
	sim = Sim.create()
	camera = CameraView.new(Stage.get_map(sim.map_id))
	camera.on_frame(sim)
	controls = Controls.new()
	add_child(controls)
	world = Node2D.new()
	add_child(world)
	stage_view = StageView.new()
	stage_view.map_id = sim.map_id
	world.add_child(stage_view)
	fighter_view = FighterView.new()
	fighter_view.sim = sim
	world.add_child(fighter_view)
	fx_view = FxView.new()
	fx_view.sim = sim
	fx_view.map = Stage.get_map(sim.map_id)
	fx_view.camera = camera
	world.add_child(fx_view)
	audio_view = AudioView.new()
	world.add_child(audio_view)
	hud = CanvasLayer.new()
	hud.layer = 10
	add_child(hud)
	var hud_view := HudView.new()
	hud_view.map_id = sim.map_id
	hud.add_child(hud_view)
	var offscreen := OffscreenView.new()
	offscreen.sim = sim
	offscreen.camera = camera
	offscreen.fighter_view = fighter_view
	offscreen.map = Stage.get_map(sim.map_id)
	hud.add_child(offscreen)
	var portraits := PortraitView.new()
	portraits.sim = sim
	portraits.fighter_view = fighter_view
	hud.add_child(portraits)


func _process(delta: float) -> void:
	var ui: Dictionary = controls.take_ui()
	if ui.has("boxes"):
		fighter_view.show_boxes = not fighter_view.show_boxes
	if ui.has("botmode"):
		bot.mode = "dummy" if bot.mode == "parry" else "parry"
	for i in 2:   # practice: the sword on or off (between sim frames, like a loadout change)
		if ui.has(["weapon", "botweapon"][i]) and sim.fighters.size() > i:
			var f: Dictionary = sim.fighters[i]
			f.wpn = "" if f.wpn == "sword" else "sword"
	if ui.has("fullscreen"):
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
	if paused:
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
	audio_view.on_frame(sim)
