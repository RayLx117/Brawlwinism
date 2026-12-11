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
