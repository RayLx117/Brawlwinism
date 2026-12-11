extends Node2D
## Background weather (cosmetic, its own randomness; never touches the sim): the map's `weather`. Drawn over the backdrop and
## under the ground, fixed on the screen like the vignette (follow() covers whatever the camera shows), and kept faint so the
## fighters always read.
##   rain      = how much rain (0..1): thin ink streaks falling, slanted by the wind
##   wind      = the wind's base strength (0..1); gusts come and go on top of it, leaning the rain harder and blowing pale
##               spray streaks across
##   lightning = true: now and then a strike far off, one of the map's painted bolts (bolts, set by stage_view; never the
##               same one twice running) in the sky, and the sky flashing paper-white twice

const Ink = preload("res://art/ink.gd")

const GW := 1280.0
const GH := 720.0
const DROPS := 150          # rain streaks at rain 1
const RAIN_A := 0.13        # a streak's ink at its darkest
const FALL := 1100.0        # px/s
const GUST_EVERY := [4.0, 9.0]       # s between gusts
const STRIKE_EVERY := [7.0, 16.0]    # s between lightning strikes
const FLASH_A := 0.28       # the sky's flash at its brightest
const BOLT_T := 0.32        # s a bolt stays
const BOLT_H := [0.42, 0.62]         # a bolt's height, a share of the screen's (it hangs from the top, ending above the city)

var cfg := {}
var dark := false           # a night map: the rain and the bolt in light instead of ink
var rain_col := Ink.INK
var _r := RandomNumberGenerator.new()
var _drops := []            # [x, y, length, alpha, speed share]
var _spray := []            # [x, y, length, life, age]
var _t := 0.0
var _gust := 0.0            # the gust now (0..1), easing toward...
var _gust_to := 0.0
var _next_gust := 3.0
var _strike_t := 99.0       # s since the last strike
var _next_strike := 5.0
var bolts := []             # the painted bolts (Texture2D each)
var _bolt := -1             # the bolt striking now...
var _bolt_rect := Rect2()   # ...where (screen px; a negative width mirrors it)


func _ready() -> void:
	_r.seed = 1234
	if dark:
		rain_col = Color(0.78, 0.83, 0.92)
	for i in int(DROPS * float(cfg.get("rain", 0.0))):
		_drops.append([_r.randf() * (GW + 400.0) - 200.0, _r.randf() * GH, 16.0 + _r.randf() * 20.0, 0.35 + _r.randf() * 0.65, 0.75 + _r.randf() * 0.5])
	_next_strike = _r.randf_range(2.0, 6.0)


## cover this part of the world (the camera's view)
func follow(view: Rect2) -> void:
	position = view.position
	scale = view.size / Vector2(GW, GH)


## the wind now: how far the rain leans (px across per px down)
func lean() -> float:
	return 0.18 + 0.5 * float(cfg.get("wind", 0.0)) + 0.55 * _gust


func _process(delta: float) -> void:
	_t += delta
	# gusts: pick a strength now and then, ease toward it, and die back down
	_next_gust -= delta
	if _next_gust <= 0.0:
		_gust_to = _r.randf_range(0.4, 1.0) if _gust_to < 0.2 else 0.0
		_next_gust = _r.randf_range(GUST_EVERY[0], GUST_EVERY[1]) * (0.4 if _gust_to > 0.0 else 1.0)
	_gust = move_toward(_gust, _gust_to, delta * 0.6)
	var k := lean()
	for d in _drops:
		var v: float = FALL * d[4]
		d[1] += v * delta
		d[0] += v * k * delta
		if d[1] > GH + 40.0:
			d[1] -= GH + 80.0
			d[0] = _r.randf() * (GW + 400.0) - 200.0 - GH * k * 0.5
	# spray in the gusts: pale streaks blown across
	if _gust > 0.3 and _r.randf() < _gust * delta * 6.0:
		_spray.append([-80.0, _r.randf() * GH * 0.8, 60.0 + _r.randf() * 120.0, 0.9 + _r.randf() * 0.8, 0.0])
	for s in _spray:
		s[4] += delta
		s[0] += (700.0 + 500.0 * _gust) * delta
		s[1] += 60.0 * delta
	_spray = _spray.filter(func(s): return s[4] < s[3] and s[0] < GW + 200.0)
	# lightning
	if cfg.get("lightning", false):
		_strike_t += delta
		_next_strike -= delta
		if _next_strike <= 0.0:
			_strike()
			_next_strike = _r.randf_range(STRIKE_EVERY[0], STRIKE_EVERY[1])
	queue_redraw()


func _strike() -> void:
	_strike_t = 0.0
	if bolts.is_empty():
		return
	var n := _r.randi_range(0, bolts.size() - 1)
	if n == _bolt and bolts.size() > 1:   # never the same bolt twice running
		n = (n + 1 + _r.randi_range(0, bolts.size() - 2)) % bolts.size()
	_bolt = n
	var tex: Texture2D = bolts[n]
	var h := GH * _r.randf_range(BOLT_H[0], BOLT_H[1])
	var w := h * tex.get_width() / tex.get_height() * (-1.0 if _r.randf() < 0.5 else 1.0)
	var x := _r.randf_range(GW * 0.08, GW * 0.92)
	_bolt_rect = Rect2(x - w * 0.5, -6.0, w, h)


## the flash now (0..1): two quick pulses, the second weaker (light_view.gd lights the stage with it too)
func flash() -> float:
	var t := _strike_t
	return maxf(maxf(0.0, 1.0 - t / 0.09), 0.6 * maxf(0.0, 1.0 - absf(t - 0.2) / 0.07)) if t < 0.4 else 0.0


func _draw() -> void:
	var f := flash()
	if f > 0.0:
		draw_rect(Rect2(-40.0, -40.0, GW + 80.0, GH + 80.0), Color(Ink.PAPER, FLASH_A * f * (1.6 if dark else 1.0)))
	if _strike_t < BOLT_T and _bolt >= 0:
		var a := 1.0 - _strike_t / BOLT_T
		draw_texture_rect(bolts[_bolt], _bolt_rect, false, Color(1, 1, 1, a * a * (0.6 + 0.4 * f)))
	var k := lean()
	for d in _drops:
		var p := Vector2(d[0], d[1])
		var len: float = d[2] * (1.0 + 0.3 * _gust)
		var dir := Vector2(k, 1.0).normalized()
		draw_line(p, p - dir * len, Color(rain_col, RAIN_A * d[3] * float(cfg.get("rain", 0.0)) * (1.3 if dark else 1.0)), 1.0, true)
	for s in _spray:
		var u: float = s[4] / s[3]
		var a := sin(u * PI) * 0.35 * _gust
		var p := Vector2(s[0], s[1])
		draw_line(p, p - Vector2(s[2], s[2] * 0.08), Color(Ink.PAPER, a), 1.6, true)
