extends Node2D
## A stage (cosmetic, never touches the sim): its children, back to front: the backdrop (backdrop_view.gd: the paper and the
## parallax layers behind the stage), the vignette (fixed on the screen) and the ground (ground_view.gd: the pseudo-3D blocks
## and platforms). Everything covers the map's hidden camera edge plus EDGE past it, so the camera (and the screen kick on
## hits) never shows past the art. main.gd calls look() every drawn frame with the camera's view.

const Stage = preload("res://stages/stage.gd")
const BackdropView = preload("res://stages/backdrop_view.gd")
const VignetteView = preload("res://stages/vignette_view.gd")
const GroundView = preload("res://stages/ground_view.gd")

const EDGE := 40.0   # px of art past the camera edge on every side

var map_id := "practice"
var backdrop: Node2D
var vignette: Node2D
var ground: Node2D


## the part of the world a map's art covers
static func area(map: Dictionary) -> Rect2:
	return Stage.camera_box(map).grow(EDGE)


func _ready() -> void:
	var a := area(Stage.get_map(map_id))
	backdrop = BackdropView.new()
	backdrop.map_id = map_id
	backdrop.area = a
	add_child(backdrop)
	vignette = VignetteView.new()
	add_child(vignette)
	ground = GroundView.new()
	ground.map_id = map_id
	ground.area = a
	add_child(ground)


## the camera shows this part of the world
func look(view: Rect2) -> void:
	backdrop.look(view)
	vignette.follow(view)
	ground.look(view)
