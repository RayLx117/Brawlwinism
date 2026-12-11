extends RefCounted
## The dynamic camera (view only: it reads the fighters and never changes the sim). It keeps every fighter in frame with room
## around them, zooms in to MAX_ZOOM at most and out to the map's whole hidden camera edge at least, and never shows past that
## edge (stage.gd, "the rule for every stage"). A fighter past the edge is simply off the screen and can recover from there.
##
## Smooth by construction, at any frame rate:
##   - it follows where the fighters stand, not their animation (an idle bob or a punch doesn't move it);
##   - a launched or knocked-back fighter is also framed where they're headed (LEAD ahead), so it zooms out as the hit lands
##     instead of chasing them;
##   - each target is softened first (SOFT), then followed by a critically damped spring, so a move starts gently, never
##     overshoots and settles without a bump, even when a fighter respawns somewhere else;
##   - its position on each axis is kept as a share (0..1) of the room the camera edge leaves at the current zoom, so it can't
##     run into the edge and stop dead: it eases into it like any other target;
##   - it zooms out quickly (nobody gets lost) and back in slowly (no breathing in and out).
## main.gd calls on_frame() after every sim frame and update() every drawn frame, and moves the world to the view it returns.

const Stage = preload("res://stages/stage.gd")

# ---- the numbers to tune
const MAX_ZOOM := 1.2        # the closest it gets (Ray): 1067 × 600 px of the game in view
const PAD_X := 330.0         # room kept left and right of the outermost fighters (closer than 400 px apart: fully zoomed in)
const PAD_UP := 170.0        # room kept above the highest fighter's middle (a full jump on Practice doesn't move the camera)
const PAD_DOWN := 170.0      # room kept below the lowest fighter's middle
const FEET_AT := 0.7         # at rest the lowest fighter's feet sit this far down the screen (0 = top, 1 = bottom)
const SOFT := 0.1            # s: targets are softened this much first (no sudden starts)
const PAN_X_TIME := 0.3      # s: how long the camera takes to settle sideways...
const PAN_Y_TIME := 0.45     # ...and up and down (a little calmer: jumps come and go)
const ZOOM_OUT_TIME := 0.25  # s: zooming out (fighters split up, someone launched): quick
const ZOOM_IN_TIME := 0.85   # s: zooming back in: slow and calm
const BODY := 55.0           # a fighter's middle is this far above their feet
const LEAD := 0.2            # s: how far ahead a launched / knocked-back fighter is framed
const LEAD_MAX := 280.0      # px: ...at most (the hardest launches, past 150%, would swing the view too fast)
const KICK_TIME := 0.16      # s: a hit's camera kick dies away over this
const LEAD_KEY := 1000       # (the lead points are kept under fighter id + this)

const GW := 1280.0
const GH := 720.0

var box := Rect2()           # the map's hidden camera edge
var fixed := false           # hold today's full-screen view instead (the frame-sheet tools)
var view := Rect2(0, 0, GW, GH)
var zoom := 1.0
var shake := 1.0             # the Screen shake setting (0..1) scales every kick

var _pts := {}               # fighter id (or id + LEAD_KEY) -> [point last frame, point this frame] (null when there's none)
var _soft := Vector3.ZERO    # softened targets: (share x, share y, log zoom)
var _cur := Vector3.ZERO     # where the camera is: (share x, share y, log zoom)...
var _vel := Vector3.ZERO     # ...and how fast it's moving
var _started := false
var _kick := Vector2.ZERO    # a hit's kick: the jolt along the hit (px)...
var _kick_t := 9.0           # ...and the time since it (s)


func _init(map: Dictionary = {}) -> void:
	if not map.is_empty():
		box = Stage.camera_box(map)


## a hit jolts the view along it (amount in px, fading in KICK_TIME). The jolt is a small punch in, so it never shows past
## the camera edge even when the whole edge is in view.
func kick(dir: Vector2, amount: float) -> void:
	amount *= shake
	if amount <= 0.0:
		return
	var left := _kick.length() * _kick_k(_kick_t)
	if amount >= left:
		_kick = dir.normalized() * amount
		_kick_t = 0.0


static func _kick_k(t: float) -> float:
	return exp(-t / KICK_TIME * 3.0) * cos(t * 55.0) if t < KICK_TIME else 0.0


func _kicked(v: Rect2) -> Rect2:
	var k := _kick_k(_kick_t)
	if k == 0.0:
		return v
	var d := _kick * k / zoom
	var grow := absf(k) * _kick.length() / zoom
	var inner := v.grow(-grow)
	inner.position += d.clamp(-Vector2(grow, grow), Vector2(grow, grow))
	return inner


## the most zoomed out it can be: the whole camera edge in view
func min_zoom() -> float:
	return clampf(maxf(GW / box.size.x, GH / box.size.y), 0.01, MAX_ZOOM)


## after every sim frame: where each fighter is now (the camera interpolates between the last two, like the fighters' drawing)
const DG_KEY := 9000

func on_frame(sim: Dictionary) -> void:
	for f in sim.fighters:
		var p = null
		var lead = null
		if f.st != "dead" and not f.R.is_empty():
			p = f.R.centre if f.st == "ragdoll" and f.R.has("centre") else Vector2(f.x, f.y - BODY)
			if f.st == "ragdoll" or f.knocked:
				lead = p + (Vector2(f.vx, f.vy) * LEAD).limit_length(LEAD_MAX)
		_track(f.id, p)
		_track(f.id + LEAD_KEY, lead)
	var g: Dictionary = sim.get("dg", {})   # the Divine General: his middle, once he's down from the sky
	var gp = null
	var gw = null
	if not g.is_empty() and not g.B.is_empty() and g.y > float(g.floor) - 700.0:
		gp = g.B.centre
		gw = (g.B.wheel as Vector2) + Vector2(0, 40)   # and his wheel (he's three times a fighter's height)
	_track(DG_KEY, gp)
	_track(DG_KEY + 1, gw)


func _track(key: int, p) -> void:
	var was: Array = _pts.get(key, [null, null])
	_pts[key] = [was[1] if was[1] != null else p, p]


## every drawn frame: dt = seconds since the last one, alpha = how far between the last two sim frames. Returns the view.
func update(dt: float, alpha := 1.0) -> Rect2:
	_kick_t += clampf(dt, 0.0, 0.1)
	if fixed or box.size.x <= 0.0:
		zoom = 1.0
		view = Rect2(0, 0, GW, GH)
		return _kicked(view)
	var lo := Vector2(INF, INF)    # the fighters' extent: lowest x and highest middle...
	var hi := Vector2(-INF, -INF)  # ...highest x and lowest middle
	for id in _pts:
		var ab: Array = _pts[id]
		if ab[1] == null:
			continue
		var p: Vector2 = (ab[0] as Vector2).lerp(ab[1], alpha)
		lo = lo.min(p)
		hi = hi.max(p)
	if lo.x == INF:   # nobody to follow (everyone knocked out): stay put
		return view
	var zmin := min_zoom()
	var need := Vector2(hi.x - lo.x + 2.0 * PAD_X, hi.y - lo.y + PAD_UP + PAD_DOWN)
	var zt := clampf(minf(GW / need.x, GH / need.y), zmin, MAX_ZOOM)
	var size := Vector2(GW, GH) / zt
	var cx := (lo.x + hi.x) * 0.5
	# up and down: rest with the lowest fighter's feet FEET_AT down the screen, but rise to keep the highest one's head room
	var cy := minf(hi.y + BODY - (FEET_AT - 0.5) * size.y, lo.y - PAD_UP + size.y * 0.5)
	var target := Vector3(_share(cx, box.position.x, box.size.x, size.x, _soft.x),
		_share(cy, box.position.y, box.size.y, size.y, _soft.y), log(zt))
	dt = clampf(dt, 0.0, 0.1)
	if not _started:
		_started = true
		_soft = target
		_cur = target
		_vel = Vector3.ZERO
	else:
		_soft += (target - _soft) * (1.0 - exp(-dt / SOFT))
		var zt_time := ZOOM_OUT_TIME if _soft.z < _cur.z else ZOOM_IN_TIME
		var sx := _damp(_cur.x, _soft.x, _vel.x, PAN_X_TIME, dt)
		var sy := _damp(_cur.y, _soft.y, _vel.y, PAN_Y_TIME, dt)
		var sz := _damp(_cur.z, _soft.z, _vel.z, zt_time, dt)
		_cur = Vector3(sx.x, sy.x, sz.x)
		_vel = Vector3(sx.y, sy.y, sz.y)
	zoom = clampf(exp(_cur.z), zmin, MAX_ZOOM)
	size = Vector2(GW, GH) / zoom
	var pos := box.position + Vector2(clampf(_cur.x, 0.0, 1.0), clampf(_cur.y, 0.0, 1.0)) * (box.size - size).max(Vector2.ZERO)
	view = Rect2(pos, size)
	return _kicked(view)


## jump straight to the right view next update (a new match, a scene change)
func snap() -> void:
	_started = false


## where a view centred on c sits in the room the edge leaves (0 = against the near edge, 1 = against the far one)
static func _share(c: float, edge: float, length: float, span: float, keep: float) -> float:
	var room := length - span
	if room < 0.5:
		return keep   # the view fills the edge: any share gives the same view
	return clampf((c - span * 0.5 - edge) / room, 0.0, 1.0)


## a critically damped spring step toward target (Game Programming Gems 4, 1.10): returns (new value, new velocity)
static func _damp(cur: float, target: float, vel: float, time: float, dt: float) -> Vector2:
	var w := 2.0 / maxf(time, 0.0001)
	var x := w * dt
	var e := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var change := cur - target
	var tmp := (vel + w * change) * dt
	return Vector2(target + (change + tmp) * e, (vel - w * tmp) * e)
