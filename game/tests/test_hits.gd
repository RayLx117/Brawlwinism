extends RefCounted
## Hit feel (the sim side): the combo lock places the target where the next hit lands and turns them to face the hit, a
## lunge never carries you into someone's body, and the whole ground string (jab > cross > each finisher) connects on a
## standing dummy from close, mid and far, with the light hits a true combo and no free frame before an in-rhythm finisher.

const Sim = preload("res://core/sim.gd")
const T = preload("res://core/tuning.gd")
const In = preload("res://netcode/input.gd")
const Moves = preload("res://weapons/fists/moves.gd")
const Rig = preload("res://characters/rig.gd")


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
	# a jab on a standing dummy: locked onto the jab's spot in front of you, turned to face the hit, a head-or-body flinch
	var s := _setup(70.0)
	var b: Dictionary = s.fighters[1]
	var hit_at := [-1]
	_play(s, 30, { 0: In.ATTACK }, 0, 0, func(ss, i):
		if hit_at[0] < 0 and ss.fighters[1].st == "hitstun":
			hit_at[0] = i)
	t.check(hit_at[0] >= 0, "the jab hits a dummy 70 px away")
	var want: float = Moves.gap(Moves.MOVES.jab, Moves.MOVES.jab.lock)   # (the running move's spacing)
	var gap: float = b.x - s.fighters[0].x
	t.check(absf(gap - want) < 4.0, "...and the lock eases them out to the jab's spot, %.0f px (%.1f)" % [want, gap])
	t.check(b.facing == -1, "...turned round to face the hit")
	t.check(b.hurt_kind in [0, 2], "...with a head or body flinch, not a launch (%d)" % b.hurt_kind)

	# the full string on a dummy from close, mid and far: every hit lands, the light hits leave no free frame, the finisher
	# pressed in rhythm leaves none either, and no lunge carries the attacker into them
	for start in [55.0, 90.0, 102.0]:   # (from much further the jab is out of reach, more so at a turned back)
		for fin in [["uppercut", 0], ["sucker", In.RIGHT], ["headbutt", In.DOWN]]:
			s = _setup(start)
			var a: Dictionary = s.fighters[0]
			b = s.fighters[1]
			var moves := []
			var closest := [INF]
			var hits := []
			var free_mid := [0]
			var lift := [0.0]
			var p3: int = 2 + int(Moves.MOVES.jab.link) + 6   # (the third press: early in the cross)
			_play(s, 140, { 2: In.ATTACK, 10: In.ATTACK, p3: In.ATTACK }, fin[1], p3 - 2, func(ss, i):
				var aa: Dictionary = ss.fighters[0]
				if aa.st == "attack" and aa.ground and Moves.MOVES[aa.move].get("plant", false):
					var low := -1e9
					for p in Rig.SOLE:
						low = maxf(low, ((aa.R.fl_ft as Transform2D) * p).y)
					lift[0] = maxf(lift[0], aa.y - low)
				if aa.st == "attack" and (moves.is_empty() or moves[-1] != aa.move):
					moves.append(aa.move)
				for e in ss.events:
					if e.type == "hit":
						hits.append(e.move)
				if not hits.is_empty() and hits.size() < 3 and ss.fighters[1].st == "free":
					free_mid[0] += 1
				if ss.fighters[1].st != "ragdoll" and aa.move != "uppercut":
					closest[0] = minf(closest[0], absf(ss.fighters[1].x - aa.x)))
			var tag := "%s from %.0f px" % [fin[0], start]
			t.check(moves == ["jab", "cross", fin[0]], "jab > cross > %s comes out (%s)" % [tag, ", ".join(moves)])
			t.check(hits == ["jab", "cross", fin[0]], "...all three land, %s (%s)" % [tag, ", ".join(hits)])
			t.check(lift[0] < 0.5, "...the front foot never leaves the floor (%.1f px up at most)" % lift[0])
			t.check(free_mid[0] == 0, "...a true combo: never free between the hits (%d frames)" % free_mid[0])
			t.check(closest[0] >= T.LUNGE_STOP - 2.0, "...never closer than %.0f px centre to centre (%.1f)" % [T.LUNGE_STOP, closest[0]])

	# a cross pressed at any frame that still chains (buffered, after the link, after the jab ends within its window) combos
	var jab: Dictionary = Moves.MOVES.jab
	var last := 2 + Moves.total(jab) + Moves.chain_after("jab")
	var late_ok := true
	var worst := ""
	for p in range(2 + jab.startup, last + 1):
		s = _setup(90.0)
		var seen := []
		var free := [false]
		_play(s, 80, { 2: In.ATTACK, p: In.ATTACK }, 0, 0, func(ss, i):
			for e in ss.events:
				if e.type == "hit":
					seen.append(e.move)
			if seen.size() == 1 and ss.fighters[1].st == "free":
				free[0] = true)
		if seen != ["jab", "cross"] or free[0]:
			late_ok = false
			worst = "press at %d: %s%s" % [p, ", ".join(seen), " (free first)" if free[0] else ""]
	t.check(late_ok, "a cross pressed on any frame that still chains (to %d) combos %s" % [last, worst])

	# the lock lets go: stop attacking after the jab and they slide to a stop and recover, nowhere near being dragged along
	s = _setup(90.0)
	_play(s, 90, { 0: In.ATTACK })
	t.check(s.fighters[1].lock_by == -1 and s.fighters[1].st == "free", "after a lone jab the lock lets go and they recover")
	var x1: float = s.fighters[1].x
	_play(s, 30, {}, In.LEFT, 0)
	t.check(absf(s.fighters[1].x - x1) < 0.5, "...and walking away doesn't drag them (moved %.1f)" % (s.fighters[1].x - x1))

	# a finisher in rhythm (up to 12 frames past the cross's link) still lands for sure; a late one (well past it) leaves a
	# gap to parry: kill blows aren't guaranteed out of rhythm
	var link_at: int = 2 + int(jab.link) + int(Moves.MOVES.cross.link)   # (the frame the cross's link opens)
	for late in [[12, false], [20, true]]:
		s = _setup(90.0)
		var free_before := [0]
		var fin_hit := [false]
		_play(s, 120, { 2: In.ATTACK, 10: In.ATTACK, link_at + late[0]: In.ATTACK }, 0, 0, func(ss, i):
			for e in ss.events:
				if e.type == "hit" and e.move == "uppercut":
					fin_hit[0] = true
			if not fin_hit[0] and i > 20 and ss.fighters[1].st == "free":
				free_before[0] += 1)
		if late[1]:
			t.check(free_before[0] > 0, "a finisher %d frames late leaves them free first (parryable): %d free frames" % [late[0], free_before[0]])
		else:
			t.check(fin_hit[0] and free_before[0] == 0, "a finisher %d frames past the link still lands, no free frame (%d)" % [late[0], free_before[0]])

	# a lunge stops short of someone standing right in front of you (it doesn't push through or overlap them)
	s = _setup(30.0)
	_play(s, 12, { 0: In.ATTACK })
	t.check(s.fighters[0].x <= 300.5 + 2.0, "a jab right up against someone doesn't lunge into them (moved %.1f px)" % (s.fighters[0].x - 300.0))

	# the reuse delay: after a finisher the next jab waits the finisher's delay (a held press comes out then, never dropped);
	# a whiffed aerial waits its own before the same aerial again
	s = _setup(90.0)
	var fin: Dictionary = Moves.MOVES.sucker
	var starts := []
	var fin_end := [-1]
	var in_fin := [false]
	var press: int = link_at + Moves.total(fin) - 3   # (3 frames before the finisher ends)
	var p3: int = 2 + int(jab.link) + 6
	_play(s, press + 30, { 2: In.ATTACK, 10: In.ATTACK, p3: In.ATTACK, press: In.ATTACK }, In.RIGHT, p3 - 2, func(ss, i):
		var aa: Dictionary = ss.fighters[0]
		if aa.st == "attack" and aa.mt == 0:
			starts.append([aa.move, i])
		if in_fin[0] and not (aa.st == "attack" and aa.move == "sucker"):
			fin_end[0] = i
		in_fin[0] = aa.st == "attack" and aa.move == "sucker")
	var again: int = starts[-1][1] if starts.size() == 4 else -1
	t.check(starts.size() == 4 and starts[-1][0] == "jab", "a jab mashed through the finisher comes out after it (%s)" % str(starts))
	t.check(again - fin_end[0] == int(fin.reuse), "...%d frames after the finisher ends, its reuse delay (%d)" % [again - fin_end[0], fin.reuse])
	s = Sim.create()
	s.fighters[1].x = 2000.0
	var nair: Dictionary = Moves.MOVES.nair
	var n_starts := []
	_play(s, 70, { 0: In.JUMP, 4: In.ATTACK, 4 + Moves.total(nair) - 2: In.ATTACK }, In.JUMP, 0, func(ss, i):
		if ss.fighters[0].st == "attack" and ss.fighters[0].mt == 0:
			n_starts.append(i))
	t.check(n_starts.size() == 2 and n_starts[1] - n_starts[0] == Moves.total(nair) + int(nair.reuse),
		"a nair pressed again early comes out %d frames after the last one ends (%s)" % [nair.reuse, str(n_starts)])
