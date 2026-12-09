extends RefCounted
## The Divine General (companions/general/): drops in on his owner, fights the other fighter, takes hits his own way (60%,
## capped), regenerates, breaks after a run of parries, ascends, and the whole thing stays deterministic.

const Sim = preload("res://core/sim.gd")
const In = preload("res://netcode/input.gd")
const Drive = preload("res://tests/drive.gd")
const General = preload("res://companions/general/general.gd")
const A = preload("res://companions/general/attacks.gd")
const KO = preload("res://characters/fighter/ko.gd")


func _new() -> Dictionary:
	var s := Sim.create()
	s.fighters[0].cards = ["divineGeneral"]
	return s


func _steps(s: Dictionary, n: int, b := In.empty()) -> Array:
	var evs := []
	for i in n:
		Sim.step(s, [In.empty(), b])
		for e in s.events:
			evs.append(e)
	return evs


func _has(evs: Array, type: String) -> bool:
	for e in evs:
		if e.type == type:
			return true
	return false


func run(t) -> void:
	# ---- the entrance
	var s := _new()
	var evs := _steps(s, 1)
	t.check(General.alive(s), "the card brings him in on the first frame")
	evs.append_array(_steps(s, 200))
	t.check(_has(evs, "dg_entrance"), "he lands (entrance)")
	t.check(s.fighters[0].st == "dead" or s.fighters[0].st == "ragdoll", "his landing sends his owner off")
	evs = _steps(s, 400)
	t.check(s.fighters[0].st == "dead", "his owner sits out while he fights")
	t.check(_has(evs, "dg_attack"), "he attacks the other fighter")
	var g: Dictionary = s.dg

	# ---- being hit: 60%, capped at 20, no launch below 500
	var s2 := _new()
	_steps(s2, 260)
	var g2: Dictionary = s2.dg
	g2.st = "idle"
	g2.atk = {}
	var b: Dictionary = s2.fighters[1]
	b.move = "jab"
	b.mhit = []
	General.take_hit(s2, b, g2.B.centre, 10.0)
	t.near(g2.damage, 6.0, 0.01, "a 10 damage hit does 6 to him")
	General.take_hit(s2, b, g2.B.centre, 60.0)
	t.near(g2.damage, 6.0 + A.HIT_CAP, 0.01, "one hit is capped at %d" % A.HIT_CAP)
	t.check(g2.st != "rag", "no launch while he's under %d" % A.WEAK)
	g2.damage = 520.0
	b.move = "uppercut"
	General.take_hit(s2, b, g2.B.centre, 20.0)
	t.check(g2.st == "rag", "a kill move launches him once he's past %d" % A.WEAK)

	# ---- regen
	var s3 := _new()
	_steps(s3, 260)
	s3.dg.damage = 100.0
	s3.dg.regen_t = 0
	evs = _steps(s3, A.REGEN_EVERY + 1)
	t.check(_has(evs, "dg_regen") and s3.dg.damage <= 100.0 - A.REGEN + 0.01, "he regenerates %d%% every %d frames" % [A.REGEN, A.REGEN_EVERY])

	# ---- the upgrade: a run of parries breaks him, and broken he takes everything in full
	var s4 := _new()
	_steps(s4, 260)
	var g4: Dictionary = s4.dg
	var e4: Dictionary = s4.fighters[1]
	for i in A.BREAK_AT:
		e4.st = "parry"
		General._parried(s4, g4, e4, g4.B.centre)
	t.check(g4.st == "broken", "%d parries in a row break him" % A.BREAK_AT)
	var dmg0: float = g4.damage
	e4.st = "free"
	e4.move = "jab"
	General.take_hit(s4, e4, g4.B.centre, 30.0)
	t.near(g4.damage - dmg0, 30.0, 0.01, "broken, he takes a hit in full")
	_steps(s4, A.BROKEN + 60)
	t.check(g4.st != "broken", "he gets back up")

	# ---- ascension
	var s5 := _new()
	_steps(s5, 260)
	s5.dg.st = "idle"
	s5.dg.atk = {}
	s5.dg.damage = A.ASCEND + 1.0
	evs = _steps(s5, 2)
	t.check(_has(evs, "dg_ascend") and s5.dg.ascended, "past %d damage he ascends" % A.ASCEND)

	# ---- he falls: the owner comes back
	var s6 := _new()
	_steps(s6, 260)
	General._fall(s6, s6.dg)
	_steps(s6, 3)
	t.check(not General.alive(s6) and s6.fighters[0].st != "dead", "when he falls his owner drops back in")

	# ---- hit through Combat: a jab touching him reaches take_hit
	var s7 := _new()
	_steps(s7, 260)
	var g7: Dictionary = s7.dg
	g7.st = "idle"
	g7.atk = {}
	var f7: Dictionary = s7.fighters[1]
	KO.respawn(s7, f7)
	f7.ground = true
	f7.x = g7.x + g7.facing * 150.0
	f7.y = g7.floor
	f7.facing = -g7.facing
	var hit := false
	Sim.step(s7, [In.empty(), In.make(In.ATTACK, In.ATTACK)])
	for i in 30:
		s7.dg.st = "idle"
		s7.dg.gap = 99.0
		Sim.step(s7, [In.empty(), In.empty()])
		for e in s7.events:
			if e.type == "hit" and e.f == General.ID:
				hit = true
	t.check(hit, "a fighter's jab hits him through Combat")

	# ---- deterministic, with rollback
	var n := 1400
	var ia := Drive.mash(n, 5)
	var ib := Drive.mash(n, 9)
	var r1 := _new()
	Drive.run(r1, ia, ib)
	var r2 := _new()
	Drive.run(r2, ia, ib, 0, 600)
	var snap := Sim.save(r2)
	Drive.run(r2, ia, ib, 600, n)
	var end := Sim.checksum(r2)
	Sim.restore(r2, snap)
	Drive.run(r2, ia, ib, 600, n)
	t.check(Sim.checksum(r2) == end and end == Sim.checksum(r1), "with him in play: same inputs, same game; restore + replay matches")
	if General.alive(r1):
		t.check(is_finite(r1.dg.x) and is_finite(r1.dg.y), "his position stays finite")
