extends Node2D
## Everything fixed on the screen, over the game (cosmetic): for now the stage's name, stencilled in the top-left corner and
## underlined with a short brush stroke. (The portraits with damage % come here later.) Lives on a CanvasLayer, so the camera
## never moves it.

const Ink = preload("res://art/ink.gd")
const Stage = preload("res://stages/stage.gd")

var map_id := "practice"
var title_font: Font


func _ready() -> void:
	title_font = load("res://fonts/Gelasio-Italic.ttf")
	queue_redraw()


func _draw() -> void:
	var name: String = Stage.get_map(map_id).name
	var size := 34
	draw_string(title_font, Vector2(40, 66), name, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Ink.INK)
	var tw := title_font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	Ink.fill(self, Ink.brush_path(PackedVector2Array([Vector2(38, 76), Vector2(40 + tw * 0.5, 77), Vector2(44 + tw, 75)]), 4.0, 0.05, 0.55, 0.4, 31), Ink.INK)
