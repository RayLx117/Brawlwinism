extends Node2D
## Placeholder game entry while the core is being rebuilt. The launcher starts res://main.tscn after mounting the newest pack.

var build := {}


func _ready() -> void:
	if FileAccess.file_exists("res://build.json"):
		var d = JSON.parse_string(FileAccess.get_file_as_string("res://build.json"))
		if typeof(d) == TYPE_DICTIONARY:
			build = d
	print("game: started build ", build.get("version", "?"), " (", build.get("channel", "?"), ")")
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.953, 0.925, 0.867))
	var f := ThemeDB.fallback_font
	draw_string(f, Vector2(40, 60), "Brawlwinism (Godot)", HORIZONTAL_ALIGNMENT_LEFT, -1, 36, Color(0.082, 0.071, 0.059))
	draw_string(f, Vector2(40, 700), "build %s · %s · %s" % [build.get("version", "?"), build.get("channel", "?"), build.get("commit", "?")], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.082, 0.071, 0.059, 0.5))
