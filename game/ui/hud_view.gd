extends Node2D
## Everything fixed on the screen, over the game (cosmetic): the stage's name, stencilled in the top-left corner and
## underlined with a short brush stroke, and the FPS counter in the top-right corner when the Show FPS setting is on. Lives on
## a CanvasLayer, so the camera never moves it.

const Ink = preload("res://art/ink.gd")
const Stage = preload("res://stages/stage.gd")
const MI = preload("res://ui/menu_ink.gd")
const Type = preload("res://ui/type.gd")

var map_id := "practice"
var show_fps := false


func _ready() -> void:
	queue_redraw()


func _process(_delta: float) -> void:
	if show_fps:
		queue_redraw()


func _draw() -> void:
	MI.title(self, Stage.get_map(map_id).name, Vector2(40, 64), 34, 31, -1, Color(Ink.INK, 0.88))   # bold italic, brush underline
	if show_fps:
		MI.text(self, Type.italic(600), "%d fps" % Engine.get_frames_per_second(), Vector2(1250, 34), 18, Color(Ink.INK, 0.7), 1)
