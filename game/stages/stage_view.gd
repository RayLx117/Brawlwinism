extends Node2D
## A stage, drawn once (cosmetic, never touches the sim): the sheet of graph paper here, then its children on top, in order: the
## vignette (fixed on the screen, so the camera moves it) and the ground (ground_view.gd). Everything covers the map's hidden
## camera edge plus EDGE past it, so the camera (and the screen kick on hits) never shows past the art.

const Ink = preload("res://art/ink.gd")
const Stage = preload("res://stages/stage.gd")
const VignetteView = preload("res://stages/vignette_view.gd")
const GroundView = preload("res://stages/ground_view.gd")

const EDGE := 40.0   # px of art past the camera edge on every side
const GRID := 100.0  # px between the bold grid lines

var map_id := "practice"
var vignette: Node2D
var ground: Node2D
var _paper: ImageTexture   # textures are held here: one freed after _draw leaves the draw call pointing at nothing (white)
var _grid: ImageTexture


## the part of the world a map's art covers
static func area(map: Dictionary) -> Rect2:
	return Stage.camera_box(map).grow(EDGE)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	vignette = VignetteView.new()
	add_child(vignette)
	ground = GroundView.new()
	ground.map_id = map_id
	ground.area = area(Stage.get_map(map_id))
	add_child(ground)
	queue_redraw()


func _draw() -> void:
	var map := Stage.get_map(map_id)
	var a := area(map)
	if _paper == null:
		_paper = _make_paper(a.size)
		_grid = _make_grid()
	draw_texture_rect(_paper, a, false)
	# graph paper: a fine blue-grey grid, bolder every fifth line, lined up with the wall and the floor. Drawn from a smooth tiled
	# texture (2 texels per px, mipmapped), so the lines keep the same weight at any zoom and never flicker as the camera moves.
	var o := Vector2(map.blocks[-1][0], map.blocks[0][1])
	var from := o - ((o - a.position) / GRID).ceil() * GRID
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(0.5, 0.5))
	draw_texture_rect(_grid, Rect2(from * 2.0, (a.end - from) * 2.0), true)
	draw_set_transform_matrix(Transform2D.IDENTITY)


## the sheet: flat paper with a faint grain, one texel per px
static func _make_paper(size: Vector2) -> ImageTexture:
	var w := int(ceilf(size.x))
	var h := int(ceilf(size.y))
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGB8)
	img.fill(Ink.PAPER_DEEP)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var grain := Color8(90, 70, 45)
	for i in int(6000.0 * w * h / (1280.0 * 720.0)):
		var x := rng.randi_range(0, w - 2)
		var y := rng.randi_range(0, h - 2)
		for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)]:
			var c := img.get_pixelv(Vector2i(x, y) + d)
			img.set_pixelv(Vector2i(x, y) + d, c.lerp(grain, 0.05 if d == Vector2i.ZERO else 0.02))
	return ImageTexture.create_from_image(img)


## one tile of the grid: GRID px square at 2 texels per px, a bold line on its left and top edges and four fine ones between
static func _make_grid() -> ImageTexture:
	var n := int(GRID * 2.0)
	var img := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
	var line := PackedFloat32Array()   # per texel column: how much line covers it (bold and fine lines as alpha)
	line.resize(n)
	for i in n:
		var a := 0.0
		for k in 5:
			var c := k * GRID * 2.0 / 5.0
			var hw := 1.2 if k == 0 else 0.8   # half-width in texels (lines 1.2 / 0.8 px wide)
			var al := 0.2 if k == 0 else 0.09
			for cc in [c, c + n]:   # the bold line at 0 wraps round to the tile's far edge
				var cover := clampf(minf(i + 1.0, cc + hw) - maxf(float(i), cc - hw), 0.0, 1.0)
				a = maxf(a, cover * al)
		line[i] = a
	var col := Color(0.275, 0.39, 0.51)
	for y in n:
		for x in n:
			var al := 1.0 - (1.0 - line[x]) * (1.0 - line[y])
			img.set_pixel(x, y, Color(col, al))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
