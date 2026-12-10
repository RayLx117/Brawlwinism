extends SceneTree
## Character sheet (preview only, never shipped): every body part on its own, and the fighter put together (with and
## without the goo border), drawn by the real fighter view.
##   xvfb-run godot --path game --rendering-driver opengl3 --audio-driver Dummy --script res://tests/parts_sheet.gd -- out=/tmp/parts.png

const Rig = preload("res://characters/rig.gd")
const Poses = preload("res://animations/poses.gd")
const Ink = preload("res://art/ink.gd")
const Goo = preload("res://characters/fighter/goo.gd")
const FighterView = preload("res://characters/fighter/fighter_view.gd")

const W := 1600
const H := 900
const PART_K := 4.0   # parts drawn this many px per rig unit
const LIST := ["head", "chest", "abdomen", "hips", "upper_arm", "forearm", "hand", "upper_leg", "lower_leg", "foot"]

var fv
var sheet: Node2D
var goo
var B := {}
var frame := 0


class Sheet extends Node2D:
	var host
	func _draw() -> void:
		host.paint(self)


func _initialize() -> void:
	DisplayServer.window_set_size(Vector2i(W, H))
	root.size = Vector2i(W, H)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	fv = FighterView.new()
	fv.visible = false
	root.add_child(fv)
	sheet = Sheet.new()
	sheet.host = self
	sheet.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	sheet.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	root.add_child(sheet)
	var pose: Dictionary = Poses.idle(0.0)
	B = Rig.build(0, 0, 1, pose)
	goo = Goo.new()


func paint(ci: CanvasItem) -> void:
	ci.draw_rect(Rect2(0, 0, W, H), Ink.PAPER)
	var font: Font = ThemeDB.fallback_font
	var tex: Array = fv._stain[0]
	# the parts: two rows, each shape at its own size around its pivot (the red dot)
	ci.draw_string(font, Vector2(40, 50), "PARTS  (pivot = red dot, %dx)" % int(PART_K), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Ink.INK)
	for i in LIST.size():
		var id: String = LIST[i]
		var part: Dictionary = Rig.PARTS[id]
		var r := Rect2(part.hull[0], Vector2.ZERO)
		for p in part.hull:
			r = r.expand(p)
		var col := i % 5
		var row := i / 5
		var cell := Vector2(40 + col * 190, 80 + row * 400)
		var c := cell + Vector2(85, 190) - r.get_center() * PART_K
		var m := Transform2D(0, Vector2(PART_K, PART_K), 0, c)
		fv._draw_part(ci, part, id, m, false, tex[1] if id == "head" else tex[0], Ink.INK, 0.0, PART_K / Rig.S)
		ci.draw_set_transform_matrix(Transform2D.IDENTITY)
		ci.draw_circle(c, 3.5, Ink.RED)
		ci.draw_string(font, cell + Vector2(0, 360), id.replace("_", " "), HORIZONTAL_ALIGNMENT_CENTER, 170, 22, Ink.INK)
	# put together: plain, then with the goo border, in the game's draw order
	ci.draw_string(font, Vector2(1010, 50), "PUT TOGETHER", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Ink.INK)
	for j in 2:
		var at := Vector2(1130 + j * 300, 700)
		var xf := Transform2D(0, Vector2(3.2, 3.2), 0, at)
		if j == 1 and goo.ready:
			goo.draw(ci, B, B.centre, Ink.INK, xf)
		var order := [["ba_up", "upper_arm", true], ["ba_lo", "forearm", true], ["ba_hd", "hand", true],
			["bl_up", "upper_leg", true], ["bl_ft", "foot", true], ["bl_lo", "lower_leg", true],
			["hips", "hips", false], ["abdomen", "abdomen", false], ["chest", "chest", false],
			["fl_up", "upper_leg", false], ["fl_ft", "foot", false], ["fl_lo", "lower_leg", false],
			["head", "head", false], ["fa_up", "upper_arm", false], ["fa_lo", "forearm", false], ["fa_hd", "hand", false]]
		for o in order:
			fv._draw_part(ci, Rig.PARTS[o[1]], o[1], xf * B[o[0]], o[2], tex[1] if o[1] == "head" else tex[0], Ink.INK, 0.0, 3.2)
		ci.draw_set_transform_matrix(Transform2D.IDENTITY)
		ci.draw_string(font, Vector2(at.x - 120, 760), "goo border" if j == 1 else "parts only", HORIZONTAL_ALIGNMENT_CENTER, 240, 22, Ink.INK)


func _process(_delta: float) -> bool:
	frame += 1
	goo.update(B, B.centre, Vector2.ZERO, 1, 1.0 / 60.0)
	sheet.queue_redraw()
	if frame == 40:
		var out := "/tmp/parts.png"
		for a in OS.get_cmdline_user_args():
			if a.begins_with("out="):
				out = a.substr(4)
		root.get_viewport().get_texture().get_image().save_png(out)
		return true
	return false
