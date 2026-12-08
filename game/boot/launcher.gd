extends Control
## The launcher: the one part of Brawlwinism that is baked into the .exe for good.
##
## On every start it asks GitHub for the newest build on its channel ("test" = builds from the test branch, "live" = builds from
## main; each .exe is built for one channel and stays on it: Brawlwinism-Test.exe and Brawlwinism.exe, with separate folders), downloads that build's game pack if it is newer than what this computer already has, checks the file against the
## SHA-256 in the build's manifest, mounts it over the game inside the .exe and starts the game. Offline, or if anything goes
## wrong, it starts the newest pack it already has (or the game inside the .exe). Nothing here needs a login: the repo is public.
##
## Keep this file small and stable. A content update can change every other file of the game, but not this one: the .exe always
## runs its own copy of the launcher, so changing it means everyone needs a new .exe.
## Rules the game follows so that a pack can replace it (see docs/godot-plan.md, "Updates"): no class_name, no autoloads, and no
## project settings it depends on being changed (it sets up its input map and the rest from code).

const REPO := "RayLx117/Brawlwinism"
const GAME_SCENE := "res://main.tscn"
const DIR := "user://update"
const STATE_FILE := "user://update/state.json"
const CHANNELS := ["test", "live"]
const MANIFEST_TIMEOUT := 8.0
const PACK_TIMEOUT := 180.0
## Tests can point the launcher at another server: --update-url=http://127.0.0.1:8000/{channel} (after -- on the command line).
var base_url := "https://github.com/%s/releases/download/{channel}-latest" % REPO

var state := {}          # what this computer has: { "test": { "version": 12, "file": "game-test-12.pck", "commit": "…" }, … }
var embedded := {}       # the build inside the .exe (res://build.json, read before anything is mounted)
var manifest := {}       # the newest build on the channel, from GitHub
var channel := "test"
var _http: HTTPRequest
var _phase := ""         # "manifest" / "pack" / "" (done)
var _started := false
var _min_show := 0.35    # the splash stays up at least this long, so it never just flickers

@onready var status_label: Label = $Status
@onready var detail_label: Label = $Detail
@onready var hint_label: Label = $Hint


func _ready() -> void:
	embedded = _read_json("res://build.json")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--update-url="):
			base_url = a.trim_prefix("--update-url=")
	if OS.has_feature("editor"):   # run from the editor: no updating, just play the project as it is
		_start(false)
		return
	DirAccess.make_dir_recursive_absolute(DIR)
	state = _read_json(STATE_FILE)
	# the .exe's own channel, stamped into build.json by CI (a local build, "dev", follows the test channel)
	channel = str(embedded.get("channel", "test"))
	if not channel in CHANNELS:
		channel = "test"
	_http = HTTPRequest.new()
	_http.use_threads = true
	_http.max_redirects = 8   # release downloads redirect to GitHub's file storage
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)
	_check()


func _check() -> void:
	_show("Checking for updates…", _have_text())
	_phase = "manifest"
	_http.timeout = MANIFEST_TIMEOUT
	_http.download_file = ""
	var err := _http.request(_url("version.json"))
	if err != OK:
		_fail("Couldn't check for updates (error %d)." % err)


func _process(delta: float) -> void:
	_min_show -= delta
	if _phase == "pack" and _http:
		var total := _http.get_body_size()
		var got := _http.get_downloaded_bytes()
		if total > 0:
			_show("Downloading build %s…" % manifest.get("version", "?"), "%.1f / %.1f MB" % [got / 1048576.0, total / 1048576.0])


func _unhandled_input(event: InputEvent) -> void:
	# Esc skips the update check and starts what's already here
	if _started or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		_http.cancel_request()
		_start(true)


func _on_request_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if _phase == "manifest":
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			_fail("No connection to the update server." if result != HTTPRequest.RESULT_SUCCESS else "No %s build is published yet." % channel)
			return
		var m = JSON.parse_string(body.get_string_from_utf8())
		if typeof(m) != TYPE_DICTIONARY or not m.has("version") or not m.has("pack") or not m.has("sha256"):
			_fail("The update info didn't make sense.")
			return
		manifest = m
		if str(m.get("engine", "")) != _engine():
			# a pack only runs on the engine it was built with: this build needs a new .exe
			_fail("Build %s needs a newer %s (engine %s). Download it from the GitHub releases page." % [m.version, _exe_name(), m.get("engine", "?")])
			return
		if int(m.version) <= _have_version():
			_start(true)
			return
		_phase = "pack"
		_http.timeout = PACK_TIMEOUT
		_http.download_file = DIR.path_join("download.part")
		var err := _http.request(_url(str(m.pack)))
		if err != OK:
			_fail("Couldn't start the download (error %d)." % err)
	elif _phase == "pack":
		_phase = ""
		var part := DIR.path_join("download.part")
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			DirAccess.remove_absolute(part)
			_fail("The download didn't finish.")
			return
		if FileAccess.get_sha256(part) != str(manifest.sha256):
			DirAccess.remove_absolute(part)
			_fail("The download was damaged; try again later.")
			return
		var file := "game-%s-%d.pck" % [channel, int(manifest.version)]
		var old := _pack_path()
		DirAccess.remove_absolute(DIR.path_join(file))
		if DirAccess.rename_absolute(part, DIR.path_join(file)) != OK:
			_fail("Couldn't save the update.")
			return
		state[channel] = { "version": int(manifest.version), "file": file, "commit": str(manifest.get("commit", "")) }
		_write_json(STATE_FILE, state)
		if old != "" and old != DIR.path_join(file):
			DirAccess.remove_absolute(old)   # keep only the newest pack per channel
		_start(true)


## Something went wrong: say so briefly, then start the newest thing this computer has.
func _fail(msg: String) -> void:
	_phase = ""
	_show(msg, _have_text())
	await get_tree().create_timer(1.6).timeout
	_start(true)


## Mount the downloaded pack (when it's newer than the game inside the .exe) and start the game.
func _start(use_pack: bool) -> void:
	if _started:
		return
	_started = true
	_phase = ""
	var path := _pack_path() if use_pack else ""
	if path != "" and int(state[channel].version) > int(embedded.get("version", 0)):
		if not ProjectSettings.load_resource_pack(path, true):
			push_warning("launcher: couldn't mount %s, starting the built-in game" % path)
	while _min_show > 0.0:
		await get_tree().process_frame
	get_tree().change_scene_to_file(GAME_SCENE)


func _pack_path() -> String:
	var s = state.get(channel)
	if typeof(s) != TYPE_DICTIONARY or not s.has("file"):
		return ""
	var p := DIR.path_join(str(s.file))
	return p if FileAccess.file_exists(p) else ""


func _have_version() -> int:
	var v := int(embedded.get("version", 0))
	if _pack_path() != "":
		v = max(v, int(state[channel].version))
	return v


func _have_text() -> String:
	return "%s channel · this computer has build %d   (Esc: skip)" % [channel, _have_version()]


func _exe_name() -> String:
	return "Brawlwinism.exe" if channel == "live" else "Brawlwinism-Test.exe"


func _url(file: String) -> String:
	return base_url.replace("{channel}", channel).path_join(file)


func _engine() -> String:
	var v := Engine.get_version_info()
	return "%d.%d.%d" % [v.major, v.minor, v.patch] if v.patch > 0 else "%d.%d" % [v.major, v.minor]


func _show(main: String, detail: String) -> void:
	status_label.text = main
	detail_label.text = detail
	hint_label.text = ""


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if typeof(d) == TYPE_DICTIONARY else {}


func _write_json(path: String, d: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d, "  "))
