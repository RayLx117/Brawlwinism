extends RefCounted
## The slide (core/tuning.gd "slide"): a real speed boost out of a run that rolls into the sprint, a slide jump and a slide off
## a ledge that keep its speed, no chaining slides, and the dash-slide (an air dash diagonally down into the floor).

const Sim = preload("res://core/sim.gd")
const T = preload("res://core/tuning.gd")
const In = preload("res://netcode/input.gd")


func run(t) -> void:
	# out of a run, holding the way: a burst, about 240 px, then straight into the sprint boost
	var s := _running(180.0, In.RIGHT)
	var f: Dictionary = s.fighters[0]
	_step(s, In.RIGHT | In.DOWN, In.DOWN)
	var x0: float = f.x
	var top := 0.0
	var n := 0
	while f.st == "slide" and n < 60:
		top = maxf(top, absf(f.vx))
		_step(s, In.RIGHT | In.DOWN if n < 3 else In.RIGHT, 0)
		n += 1
	t.check(top >= T.SLIDE_SPEED - 40.0, "the slide bursts out well over the run (%.0f px/s)" % top)
	t.check(f.x - x0 > 215.0 and f.x - x0 < 275.0, "...covers about 240 px (%.0f)" % (f.x - x0))
	t.check(f.boost_t > 0 and is_equal_approx(f.vx, T.SPRINT_BOOST_SPEED), "...and rolls straight into the sprint boost (%.0f px/s)" % f.vx)
	# letting go: up out of it and skidding to a stop
	s = _running(180.0, In.RIGHT)
	f = s.fighters[0]
	_step(s, In.RIGHT | In.DOWN, In.DOWN)
	for i in 40:
		if f.st != "slide":
			break
		_step(s, 0, 0)
	var stop := 0
	while absf(f.vx) > 0.0 and stop < 40:
		_step(s, 0, 0)
		stop += 1
	t.check(f.boost_t == 0 and stop <= 10, "let go and it ends in a short skid (%d frames)" % stop)
	# no chaining: the next slide waits out the cooldown
	s = _running(180.0, In.RIGHT)
	f = s.fighters[0]
	_step(s, In.RIGHT | In.DOWN, In.DOWN)
	while f.st == "slide":
		_step(s, In.RIGHT, 0)
	_step(s, In.RIGHT | In.DOWN, In.DOWN)
	t.check(f.st != "slide", "no slide again straight out of one")
	for i in T.F(T.SLIDE_COOLDOWN):
		_step(s, In.RIGHT, 0)
	_step(s, In.RIGHT | In.DOWN, In.DOWN)
	t.check(f.st == "slide", "...until the cooldown is over")
	# the slide jump keeps the slide's speed
	s = _running(560.0, In.RIGHT)
	f = s.fighters[0]
	_step(s, In.RIGHT | In.DOWN, In.DOWN)
	for i in 5:
		_step(s, In.RIGHT, 0)
	_step(s, In.RIGHT | In.JUMP, In.JUMP)
	for i in 12:
		_step(s, In.RIGHT | In.JUMP, 0)
	t.check(not f.ground and absf(f.vx) >= 500.0, "a slide jump keeps the slide's speed in the air (%.0f px/s)" % f.vx)
	# sliding off the open edge carries on through the air
	s = _running(330.0, In.LEFT)
	f = s.fighters[0]
	_step(s, In.LEFT | In.DOWN, In.DOWN)
	var air := 0
	for i in 60:
		_step(s, In.LEFT, 0)
		if not f.ground:
			air += 1
			if air == 8:
				break
	t.check(air == 8 and absf(f.vx) >= 500.0, "sliding off a ledge keeps the slide's speed (%.0f px/s)" % f.vx)
	# the dash-slide: an air dash diagonally down into the floor becomes an even faster slide
	s = _fresh(560.0)
	f = s.fighters[0]
	f.y = 480.0
	f.ground = false
	_step(s, In.RIGHT | In.DOWN | In.SHIFT, In.SHIFT)
	var slid := false
	var top2 := 0.0
	var sx := 0.0
	for i in 40:
		_step(s, In.RIGHT | In.DOWN, 0)
		if f.st == "slide" and not slid:
			slid = true
			sx = f.x
		if f.st == "slide":
			top2 = maxf(top2, absf(f.vx))
		elif slid:
			break
	t.check(slid and top2 >= T.DASH_SLIDE_SPEED - 40.0, "an air dash down-forward into the floor: a faster slide (%.0f px/s)" % top2)
	t.check(f.x - sx > 260.0 and f.x - sx < 340.0, "...covering about 300 px (%.0f)" % (f.x - sx))
	s = _fresh(560.0)
	f = s.fighters[0]
	f.y = 480.0
	f.ground = false
	_step(s, In.DOWN | In.SHIFT, In.SHIFT)
	var any_slide := false
	for i in 20:
		_step(s, In.DOWN, 0)
		any_slide = any_slide or f.st == "slide"
	t.check(not any_slide and f.st == "free" and absf(f.vx) < 1.0, "an air dash straight down into the floor: a hard landing, no slide")


## fighter 0 running at full speed the way `held` points, from x
func _running(x: float, held: int) -> Dictionary:
	var s := _fresh(x)
	_step(s, held, held)
	for i in 18:
		_step(s, held, 0)
	return s


func _fresh(x: float) -> Dictionary:
	var s := Sim.create()
	s.fighters[1].x = 1150.0
	s.fighters[0].x = x
	return s


func _step(s: Dictionary, held: int, pressed: int) -> void:
	Sim.step(s, [In.make(held, pressed), In.empty()])
