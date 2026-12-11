extends Node2D
## The tower's own details (cosmetic; the map's `tower`), drawn over the ground and behind the fighters: the beacon, the
## painted lattice mast standing at the back of the roof with a red lamp that blinks (blink()). Its light, and the lit
## windows, are light_view.gd's.

const Ink = preload("res://art/ink.gd")
const Stage = preload("res://stages/stage.gd")
const Ground = preload("res://stages/ground_view.gd")
const Backdrop = preload("res://stages/backdrop_view.gd")

const PERIOD := 1.6                # s between the beacon's blinks
const LAMP_AT := 0.205             # the lamp's height down the mast image (its foot on the bottom edge)

var map_id := ""
var _t := 0.0
var _mast: Texture2D


## the beacon's light now (0..1): a quick rise, a slower fade, dark the rest of the period
static func blink(t: float) -> float:
	var p := fmod(t, PERIOD)
	if p < 0.05:
		return p / 0.05
	return maxf(0.0, 1.0 - (p - 0.05) / 0.5)


## the lamp's world position
static func lamp(map: Dictionary) -> Vector2:
	var b: Array = map.tower.beacon
	return Vector2(b[0], map.blocks[0][1] - Ground.D * 0.6 - b[1])


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_mast = Backdrop.art(Stage.get_map(map_id), "beacon")


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var map := Stage.get_map(map_id)
	if map.tower.has("beacon"):
		var L := lamp(map)
		var h: float = map.tower.beacon[1]
		if _mast != null:   # the mast image is square, its foot on the bottom edge, the lamp LAMP_AT down from the top
			var s := h / (1.0 - LAMP_AT)
			draw_texture_rect(_mast, Rect2(L.x - s * 0.5, L.y + h - s, s, s), false)
		var k := blink(_t)
		draw_circle(L, 3.2, Color8(70, 16, 14).lerp(Color8(255, 70, 50), k))
		if k > 0.5:
			draw_circle(L + Vector2(-0.8, -0.8), 1.2, Color(1.0, 0.85, 0.8, k))
