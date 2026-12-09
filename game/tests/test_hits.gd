extends RefCounted
## Hit feel (the sim side): ground hits slide the target back a set distance and turn them to face the hit, a lunge never
## carries you into someone's body, and the whole ground string (jab > cross > each finisher) connects on a standing dummy.

const Sim = preload("res://core/sim.gd")
const T = preload("res://core/tuning.gd")
const In = preload("res://netcode/input.gd")
const Moves = preload("res://weapons/fists/moves.gd")


func _setup(gap: float) -> Dictionary:
	var s := Sim.create()
	s.fighters[0].x = 300.0
	s.fighters[0].facing = 1
	s.fighters[1].x = 300.0 + gap
	s.fighters[1].facing = 1   # facing away: a hit turns them round
	return s


## presses: frame -> buttons pressed (and held that frame); hold: buttons held throughout from frame `from`
func _play(s: Dictionary, frames: int, presses: Dictionary, hold := 0, from := 0, watch := Callable()) -> void:
	for i in frames:
		var p: int = presses.get(i, 0)
		var h: int = p | (hold if i >= from else 0)
		Sim.step(s, [In.make(h, p), In.empty()])
		if watch.is_valid():
			watch.call(s, i)


func run(t) -> void:
	# a jab on a standing dummy: slid back by its push, turned to face the hit, the head-or-body reaction
	var s := _setup(90.0)
	var b: Dictionary = s.fighters[1]
	var x0: float = b.x
	var hit_at := [-1]
	_play(s, 40, { 0: In.ATTACK }, 0, 0, func(ss, i):
		if hit_at[0] < 0 and ss.fighters[1].st == "hitstun":
			hit_at[0] = i)
	t.check(hit_at[0] >= 0, "the jab hits a dummy 90 px away")
	var slid: float = b.x - x0
	var want: float = Moves.MOVES.jab.push
	t.check(slid > want * 0.85 and slid < want * 1.4, "...and slides them back about %.0f px (%.1f)" % [want, slid])
	t.check(b.facing == -1, "...turned round to face the hit")
	t.check(b.hurt_kind in [0, 2], "...with a head or body flinch, not a launch (%d)" % b.hurt_kind)

	# the full string on a dummy: every hit lands, and no lunge ever carries the attacker into them
	for fin in [["uppercut", 0], ["sucker", In.RIGHT], ["spin_kick", In.DOWN]]:
		s = _setup(80.0)
		var a: Dictionary = s.fighters[0]
		b = s.fighters[1]
		var moves := []
		var closest := [INF]
		_play(s, 90, { 2: In.ATTACK, 14: In.ATTACK, 30: In.ATTACK }, fin[1], 28, func(ss, i):
			var aa: Dictionary = ss.fighters[0]
			if aa.st == "attack" and (moves.is_empty() or moves[-1] != aa.move):
				moves.append(aa.move)
			if ss.fighters[1].st != "ragdoll":
				closest[0] = minf(closest[0], absf(ss.fighters[1].x - aa.x)))
		t.check(moves == ["jab", "cross", fin[0]], "jab > cross > %s comes out (%s)" % [fin[0], ", ".join(moves)])
		t.check(b.st == "ragdoll" or b.combo >= 3 or b.damage >= 2.5 + 3.5 + Moves.MOVES[fin[0]].dmg - 0.01,
			"...and all three land (damage %.1f)" % b.damage)
		t.check(closest[0] >= T.LUNGE_STOP - 2.0, "...never closer than %.0f px centre to centre (%.1f)" % [T.LUNGE_STOP, closest[0]])

	# a lunge stops short of someone standing right in front of you (it doesn't push through or overlap them)
	s = _setup(30.0)
	_play(s, 12, { 0: In.ATTACK })
	t.check(s.fighters[0].x <= 300.5 + 2.0, "a jab right up against someone doesn't lunge into them (moved %.1f px)" % (s.fighters[0].x - 300.0))
