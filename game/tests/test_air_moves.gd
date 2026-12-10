extends RefCounted
## Moving in the air (Air 8): jump heights, the air dodge the same length every way, no speed snap coming out of it, and its
## cancel windows.

const Sim = preload("res://core/sim.gd")
const T = preload("res://core/tuning.gd")
const In = preload("res://netcode/input.gd")
const State = preload("res://characters/fighter/state.gd")

var report := false


func run(t) -> void:
	var full := _jump(true)
	t.check(full > 180.0 and full < 196.0, "a full jump rises about 188 px (%d)" % int(full))
	var hop := _jump(false)
	t.check(hop > full * 0.15 and hop < full * 0.45, "a short hop (let go at once) is a small part of it (%d)" % int(hop))
	var dj := _double_jump()
	t.check(dj > 148.0 and dj < 164.0, "the double jump adds about 156 px (%d)" % int(dj))
	var lens := []
	for d in [In.RIGHT, In.RIGHT | In.UP, In.UP, In.LEFT | In.UP, In.LEFT, In.LEFT | In.DOWN, In.DOWN, In.RIGHT | In.DOWN]:
		lens.append(_dodge(d).dist)
	t.check(lens.min() > 125.0 and lens.max() < 150.0, "the air dodge covers about 140 px every way %s" % str(lens.map(func(v): return int(v))))
	t.check(lens.max() - lens.min() < 12.0, "...within 12 px of each other")
	var snap := 0.0
	for d in [In.RIGHT, In.UP, In.RIGHT | In.DOWN, In.DOWN]:   # (holding down out of a down dodge: the fast fall builds up)
		snap = maxf(snap, _dodge(d).snap)
	t.check(snap < 150.0, "no speed snap coming out of the dodge (biggest step %d px/s)" % int(snap))
	var atk := _cancel(In.ATTACK)
	t.check(atk == State.F_AIR_DASH_CANCEL, "an attack pressed early in the dodge comes out at its cancel frame (%d)" % atk)
	var jmp := _cancel(In.JUMP)
	t.check(jmp == State.F_AIR_DASH_CANCEL, "...and so does a double jump (%d)" % jmp)
	for k in [3, 6]:
		t.check(_hop_hit(In.RIGHT, k), "the flying kick pressed %d frames into a short hop hits someone standing in front" % k)
	for k in [3, 6, 8]:
		t.check(_hop_hit(0, k), "...and so does the split kick (%d frames in)" % k)
	var lk := _land_mid()
	t.check(lk[0] and lk[1], "an aerial that lands mid-move plays out on the ground (landed while attacking: %s, ran to its end: %s)" % lk)


func _sim() -> Dictionary:
	var sim := Sim.create()
	sim.fighters[0].x = 400.0
	sim.fighters[1].x = 1150.0
	return sim


## the rise of a jump from the floor: held all the way, or let go at once (the short hop)
func _jump(hold: bool) -> float:
	var sim := _sim()
	var p: Dictionary = sim.fighters[0]
	var floor_y: float = p.y
	var top := floor_y
	for i in 60:
		var held := In.JUMP if hold else 0
		Sim.step(sim, [In.make(In.JUMP if i == 0 or hold else held, In.JUMP if i == 0 else 0), In.empty()])
		top = minf(top, p.y)
	return floor_y - top


## the extra rise of the double jump, pressed at the top of a full jump
func _double_jump() -> float:
	var sim := _sim()
	var p: Dictionary = sim.fighters[0]
	for i in 60:
		Sim.step(sim, [In.make(In.JUMP, In.JUMP if i == 0 else 0), In.empty()])
		if p.vy >= 0.0 and i > 2:
			break
	var from: float = p.y
	var top := from
	for i in 60:
		Sim.step(sim, [In.make(In.JUMP, In.JUMP if i == 0 else 0), In.empty()])
		top = minf(top, p.y)
	return from - top


## an air dodge from hanging high in the air: how far it went, and the biggest frame-to-frame speed change from its last
## frames into the fall
func _dodge(d: int) -> Dictionary:
	var sim := _sim()
	var p: Dictionary = sim.fighters[0]
	p.x = 640.0
	p.y -= 360.0
	p.ground = false
	p.vx = 0.0
	p.vy = 0.0
	var from := Vector2(p.x, p.y)
	Sim.step(sim, [In.make(In.SHIFT | d, In.SHIFT | d), In.empty()])
	var v := Vector2(p.vx, p.vy)
	var snap := 0.0
	var dist := 0.0
	for i in State.F_AIR_DASH + 4:
		var was: String = p.st
		Sim.step(sim, [In.make(d, 0), In.empty()])
		var nv := Vector2(p.vx, p.vy)
		if i >= State.F_AIR_DASH - 3:   # the glide out and the hand-over to the fall (not the burst's own ease)
			snap = maxf(snap, (nv - v).length())
		v = nv
		if was == "airdash" and p.st != "airdash":
			dist = Vector2(p.x, p.y).distance_to(from)
	return { "dist": dist, "snap": snap }


## press button on the dodge's second frame: how many frames into the dodge it ends (out into the attack or the jump)
func _cancel(button: int) -> int:
	var sim := _sim()
	var p: Dictionary = sim.fighters[0]
	p.y -= 360.0
	p.ground = false
	Sim.step(sim, [In.make(In.SHIFT | In.RIGHT, In.SHIFT | In.RIGHT), In.empty()])
	for i in range(1, State.F_AIR_DASH + 2):
		var b := button if i == 1 else 0
		Sim.step(sim, [In.make(In.RIGHT | b, b), In.empty()])
		if p.st != "airdash":
			return i
	return -1


## the flying kick pressed late in a short hop, nobody there: [it landed while still attacking, the attack ran to its last
## frame] (Ray: only a dash, a parry or a hit cuts an attack short, never landing)
func _land_mid() -> Array:
	var sim := _sim()
	var a: Dictionary = sim.fighters[0]
	var mv: Dictionary = preload("res://weapons/fists/moves.gd").MOVES.fair
	var total: int = mv.startup + mv.active + mv.recovery
	var landed := false
	var last := 0
	for i in 80:
		var held := In.JUMP if i == 0 else (In.RIGHT | In.ATTACK if i == 10 else 0)
		var pr := In.JUMP if i == 0 else (In.ATTACK if i == 10 else 0)
		Sim.step(sim, [In.make(held, pr), In.empty()])
		if a.st == "attack" and a.move == "fair":
			last = a.mt
			if a.ground:
				landed = true
	return [landed, last >= total - 1]


## a short hop (jump let go at once), an aerial pressed k frames in, at someone standing 80 px in front: does it hit?
func _hop_hit(dir: int, k: int) -> bool:
	var sim := _sim()
	var a: Dictionary = sim.fighters[0]
	sim.fighters[1].x = a.x + 80.0
	for i in 40:
		var held := In.JUMP if i == 0 else (dir | In.ATTACK if i == k else (dir if i > k and i < k + 3 else 0))
		var pr := In.JUMP if i == 0 else (In.ATTACK if i == k else 0)
		sim.events.clear()
		Sim.step(sim, [In.make(held, pr), In.empty()])
		for e in sim.events:
			if e.type == "hit" and e.by == a.id:
				return true
	return false
