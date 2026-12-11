extends Node2D
## The night's light (cosmetic; maps with a `tower`), added over the stage and under the fighters: the city's warm light rising
## from below (strongest at the foot of the view, fading up the tower), the beacon's red light pulsing round its lamp and
## spilling across the roof, and the lightning lighting the whole stage for a moment. Drawn additively, as light.

const Stage = preload("res://stages/stage.gd")
const Tower = preload("res://stages/tower_view.gd")

const UP_A := 0.32       # the city's light at the bottom of the art
const UP_H := 900.0      # how far up it reaches (px over the art's bottom)
const RED := Color(1.0, 0.16, 0.1)
const FLASH := Color(0.62, 0.68, 0.85)   # the lightning's light over the stage, at its brightest

var map_id := ""
var area := Rect2()
var weather: Node2D      # the flash comes from the weather (weather_view.gd)
var _t := 0.0
var _up: ImageTexture
var _soft: ImageTexture


func _ready() -> void:
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = m
	_up = _ramp()
	_soft = _blob()


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var map := Stage.get_map(map_id)
	var c: Array = map.tower.get("uplight", [255, 168, 96])
	var up := Color8(int(c[0]), int(c[1]), int(c[2]))
	draw_texture_rect(_up, Rect2(area.position.x - 60.0, area.end.y - UP_H, area.size.x + 120.0, UP_H + 60.0), false, Color(up, UP_A))
	if map.tower.has("beacon"):
		var k := Tower.blink(_t)
		var L := Tower.lamp(map)
		var roof: float = map.blocks[0][1]
		draw_texture_rect(_soft, Rect2(L - Vector2(130, 130), Vector2(260, 260)), false, Color(RED, 0.4 * k))
		draw_texture_rect(_soft, Rect2(L - Vector2(26, 26), Vector2(52, 52)), false, Color(RED, 0.8 * k))
		draw_texture_rect(_soft, Rect2(Vector2(L.x - 300.0, roof - 34.0), Vector2(600, 68)), false, Color(RED, 0.22 * k))   # on the roof
	if weather != null:
		var f: float = weather.flash()
		if f > 0.0:
			draw_rect(area.grow(60.0), Color(FLASH, 0.3 * f))


## a vertical ramp: full at the bottom, eased out to nothing at the top, with a faint mottle so it reads as a wash
static func _ramp() -> ImageTexture:
	var img := Image.create_empty(64, 256, false, Image.FORMAT_RGBA8)
	var r := RandomNumberGenerator.new()
	r.seed = 9
	for y in 256:
		var u := float(y) / 255.0
		for x in 64:
			var a := pow(u, 2.2) * (0.9 + 0.1 * sin(x * 0.4 + y * 0.07))
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


## a soft round light: falling off to nothing at its edge
static func _blob() -> ImageTexture:
	var n := 128
	var img := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() / (n * 0.5)
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a * a))
	return ImageTexture.create_from_image(img)
