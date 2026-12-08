extends RefCounted
## The pieces the launcher and CI rely on: the build stamp is readable and the game scene loads.


func run(t) -> void:
	var b = JSON.parse_string(FileAccess.get_file_as_string("res://build.json"))
	t.check(typeof(b) == TYPE_DICTIONARY and b.has("version") and b.has("channel"), "build.json has version and channel")
	t.check(load("res://main.tscn") is PackedScene, "main.tscn loads")
	t.check(load("res://boot/launcher.tscn") is PackedScene, "launcher.tscn loads")
