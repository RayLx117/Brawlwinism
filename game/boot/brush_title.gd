extends Control
## The launcher's title: "Brawlwinism" in italic serif ink, underlined with one short dry-brush stroke whose tail splits into
## bristle hairlines. (Self-contained on purpose: the launcher never depends on game files, which updates can change.)

@export var font: Font
const INK := Color(0.082, 0.071, 0.059)


func _draw() -> void:
	var size_px := 84
	var text := "Brawlwinism"
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	var x0 := (size.x - w) * 0.5
	draw_string(font, Vector2(x0, 104), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, INK)
	# the brush stroke: heavy at the start, tapering out to the right, with a slight upward sweep
	var a := Vector2(x0 + w * 0.08, 132)
	var b := Vector2(x0 + w * 0.92, 124)
	var n := 28
	var top := PackedVector2Array()
	var bot := PackedVector2Array()
	for i in n + 1:
		var t := float(i) / n
		var p := a.lerp(b, t) + Vector2(0, -6.0 * sin(PI * t))
		var half := 7.0 * (1.0 - pow(t, 1.6)) * (0.55 + 0.45 * smoothstep(0.0, 0.08, t)) + 0.4
		top.append(p + Vector2(0, -half))
		bot.append(p + Vector2(0, half))
	bot.reverse()
	draw_colored_polygon(top + bot, INK)
	# bristle hairlines splitting off the tail
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for k in 9:
		var s := 0.45 + rng.randf() * 0.3
		var off := rng.randf_range(-6.0, 6.0) * (1.0 - s)
		var pts := PackedVector2Array()
		for i in 8:
			var t := s + (1.0 - s) * (float(i) / 7.0) * rng.randf_range(0.85, 1.05)
			pts.append(a.lerp(b, t) + Vector2(0, -6.0 * sin(PI * t) + off * (1.0 - t) * 1.6))
		draw_polyline(pts, Color(INK, 0.75), rng.randf_range(0.7, 1.4), true)
