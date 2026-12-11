extends RefCounted
## The sword (weapons/sword/): its moves, and the whole thing stays deterministic (save / restore / checksum).

const Sim = preload("res://core/sim.gd")
const In = preload("res://netcode/input.gd")
const Drive = preload("res://tests/drive.gd")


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
	# the two swings: Draw Cut > Sting, a true combo (never out of hitstun between), half the weapon's damage and a bit
	var s0 := _setup(140.0)
	var b0: Dictionary = s0.fighters[1]
	var moves0 := []
	var free_between := [false]
	var hits := [0]
	_play(s0, 80, { 0: In.ATTACK, 22: In.ATTACK }, 0, 0, func(ss, i):
		_moves(moves0).call(ss, i)
		for e in ss.events:
			if e.type == "hit":
				hits[0] += 1
		if hits[0] == 1 and ss.fighters[1].st != "hitstun":
			free_between[0] = true)
	t.check(moves0 == ["sword_draw", "sword_sting"], "Attack, Attack: Draw Cut > Sting (%s)" % ", ".join(moves0))
	t.check(hits[0] == 2 and not free_between[0], "...both land, a true combo")
	t.check(absf(b0.damage - 8.5) < 0.01, "...for 4 + 4.5 at a base-10 sword (%.1f)" % b0.damage)

	# a third plain Attack never chains: it waits out the Sting and the string's reuse, so it can't loop as a true combo
	s0 = _setup(140.0)
	moves0 = []
	var freed := [false]
	var nh := [0]
	_play(s0, 120, { 0: In.ATTACK, 22: In.ATTACK, 46: In.ATTACK }, 0, 0, func(ss, i):
		_moves(moves0).call(ss, i)
		for e in ss.events:
			if e.type == "hit":
				nh[0] += 1
		if nh[0] == 2 and ss.fighters[1].st != "hitstun":
			freed[0] = true)
	t.check(moves0 == ["sword_draw", "sword_sting", "sword_draw"], "Attack x3: Draw Cut, Sting, Draw Cut again (%s)" % ", ".join(moves0))
	t.check(freed[0], "...and they're free before the third swing (no loop)")

	# Draw Cut > Sting > side: the Lunge Thrust ends it, a kill blow
	s0 = _setup(140.0)
	b0 = s0.fighters[1]
	moves0 = []
	var rag := [false]
	_play(s0, 80, { 0: In.ATTACK, 22: In.ATTACK, 44: In.ATTACK | In.RIGHT }, 0, 0, func(ss, i):
		_moves(moves0).call(ss, i)
		rag[0] = rag[0] or ss.fighters[1].st == "ragdoll")
	t.check(moves0 == ["sword_draw", "sword_sting", "sword_lunge"], "Attack, Attack, side: > Lunge Thrust (%s)" % ", ".join(moves0))
	t.check(rag[0], "...a kill blow")
	t.check(absf(b0.damage - 15.5) < 0.01, "...for 4 + 4.5 + 7 (%.1f)" % b0.damage)

	# Rising Moon pops them straight up, and a jump cancels it once it's hit
	s0 = _setup(120.0)
	b0 = s0.fighters[1]
	moves0 = []
	var top := [INF]
	var y0: float = b0.y
	_play(s0, 60, { 0: In.ATTACK | In.UP }, 0, 0, func(ss, i):
		_moves(moves0).call(ss, i)
		top[0] = minf(top[0], ss.fighters[1].y))
	t.check(moves0 == ["sword_rising"], "up + Attack: Rising Moon (%s)" % ", ".join(moves0))
	t.check(y0 - top[0] > 100.0, "...launches them up (%.0f px)" % (y0 - top[0]))

	# rollback: the same inputs from a saved state give the same game, sword moves and all
	var s := _setup(90.0)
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
