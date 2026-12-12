extends SceneTree
## Screenshot tool (tests and previews, never shipped): loads a scene, lets it run some frames, saves the window as a PNG.
##   xvfb-run godot --path game --rendering-driver opengl3 --audio-driver Dummy --script res://tests/capture.gd -- \
##     scene=res://boot/launcher.tscn frames=30 out=/tmp/shot.png [every=N count=K] [pause=N [intab=1] [drop=<row id>]] [dg=1] [cd=1] (every/count: save K frames, N apart;
##     pause: the pause menu open, row N picked; cd: card, parry and air dash cooldowns running on the player, the bot dazed)

var args := {}
var frame := 0
var saved := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	var scene: PackedScene = load(args.get("scene", "res://main.tscn"))
	var node := scene.instantiate()
	if "start_home" in node:   # main.tscn: the home screen with home=1, else straight into practice
		node.start_home = args.has("home")
	root.add_child(node)
	if args.has("dg"):   # main.tscn: the player brings the Divine General (dg=1)
		await process_frame
		node.loadouts[0].companion = "divineGeneral"
		node.restart_round()
	if args.has("cd"):   # main.tscn: cooldowns running on the player (the HUD badges and the arcs over the head)
		await process_frame
		var f: Dictionary = node.sim.fighters[0]
		f.card_cd = { "noScope": [400, 600], "divineGeneral": [200, 900] }
		f.parry_cd = 90
		f.airdash_cd = 30
		node.sim.fighters[1].st = "parried"   # and the bot dazed (the circling ink dots)
		node.sim.fighters[1].stun = 90
	if args.has("pause"):   # main.tscn: open the pause menu (pause=N picks row N)
		await process_frame
		await process_frame
		node._pause(true)
		node.pause_view._pick(int(args.pause) if args.pause != "" else 0)
		if args.has("intab"):   # and enter the picked section (intab=1)
			node.pause_view._activate_side(node.pause_view.sel)
		if args.has("drop"):   # and open a choice row's drop-down (drop=<row id>, e.g. vmode)
			node.pause_view.focus_row(args.drop)
			node.pause_view._activate_row(node.pause_view.psel)


func _process(_delta: float) -> bool:
	frame += 1
	var first := int(args.get("frames", "20"))
	var every := int(args.get("every", "0"))
	var count := int(args.get("count", "1"))
	if frame >= first and (every <= 0 or (frame - first) % every == 0) and saved < count:
		var out: String = args.get("out", "/tmp/shot.png")
		if count > 1:
			out = out.get_basename() + "_%03d.png" % saved
		root.get_viewport().get_texture().get_image().save_png(out)
		saved += 1
	return saved >= count
