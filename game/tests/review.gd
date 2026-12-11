extends SceneTree
## Attack review capture (for Ray's review GIFs, never shipped): runs practice with scripted input for the player against a
## standing bot, hitboxes shown, and saves one image per sim frame plus a per-frame log (JSON) of both fighters.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path game --rendering-driver opengl3 --audio-driver Dummy --max-fps 60 \
##     --script res://tests/review.gd -- script="0:attack;12:attack;28:attack+right" frames=80 out=/tmp/rev/jab [gap=90] \
##     [hold=right@20,down@6-14] [boxes=0] [bot_face=1] [noimg=1] [x=420] [dmg=0] [wpn=sword] [bot_y=-2000]
##     [bot_script=10:attack] [bot_wpn=sword]
## script: frame:buttons;... (buttons joined with +, pressed and held that frame). hold: buttons held from a frame on (or over
## a span of frames, from-to), several joined with commas.
## Saves <out>_000.png ... and <out>.json; tests/review_sheet.py turns them into the sheet, the trace and the clip.

const Sim = preload("res://core/sim.gd")
const In = preload("res://netcode/input.gd")
const Moves = preload("res://weapons/fists/moves.gd")

const BUTTONS := { "attack": In.ATTACK, "jump": In.JUMP, "shift": In.SHIFT, "left": In.LEFT, "right": In.RIGHT,
	"up": In.UP, "down": In.DOWN }

var args := {}
var game: Node
var presses := {}
var holds := []   # [buttons, from, to]
var sim_frame := 0
var tick := 0
var log := []
var pending := {}
var bot_presses := {}


func _buttons(s: String) -> int:
	var m := 0
	for b in s.split("+", false):
		m |= BUTTONS[b]
	return m


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	for part in String(args.get("script", "0:attack")).split(";", false):
		var kv := part.split(":")
		presses[int(kv[0])] = _buttons(kv[1])
	for part in String(args.get("bot_script", "")).split(";", false):   # the bot's presses, the same way
		var kv := part.split(":")
		bot_presses[int(kv[0])] = _buttons(kv[1])
	if args.has("hold"):   # buttons@from or buttons@from-to, several joined with commas
		for part in String(args.hold).split(",", false):
			var hv := part.split("@")
			var span := (hv[1] if hv.size() > 1 else "0").split("-")
			holds.append([_buttons(hv[0]), int(span[0]), int(span[1]) if span.size() > 1 else 1 << 30])
	game = load("res://main.tscn").instantiate()
	game.start_home = false
	root.add_child(game)


func _snap(f: Dictionary) -> Dictionary:
	var scr: Vector2 = game.world.transform * Vector2(f.x, f.y)
	var mv: Dictionary = Moves.MOVES.get(f.move, {})
	var phase := ""
	if f.st == "attack" and not mv.is_empty():
		var t: int = f.mt
		phase = "startup" if t < mv.startup else ("active" if t < mv.startup + mv.active else "recovery")
	var lift := {}   # each foot's lowest sole point above the fighter's floor line (px): 0 = planted
	for side in ["fl", "bl"]:
		var low := -1e9
		if f.R.has(side + "_ft"):
			for p in preload("res://characters/rig.gd").SOLE:
				low = maxf(low, ((f.R[side + "_ft"] as Transform2D) * p).y)
		lift[side] = snappedf(f.y - low, 0.1) if low > -1e8 else 0.0
	var ank := [0.0, 0.0]   # each ankle's world x (planted feet hold still)
	if f.R.has("fl_ft"):
		ank = [snappedf((f.R.fl_ft as Transform2D).origin.x, 0.1), snappedf((f.R.bl_ft as Transform2D).origin.x, 0.1)]
	return { "ank": ank, "lift_f": lift.fl, "lift_b": lift.bl, "x": f.x, "y": f.y, "sx": scr.x, "sy": scr.y, "vx": f.vx, "vy": f.vy, "facing": f.facing, "ground": f.ground,
		"st": f.st, "move": f.move, "mt": f.mt, "phase": phase, "stun": f.stun, "damage": f.damage, "combo": f.combo,
		"hurt_kind": f.hurt_kind }


func _process(_delta: float) -> bool:
	tick += 1
	if tick < 3:
		return false
	var out: String = args.get("out", "/tmp/rev/move")
	var frames := int(args.get("frames", "60"))
	if tick == 3:
		game.set_process(false)   # the tool steps the sim itself (main's loop would run it on real time)
		game.camera.fixed = true
		game._look(game.camera.update(0.0))
		game.fighter_view.show_boxes = args.get("boxes", "1") != "0"
		game.fx_view.set_process(false)   # (effects age one 60 Hz frame per sim frame, not by how slowly this renders)
		game.fx_view.debris.set_process(false)
		var a: Dictionary = game.sim.fighters[0]
		var b: Dictionary = game.sim.fighters[1]
		a.x = float(args.get("x", "420"))
		a.facing = 1
		if args.has("wpn"):
			a.wpn = args.wpn   # the player holds a weapon (wpn=sword)
		b.x = a.x + float(args.get("gap", "90"))
		b.facing = int(args.get("bot_face", "-1"))
		if args.has("bot_wpn"):
			b.wpn = args.bot_wpn
		if args.has("bot_y"):
			b.y = float(args.bot_y)   # (past the top knock-out line: a knock-out at once, to see it)
			b.ground = false
		b.damage = float(args.get("dmg", "0"))   # (the bot's damage going in: kill blows launch harder the more it has)
		DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	# alternate: step the sim one frame, then save the frame drawn from it on the next tick
	if tick % 2 == 0:
		if not pending.is_empty():
			if args.get("noimg", "0") == "0":
				root.get_viewport().get_texture().get_image().save_png(out + "_%03d.png" % (sim_frame - 1))
			log.append(pending)
			pending = {}
		if sim_frame >= frames:
			var fa := FileAccess.open(out + ".json", FileAccess.WRITE)
			fa.store_string(JSON.stringify({ "script": args.get("script", ""), "hold": args.get("hold", ""), "frames": log }))
			fa.close()
			return true
		return false
	var p: int = presses.get(sim_frame, 0)
	var h: int = p
	for hd in holds:
		if sim_frame >= hd[1] and sim_frame <= hd[2]:
			h |= hd[0]
	var bp: int = bot_presses.get(sim_frame, 0)
	Sim.step(game.sim, [In.make(h, p), In.make(bp, bp)])
	game.fighter_view.on_events(game.sim.events)
	game.fx_view.on_frame(game.sim.events)
	game.fx_view._process(1.0 / 60.0)
	game.fx_view.debris._process(1.0 / 60.0)
	game.fighter_view.alpha = 1.0
	var ev := []
	for e in game.sim.events:
		if e.type in ["hit", "parried"]:
			ev.append({ "type": e.type, "by": e.by, "f": e.f, "move": e.move, "x": e.x, "y": e.y })
	pending = { "i": sim_frame, "input": p, "a": _snap(game.sim.fighters[0]), "b": _snap(game.sim.fighters[1]), "events": ev }
	sim_frame += 1
	return false
