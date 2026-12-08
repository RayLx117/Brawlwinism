extends SceneTree
## Headless test runner (CI runs it before publishing a build; a failure stops the build from reaching anyone's .exe):
##   godot --headless --path game --script res://tests/run_all.gd [-- only=<name part>]
## Runs every res://tests/test_*.gd. Each is a RefCounted script with func run(t) that calls t.check(ok, what) / t.near(a, b, eps, what).

var failures := 0
var checks := 0
var current := ""


func _initialize() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.trim_prefix("only=")
	var files := []
	for f in DirAccess.get_files_at("res://tests"):
		if f.begins_with("test_") and f.ends_with(".gd") and (only == "" or only in f):
			files.append(f)
	files.sort()
	var t0 := Time.get_ticks_msec()
	for f in files:
		current = f.get_basename()
		var before := failures
		var s = load("res://tests/" + f).new()
		s.run(self)
		print("%s %s" % ["PASS" if failures == before else "FAIL", current])
	print("%d checks, %d failed, %d ms" % [checks, failures, Time.get_ticks_msec() - t0])
	quit(1 if failures > 0 else 0)


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("  FAIL [%s] %s" % [current, what])


func near(a: float, b: float, eps: float, what: String) -> void:
	check(absf(a - b) <= eps, "%s: got %s, want %s ± %s" % [what, a, b, eps])
