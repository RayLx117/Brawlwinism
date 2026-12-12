extends RefCounted
## No Scope (cards/no_scope_shot.gd): X does nothing extra without a ragdolled target; with one, the rifle comes out (instead of
## an attack), tracks them and shoots them through the ragdoll for 20% and a fresh launch; then the 10 s cooldown (or none with
## the practice switch); a hit cancels it; and it replays the same after a restore.

const Sim = preload("res://core/sim.gd")
const In = preload("res://netcode/input.gd")
const Ragdoll = preload("res://animations/ragdoll.gd")
const Shot = preload("res://cards/no_scope_shot.gd")
const Combat = preload("res://hitboxes/combat.gd")


func _setup(gap := 300.0) -> Dictionary:
	var s := Sim.create()
	for i in 30:
		Sim.step(s, [In.empty(), In.empty()])
	var a: Dictionary = s.fighters[0]
	var b: Dictionary = s.fighters[1]
	a.cards = ["noScope"]
	a.x = 300.0
	a.facing = 1
	b.x = 300.0 + gap
	Sim.step(s, [In.empty(), In.empty()])
	return s


func _launch(s: Dictionary) -> void:
	var b: Dictionary = s.fighters[1]
	b.damage = 60.0
	Ragdoll.start(s, b, 120.0, -700.0, 3.0, 3.0, false)
	Sim.step(s, [In.empty(), In.empty()])


const X := In.ATTACK | In.SNIPE   # the X key / button


func _press_x(s: Dictionary) -> void:
	Sim.step(s, [In.make(X, X), In.empty()])


func _steps(s: Dictionary, n: int) -> Array:
	var ev := []
	for i in n:
		Sim.step(s, [In.empty(), In.empty()])
		ev.append_array(s.events)
	return ev


func run(t) -> void:
	var s := _setup()
	var a: Dictionary = s.fighters[0]
	var b: Dictionary = s.fighters[1]
	_press_x(s)
	t.check(a.st == "attack", "no ragdolled target: X just attacks")

	s = _setup()
	a = s.fighters[0]
	b = s.fighters[1]
	_launch(s)
	t.check(Shot.ready(a) and not Shot.target(s, a).is_empty(), "a ragdolled enemy: the card is ready and they're marked")
	_press_x(s)
	t.check(a.st == "snipe" and a.move == "", "X whips out the rifle instead of attacking")
	t.check(Shot.cd_left(a, "noScope") == Shot.CD, "...and the 10 s cooldown starts")
	var d0: float = b.damage
	var ev := _steps(s, Shot.ANIM + 2)
	var shot := ev.filter(func(e): return e.type == "snipe")
	t.check(shot.size() == 1 and shot[0].hit, "the shot goes off after %d frames and hits them" % Shot.ANIM)
	t.near(b.damage - d0, Shot.DMG, 0.001, "...for 20%")
	t.check(b.st == "ragdoll" and b.vx > 100.0, "...launched again, away from the shooter (vx %.0f)" % b.vx)
	_steps(s, Shot.HOLD)
	t.check(a.st == "free" and (a.snipe as Dictionary).is_empty(), "the rifle goes away after the shot")
	_launch(s)
	_press_x(s)
	t.check(a.st != "snipe", "on cooldown: no second shot")
	a.no_card_cd = true
	_steps(s, 1)
	_launch(s)
	_press_x(s)
	t.check(a.st == "snipe", "with No card cooldowns: ready again at once")

	# a hit knocks you out of it
	var c := Sim.save(s)
	var o: Dictionary = s.fighters[1]
	o.st = "free"
	o.x = a.x + 60.0
	o.facing = -1
	Sim.step(s, [In.empty(), In.empty()])
	o.move = "cross"
	o.wpn = "sword"
	a.mhit = []
	o.mhit = []
	Combat.land(s, o, a, (a.R.centre as Vector2), "cross")
	_steps(s, 1)
	t.check(a.st != "snipe" and (a.snipe as Dictionary).is_empty(), "getting hit cancels the shot")

	# deterministic
	Sim.restore(s, c)
	_steps(s, 30)
	var h1 := Sim.checksum(s)
	Sim.restore(s, c)
	_steps(s, 30)
	t.check(Sim.checksum(s) == h1, "the shot replays the same after a restore")

	# free to move while aiming: walking on the ground, jumping, and the 360 (a double jump before the shot hits harder)
	s = _setup()
	a = s.fighters[0]
	b = s.fighters[1]
	_launch(s)
	_press_x(s)
	var x0: float = a.x
	for i in 10:
		Sim.step(s, [In.make(In.LEFT, 0), In.empty()])
	t.check(a.st == "snipe" and a.x < x0 - 20.0 and a.facing == 1, "aiming: walks (backwards, still facing them) (moved %.0f px)" % (a.x - x0))
	Sim.step(s, [In.make(In.JUMP, In.JUMP), In.empty()])
	_steps(s, 5)
	t.check(a.st == "snipe" and not a.ground, "aiming: jumps, the rifle still up")
	Sim.step(s, [In.make(In.JUMP, In.JUMP), In.empty()])
	t.check(a.st == "snipe" and a.flip > 0 and a.snipe.trick, "aiming: the double jump somersaults with the rifle up (the 360)")
	var vx_before: float = b.vx
	d0 = b.damage
	var dmg_in: float = b.damage
	ev = []
	for i in 60:
		Sim.step(s, [In.empty(), In.empty()])
		ev.append_array(s.events)
		if a.snipe.get("fired", false):
			break
	shot = ev.filter(func(e): return e.type == "snipe")
	t.check(shot.size() == 1 and shot[0].hit and shot[0].trick, "the 360 shot goes off once the barrel has come round, and hits")
	t.check(absf(wrapf(a.rot, -PI, PI)) < 0.2, "...fired with the body upright (rot %.2f)" % a.rot)
	t.near(b.damage - d0, Shot.DMG * Shot.TRICK_DMG, 0.001, "...for %.0f%%" % (Shot.DMG * Shot.TRICK_DMG))
	# the shot leaves the muzzle along the barrel
	var B: Dictionary = a.R_prev.duplicate()   # (the shot came from last frame's rig, its arms as drawn)
	preload("res://characters/rig.gd").fit_arms(B)
	var fr := Shot.rifle_frame(B, a)
	var muz: Vector2 = fr.h + ((fr.u as Vector2) * Shot.STOCK - (fr.p as Vector2) * Shot.BORE) * Shot.SCALE
	var line_u := Vector2(shot[0].x1 - shot[0].x0, shot[0].y1 - shot[0].y0).normalized()
	var off := Vector2(shot[0].x0, shot[0].y0).distance_to(muz)
	t.check(off < 1.0 and line_u.dot(fr.u) > 0.9999, "the shot's line (the hitbox) runs from the back of the stock straight down the drawn barrel (%.2f px off)" % off)
	t.check(Vector2(shot[0].ex, shot[0].ey) != Vector2(shot[0].hx, shot[0].hy), "...and comes out of their back (the exit splat)")

	# the 360 launches 25% harder than the same shot without it
	var launch := []
	for trick in [false, true]:
		s = _setup()
		a = s.fighters[0]
		b = s.fighters[1]
		_launch(s)
		_press_x(s)
		a.snipe.trick = trick
		_steps(s, Shot.ANIM + 1)
		launch.append(Vector2(b.vx, b.vy))
	t.check(launch[1].x > launch[0].x * 1.1, "the 360 flings them harder (vx %.0f vs %.0f)" % [launch[1].x, launch[0].x])

	# the 360 only early: a double jump past TRICK_BY doesn't come out (it would still be turning at the shot)
	s = _setup()
	a = s.fighters[0]
	_launch(s)
	_press_x(s)
	Sim.step(s, [In.make(In.JUMP, In.JUMP), In.empty()])
	while a.snipe.t <= Shot.TRICK_BY:
		_steps(s, 1)
	var j0: int = a.jumps
	Sim.step(s, [In.make(In.JUMP, In.JUMP), In.empty()])
	t.check(a.jumps == j0 and a.flip == 0 and not a.snipe.trick, "no double jump late in the shot (frame %d > %d)" % [a.snipe.t, Shot.TRICK_BY])
