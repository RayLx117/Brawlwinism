extends SceneTree
## Headless test runner (CI runs it before publishing a build; a failure stops the build from reaching anyone's .exe):
##   godot --headless --path game --script res://tests/run_all.gd [-- only=<name part>]
## Runs every res://tests/test_*.gd. Each is a RefCounted script with func run(t) that calls t.check(ok, what) / t.near(a, b, eps, what).

var failures := 0
var checks := 0
var current := ""
var log := ErrLog.new()


## any engine or script error while a test runs fails it (a script error doesn't stop GDScript, so it has to be caught here)
class ErrLog extends Logger:
	var errors := 0
	var first := ""

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool,
			_error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		errors += 1
		if first == "":
			first = "%s (%s:%d %s)" % [rationale if rationale != "" else code, file, line, function]


func _initialize() -> void:
	OS.add_logger(log)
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
		log.errors = 0
		log.first = ""
		var script = load("res://tests/" + f)   # (a test that doesn't parse fails here instead of stopping the run)
		var s = script.new() if script is GDScript and script.can_instantiate() else null
		if s == null:
			failures += 1
			print("FAIL %s (did not load)" % current)
			continue
		s.run(self)
		if log.errors > 0:
			failures += 1
			printerr("  FAIL [%s] %d engine/script errors, first: %s" % [current, log.errors, log.first])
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
