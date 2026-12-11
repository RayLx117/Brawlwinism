extends RefCounted
## Hits. Every fighter's live hitbox is checked against where everyone is this frame, and only then are the hits applied, so
## neither player's attack lands first: a trade is a trade, whoever is player 1 (no host advantage online).
##   - a hit on someone in their parry window is parried: the attacker is stunned (1.5 s) and the parry recharges at once;
##   - a hit from in front on someone in a counter stance's window (the sword's Riposte) is caught: held, then countered;
##   - a combo hit: hitstun that shrinks the longer the combo goes (stun_for), knocked back a little (more the more damaged
##     they are), popped up if the move pops; it gives back their double jump and air dash, and they can bend their flight;
##   - a kill blow: they ragdoll, launched harder the more damaged they are.
##   - a string hit (move field `lock`) locks them: shoved back its `push`, hanging if off the floor, and eased out if the
##     attacker's next move finds them too close (move.gd), while the string goes on.
## Ragdolled or knocked-out fighters can't be hit, and neither can anyone in the air dodge (the whole of it; attacking or
## jumping out of it ends it). On the ground there's no dodge: the dash only moves you, the parry is the ground's defence.

const T = preload("res://core/tuning.gd")
const Rig = preload("res://characters/rig.gd")
const Moves = preload("res://weapons/fists/moves.gd")
const Ragdoll = preload("res://animations/ragdoll.gd")
const State = preload("res://characters/fighter/state.gd")
const Impale = preload("res://weapons/sword/impale.gd")
const Effects = preload("res://cards/effects.gd")
const Attack = preload("res://characters/fighter/attack.gd")
const General = preload("res://companions/general/general.gd")
const GR = preload("res://companions/general/rig.gd")

const SAMPLE := 3.0   # px between test points along a hit capsule


## fair juggles: the longer the combo, the shorter each hit's stun (down to STUN_FLOOR of the move's own)
static func stun_for(mv: Dictionary, combo: int) -> int:
	return int(round(float(mv.stun) * maxf(T.STUN_FLOOR, 1.0 - T.STUN_DECAY * (combo - 1))))


static func can_be_hit(f: Dictionary) -> bool:
	return not (f.st in ["ragdoll", "dead", "airdash"])


static func resolve(sim: Dictionary) -> void:
	var hits := []
	for a in sim.fighters:
		if a.hit.is_empty() or a.move == "":
			continue
		for b in sim.fighters:
			if b.id == a.id or b.id in a.mhit or not can_be_hit(b):
				continue
			var pt = hit_point(a, b)
			if pt != null:
				hits.append([a, b, pt, a.move])
	var dg: Dictionary = sim.get("dg", {})
	if General.can_be_hit(dg):   # the Divine General: hit like anyone, but he takes it his own way (companions/general/)
		var shapes := GR.hurt_shapes(dg.B)
		for a in sim.fighters:
			if a.hit.is_empty() or a.move == "" or General.ID in a.mhit or a.id == dg.owner:
				continue
			var pt = _hit_shapes(a, shapes)
			if pt != null:
				hits.append([a, null, pt, a.move])
	for h in hits:   # (all found first: a trade lands both ways, even though the first hit stops the other's attack)
		if h[1] == null:
			if General.alive(sim):
				General.take_hit(sim, h[0], h[2], damage_of(h[0], Moves.at_hit(Moves.MOVES[h[3]], h[0].mt)))
			continue
		land(sim, h[0], h[1], h[2], h[3])


## where a's hitbox first touches b's hurtboxes (tip first), or null
static func hit_point(a: Dictionary, b: Dictionary):
	return _hit_shapes(a, Rig.hurt_shapes(b.R))


static func _hit_shapes(a: Dictionary, shapes: Array):
	var mv: Dictionary = Moves.MOVES[a.move]
	var front: bool = mv.get("front", false)
	for c in a.hit:
		var p0: Vector2 = c[0]
		var p1: Vector2 = c[1]
		var n := maxi(1, ceili(p0.distance_to(p1) / SAMPLE))
		for i in n + 1:
			var q := p0.lerp(p1, float(i) / n)
			if front and (q.x - a.x) * a.facing < -6.0:
				continue
			if Rig.hurt_hit(shapes, q, c[2]):
				return q
	return null


## what a hit does to their damage: a fist move its own dmg; a weapon move a share of the weapon's damage (1 for a kill blow,
## half for the rest, unless the move says: Ray's rule)
static func damage_of(a: Dictionary, mv: Dictionary) -> float:
	if mv.has("dmg"):
		return float(mv.dmg)
	return float(a.wpn_dmg) * float(mv.get("share", 1.0 if mv.get("kill", false) else 0.5))


## a hit from in front caught in a counter stance's window (move field `catch`): stopped dead, no damage; the attacker is
## held off balance for the stance's `stagger` frames and the counter (`counter`) comes out at once
static func _riposte(sim: Dictionary, a: Dictionary, b: Dictionary, cm: Dictionary, mv: Dictionary, pt: Vector2) -> void:
	a.st = "parried"
	a.st_t = 0
	a.move = ""
	a.slide_hold = false
	a.push_arm = "fa"
	a.since_atk = 999
	a.chain = 0
	a.stun = int(cm.stagger)
	a.vx = 0.0
	a.hit = []
	b.combo = 0
	sim.events.append({ "type": "parried", "f": b.id, "by": a.id, "x": pt.x, "y": pt.y, "move": mv.name, "riposte": true })
	Attack.start(sim, b, String(cm.counter), 0)


static func land(sim: Dictionary, a: Dictionary, b: Dictionary, pt: Vector2, move: String) -> void:
	var mv: Dictionary = Moves.MOVES[move]
	if mv.has("hits") and move == a.move:   # (several hits: this one's window)
		var w := Moves.at_hit(mv, a.mt)
		if not w.is_empty():
			mv = w
	a.mhit.append(b.id)
	if b.st == "parry" and not Effects.guard_break(sim, a, pt):   # parried: the attacker is knocked off balance, the parry
		Effects.on_parry(sim, b, a, mv, pt)                         # recharges at once (Guard Breaker goes through it)
		a.st = "parried"
		a.st_t = 0
		a.move = ""
		a.slide_hold = false
		a.push_arm = "fa"
		a.since_atk = 999
		a.chain = 0
		a.stun = T.F(T.PARRY_STUN)
		a.vx = -a.facing * 220.0
		a.hit = []
		b.parry_ok = true
		b.parry_cd = 0
		b.parry_ready = 18
		b.combo = 0
		sim.events.append({ "type": "parried", "f": b.id, "by": a.id, "x": pt.x, "y": pt.y, "move": mv.name })
		return
	var cm: Dictionary = Moves.MOVES[b.move] if b.st == "attack" and b.move != "" else {}
	if cm.get("catch", false) and b.mt >= cm.startup and b.mt < cm.startup + cm.active and b.ground \
			and (a.x - b.x) * b.facing > -6.0:   # caught by a counter stance (the sword's Riposte)
		_riposte(sim, a, b, cm, mv, pt)
		return
	Impale.clear(sim, b)   # a hit knocks anyone off a blade they're on, and makes anyone carrying someone let go
	# contact soaks up the lunge, so you don't carry on through them (a slide kick slides on under them)
	a.vx *= float(mv.get("keep", 0.7 if mv.air else 0.3))
	var was_stunned: bool = b.st == "hitstun" or not b.ground
	b.combo = b.combo + 1 if was_stunned else 1
	var ls := 1.0 + (Ragdoll.launch_scale(b.damage, Ragdoll.cap(b)) - 1.0) * float(mv.get("lsk", 1.0))   # from the damage they had going in
	var kd: int = a.facing
	if mv.get("two_sided", false):
		kd = int(signf(b.x - a.x)) if b.x != a.x else a.facing
	var away := Vector2(kd, 0.0)   # radial: straight away from the attacker, centre to centre
	if mv.get("radial", false) and a.R.has("centre") and b.R.has("centre"):
		var d: Vector2 = (b.R.centre as Vector2) - (a.R.centre as Vector2)
		away = d.normalized() if d.length() > 0.5 else Vector2(a.facing, 0.0)
		kd = int(signf(away.x)) if absf(away.x) > 0.01 else a.facing
	var dmg := damage_of(a, mv)
	var kbk := 1.0   # the weapon's modifiers: knockback times this, extra stun frames
	var stun_add := 0
	if not mv.has("dmg") and Effects.armed(a):
		var w := Effects.on_hit(sim, a, b, mv, pt, dmg)
		dmg = w.dmg
		kbk = w.kb
		stun_add = w.stun
	b.damage = minf(Ragdoll.cap(b), b.damage + dmg)
	var kill: bool = mv.get("kill", false)
	var launch := Vector2.ZERO
	b.lock_by = -1
	if kill:
		var kls := 1.0 + (Ragdoll.kill_scale(b.damage, Ragdoll.cap(b)) - 1.0) * float(mv.get("lsk", 1.0))   # (kill blows: wider)
		launch = Vector2(kd * mv.kb * kls, -mv.pop * kls) * kbk
		var down: bool = mv.get("down", false)
		if mv.has("floor_kb") and b.ground:   # a spike on someone standing: floored and swept out from under you, not bounced
			var side: int = int(signf(b.x - a.x)) if absf(b.x - a.x) > 0.5 else a.facing
			launch = Vector2(side * float(mv.floor_kb) * kls * kbk, 0.0)
			down = true
		if mv.get("impale", false):   # run through first: held up on the point, then flung off it as the kill (Impale.carry)
			Impale.impale(sim, a, b)
			a.fling = { "at": int(mv.fling_at), "v": launch, "spin": float(mv.get("spin", -7.5)),
				"secs": Ragdoll.rag_time(b.damage, Ragdoll.cap(b)) }
			if not a.ground:   # the carrier hangs a moment, holding them up
				a.vy = minf(a.vy, T.HIT_FLOAT_VY)
				a.float_t = State.F_HIT_FLOAT
				a.float_n = State.F_HIT_FLOAT
				a.fastfall = false
		else:
			Ragdoll.start(sim, b, launch.x, launch.y, float(mv.get("spin", -7.5)), Ragdoll.rag_time(b.damage, Ragdoll.cap(b)), down)
		if mv.has("rebound") and not a.ground:   # a stomp bounces you off them, never through them
			a.vy = minf(a.vy, -float(mv.rebound))
			a.fastfall = false
	else:
		b.merge({ "st": "hitstun", "st_t": 0, "move": "", "slide_hold": false, "push_arm": "fa", "dash_t": 0, "flip": 0,
			"fastfall": false, "carry": false, "parry_t": 0, "chain": 0, "hit": [], "confirm": 0, "float_t": 0 }, true)
		b.stun = stun_for(mv, b.combo) + stun_add
		# the combo lock: a string hit on someone in front of you holds them on the spot for the next hit (see move.gd lock)
		b.lock_by = -1
		if mv.has("lock") and (b.x - a.x) * a.facing > -4.0 and absf(b.y - a.y) < 60.0:
			b.lock_by = a.id
			b.lock_gap = float(mv.lock)
			b.lock_t = b.stun
		b.jumps = T.AIR_JUMPS   # being hit gives back the double jump and the air dash (still on its cooldown), so you
		b.airdashes = T.AIR_DASHES   # always have a way out once the stun ends
		b.hurt = State.HURT_FRAMES + 3 * int(mv.get("weight", 0))   # heavier hits hold the flinch longer
		b.hurt_n = b.hurt
		# the reaction: launched, or snapped back from a hit to the head, doubled over one to the body, or the leg swept
		# from under a hit below the hips
		b.hurt_kind = 1 if mv.pop > 200.0 else (0 if pt.y < (b.R.chest as Transform2D).origin.y \
			else (3 if pt.y > (b.R.hips as Transform2D).origin.y else 2))
		b.knocked = true
		b.facing = -kd   # turned to face the hit, so every reaction reads the right way round
		var grow := (1.0 + 0.4 * (ls - 1.0)) * kbk
		if mv.get("keep_vx", false):   # no sideways push: they keep their own way
			pass
		else:
			b.vx = kd * mv.kb * grow
		if b.lock_by >= 0:   # a locked hit shoves them back its push (by weight), and the next move's lunge closes it again
			b.lock_v = sqrt(2.0 * T.KNOCK_FRICTION * float(mv.get("push", 0.0)))
			b.vx = kd * b.lock_v
		elif b.ground and mv.pop == 0.0 and mv.has("push"):   # on the floor: slid back a set distance, so a string never runs
			b.vx = kd * sqrt(2.0 * T.KNOCK_FRICTION * float(mv.push) * grow)   # you into them
		if mv.pop != 0.0:
			b.vy = -mv.pop * (1.0 if mv.get("fixed_pop", false) else 1.0 + 0.3 * (ls - 1.0)) * kbk
			b.ground = false
		if mv.get("radial", false):   # (on the floor, a push down into it goes along it instead)
			var v: Vector2 = away * mv.kb * grow
			if b.ground and v.y > 0.0:
				v = Vector2(signf(v.x) if v.x != 0.0 else float(a.facing), 0.0) * v.length()
			b.vx = v.x
			b.vy = v.y
			if v.y < 0.0:
				b.ground = false
		launch = Vector2(b.vx, b.vy)
		if mv.get("impale", false):   # run through and carried down on the blade
			Impale.impale(sim, a, b)
		if a.st == "attack":   # the hit is confirmed: a moment to chase it (Shift + direction), and an aerial holds you up
			a.confirm = State.F_CONFIRM
			if not a.ground and mv.air:
				a.vy = minf(a.vy, T.HIT_FLOAT_VY)
				if mv.has("rise_cap"):   # a juggle pops them clear above you: your own rise is cut, never riding up into them
					a.vy = maxf(a.vy, -float(mv.rise_cap))
				a.float_t = State.F_HIT_FLOAT
				a.float_n = State.F_HIT_FLOAT
				a.fastfall = false
	sim.events.append({ "type": "hit", "f": b.id, "by": a.id, "x": pt.x, "y": pt.y, "move": move, "kill": kill,
		"dmg": dmg, "damage": b.damage, "combo": b.combo, "dir": kd, "launch": launch, "weight": int(mv.get("weight", 0)) })
