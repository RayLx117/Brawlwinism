extends Node2D
## The night's light (cosmetic; maps with a `tower`), added over the stage and under the fighters: the city's warm light rising
## from below (the painted light_city, over the art's whole area, fading up the tower), the beacon's red light pulsing round
## its lamp (the painted light_beacon bloom) and spilling across the roof, and the lightning lighting the whole stage for a
## moment. Drawn additively, as light.

const Stage = preload("res://stages/stage.gd")
const Tower = preload("res://stages/tower_view.gd")
const Backdrop = preload("res://stages/backdrop_view.gd")

const PANE := Vector2(50.0, 72.0)    # a painted window's pane
const WARM := Color(0.95, 0.62, 0.28) # a lit window's light
const BLOOM := 300.0     # the beacon's painted bloom, px across
const RED := Color(1.0, 0.16, 0.1)
const FLASH := Color(0.62, 0.68, 0.85)   # the lightning's light over the stage, at its brightest

var map_id := ""
var area := Rect2()
var weather: Node2D      # the flash comes from the weather (weather_view.gd)
var _t := 0.0
var _up: Texture2D       # the painted city light
var _bloom: Texture2D    # the painted beacon bloom
var _soft: ImageTexture


func _ready() -> void:
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = m
	var map := Stage.get_map(map_id)
	_up = Backdrop.art(map, "light_city")
	_bloom = Backdrop.art(map, "light_beacon")
	_soft = _blob()


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var map := Stage.get_map(map_id)
	if _up != null:   # laid like a painted backdrop layer: over the art's area, its bottom on the area's bottom
		var a := area.grow(60.0)
		var sz := Vector2(_up.get_width(), _up.get_height()) * maxf(a.size.x / _up.get_width(), a.size.y / _up.get_height())
		draw_texture_rect(_up, Rect2(Vector2(a.get_center().x - sz.x * 0.5, a.end.y - sz.y), sz), false, Color(1, 1, 1, float(map.tower.get("uplight", 0.5))))
	for c in map.tower.get("lit", []):   # a lit window: warm light added into the painted pane (its glass and streaks show
		var rc := Rect2(Vector2(c[0], c[1]) - PANE * 0.5, PANE)   # through), brightest up top, and a faint halo round it
		draw_rect(rc, Color(WARM, 0.55))
		draw_rect(Rect2(rc.position, Vector2(rc.size.x, rc.size.y * 0.5)), Color(WARM, 0.25))
		draw_texture_rect(_soft, rc.grow(46.0), false, Color(WARM, 0.18))
	if map.tower.has("beacon"):
		var k := Tower.blink(_t)
		var L := Tower.lamp(map)
		var roof: float = map.blocks[0][1]
		if _bloom != null:
			draw_texture_rect(_bloom, Rect2(L - Vector2(BLOOM, BLOOM) * 0.5, Vector2(BLOOM, BLOOM)), false, Color(1, 1, 1, float(map.tower.get("bloom", 0.9)) * k))
		draw_texture_rect(_soft, Rect2(Vector2(L.x - 300.0, roof - 34.0), Vector2(600, 68)), false, Color(RED, 0.22 * k))   # on the roof
	if weather != null:
		var f: float = weather.flash()
		if f > 0.0:
			draw_rect(area.grow(60.0), Color(FLASH, 0.3 * f))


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
