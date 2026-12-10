extends SceneTree
## Character sheet (preview only, never shipped): every painted part on its own (red dot = the joint it turns on, blue = where
## the next part joins), and the fighter put together by the real fighter view: the stance with the goo border, and a reach
## pose that pulls every joint open.
##   xvfb-run godot --path game --rendering-driver opengl3 --audio-driver Dummy --script res://tests/parts_sheet.gd -- \
##     out=/tmp/parts.png [colour=N] [bones=1] [ref=/abs/put_together.png]
##   colour: Skins.COLOURS index; bones: the rig's joints over the fighters; ref: instead of the sheet, the stance large beside
##   that image (Ray's own put-together), to tune the pins

const Rig = preload("res://characters/rig.gd")
const Poses = preload("res://animations/poses.gd")
const Ink = preload("res://art/ink.gd")
const Goo = preload("res://characters/fighter/goo.gd")
const Skins = preload("res://characters/skins/skins.gd")
const FighterView = preload("res://characters/fighter/fighter_view.gd")

const W := 1920
const H := 1080
const PART_K := 3.6   # parts drawn this many px per rig unit
const FIG_K := 3.0    # the put-together fighters
const LIST := ["head", "chest", "abdomen", "hips",
	"front_upper_arm", "front_forearm", "front_hand", "front_upper_leg", "front_lower_leg", "front_foot",
	"back_upper_arm", "back_forearm", "back_hand", "back_upper_leg", "back_lower_leg", "back_foot"]
const ORDER := [["ba_up", "upper_arm"], ["ba_lo", "forearm"], ["ba_hd", "hand"], ["bl_up", "upper_leg"], ["bl_ft", "foot"],
	["bl_lo", "lower_leg"], ["hips", "hips"], ["abdomen", "abdomen"], ["chest", "chest"], ["fl_up", "upper_leg"], ["fl_ft", "foot"],
	["fl_lo", "lower_leg"], ["head", "head"], ["fa_up", "upper_arm"], ["fa_lo", "forearm"], ["fa_hd", "hand"]]

var sheet: Node2D
var goo
var poses := []
var frame := 0
var args := {}


class Sheet extends Node2D:
	var host
	func _draw() -> void:
		host.paint(self)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	DisplayServer.window_set_size(Vector2i(W, H))
	root.size = Vector2i(W, H)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	sheet = Sheet.new()
	sheet.host = self
	sheet.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	root.add_child(sheet)
	var q: Dictionary = Poses.idle(0.0)
	poses.append(Rig.build(0, 0, 1, q))
	FighterView._fit_arms(poses[0])
	var r := q.duplicate()   # reach: both arms out straight, legs split, so every joint shows
	r.fa1 = -1.45; r.fa2 = 0.0; r.fa3 = 0.0
	r.ba1 = -0.6; r.ba2 = -0.9; r.ba3 = 0.0
	r.fl1 = -0.9; r.fl2 = 0.9; r.bl1 = 0.55; r.bl2 = 0.5
	poses.append(Rig.build(0, 0, 1, r))
	FighterView._fit_arms(poses[1])
	goo = Goo.new()


func paint(ci: CanvasItem) -> void:
	var skin: String = Skins.COLOURS[int(args.get("colour", "0"))][0]
	ci.draw_rect(Rect2(0, 0, W, H), Ink.PAPER)
	if args.has("ref"):
		_compare(ci, skin)
		return
	var font: Font = ThemeDB.fallback_font
	ci.draw_string(font, Vector2(40, 50), "PARTS — %s  (red: joint, blue: next joint)" % Skins.COLOURS[int(args.get("colour", "0"))][1].to_upper(),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Ink.INK)
	for i in LIST.size():
		var img: String = LIST[i]
		var row := 0 if i < 4 else (1 if i < 10 else 2)
		var col := i if i < 4 else (i - 4 if i < 10 else i - 10)
		var cell := Vector2(40 + col * 175, 80 + row * 330)
		var o := Rect2()
		var outl := Skins.outline(img)
		o = Rect2(outl[0], Vector2.ZERO)
		for p in outl:
			o = o.expand(p)
		var c := cell + Vector2(80, 140) - o.get_center() * PART_K
		var m := Transform2D(0, Vector2(PART_K, PART_K), 0, c)
		FighterView.draw_skin(ci, skin, img, m)
		ci.draw_set_transform_matrix(Transform2D.IDENTITY)
		var pin: Array = Skins.PIN[img]
		ci.draw_circle(m * Vector2.ZERO, 4.0, Ink.RED)
		var nxt: Vector2 = Vector2(0, { "upper_arm": Rig.LEN_UPPER_ARM, "forearm": Rig.LEN_FOREARM, "upper_leg": Rig.LEN_UPPER_LEG,
			"lower_leg": Rig.LEN_LOWER_LEG }.get(img.trim_prefix("front_").trim_prefix("back_"), 0.0))
		if img in ["chest"]:
			nxt = Rig.NECK
		if nxt != Vector2.ZERO:
			ci.draw_circle(m * nxt, 4.0, Color(0.2, 0.4, 0.9))
		ci.draw_string(font, cell + Vector2(0, 300), img.replace("_", " "), HORIZONTAL_ALIGNMENT_CENTER, 160, 18, Ink.INK)
	ci.draw_string(font, Vector2(1230, 50), "PUT TOGETHER", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Ink.INK)
	for j in poses.size():
		var B: Dictionary = poses[j]
		var xf := Transform2D(0, Vector2(FIG_K, FIG_K), 0, Vector2(1330 + j * 330, 900))
		if j == 0 and goo.ready:
			goo.draw(ci, B, B.centre, Ink.INK, xf)
		for e in ORDER:
			FighterView.draw_skin(ci, skin, Skins.image(e[0], e[1]), xf * B[e[0]])
		ci.draw_set_transform_matrix(Transform2D.IDENTITY)
		if args.has("bones"):
			for bone in Rig.BONE_PARTS:
				ci.draw_circle(xf * (B[bone] as Transform2D).origin, 3.0, Ink.RED)
		ci.draw_string(font, Vector2(1330 + j * 330 - 120, 960), ["stance + goo", "reach"][j], HORIZONTAL_ALIGNMENT_CENTER, 240, 20, Ink.INK)


var _ref: Texture2D


## the stance large (with the joints), beside Ray's put-together at the same height
func _compare(ci: CanvasItem, skin: String) -> void:
	if _ref == null:
		_ref = ImageTexture.create_from_image(Image.load_from_file(args.ref))
	var B: Dictionary = poses[0]
	var k := 7.0
	var xf := Transform2D(0, Vector2(k, k), 0, Vector2(560, 1040))
	for e in ORDER:
		FighterView.draw_skin(ci, skin, Skins.image(e[0], e[1]), xf * B[e[0]])
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	if args.has("bones"):
		for bone in Rig.BONE_PARTS:
			ci.draw_circle(xf * (B[bone] as Transform2D).origin, 5.0, Ink.RED)
	var h := 1000.0
	var sc := h / _ref.get_height()
	ci.draw_texture_rect(_ref, Rect2(1150, 40, _ref.get_width() * sc, h), false)


func _process(_delta: float) -> bool:
	frame += 1
	goo.update(poses[0], poses[0].centre, Vector2.ZERO, 1, 1.0 / 60.0)
	sheet.queue_redraw()
	if frame == 40:
		root.get_viewport().get_texture().get_image().save_png(args.get("out", "/tmp/parts.png"))
		return true
	return false
