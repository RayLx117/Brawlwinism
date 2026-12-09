extends Node2D
## A soft warm darkening toward the screen's corners, over the paper and under the ground (cosmetic). It's a lens effect, so it
## stays fixed on the screen: the camera moves it to cover whatever is in view each frame (follow()).

const GW := 1280.0
const GH := 720.0

var _tex: ImageTexture   # held here: a texture freed after _draw leaves the draw call pointing at nothing (drawn white)


func _draw() -> void:
	if _tex == null:
		_tex = _make()
	draw_texture_rect(_tex, Rect2(0, 0, GW, GH), false)


## cover this part of the world (the camera's view)
func follow(view: Rect2) -> void:
	position = view.position
	scale = view.size / Vector2(GW, GH)


static func _make() -> ImageTexture:
	var w := 256
	var h := 144
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var c := Vector2(0.5, 0.47)
	var reach := (Vector2(1.18, 1.05) - c).length()
	for y in h:
		for x in w:
			var t := (Vector2((x + 0.5) / w, (y + 0.5) / h) - c).length() / reach
			var k := clampf((t - 0.45) / 0.55, 0.0, 1.0)
			img.set_pixel(x, y, Color8(70, 52, 30, int(41.0 * k)))
	return ImageTexture.create_from_image(img)
