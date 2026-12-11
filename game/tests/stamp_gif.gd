extends SceneTree
## Impact stamp previews (never shipped): one light and one kill-blow splatter stamp side by side, magnified, in slow motion,
## one PNG per frame for each way it can vanish (fx_view.gd VANISHES); tests/stamp_gif.py turns them into GIFs (previews/stamps/).
##   xvfb-run -a -s "-screen 0 1200x480x24" godot --path game --rendering-driver opengl3 --audio-driver Dummy \
##     --script res://tests/stamp_gif.gd -- out=/tmp/stamps [slow=5]

const FxView = preload("res://fx/fx_view.gd")
const Sim = preload("res://core/sim.gd")
const Ink = preload("res://art/ink.gd")
const Type = preload("res://ui/type.gd")

const W := 1200
const H := 480
const K := 5.0      # magnified
const FPS := 30.0
const HOLD := 12    # blank frames before it loops

var args := {}
var fx
var mode := 0
var step := 0
var frames := 0
var label: Label


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	DisplayServer.window_set_size(Vector2i(W, H))
	root.size = Vector2i(W, H)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var bg := ColorRect.new()
	bg.color = Ink.PAPER
	bg.size = Vector2(W, H)
	root.add_child(bg)
	var zoom := Node2D.new()
	zoom.scale = Vector2(K, K)
	root.add_child(zoom)
	fx = FxView.new()
	fx.sim = Sim.create()
	fx.map = {}
	zoom.add_child(fx)
	fx.set_process(false)
	label = Label.new()
	label.position = Vector2(24, 16)
	label.add_theme_font_override("font", Type.italic(500))
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_color_override("font_color", Ink.INK)
	root.add_child(label)
	_start()


func _start() -> void:
	fx.vanish = FxView.VANISHES[mode]
	fx._stamps = []
	fx._rng.seed = 5
	fx.burst(Vector2(200, 270) / K, Vector2.RIGHT, 0)
	fx.burst(Vector2(560, 270) / K, Vector2(1, -0.2).normalized(), 3)
	fx._drops = []   # (the stamp alone)
	label.text = "%s   (light, KO; %sx slow motion)" % [fx.vanish, args.get("slow", "5")]
	step = 0


func _process(_d: float) -> bool:
	frames += 1
	if frames < 12:   # (let the window and the canvas group settle)
		if frames == 11:
			_start()
		return false
	var slow := float(args.get("slow", "5"))
	var t := step / FPS / slow
	for st in fx._stamps:
		st.t = minf(t, st.life + 1.0)
	fx._stamps = fx._stamps.filter(func(st): return st.t < st.life)
	fx._stamp_layer.queue_redraw()
	if step > 0:   # (the frame drawn last time round)
		var img := root.get_texture().get_image()
		img.save_png("%s_%s_%03d.png" % [args.get("out", "/tmp/stamps"), FxView.VANISHES[mode], step - 1])
	step += 1
	if fx._stamps.is_empty() and step > 2:
		if step > HOLD + 2 + int(0.25 * FPS * slow):
			mode += 1
			if mode >= FxView.VANISHES.size():
				return true
			_start()
	return false
