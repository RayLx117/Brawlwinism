extends Node2D
## A stage (cosmetic, never touches the sim): its children, back to front: the backdrop (backdrop_view.gd: the paper and the
## parallax layers behind the stage), the weather if the map has any (weather_view.gd), the vignette (fixed on the screen) and the ground (ground_view.gd: the pseudo-3D blocks
## and platforms), then the tower's details and the night's light if the map has them (tower_view.gd, light_view.gd). Everything covers the map's hidden camera edge plus EDGE past it, so the camera (and the screen kick on
## hits) never shows past the art. main.gd calls look() every drawn frame with the camera's view.

const Stage = preload("res://stages/stage.gd")
const BackdropView = preload("res://stages/backdrop_view.gd")
const VignetteView = preload("res://stages/vignette_view.gd")
const GroundView = preload("res://stages/ground_view.gd")
const TowerView = preload("res://stages/tower_view.gd")
const LightView = preload("res://stages/light_view.gd")
const WeatherView = preload("res://stages/weather_view.gd")

const EDGE := 40.0   # px of art past the camera edge on every side

var map_id := "practice"
var backdrop: Node2D
var vignette: Node2D
var ground: Node2D
var weather: Node2D


## the part of the world a map's art covers
static func area(map: Dictionary) -> Rect2:
	return Stage.camera_box(map).grow(EDGE)


func _ready() -> void:
	var a := area(Stage.get_map(map_id))
	backdrop = BackdropView.new()
	backdrop.map_id = map_id
	backdrop.area = a
	add_child(backdrop)
	var map := Stage.get_map(map_id)
	if map.has("weather"):   # rain, wind and lightning behind the ground (weather_view.gd)
		weather = WeatherView.new()
		weather.cfg = map.weather
		weather.dark = map.get("dark", false)
		var i := 0
		while BackdropView.art(map, "bolt_%d" % i) != null:   # the map's painted lightning bolts
			weather.bolts.append(BackdropView.art(map, "bolt_%d" % i))
			i += 1
		add_child(weather)
	vignette = VignetteView.new()
	add_child(vignette)
	ground = GroundView.new()
	ground.map_id = map_id
	ground.area = a
	add_child(ground)
	if map.has("tower"):   # the tower's windows and beacon (tower_view.gd), then the night's light over it all (light_view.gd)
		var tower := TowerView.new()
		tower.map_id = map_id
		add_child(tower)
		var light := LightView.new()
		light.map_id = map_id
		light.area = a
		light.weather = weather
		add_child(light)


## the camera shows this part of the world
func look(view: Rect2) -> void:
	backdrop.look(view)
	vignette.follow(view)
	if weather != null:
		weather.follow(view)
	ground.look(view)
