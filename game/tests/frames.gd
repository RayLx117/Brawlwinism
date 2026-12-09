extends SceneTree
## Frame-by-frame capture tool (previews and contact sheets, never shipped): runs the game scene with scripted input for the
## player, one sim frame per saved image, the bot standing still.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path game --rendering-driver opengl3 --audio-driver Dummy --max-fps 60 \
##     --script res://tests/frames.gd -- press=attack at=20 from=18 count=26 out=/tmp/jab.png [hold=right] [bot_x=900]
## Saves out_000.png, out_001.png, ... (full 1280 x 720 frames; crop and tile them afterwards, e.g. with Python + PIL).

const Sim = preload("res://core/sim.gd")
const In = preload("res://netcode/input.gd")

const BUTTONS := { "attack": In.ATTACK, "jump": In.JUMP, "shift": In.SHIFT, "left": In.LEFT, "right": In.RIGHT,
	"up": In.UP, "down": In.DOWN, "": 0 }

var args := {}
var game: Node
var sim_frame := 0
var saved := 0
var tick := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	game = load("res://main.tscn").instantiate()
	game.start_home = false   # straight into practice
	root.add_child(game)


func _process(_delta: float) -> bool:
	tick += 1
	if tick < 3:
		return false
	if tick == 3:
		game.paused = true
		game.camera.fixed = true   # frame sheets crop fixed screen boxes: hold the full-screen view
		game._look(game.camera.update(0.0))
		if args.has("bot_x"):
			game.sim.fighters[1].x = float(args.bot_x)
	var from := int(args.get("from", "18"))
	var count := int(args.get("count", "20"))
	# alternate: step the sim one frame, then save the frame drawn from it on the next tick
	if tick % 2 == 0:
		if sim_frame > from and saved < count:
			var out: String = args.get("out", "/tmp/frames.png")
			root.get_viewport().get_texture().get_image().save_png(out.get_basename() + "_%03d.png" % saved)
			saved += 1
		return saved >= count
	var at := int(args.get("at", "20"))
	var press: int = BUTTONS[args.get("press", "")]
	var hold: int = BUTTONS[args.get("hold", "")]
	var inp := In.make(hold | (press if sim_frame == at else 0), press if sim_frame == at else 0)
	Sim.step(game.sim, [inp, In.empty()])
	game.fighter_view.on_events(game.sim.events)
	game.fighter_view.alpha = 1.0
	sim_frame += 1
	return false
