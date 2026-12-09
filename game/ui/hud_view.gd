extends Node2D
## Everything fixed on the screen, over the game (cosmetic): for now the stage's name, stencilled in the top-left corner and
## underlined with a short brush stroke. (The portraits with damage % come here later.) Lives on a CanvasLayer, so the camera
## never moves it.

const Ink = preload("res://art/ink.gd")
const Stage = preload("res://stages/stage.gd")
const MI = preload("res://ui/menu_ink.gd")

var map_id := "practice"


func _ready() -> void:
	queue_redraw()


func _draw() -> void:
	MI.title(self, Stage.get_map(map_id).name, Vector2(40, 64), 34, 31, -1, Color(Ink.INK, 0.88))   # bold italic, brush underline
