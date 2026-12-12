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


## a combo route, played in the real sim: the opener's presses (frame: buttons, held toward them until `held`), then each
## follow-up [buttons, the move it must start, (jump this many frames before it)], each pressed at the first delay (with or
## without drifting toward them) that lands it while they're still in stun. Returns the moves that landed, or "" on a break.
var _drift := 0


func _step_hits(s: Dictionary, p: int, hold: int, bot := 0) -> bool:
	Sim.step(s, [In.make(p | hold, p), In.make(bot, bot)])
	for e in s.events:
		if e.type in ["hit", "impale"] and e.by == 0:
			return true
	return false


func _stunned(b: Dictionary) -> bool:
	return b.st in ["hitstun", "parried", "ragdoll"] or b.stun > 0


func _follow(s: Dictionary, btn: int, want: String, d: int, jump: int) -> bool:
	var hold := (btn & (In.RIGHT | In.LEFT)) | _drift
	for i in d:
		_step_hits(s, In.JUMP if jump >= 0 and i == d - jump else 0, hold)
		if not _stunned(s.fighters[1]):
			return false
	_step_hits(s, btn, hold)
	for i in 45:
		if _step_hits(s, 0, hold) and s.fighters[0].move == want:
			return true
		if not _stunned(s.fighters[1]):
			return false
	return false


func _route(gap: float, opener: Dictionary, held: int, steps: Array, air := false, riposte := false) -> Array:
	var s := _setup(gap)
	if air:
		s.fighters[1].y -= 450.0
		s.fighters[1].ground = false
		s.fighters[0].y = s.fighters[1].y
		s.fighters[0].ground = false
	var landed := false
	for i in 60:
		var p: int = opener.get(i, 0)
		if _step_hits(s, p, In.RIGHT if i < held else 0, In.ATTACK if riposte and i == 1 else 0) \
				and s.fighters[0].move != "sword_riposte":
			landed = true
			break
	if not landed:
		return []
	var out := [s.fighters[0].move]
	for st in steps:
		var ok := false
		for dd in 60:
			_drift = In.RIGHT if dd >= 30 else 0
			var saved := Sim.save(s)
			if _follow(s, st[0], st[1], dd % 30, st[2] if st.size() > 2 else -1):
				ok = true
				break
			Sim.restore(s, saved)
		if not ok:
			return out
		out.append(s.fighters[0].move)
	out.append(s.fighters[1].damage)
	return out


func run(t) -> void:
	# the two swings: Draw Cut > Sweeping Cut, a true combo (never out of hitstun between), half the weapon's damage and a bit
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
	t.check(moves0 == ["sword_draw", "sword_sting"], "Attack, Attack: Draw Cut > Sweeping Cut (%s)" % ", ".join(moves0))
	t.check(hits[0] == 2 and not free_between[0], "...both land, a true combo")
	t.check(absf(b0.damage - 8.5) < 0.01, "...for 4 + 4.5 at a base-10 sword (%.1f)" % b0.damage)

	# a third plain Attack never chains: it waits out the Sweeping Cut and the string's reuse, so it can't loop as a true combo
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
	t.check(moves0 == ["sword_draw", "sword_sting", "sword_draw"], "Attack x3: Draw Cut, Sweeping Cut, Draw Cut again (%s)" % ", ".join(moves0))
	t.check(freed[0], "...and they're free before the third swing (no loop)")

	# Draw Cut > Sweeping Cut > side: the Flash Cut ends it, knocking them back along the floor (no kill)
	s0 = _setup(140.0)
	b0 = s0.fighters[1]
	moves0 = []
	var rag := [false]
	var sl_hit := [0.0]
	var bx := [0.0, 0.0]
	var air := [false]
	_play(s0, 110, { 0: In.ATTACK, 22: In.ATTACK, 44: In.ATTACK | In.RIGHT }, 0, 0, func(ss, i):
		_moves(moves0).call(ss, i)
		for e in ss.events:
			if e.type == "hit" and ss.fighters[0].move == "sword_flash":
				sl_hit[0] = ss.fighters[0].sl
				bx[0] = ss.fighters[1].x
		if bx[0] != 0.0:
			air[0] = air[0] or not ss.fighters[1].ground
		bx[1] = ss.fighters[1].x
		rag[0] = rag[0] or ss.fighters[1].st == "ragdoll")
	t.check(moves0 == ["sword_draw", "sword_sting", "sword_flash"], "Attack, Attack, side: > Flash Cut (%s)" % ", ".join(moves0))
	t.check(not rag[0] and not air[0], "...not a kill: they stay on the floor")
	t.check(bx[1] - bx[0] > 60.0, "...slid back along it (%.0f px)" % (bx[1] - bx[0]))
	t.check(absf(b0.damage - 13.5) < 0.01, "...for 4 + 4.5 + 5 (%.1f)" % b0.damage)
	t.check(absf(sl_hit[0] - 1.0) < 0.001, "...the blade is full length (side-on) at the Flash Cut's contact (%.2f)" % sl_hit[0])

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

	# Riposte: a jab into the stance is caught (no damage), the jabber held, and the Riposte Cut lands; the Sweeping Cut chains off it
	s0 = _setup(100.0)
	var a0: Dictionary = s0.fighters[0]
	b0 = s0.fighters[1]
	moves0 = []
	var held := [false]
	for i in 70:
		var p0: int = { 0: In.ATTACK | In.DOWN, 24: In.ATTACK }.get(i, 0)
		var p1: int = In.ATTACK if i == 1 else 0
		Sim.step(s0, [In.make(p0, p0), In.make(p1, p1)])
		_moves(moves0).call(s0, i)
		held[0] = held[0] or s0.fighters[1].st == "parried"
	t.check(moves0.slice(0, 3) == ["sword_riposte", "sword_riposte_cut", "sword_sting"], "down + Attack, caught: Riposte > Riposte Cut > Sweeping Cut (%s)" % ", ".join(moves0))
	t.check(held[0] and a0.damage == 0.0, "...the jab is stopped dead (no damage) and they're held")
	t.check(absf(b0.damage - 8.5) < 0.01, "...then cut and stung for 4 + 4.5 (%.1f)" % b0.damage)

	# out of a dash: the Passing Slash; out of a slide: the Quickdraw, knocking them up
	s0 = _setup(260.0)
	moves0 = []
	_play(s0, 30, { 0: In.SHIFT | In.RIGHT, 3: In.ATTACK }, In.RIGHT, 0, _moves(moves0))
	t.check(moves0 == ["sword_passing"] and s0.fighters[1].st == "hitstun", "dash, Attack: the Passing Slash lands (%s)" % ", ".join(moves0))
	s0 = _setup(420.0)
	b0 = s0.fighters[1]
	moves0 = []
	top = [INF]
	y0 = b0.y
	var slid := [false]
	for i in 70:
		var h0 := In.RIGHT | (In.DOWN if i >= 22 and i < 30 else 0)
		var p0: int = { 0: In.RIGHT, 22: In.DOWN, 30: In.ATTACK }.get(i, 0)
		Sim.step(s0, [In.make(h0 | p0, p0), In.empty()])
		slid[0] = slid[0] or s0.fighters[0].st == "slide"
		_moves(moves0).call(s0, i)
		top[0] = minf(top[0], s0.fighters[1].y)
	t.check(slid[0] and moves0 == ["sword_quickdraw"], "slide, Attack: the Quickdraw (%s)" % ", ".join(moves0))
	t.check(y0 - top[0] > 100.0, "...knocks them up (%.0f px)" % (y0 - top[0]))

	# the aerials, both of them in the air: Crosscut lands twice (2 + 3), Sky Draw once (5), Falling Cleave drives them down
	for c in [["Crosscut", In.ATTACK, 60.0, 0.0, "sword_nair", 2, 5.0], ["Sky Draw", In.ATTACK | In.RIGHT, 80.0, 0.0, "sword_sair", 1, 5.0],
			["Falling Cleave", In.ATTACK | In.DOWN, 30.0, -90.0, "sword_dair", 1, 6.0]]:
		s0 = _setup(c[2])
		a0 = s0.fighters[0]
		b0 = s0.fighters[1]
		b0.y -= 260.0
		b0.ground = false
		a0.y = b0.y + c[3]
		a0.ground = false
		moves0 = []
		nh = [0]
		var dy := [0.0]
		var y_hit := [INF]
		_play(s0, 60, { 0: c[1] }, 0, 0, func(ss, i):
			_moves(moves0).call(ss, i)
			for e in ss.events:
				if e.type == "hit":
					nh[0] += 1
					y_hit[0] = ss.fighters[1].y
			if nh[0] > 0 and i < 40:
				dy[0] = ss.fighters[1].y - y_hit[0])
		t.check(moves0 == [c[4]] and nh[0] == c[5], "%s: lands %d time(s) (%s, %d)" % [c[0], c[5], ", ".join(moves0), nh[0]])
		t.check(absf(b0.damage - c[6]) < 0.01, "...for %.0f (%.1f)" % [c[6], b0.damage])
		if c[0] == "Falling Cleave":
			t.check(dy[0] > 20.0, "...a spike: they're driven down (%.0f px)" % dy[0])

	# Rising Moon > short hop > up + Attack: Zenith runs them through, carries them up, then flings them off (a kill)
	s0 = _setup(120.0)
	b0 = s0.fighters[1]
	var seen := []
	var limp := [false]
	for i in 70:
		var p0: int = { 0: In.ATTACK | In.UP, 24: In.JUMP, 26: In.ATTACK | In.UP }.get(i, 0)
		var h0: int = p0 | (In.RIGHT if i >= 24 else 0)
		Sim.step(s0, [In.make(h0, p0), In.empty()])
		for e in s0.events:
			if e.type in ["impale", "fling"]:
				seen.append(e.type)
		limp[0] = limp[0] or s0.fighters[1].st == "ragdoll"
	t.check(seen == ["impale", "fling"] and limp[0], "Rising Moon > short hop > Zenith: impaled, then flung limp (%s)" % ", ".join(seen))
	t.check(absf(b0.damage - 11.5) < 0.01, "...for 5 + 6.5 (%.1f)" % b0.damage)

	# the combo routes from docs/sword-moveset.md, each a true combo at 0% in the real sim
	var A := In.ATTACK
	var slide := { 0: In.RIGHT, 22: In.DOWN, 30: A }
	for r in [
			["Draw > Sweeping Cut > Rising Moon > (hop) Zenith", _route(140.0, { 0: A }, 0, [[A, "sword_sting"], [A | In.UP, "sword_rising"],
				[A | In.UP, "sword_uair", 2]]), 4],
			["Riposte > Sweeping Cut > Flash Cut", _route(100.0, { 0: A | In.DOWN }, 0, [[A, "sword_sting"], [A | In.RIGHT, "sword_flash"]],
				false, true), 3],
			["Riposte > Rising Moon > Zenith", _route(100.0, { 0: A | In.DOWN }, 0, [[A | In.UP, "sword_rising"],
				[A | In.UP, "sword_uair", 2]], false, true), 3],
			["Passing Slash > Sweeping Cut > Flash Cut", _route(260.0, { 0: In.SHIFT | In.RIGHT, 3: A }, 20, [[A, "sword_sting"],
				[A | In.RIGHT, "sword_flash"]]), 3],
			["Quickdraw > (hop) Crosscut > Zenith", _route(300.0, slide, 30, [[A, "sword_nair", 2], [0, "sword_nair"],
				[A | In.UP, "sword_uair"]]), 4],
			["Crosscut > Sky Draw", _route(60.0, { 0: A }, 0, [[0, "sword_nair"], [A | In.RIGHT, "sword_sair"]], true), 3],
			["Crosscut > Zenith", _route(60.0, { 0: A }, 0, [[0, "sword_nair"], [A | In.UP, "sword_uair"]], true), 3]]:
		var got: Array = r[1]
		t.check(got.size() == r[2] + 1, "combo %s: true at 0%% (%s)" % [r[0], ", ".join(got.map(func(m): return str(m)))])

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
