extends RefCounted
## The sword (weapons/sword/): the string (rising slash > overhead) connects and kills, the dash stab and its cooldown, the
## sword spin knocks away whoever's behind you, the plunge stab impales, sticks in the floor and kicks them off, and the whole
## thing stays deterministic (save / restore / checksum).

const Sim = preload("res://core/sim.gd")
const In = preload("res://netcode/input.gd")
const Drive = preload("res://tests/drive.gd")
const Plunge = preload("res://weapons/sword/plunge.gd")


func _setup(gap: float, bot_y := 0.0) -> Dictionary:
	var s := Sim.create()
	for i in 30:   # settle on the floor
		Sim.step(s, [In.empty(), In.empty()])
	var a: Dictionary = s.fighters[0]
	var b: Dictionary = s.fighters[1]
	a.wpn = "sword"
	a.x = 300.0
	a.facing = 1
	b.x = 300.0 + gap
	b.facing = -1
	if bot_y != 0.0:
		a.y = b.y + bot_y
		a.ground = false
	return s


func _play(s: Dictionary, frames: int, presses: Dictionary, hold := 0, from := 0, watch := Callable()) -> void:
	for i in frames:
		var p: int = presses.get(i, 0)
		var h: int = p | (hold if i >= from else 0)
		Sim.step(s, [In.make(h, p), In.empty()])
		if watch.is_valid():
			watch.call(s, i)


func _moves(list: Array) -> Callable:
	return func(ss, _i):
		var a: Dictionary = ss.fighters[0]
		if a.st == "attack" and (list.is_empty() or list[-1] != a.move):
			list.append(a.move)


func run(t) -> void:
	# the string: rising slash pops them straight up (a fixed height), the overhead catches them coming down and kills
	var s := _setup(85.0)
	var b: Dictionary = s.fighters[1]
	var moves := []
	var top := [INF]
	var y0: float = b.y
	var killed := [false]
	_play(s, 90, { 0: In.ATTACK, 16: In.ATTACK }, 0, 0, func(ss, i):
		_moves(moves).call(ss, i)
		if ss.fighters[1].st == "ragdoll":
			killed[0] = true
		else:
			top[0] = minf(top[0], ss.fighters[1].y))
	t.check(moves == ["sword_rise", "sword_over"], "rising slash > overhead comes out (%s)" % ", ".join(moves))
	t.check(y0 - top[0] > 120.0 and y0 - top[0] < 240.0, "...the rising slash pops them up about 178 px (%.0f)" % (y0 - top[0]))
	t.check(killed[0], "...and the overhead lands as a kill blow (%s)" % b.st)
	t.check(absf(b.damage - 15.0) < 0.01, "...for half then all of the weapon's damage (%.1f)" % b.damage)

	# the dash stab out of a ground dash: a semi-kill, then a cooldown before the next one
	s = _setup(260.0)
	b = s.fighters[1]
	moves = []
	_play(s, 30, { 0: In.SHIFT | In.RIGHT, 3: In.ATTACK }, In.RIGHT, 0, _moves(moves))
	t.check(moves == ["sword_dash"], "a dash then attack is the dash stab (%s)" % ", ".join(moves))
	t.check(b.st == "ragdoll", "...a kill blow (%s)" % b.st)
	t.check(absf(b.damage - 5.0) < 0.01, "...for half the weapon's damage (%.1f)" % b.damage)

	# the sword spin hits behind you too and knocks them straight away
	s = _setup(-40.0, -10.0)
	b = s.fighters[1]
	var a: Dictionary = s.fighters[0]
	a.vy = -300.0
	b.y = a.y
	b.ground = false
	moves = []
	var hit_vx := [0.0]
	_play(s, 24, { 0: In.ATTACK }, 0, 0, func(ss, i):
		_moves(moves).call(ss, i)
		if ss.fighters[1].st == "hitstun" and hit_vx[0] == 0.0:
			hit_vx[0] = ss.fighters[1].vx)
	t.check(moves == ["sword_nair"], "neutral air is the sword spin (%s)" % ", ".join(moves))
	t.check(b.st == "hitstun", "...it hits someone behind you (%s)" % b.st)
	t.check(hit_vx[0] < -150.0, "...and knocks them away from you, back the way they were (vx %.0f)" % hit_vx[0])

	# the plunge stab: impaled, carried down, stuck in the floor, kicked off it
	s = _setup(10.0, -260.0)
	a = s.fighters[0]
	b = s.fighters[1]
	var seen := {}
	_play(s, 140, { 0: In.ATTACK | In.DOWN }, In.ATTACK | In.DOWN, 0, func(ss, i):
		var aa: Dictionary = ss.fighters[0]
		var bb: Dictionary = ss.fighters[1]
		if aa.st == "attack" and not seen.has("move"):
			seen.move = aa.move
		if bb.st == "pinned" and not seen.has("pinned"):
			seen.pinned = i
		if aa.st == "stuck" and not seen.has("stuck"):
			seen.stuck = i
			seen.stuck_on = aa.stuck_on
		if bb.st == "ragdoll" and not seen.has("kicked"):
			seen.kicked = i
		if aa.st == "free" and seen.has("stuck") and not seen.has("free"):
			seen.free = i)
	t.check(seen.get("move", "") == "sword_dair", "down air is the plunge stab (%s)" % seen.get("move", "-"))
	t.check(seen.has("pinned"), "...it impales the one under you")
	t.check(seen.has("stuck") and seen.get("stuck_on", false), "...and sticks in the floor with them on it")
	t.check(seen.has("kicked") and seen.kicked - seen.stuck >= Plunge.PULL.kick - 2, "...they're kicked off it at the pull-out (frame %s)" % str(seen.get("kicked", "-")))
	t.check(seen.has("free") and seen.free - seen.stuck >= Plunge.STUCK - 1, "...after the whole 1.5 s pull-out (%s frames)" % str(seen.get("free", 0) - seen.get("stuck", 0)))
	t.check(a.pin == -1 and b.pin_by == -1, "...and nobody's left pinned")

	# a plunge into an empty floor still sticks, the full pull-out
	s = _setup(400.0, -200.0)
	a = s.fighters[0]
	seen = {}
	_play(s, 120, { 0: In.ATTACK | In.DOWN }, In.ATTACK | In.DOWN, 0, func(ss, i):
		if ss.fighters[0].st == "stuck" and not seen.has("stuck"):
			seen.stuck = i)
	t.check(seen.has("stuck"), "a plunge into the bare floor sticks too")

	# rollback: the same inputs from a saved state give the same game, sword moves and all
	s = _setup(90.0)
	s.fighters[1].wpn = "sword"
	var ma := Drive.mash(300, 11)
	var mb := Drive.mash(300, 23)
	Drive.run(s, ma, mb, 0, 120)
	var saved := Sim.save(s)
	Drive.run(s, ma, mb, 120)
	var c1 := Sim.checksum(s)
	Sim.restore(s, saved)
	Drive.run(s, ma, mb, 120)
	t.check(Sim.checksum(s) == c1, "sword fights replay exactly from a saved state")
