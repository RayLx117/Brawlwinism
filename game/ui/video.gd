extends RefCounted
## The video settings (view only, never the sim): display mode, resolution, monitor, vsync, frame-rate cap, screen shake and
## the FPS counter. Kept in user://settings.json under "video" (main.gd loads and saves it) and applied to the window here.

const MODES := ["Fullscreen", "Windowed Fullscreen", "Windowed"]   # exclusive fullscreen, borderless, a window
const RESOLUTIONS := [Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440),
	Vector2i(3200, 1800), Vector2i(3840, 2160)]
const FPS := [0, 30, 60, 120, 144, 165, 240]   # the frame-rate cap (0 = none)

const DEFAULTS := { "mode": 1, "res": [1280, 720], "screen": -1, "vsync": true, "fps": 0, "shake": 1.0, "show_fps": false }


static func defaults() -> Dictionary:
	return DEFAULTS.duplicate(true)


## a saved dictionary, checked and filled in with the defaults
static func clean(d) -> Dictionary:
	var v := defaults()
	if typeof(d) != TYPE_DICTIONARY:
		return v
	v.mode = clampi(int(d.get("mode", v.mode)), 0, MODES.size() - 1)
	var r = d.get("res", v.res)
	if typeof(r) == TYPE_ARRAY and r.size() == 2:
		v.res = [maxi(640, int(r[0])), maxi(360, int(r[1]))]
	v.screen = int(d.get("screen", v.screen))
	v.vsync = bool(d.get("vsync", v.vsync))
	v.fps = int(d.get("fps", v.fps)) if int(d.get("fps", v.fps)) in FPS else 0
	v.shake = clampf(snappedf(float(d.get("shake", v.shake)), 0.1), 0.0, 1.0)
	v.show_fps = bool(d.get("show_fps", v.show_fps))
	return v


static func _live() -> bool:
	return DisplayServer.get_name() != "headless"


## the resolutions that fit the screen the window is on (always at least the first)
static func resolutions(v: Dictionary) -> Array:
	var out := []
	var scr := screen_size(v)
	for r in RESOLUTIONS:
		if out.is_empty() or (r.x <= scr.x and r.y <= scr.y):
			out.append(r)
	return out


static func screen_size(v: Dictionary) -> Vector2i:
	if not _live():
		return Vector2i(1920, 1080)
	return DisplayServer.screen_get_size(_screen(v))


static func screen_count() -> int:
	return DisplayServer.get_screen_count() if _live() else 1


static func _screen(v: Dictionary) -> int:
	if v.screen >= 0 and v.screen < screen_count():
		return v.screen
	return DisplayServer.window_get_current_screen() if _live() else 0


## put the settings on the window
static func apply(v: Dictionary) -> void:
	Engine.max_fps = v.fps
	if not _live():
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if v.vsync else DisplayServer.VSYNC_DISABLED)
	var scr := _screen(v)
	var mode := [DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN, DisplayServer.WINDOW_MODE_FULLSCREEN,
		DisplayServer.WINDOW_MODE_WINDOWED][v.mode] as int
	if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)   # out first, so a monitor or size change lands
	if DisplayServer.window_get_current_screen() != scr:
		DisplayServer.window_set_current_screen(scr)
	if mode == DisplayServer.WINDOW_MODE_WINDOWED:
		var size := Vector2i(v.res[0], v.res[1])
		var area := DisplayServer.screen_get_usable_rect(scr)
		size = size.min(area.size)
		DisplayServer.window_set_size(size)
		DisplayServer.window_set_position(area.position + (area.size - size) / 2)
	else:
		DisplayServer.window_set_mode(mode)


# ---- the rows: a value's name and stepping it (d = -1 / +1)

static func label(v: Dictionary, id: String) -> String:
	match id:
		"vmode":
			return MODES[v.mode]
		"vres":
			if v.mode != 2:
				var s := screen_size(v)
				return "%d × %d" % [s.x, s.y]
			return "%d × %d" % [v.res[0], v.res[1]]
		"vscreen":
			return "Monitor %d" % (_screen(v) + 1)
		"vfps":
			return "Unlimited" if v.fps == 0 else "%d" % v.fps
	return ""


static func step(v: Dictionary, id: String, d: int) -> void:
	match id:
		"vmode":
			v.mode = posmod(v.mode + d, MODES.size())
		"vres":
			var rs := resolutions(v)
			var at := 0
			for i in rs.size():
				if rs[i].x <= v.res[0]:
					at = i
			var r: Vector2i = rs[posmod(at + d, rs.size())]
			v.res = [r.x, r.y]
		"vscreen":
			v.screen = posmod(_screen(v) + d, screen_count())
		"vfps":
			v.fps = FPS[posmod(FPS.find(v.fps) + d, FPS.size())]


## a row's values, by name, for its drop-down, the one it's on now, and setting it to one of them
static func options(v: Dictionary, id: String) -> Array:
	match id:
		"vmode":
			return MODES.duplicate()
		"vres":
			return resolutions(v).map(func(r): return "%d × %d" % [r.x, r.y])
		"vscreen":
			var out := []
			for i in screen_count():
				out.append("Monitor %d" % (i + 1))
			return out
		"vfps":
			return FPS.map(func(n): return "Unlimited" if n == 0 else "%d" % n)
	return []


static func index(v: Dictionary, id: String) -> int:
	match id:
		"vmode":
			return v.mode
		"vres":
			var rs := resolutions(v)
			var at := 0
			for i in rs.size():
				if rs[i].x <= v.res[0]:
					at = i
			return at
		"vscreen":
			return _screen(v)
		"vfps":
			return maxi(0, FPS.find(v.fps))
	return 0


static func set_index(v: Dictionary, id: String, i: int) -> void:
	match id:
		"vmode":
			v.mode = clampi(i, 0, MODES.size() - 1)
		"vres":
			var rs := resolutions(v)
			var r: Vector2i = rs[clampi(i, 0, rs.size() - 1)]
			v.res = [r.x, r.y]
		"vscreen":
			v.screen = clampi(i, 0, screen_count() - 1)
		"vfps":
			v.fps = FPS[clampi(i, 0, FPS.size() - 1)]


## whether a row can change now: the resolution only in a window, the monitor only with more than one
static func enabled(v: Dictionary, id: String) -> bool:
	match id:
		"vres":
			return v.mode == 2
		"vscreen":
			return screen_count() > 1
	return true
