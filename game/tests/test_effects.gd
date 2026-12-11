extends RefCounted
## Weapon modifiers in the sim (cards/effects.gd): damage modifiers, Life Steal, Echo, Bleeding Ink, Thunderclap, Ink Pool,
## Guard Breaker, Mirror, Anchor, Quick and Steady, Light, Long, Phantom; and it all stays deterministic.

const Sim = preload("res://core/sim.gd")
const In = preload("res://netcode/input.gd")
const Mods = preload("res://cards/mods.gd")
const Moves = preload("res://weapons/fists/moves.gd")
const Combat = preload("res://hitboxes/combat.gd")
const Effects = preload("res://cards/effects.gd")
const Stage = preload("res://stages/stage.gd")


## fixed reference hits for these numbers (so the sword's own moves can change): a combo hit for half the weapon's damage and
## a kill blow for all of it (Ray's default shares), landed straight through combat.gd
const REF_CUT := { "name": "ref cut", "air": false, "startup": 14, "active": 5, "recovery": 24, "hitbox": [], "r": 6.0,
	"stun": 30, "kb": 0.0, "pop": 860.0, "fixed_pop": true, "keep_vx": true, "weight": 1, "keys": [] }
const REF_KILL := { "name": "ref kill", "air": false, "startup": 30, "active": 5, "recovery": 36, "hitbox": [], "r": 6.0,
	"stun": 30, "kb": 560.0, "pop": -70.0, "kill": true, "spin": -8.0, "weight": 2, "keys": [] }


## two fighters on the floor, a holding a sword copy with these modifiers (10% base), b close in front
func _setup(mods: Array, gap := 85.0) -> Dictionary:
	Moves.MOVES["ref_cut"] = REF_CUT
	Moves.MOVES["ref_kill"] = REF_KILL
	var s := Sim.create()
	for i in 30:
		Sim.step(s, [In.empty(), In.empty()])
	var a: Dictionary = s.fighters[0]
	var b: Dictionary = s.fighters[1]
	a.wpn = "sword"
	a.wst = Mods.stats({ "id": "sword", "rarity": "legendary", "base": 10.0, "mods": mods })
	a.wpn_dmg = a.wst.dmg
	a.x = 300.0
	a.facing = 1
	b.x = 300.0 + gap
	b.facing = -1
	a.last_hit = a.time   # (so Opener stays out of it unless a test wants it)
	Sim.step(s, [In.empty(), In.empty()])
	return s


func _hit(s: Dictionary, move: String) -> void:
	var a: Dictionary = s.fighters[0]
	var b: Dictionary = s.fighters[1]
	a.mhit = []
	Combat.land(s, a, b, (b.R.centre as Vector2), move)


func _steps(s: Dictionary, n: int, held := 0) -> void:
	for i in n:
		Sim.step(s, [In.make(held, 0), In.empty()])


func _frames_to_strike(mods: Array) -> int:
	var s := _setup(mods, 400.0)
	Sim.step(s, [In.make(In.ATTACK, In.ATTACK), In.empty()])
	var a: Dictionary = s.fighters[0]
	for i in 60:
		if not (a.hit as Array).is_empty():
			return i
		Sim.step(s, [In.empty(), In.empty()])
	return -1


func _frames_to_free(mods: Array) -> int:
	var s := _setup(mods, 400.0)
	Sim.step(s, [In.make(In.ATTACK, In.ATTACK), In.empty()])
	var a: Dictionary = s.fighters[0]
	for i in 120:
		if a.st != "attack":
			return i
		Sim.step(s, [In.empty(), In.empty()])
	return -1


func run(t) -> void:
	# damage: Keen, Opener, Executioner, Skyborne; the combo share is half
	var s := _setup([{ "key": "keen" }])
	_hit(s, "ref_cut")
	t.near(s.fighters[1].damage, 5.5, 0.001, "Keen: +10% on a combo hit (5 > 5.5)")
	s = _setup([{ "key": "opener" }])
	s.fighters[0].last_hit = -9999
	_hit(s, "ref_cut")
	t.near(s.fighters[1].damage, 10.0, 0.001, "Opener: the first hit in 3 s does double")
	_hit(s, "ref_cut")
	t.near(s.fighters[1].damage, 15.0, 0.001, "...and the next one doesn't")
	s = _setup([{ "key": "executioner" }])
	s.fighters[1].damage = 120.0
	_hit(s, "ref_cut")
	t.near(s.fighters[1].damage, 126.3, 0.001, "Executioner: +25% on anyone over 100% (6.25, to 0.1)")
	s = _setup([{ "key": "skyborne" }])
	s.fighters[0].ground = false
	_hit(s, "ref_cut")
	t.near(s.fighters[1].damage, 6.0, 0.001, "Skyborne: +20% in the air")

	# Life Steal heals the attacker; Heavy pushes harder; Dazing stuns longer
	s = _setup([{ "key": "lifesteal" }])
	s.fighters[0].damage = 40.0
	_hit(s, "ref_cut")
	t.near(s.fighters[0].damage, 40.0 - 5.0 * 0.15, 0.001, "Life Steal heals 15% of the damage dealt")
	var plain := _setup([])
	_hit(plain, "ref_cut")
	s = _setup([{ "key": "heavy" }])
	_hit(s, "ref_cut")
	t.check(s.fighters[1].vy < plain.fighters[1].vy * 1.1, "Heavy: knocked further (%.0f vs %.0f)" % [s.fighters[1].vy, plain.fighters[1].vy])
	s = _setup([{ "key": "dazing" }])
	_hit(s, "ref_cut")
	t.check(s.fighters[1].stun == plain.fighters[1].stun + Effects.DAZE, "Dazing: 0.15 s more stun")

	# Echo strikes again every 3rd hit; Bleeding Ink adds 1% a second for 3 s
	s = _setup([{ "key": "echo" }])
	for i in 3:
		_hit(s, "ref_cut")
	var before: float = s.fighters[1].damage
	_steps(s, Effects.ECHO_DELAY + 1)
	t.near(s.fighters[1].damage - before, 5.0, 0.001, "Echo: the 3rd hit lands again 0.13 s later")
	s = _setup([{ "key": "bleed" }])
	_hit(s, "ref_cut")
	before = s.fighters[1].damage
	_steps(s, 240)
	t.near(s.fighters[1].damage - before, 3.0, 0.01, "Bleeding Ink: +3% over 3 s")

	# kill blows: Thunderclap's crests pop anyone on the floor they pass; Ink Pool leaves a puddle that slows; Rending launches further
	s = _setup([{ "key": "thunderclap" }, { "key": "inkpool" }], 400.0)
	var mv: Dictionary = Moves.MOVES.ref_kill
	var b: Dictionary = s.fighters[1]
	var a: Dictionary = s.fighters[0]
	Effects.on_hit(s, a, b, mv, Vector2(b.x, b.y - 50.0), 10.0)
	t.check(s.wfx.wave.size() == 2 and s.wfx.pool.size() == 1, "a kill blow with Thunderclap and Ink Pool starts two crests and a puddle")
	before = b.damage
	_steps(s, 25)
	t.check(b.damage - before >= Effects.WAVE_DMG - 0.001 and b.st == "hitstun", "a crest hits them on the floor: 4% and a pop")
	var pool: Dictionary = s.wfx.pool[0]
	a.x = pool.x
	t.check(Effects.in_pool(s, a) and is_equal_approx(Effects.run_k(s, a), Effects.POOL_SLOW), "a puddle slows whoever stands in it")
	s = _setup([{ "key": "rending" }])
	var r := Effects.on_hit(s, s.fighters[0], s.fighters[1], mv, Vector2.ZERO, 10.0)
	t.near(r.kb, 1.25, 0.001, "Rending: kill blows launch 25% further")

	# parries: Guard Breaker goes through one (then waits 5 s); Mirror sends the damage back
	s = _setup([{ "key": "guardbreak" }])
	s.fighters[1].st = "parry"
	_hit(s, "ref_cut")
	t.check(s.fighters[0].st != "parried" and s.fighters[1].damage > 0.0, "Guard Breaker: the hit goes through the parry")
	s.fighters[1].st = "parry"
	_hit(s, "ref_cut")
	t.check(s.fighters[0].st == "parried", "...and the next parry inside 5 s holds")
	s = _setup([])
	var d: Dictionary = s.fighters[1]
	d.wpn = "sword"
	d.wst = Mods.stats({ "id": "sword", "rarity": "uncommon", "base": 10.0, "mods": [{ "key": "mirror" }] })
	d.st = "parry"
	_hit(s, "ref_cut")
	t.near(s.fighters[0].damage, 5.0, 0.001, "Mirror: a parried hit's damage goes back to the attacker")

	# Anchor: the first launch off the screen stops dead inside the camera edge, once a round
	s = _setup([{ "key": "anchor" }])
	a = s.fighters[0]
	var map := Stage.get_map(s.map_id)
	a.x = Stage.blast_box(map).end.x + 50.0
	_steps(s, 1)
	t.check(a.st != "dead" and a.anchor_used and Stage.camera_box(map).has_point(Vector2(a.x, a.y)), "Anchor saves the first knock-out")
	a.x = Stage.blast_box(map).end.x + 50.0
	_steps(s, 1)
	t.check(s.events.any(func(e): return e.type == "ko" and e.f == 0), "...but only once")

	# Quick winds up faster (a curse slower); Steady ends a missed swing sooner; Light runs faster; Long reaches further
	var n0 := _frames_to_strike([])
	var nq := _frames_to_strike([{ "key": "quick", "blessed": true }])
	var nc := _frames_to_strike([{ "key": "keen", "curse": "quick" }, { "key": "heavy", "curse": "quick" }])
	t.check(nq < n0 and nc > n0, "Quick: the wind-up runs faster (%d < %d), its curse slower (%d)" % [nq, n0, nc])
	var e0 := _frames_to_free([])
	var es := _frames_to_free([{ "key": "steady" }])
	t.check(es < e0, "Steady: a missed swing recovers sooner (%d < %d)" % [es, e0])
	s = _setup([{ "key": "light" }], 600.0)
	_steps(s, 60, In.RIGHT)
	var sl: float = s.fighters[0].vx
	s = _setup([], 600.0)
	_steps(s, 60, In.RIGHT)
	t.near(sl / s.fighters[0].vx, 1.1, 0.01, "Light: 10% faster running")
	s = _setup([{ "key": "long" }])
	t.near(Effects.reach(s.fighters[0]), 1.15, 0.001, "Long: the blade is 15% longer")

	# Phantom: each swing leaves a ghost that strikes again 0.3 s later for half damage, at whoever's in it then
	s = _setup([{ "key": "phantom" }], 400.0)
	Sim.step(s, [In.make(In.ATTACK, In.ATTACK), In.empty()])
	_steps(s, 17)
	t.check(s.wfx.ghost.size() == 1, "Phantom: the swing leaves a ghost")
	var g: Dictionary = s.wfx.ghost[0]
	var c: Vector2 = s.fighters[1].R.centre
	g.caps = [[c, c + Vector2(4, 0), 8.0]]
	var got := []
	for i in 40:
		Sim.step(s, [In.empty(), In.empty()])
		for e in s.events:
			if e.type == "wdmg":
				got.append(e.dmg)
	t.check(got == [2.0], "...and it strikes for half the swing's damage (Draw Cut: 4) (%s)" % str(got))

	# all of it in the saved state: a restore replays the same
	s = _setup([{ "key": "echo" }, { "key": "bleed" }, { "key": "thunderclap" }, { "key": "fate" }])
	_hit(s, "ref_cut")
	_hit(s, "ref_cut")
	Effects.on_hit(s, s.fighters[0], s.fighters[1], mv, Vector2(s.fighters[1].x, s.fighters[1].y - 50.0), 10.0)
	var saved := Sim.save(s)
	_steps(s, 40)
	var c1 := Sim.checksum(s)
	Sim.restore(s, saved)
	_steps(s, 40)
	t.check(Sim.checksum(s) == c1, "echoes, bleeding and crests replay the same after a restore")
