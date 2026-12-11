extends Node2D
## A flood's surface in front of the ground (cosmetic; the map's `water`): a cold translucent wash from the waterline down, so
## a tower's cliffs sink into it, a waterline ink stroke, ripples drifting slowly, and a pale lap line hugging each block where
## it meets the water. Drawn over the ground and behind the fighters (fighters are always in front, the depth rule).

const Ink = preload("res://art/ink.gd")
const Stage = preload("res://stages/stage.gd")

const COL := Color8(92, 108, 120)

var map_id := ""
var area := Rect2()
var _y := 0.0
var _t := 0.0


func _ready() -> void:
	_y = Stage.get_map(map_id).water


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var x0 := area.position.x - 80.0
	var x1 := area.end.x + 80.0
	var y1 := area.end.y + 200.0
	var poly := PackedVector2Array()
	var x := x1
	poly.append(Vector2(x1, y1))
	poly.append(Vector2(x0, y1))
	x = x0
	while x <= x1:   # a slow swell along the surface
		poly.append(Vector2(x, _y + sin(x * 0.012 + _t * 0.9) * 2.5))
		x += 20.0
	draw_colored_polygon(poly, Color(COL, 0.62))
	var surf := PackedVector2Array()
	for i in range(2, poly.size()):
		surf.append(poly[i])
	draw_polyline(surf, Color(Ink.INK, 0.45), 2.2, true)
	for b in Stage.get_map(map_id).blocks:   # a pale lap line where the water meets a block's front, bobbing
		if b[1] < _y and b[3] > _y:
			var ly := _y + 4.0 + sin(_t * 1.3) * 1.5
			draw_line(Vector2(b[0] + 6.0, ly), Vector2(b[2] - 6.0, ly), Color(Ink.PAPER, 0.55), 2.0, true)
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for i in 60:   # ripples, drifting with the wind
		var w := 20.0 + r.randf() * 70.0
		var px := x0 + fposmod(r.randf() * (x1 - x0) + _t * (8.0 + r.randf() * 10.0), x1 - x0)
		var py := _y + 10.0 + r.randf() * 260.0
		var a := 0.1 + 0.08 * sin(_t * 1.1 + i)
		draw_line(Vector2(px, py), Vector2(px + w, py), Color(Ink.INK, a), 1.3, true)
		if i % 3 == 0:
			draw_line(Vector2(px + 6.0, py + 3.0), Vector2(px + w * 0.7, py + 3.0), Color(Ink.PAPER, a * 1.6), 1.2, true)
