extends RefCounted
## The Divine General (companion card, Ancient): a boss that drops in at the start of the round onto whoever holds his card,
## knocks them off the map, and fights the other fighter 1v1 while his owner sits out. Deterministic sim state in sim.dg
## (saved, restored, hashed like everything else); his look is general_view.gd. Ported from the prototype and upgraded
## (docs/cards-and-companions.md): the Break (parry him three times running and he drops to a knee, open to everything),
## Ascension at 250% (a roar that throws you back, the wheel catches fire) and the Wheel of Judgement it unlocks.
##
## Flow: drop (his entrance: the zone follows his owner, he lands on them and launches them) > roar > fighting. He wins when
## the other fighter is knocked out (the round restarts: main.gd, on "dg_round_over"); he falls when he's ragdolled off the
## screen (his owner drops back in and the round carries on without him).

const A = preload("res://companions/general/attacks.gd")
const GR = preload("res://companions/general/rig.gd")
const Rig = preload("res://characters/rig.gd")
const Stage = preload("res://stages/stage.gd")
const Ragdoll = preload("res://animations/ragdoll.gd")
const Moves = preload("res://weapons/fists/moves.gd")
const State = preload("res://characters/fighter/state.gd")
const T = preload("res://core/tuning.gd")

const ID := 100            # his id in events and in a fighter's list of who its move already hit
const CARD := "divineGeneral"
const GRAV := 2000.0
const DT := 1.0 / 60.0


# ================================================================ lifecycle

static func alive(sim: Dictionary) -> bool:
	return not sim.get("dg", {}).is_empty()


## once per round, on its first step: whoever holds his card brings him in
static func maybe_spawn(sim: Dictionary) -> void:
	if sim.get("dg_checked", false):
		return
	sim.dg_checked = true
	for f in sim.fighters:
		if CARD in f.get("cards", []):
			spawn(sim, f)
			return


static func spawn(sim: Dictionary, owner: Dictionary) -> void:
	var map := Stage.get_map(sim.map_id)
	var main: Array = map.blocks[0]
	var fy: float = main[1]
	var x0: float = main[0]
	var x1: float = main[2]
	for b in map.blocks:   # walls standing on the floor close it in
		if b != main and b[1] < fy and b[3] >= fy:
			if b[0] > owner.x:
				x1 = minf(x1, b[0])
			elif b[2] < owner.x:
				x0 = maxf(x0, b[2])
	var g := {
		"owner": owner.id, "x": owner.x, "y": fy - 1060.0, "vx": 0.0, "vy": 0.0, "facing": owner.facing, "rot": 0.0, "tail": 0.0,
		"pose": A.idle(0.0).merged(A.AIR, true), "time": 0.0, "t": 0.0, "st": "atk", "atk": {}, "damage": 0.0, "gap": 24.0,
		"behind": 0.0, "leap_cd": 0.0, "step_ph": 0.0, "shudder": 0.0, "wheel_rot": 0.0, "wheel_to": 0.0, "regen_t": 0,
		"regen_fx": 99.0, "last": "", "cracks": 0, "ascended": false, "label": "", "label_t": 0.0, "pin": -1, "slam": {},
		"disc": {}, "won": -1, "ascending": false, "roared": false, "leap_to": owner.x, "leap_from": owner.x, "gy0": fy, "rot0": 0.0, "floor": fy, "x0": x0 + 70.0, "x1": x1 - 80.0, "B": {}, "B_prev": {}, "rag": {},
	}
	sim.dg = g
	_start(sim, g, "drop", {})
	g.B = GR.build(g)
	g.B_prev = g.B


## the fighter he's fighting: the first one in play that isn't his owner, or {}
static func enemy(sim: Dictionary, g: Dictionary) -> Dictionary:
	for f in sim.fighters:
		if f.id != g.owner and f.st != "dead" and not f.R.is_empty():
			return f
	return {}


static func can_be_hit(g: Dictionary) -> bool:
	if g.is_empty() or g.B.is_empty():
		return false
	if g.st == "atk":
		return g.atk.k != "drop"
	return g.st in ["idle", "walk", "broken"]


## his adapting speed-up for the damage he carries
static func speed(g: Dictionary) -> float:
	return 1.0 + A.SPEED_STEP * minf(5.0, floorf((g.damage + 0.000001) / 100.0))


static func _rand(sim: Dictionary) -> float:
	return Ragdoll.rand(sim)


static func _event(sim: Dictionary, type: String, extra := {}) -> void:
	var e := { "type": type, "f": ID, "x": sim.dg.x if alive(sim) else 0.0, "y": sim.dg.y if alive(sim) else 0.0 }
	e.merge(extra, true)
	sim.events.append(e)


static func _say(g: Dictionary, text: String, frames := 54) -> void:
	g.label = text
	g.label_t = float(frames)


static func _clamp_x(g: Dictionary, x: float) -> float:
	return clampf(x, g.x0, g.x1)


# ================================================================ the step

static func step(sim: Dictionary) -> void:
	maybe_spawn(sim)
	if not alive(sim):
		return
	var g: Dictionary = sim.dg
	var map := Stage.get_map(sim.map_id)
	g.B_prev = g.B
	_regen(sim, g)   # on the real clock: the speed-up never shortens it
	var k := speed(g) if g.st != "rag" else 1.0   # everything he does runs faster with damage (not a ragdoll's flight)
	g.time += k * DT
	g.shudder = maxf(0.0, g.shudder - k)
	g.label_t = maxf(0.0, g.label_t - 1.0)
	g.leap_cd = maxf(0.0, g.leap_cd - k)
	g.regen_fx += k
	var snap: bool = g.regen_fx < 33.0
	g.wheel_rot += (g.wheel_to - g.wheel_rot) * (1.0 - exp(-(22.0 if snap else 12.0) * k * DT))
	if g.won >= 0:   # he's won: the round restarts in a moment
		g.won += 1
		if g.won == 108:
			_event(sim, "dg_round_over")
	var E := enemy(sim, g)
	if g.won < 0 and E.is_empty() and g.st != "atk":
		for f in sim.fighters:
			if f.id != g.owner and f.st == "dead":
				g.won = 0
				f.dead = A.SIT_OUT
				_say(g, "Divine General wins", 120)
				_event(sim, "dg_wins")
	var target := A.idle(g.time)
	var rate := 10.0
	if g.st == "idle" or g.st == "walk":
		var r := _think(sim, g, E, k)
		if not r.is_empty():
			target.merge(r, true)
	if g.st == "roar":
		g.t += k
		target.merge(A.ROAR, true)
		target.hd = A.ROAR.hd + 0.08 * sin(g.t * 0.5) * maxf(0.0, 1.0 - g.t / 60.0)
		rate = 9.0
		if g.ascending and g.t >= 10.0 and not g.roared:
			g.roared = true
			_ascend_blast(sim, g, E)
		if g.t >= 60.0:
			g.st = "idle"
			g.gap = 18.0
			g.ascending = false
	if g.st == "broken":
		g.t += k
		target.merge(A.BROKE, true)
		rate = 7.0
		if g.t >= A.BROKEN:
			g.st = "getup"
			g.t = 0.0
			g.gy0 = g.y
			g.rot0 = 0.0
	if g.pin >= 0 and not (g.st == "atk" and g.atk.k == "pierce"):
		_unpin(sim, g, false)
	if g.st == "atk":
		var r := _attack(sim, g, E, k)
		target.merge(r.pose, true)
		rate = r.rate
	if g.st == "rag":
		var done := _rag_step(sim, g, map)
		if done:
			return
		target.merge(A.RAG, true)
		rate = 6.0
	if g.st == "getup":
		g.t += k
		var e := minf(1.0, g.t / 42.0)
		var s := e * e * (3.0 - 2.0 * e)
		g.rot = g.rot0 * (1.0 - s)
		g.y = g.gy0 + (g.floor - g.gy0) * s
		g.vx = 0.0
		g.vy = 0.0
		target.merge(A.KNEEL, true)
		rate = 8.0
		if e >= 1.0:
			g.rot = 0.0
			g.y = g.floor
			g.st = "idle"
			g.gap = 24.0
			g.cracks = 0
	if g.shudder > 0.0:
		target.tl = target.tl - 0.12 * g.shudder / 8.0
		target.hd = target.hd - 0.15 * g.shudder / 8.0
	var ek := 1.0 - exp(-rate * k * DT)
	for q in GR.KEYS:
		if target.has(q):
			g.pose[q] += (float(target[q]) - g.pose[q]) * ek
	var tail_goal: float = -0.4 * (g.pose.tl - 0.1) - (0.15 * sin(g.step_ph) if g.st == "walk" else 0.0)
	g.tail += (tail_goal - g.tail) * (1.0 - exp(-6.0 * k * DT))
	g.B = GR.build(g)
	if g.pin >= 0:
		_hold_pin(sim, g)
	if not g.slam.is_empty():
		_slam_watch(sim, g)
	if not g.disc.is_empty():
		_disc_step(sim, g, E, k)
	if g.damage >= A.ASCEND and not g.ascended and g.st in ["idle", "walk"]:
		_ascend(sim, g)
	var dropping: bool = g.st == "atk" and g.atk.k == "drop" and not g.atk.struck
	if not dropping and Stage.off_screen(map, g.B.centre):
		_fall(sim, g)


## idle: pick an attack once the pause is over, else heavy steps toward them (turning round if they stay behind him)
static func _think(sim: Dictionary, g: Dictionary, E: Dictionary, k: float) -> Dictionary:
	g.gap -= k
	g.st = "idle"
	if E.is_empty() or g.won >= 0:
		return {}
	var dx: float = E.x - g.x
	var dir: int = int(signf(dx)) if dx != 0.0 else g.facing
	g.behind = g.behind + k if dir != g.facing else 0.0
	var key := _decide(sim, g, E) if g.gap <= 0.0 and _open(E) else ""
	if key != "":
		_start(sim, g, key, E)
		return {}
	if g.behind > A.TURN and absf(dx) > 300.0:
		g.facing = dir
		g.behind = 0.0
	var goal := _clamp_x(g, E.x - dir * 200.0)
	if absf(dx) > 240.0 and absf(goal - g.x) > 8.0:
		g.facing = dir
		g.st = "walk"
		g.x = _clamp_x(g, g.x + dir * A.WALK * k * DT)
		var ph0: float = g.step_ph
		g.step_ph += k * DT * 6.5
		if floori(ph0 / PI) != floori(g.step_ph / PI):   # a footfall: the floor shakes a little
			_event(sim, "dg_step", { "x": g.x + g.facing * 20.0, "y": g.floor })
		var p: float = g.step_ph
		return { "ffx": 14.0 + 15.0 * sin(p), "ffy": 9.0 * maxf(0.0, cos(p)), "bfx": -17.0 - 15.0 * sin(p), "bfy": 9.0 * maxf(0.0, -cos(p)),
			"hip": 59.0 - 2.5 * absf(sin(p)), "tl": 0.16, "fa1": -0.22 - 0.25 * sin(p), "ba1": 0.18 + 0.25 * sin(p) }
	return {}


## can his attacks touch them (not ragdolled, knocked out or mid air-dodge)
static func _open(f: Dictionary) -> bool:
	return not (f.st in ["ragdoll", "dead", "airdash"])


## which attacks work from where they are; one at random, never the one he just did (unless it's the only one)
static func _options(g: Dictionary, E: Dictionary) -> Array:
	var dx: float = E.x - g.x
	var adx := absf(dx)
	var front: bool = (int(signf(dx)) if dx != 0.0 else g.facing) == g.facing
	var above: float = g.y - E.y
	var o := []
	if above > 170.0 and adx < 240.0:
		o.append("heaven")
	if adx < 300.0 and above < 190.0:
		o.append("cleave" if front else "backhand")
	if adx < 440.0 and E.ground and above < 60.0:
		o.append("quake")
	if adx > 420.0 and g.leap_cd <= 0.0:
		o.append("leap")
	if _pierce_reach(g, E):
		o.append("pierce")
	if g.ascended and adx > 160.0 and adx < A.ATK.wheel.reach and above < 200.0:
		o.append("wheel")
	return o


static func _decide(sim: Dictionary, g: Dictionary, E: Dictionary) -> String:
	var all := _options(g, E)
	var o := all.filter(func(key): return key != g.last) if all.size() > 1 else all
	return "" if o.is_empty() else String(o[mini(o.size() - 1, int(_rand(sim) * o.size()))])


static func _start(sim: Dictionary, g: Dictionary, key: String, E: Dictionary) -> void:
	var at: Dictionary = A.ATK[key]
	if not E.is_empty() and not at.get("back", false):
		g.facing = int(signf(E.x - g.x)) if E.x != g.x else g.facing
	if key == "leap":
		g.leap_to = _clamp_x(g, E.x)
		g.leap_from = g.x
		g.leap_cd = float(A.LEAP_CD)
		g.facing = int(signf(g.leap_to - g.x)) if g.leap_to != g.x else g.facing
	g.st = "atk"
	g.atk = { "k": key, "t": 0.0, "hit": false, "struck": false, "landed": false, "zone": _zone(g, key) }
	if key != "drop":
		g.last = key
		g.wheel_to += PI / 4.0   # the wheel turns a notch before every attack
	_event(sim, "dg_attack", { "move": key })


## the red zone an attack strikes in (world px): {kind "rect": x0 x1 y0 y1, from} or {kind "ell": cx cy rx ry}; {} for none
static func _zone(g: Dictionary, key: String) -> Dictionary:
	var f := float(g.facing)
	var x: float = g.x
	var y: float = g.floor
	match key:
		"cleave":
			return _rect(x - f * 40.0, x + f * 340.0, y - 260.0, y + 4.0, "x")
		"backhand":
			return _rect(x + f * 30.0, x - f * 280.0, y - 270.0, y + 4.0, "x")
		"heaven":
			return _rect(x - f * 100.0, x + f * 200.0, y - 640.0, y - 190.0, "up")
		"quake":
			return _rect(x - 440.0, x + 440.0, y - 80.0, y + 6.0, "mid")
		"leap":
			return { "kind": "ell", "cx": g.leap_to, "cy": y - 70.0, "rx": 180.0, "ry": 120.0, "from": "grow" }
		"drop":
			return _rect(x - 120.0, x + 120.0, y - 1100.0, y + 6.0, "down")
	return {}


static func _rect(xa: float, xb: float, y0: float, y1: float, from: String) -> Dictionary:
	return { "kind": "rect", "x0": minf(xa, xb), "x1": maxf(xa, xb), "y0": y0, "y1": y1, "from": from, "ox": xa,
		"dir": signf(xb - xa) if xb != xa else 1.0 }


## where a zone first reaches one of the fighter's hurt ovals, or null
static func _zone_hits(z: Dictionary, f: Dictionary):
	for s in Rig.hurt_shapes(f.R):
		var m: Transform2D = (s[0] as Transform2D).affine_inverse()
		var e: Array = s[1]
		var c: Vector2 = m * Vector2(e[0], e[1])
		var r: float = minf(e[2], e[3]) * s[2]
		if z.kind == "ell":
			var u: float = (c.x - z.cx) / (z.rx + r)
			var v: float = (c.y - z.cy) / (z.ry + r)
			if u * u + v * v <= 1.0:
				return c
		elif c.x > z.x0 - r and c.x < z.x1 + r and c.y > z.y0 - r and c.y < z.y1 + r:
			return c
	return null


# ================================================================ attacks

## one frame of the running attack: {pose, rate}
static func _attack(sim: Dictionary, g: Dictionary, E: Dictionary, k: float) -> Dictionary:
	var a: Dictionary = g.atk
	match a.k:
		"pierce":
			return _pierce(sim, g, E, k)
		"sweep":
			return _sweep(sim, g, E, k)
		"wheel":
			return _wheel(sim, g, E, k)
	var at: Dictionary = A.ATK[a.k]
	a.t += k
	var T1: float = at.tele + at.get("air", 0)
	var T2: float = T1 + at.act
	var T3: float = T2 + at.rec
	var P: Array = A.POSE[a.k]
	var pose := {}
	var rate := 10.0
	if a.k == "drop" and a.t < at.tele - 9:   # the zone follows his owner until he's committed
		var o: Dictionary = sim.fighters[g.owner]
		if o.st != "dead":
			g.x = _clamp_x(g, o.x)
		a.zone = _zone(g, "drop")
	if at.has("air") and a.t >= at.tele and a.t < T1:   # in the air: an arc onto the landing spot
		var e: float = (a.t - at.tele) / at.air
		if a.k == "leap":
			g.x = g.leap_from + (g.leap_to - g.leap_from) * e
			g.y = g.floor - 4.0 * 240.0 * e * (1.0 - e)
		else:
			g.y = g.floor - 1060.0 + 1060.0 * e * e
		pose = A.AIR
		rate = 16.0
	elif a.t < T1:
		pose = A.quake_lift(a.t / T1) if a.k == "quake" else P[0]
		rate = 18.0 if a.k == "quake" else 14.0
		if a.k == "drop":
			g.y = g.floor - 1060.0
			pose = A.AIR
	elif a.t < T2 + 5.0:
		pose = P[1]
		rate = 60.0 if at.get("stomp", false) else 38.0
	else:
		rate = 5.0
	if a.t >= T1 and not a.struck:   # the moment it lands
		a.struck = true
		if at.has("air"):
			g.y = g.floor
			if a.k == "leap":
				g.x = g.leap_to
		if at.get("stomp", false) or at.get("wave", false):
			var z: Dictionary = a.zone
			_event(sim, "dg_slam", { "x": g.x, "y": g.floor, "stomp": at.get("stomp", false), "fx": g.x + g.facing * 60.0,
				"x0": z.get("x0", g.x - 200.0), "x1": z.get("x1", g.x + 200.0), "wave": at.get("wave", false) })
		if a.k == "drop":   # lands on his owner and sends them off the map
			var o: Dictionary = sim.fighters[g.owner]
			if o.st != "dead":
				Ragdoll.start(sim, o, -1250.0 * (1.0 if o.x < (g.x0 + g.x1) * 0.5 else -1.0), -1850.0, 9.0, 4.0, false)
			g.wheel_to += TAU   # the wheel spins a full turn as he rises
			_say(g, "Divine General", 108)
			_event(sim, "dg_entrance", { "owner": g.owner })
	if at.has("lunge") and a.t >= T1 and a.t < T1 + 6.0:
		g.x = _clamp_x(g, g.x + g.facing * at.lunge / 6.0 * k)
	if a.t >= T1 and a.t < T2 and not a.hit and not E.is_empty() and _open(E) and a.k != "drop":
		var pt = _zone_hits(a.zone, E)
		if pt != null:
			a.hit = true
			a.landed = _hit_fighter(sim, g, E, a.k, pt)
	if a.k == "quake" and a.landed and a.t >= T1 + A.ATK.sweep.delay and not E.is_empty():
		_start(sim, g, "sweep", E)   # it landed: straight into the sweep
		return { "pose": pose, "rate": rate }
	if a.t >= T3:
		if a.k == "drop":
			g.st = "roar"
			g.t = 0.0
			g.ascending = false
		else:
			_idle(sim, g)
	return { "pose": pose, "rate": rate }


static func _idle(sim: Dictionary, g: Dictionary) -> void:
	g.st = "idle"
	g.gap = A.GAP[0] + _rand(sim) * (A.GAP[1] - A.GAP[0])


static func _wpn_bonus(sim: Dictionary, g: Dictionary) -> float:
	var o: Dictionary = sim.fighters[g.owner]
	return float(o.wpn_dmg) * A.WPN_SCALE if o.get("wpn", "") != "" else 0.0


## one of his strikes connects: parried (turned aside, a crack in his wheel), or a launch that grows with their damage
## (the quake pops them up into hitstun instead). Returns whether it landed
static func _hit_fighter(sim: Dictionary, g: Dictionary, f: Dictionary, key: String, pt: Vector2) -> bool:
	var at: Dictionary = A.ATK[key]
	var cx: float = g.leap_to if key == "leap" else g.x
	var dir: int = g.facing
	if at.get("wave", false):
		dir = int(signf(f.x - cx)) if f.x != cx else g.facing
	elif key == "backhand":
		dir = -g.facing
	if _parried(sim, g, f, pt):
		return false
	var ls := Ragdoll.launch_scale(f.damage, Ragdoll.cap(f))
	var dmg := snappedf(float(at.dmg) + _wpn_bonus(sim, g), 0.1)
	f.damage = minf(Ragdoll.cap(f), f.damage + dmg)
	g.cracks = 0   # a hit on you breaks the run of parries
	if at.has("stun"):   # popped straight up and hit-stunned (not a ragdoll)
		f.merge({ "st": "hitstun", "st_t": 0, "move": "", "slide_hold": false, "push_arm": "fa", "dash_t": 0, "flip": 0,
			"fastfall": false, "carry": false, "parry_t": 0, "chain": 0, "hit": [], "confirm": 0, "float_t": 0 }, true)
		f.stun = int(at.stun)
		f.vx = dir * at.kb * (1.0 + 0.4 * (ls - 1.0))
		f.vy = -at.pop * (1.0 + 0.3 * (ls - 1.0))
		f.ground = false
		f.knocked = true
		f.hurt = State.HURT_FRAMES + 6
		f.hurt_n = f.hurt
		f.hurt_kind = 1
		f.lock_by = -1
		f.jumps = T.AIR_JUMPS
		f.airdashes = T.AIR_DASHES
	else:
		var kls := Ragdoll.kill_scale(f.damage, Ragdoll.cap(f))
		Ragdoll.start(sim, f, dir * at.kb * kls, -at.pop * kls, -8.0 * dir, Ragdoll.rag_time(f.damage, Ragdoll.cap(f)), false)
	_event(sim, "dg_hit", { "to": f.id, "x": pt.x, "y": pt.y, "dir": dir, "dmg": dmg, "kill": not at.has("stun"), "move": key,
		"damage": f.damage })
	return true


## parrying as his hit lands: turned aside, but nothing stuns him. Each parry cracks his wheel; BREAK_AT in a row breaks him
static func _parried(sim: Dictionary, g: Dictionary, f: Dictionary, pt: Vector2) -> bool:
	if f.st != "parry":
		return false
	f.parry_ok = true
	f.parry_cd = 0
	f.parry_ready = 18
	sim.events.append({ "type": "parried", "f": f.id, "by": ID, "x": pt.x, "y": pt.y, "move": "divine general" })
	g.cracks += 1
	if g.cracks >= A.BREAK_AT:
		_break(sim, g)
	else:
		_say(g, "parried, unshaken")
		_event(sim, "dg_crack", { "n": g.cracks })
	return true


## NEW: broken by a run of parries: down on one knee, open to everything
static func _break(sim: Dictionary, g: Dictionary) -> void:
	if g.pin >= 0:
		_unpin(sim, g, false)
	g.disc = {}
	g.st = "broken"
	g.t = 0.0
	g.rot = 0.0
	g.y = g.floor
	_say(g, "broken!", 90)
	_event(sim, "dg_break", { "x": g.x, "y": g.floor })


# ---- the sweep: the quake's follow-up

static func _sweep(sim: Dictionary, g: Dictionary, E: Dictionary, k: float) -> Dictionary:
	var a: Dictionary = g.atk
	var at: Dictionary = A.ATK.sweep
	var T1: float = at.tele
	var T2: float = T1 + at.act
	a.t += k
	if E.is_empty():
		_idle(sim, g)
		return { "pose": {}, "rate": 8.0 }
	if a.t < T1 or not a.has("T"):   # tracks them through the wind-up, then commits
		a.T = _centre_of(E)
	if a.t < T1:
		g.facing = int(signf(a.T.x - g.x)) if a.T.x != g.x else g.facing
	var m := _aim(g, a.T)
	if a.t < T1 + at.act * 0.5:   # a heavy shuffle step to where the blade's far end will reach them
		var goal: float = a.T.x - g.facing * at.stand
		var d: float = goal - g.x
		g.x = _clamp_x(g, g.x + signf(d) * minf(absf(d), at.step * k * DT))
	if a.t < T1:
		var c := _ease(minf(1.0, a.t / T1))
		return { "pose": { "tl": m.tl - 0.6 * c, "hd": m.hd + 0.1 * c, "fa1": (m.w - at.arc * 0.7 * c) - g.pose.tl, "fa2": -0.6 * c,
			"ba1": (m.w - g.pose.tl) * c, "ba2": -0.3 * c, "hip": m.hip - 5.0 * c, "ffx": 26.0 + 12.0 * c, "bfx": -26.0 - 12.0 * c, "flare": 0.6 },
			"rate": 18.0 }
	var e := minf(1.0, (a.t - T1) / at.act)
	var s := e * e * (3.0 - 2.0 * e)
	var w: float = m.w - at.arc * 0.7 + at.arc * s
	if not a.hit and _open(E) and e > 0.1 and not g.B.is_empty():
		var sh := Rig.hurt_shapes(E.R)
		var y := 48.0
		while y <= 120.0 and not a.hit:
			var pt: Vector2 = (g.B.fa_lo as Transform2D) * Vector2(7.6, y)
			if Rig.hurt_hit(sh, pt, 10.0):
				a.hit = true
				_hit_fighter(sim, g, E, "sweep", pt)
			y += 8.0
	if a.t < T2 + 6.0:
		return { "pose": { "tl": m.tl - 0.6 + 1.0 * s, "hd": m.hd, "fa1": w - g.pose.tl, "fa2": -0.6 * (1.0 - s), "ba1": 1.2 * s, "ba2": -0.5,
			"hip": m.hip - 5.0 - 4.0 * s, "ffx": 40.0, "bfx": -40.0, "flare": 0.8 }, "rate": 50.0 }
	if a.t >= T2 + at.rec:
		_idle(sim, g)
	return { "pose": {}, "rate": 5.0 }


static func _ease(e: float) -> float:
	return e * e * (3.0 - 2.0 * e)


static func _centre_of(f: Dictionary) -> Vector2:
	if f.R.has("centre"):
		return f.R.centre
	return Vector2(f.x, f.y - 50.0)


## the blade arm aimed at world point p: the arm's angle in his body frame, and a lean / stance to match
static func _aim(g: Dictionary, p: Vector2) -> Dictionary:
	var sh := GR.shoulder(g.B) if not g.B.is_empty() else Vector2(g.x + g.facing * 60.0, g.y - 250.0)
	var lx: float = g.facing * (p.x - sh.x)
	var ly: float = p.y - sh.y
	var phi := atan2(-ly, maxf(1.0, absf(lx)))
	var up := maxf(0.0, sin(phi))
	var dn := maxf(0.0, -sin(phi))
	return { "w": atan2(-lx, ly), "phi": phi, "tl": clampf(0.5 - 0.5 * phi, -0.45, 0.75), "hip": 54.0 - 9.0 * dn + 8.0 * up, "hd": -0.5 * phi }


# ---- the pierce: halo, lock, flash jab, skewer, slam

static func _pierce_reach(g: Dictionary, E: Dictionary) -> bool:
	if E.R.is_empty() or g.B.is_empty():
		return false
	var at: Dictionary = A.ATK.pierce
	var c := _centre_of(E)
	var sy := GR.shoulder(g.B).y
	return Vector2(maxf(0.0, absf(c.x - g.x) - 60.0 - at.lunge), c.y - sy).length() <= at.len * 0.9


static func _arrow(g: Dictionary, a: Dictionary, L: float) -> Array:
	var s := GR.shoulder(g.B)
	return [s, s + (a.dir as Vector2) * L]


static func _pierce(sim: Dictionary, g: Dictionary, E: Dictionary, k: float) -> Dictionary:
	var a: Dictionary = g.atk
	var at: Dictionary = A.ATK.pierce
	var T1: float = at.tele
	var TL: float = T1 - at.lock
	var J: float = T1 + at.gap
	a.t += k
	if a.t < TL or not a.has("T"):   # honing in: he tracks them, turning to face them
		if not E.is_empty():
			a.T = _centre_of(E)
		if not a.has("T"):
			_idle(sim, g)
			return { "pose": {}, "rate": 10.0 }
		g.facing = int(signf(a.T.x - g.x)) if a.T.x != g.x else g.facing
	elif not a.get("locked", false):   # the aim locks on where they were: the halo snaps tight there
		a.locked = true
		var sh := GR.shoulder(g.B)
		var dy: float = a.T.y - sh.y
		var hx := sqrt(maxf(0.0, pow(at.len * 0.85, 2.0) - dy * dy))
		var mv: float = g.facing * clampf(absf(a.T.x - sh.x) - hx, -at.back, at.lunge)
		var nx: float = _clamp_x(g, g.x + mv) - g.x
		var d: Vector2 = a.T - Vector2(sh.x + nx, sh.y)
		a.move = nx
		a.dir = d.normalized() if d.length() > 0.5 else Vector2(g.facing, 0)
		g.wheel_to += PI / 8.0
		_event(sim, "dg_lock", { "x": a.T.x, "y": a.T.y })
	var aim_at: Vector2 = _arrow(g, a, at.len)[1] if a.get("locked", false) else a.T
	var m := _aim(g, aim_at)
	if a.t < J:   # the wind-up: the blade arm hauled back behind his head, coiling tighter
		var c := _ease(minf(1.0, a.t / 27.0))
		var coil := _ease(clampf((a.t - 27.0) / (T1 - 27.0), 0.0, 1.0))
		var tr := 0.025 * coil * sin(a.t * 0.68)
		var ck := 2.5 + 0.22 * coil
		return { "pose": { "tl": m.tl - 0.5 * c - 0.12 * coil, "hd": m.hd + 0.15 * c, "fa1": -0.12 + (ck - g.pose.tl + 0.12) * c + tr,
			"fa2": -0.25 + (wrapf(m.w - ck, -PI, PI) + 0.25) * c, "ba1": (m.w - g.pose.tl + 0.15) * c, "ba2": -0.15 * c,
			"hip": m.hip - 7.0 * c - 4.0 * coil, "ffx": 22.0 + 14.0 * c, "bfx": -24.0 - 16.0 * c - 4.0 * coil }, "rate": 24.0 }
	if not a.get("fired", false):   # the flash: no in-between frames, he's stepped in with the arm out straight
		a.fired = true
		g.x = _clamp_x(g, g.x + a.move)
		if g.pose.fa1 > PI:
			g.pose.fa1 -= TAU
		for it in 3:
			var p := _thrust(g, a, at)
			for q in p:
				g.pose[q] = p[q]
			g.B = GR.build(g)
		a.w_hit = _aim(g, _arrow(g, a, at.len)[1]).w
		var ar := _arrow(g, a, at.len)
		_event(sim, "dg_boom", { "x": ar[0].x, "y": ar[0].y, "dx": a.dir.x, "dy": a.dir.y, "len": at.len })
	var live: bool = a.t <= J + at.live and not a.hit
	a.live = live
	if live and not E.is_empty() and _open(E):
		var sh := Rig.hurt_shapes(E.R)
		var ar := _arrow(g, a, at.len)
		var d := 30.0
		while d <= at.len and not a.hit:
			var pt: Vector2 = ar[0] + (a.dir as Vector2) * d
			if Rig.hurt_hit(sh, pt, at.width):
				a.hit = true
				a.live = false
				_skewer(sim, g, a, E, pt)
			d += 8.0
	if a.has("pin0"):   # skewered: lifted over his head, held, then slammed down to a dead stop
		var t: float = a.t - a.pin0
		var t1: float = at.lift
		var t2: float = t1 + at.hold
		var t3: float = t2 + at.slam
		var t4: float = t3 + at.snap
		var UP := -2.95
		var STOP := -2.0
		if t < t1:
			var s := _ease(t / t1)
			var w: float = a.w0 + (UP - a.w0) * s
			return { "pose": { "tl": a.tl0 * (1.0 - s) - 0.12 * s, "hd": -0.35 * s, "fa1": w - g.pose.tl, "fa2": -0.1, "ba1": 0.6, "ba2": -0.6,
				"hip": 54.0 + 9.0 * s, "ffx": 34.0, "bfx": -30.0 }, "rate": 30.0 }
		if t < t2:
			var tr := 0.03 * sin(a.t * 0.78)
			return { "pose": { "tl": -0.12, "hd": -0.4, "fa1": UP + tr - g.pose.tl, "fa2": -0.1, "ba1": 0.6, "ba2": -0.6, "hip": 63.0,
				"ffx": 34.0, "bfx": -30.0 }, "rate": 24.0 }
		if t < t3:
			var e: float = (t - t2) / at.slam
			var s := e * e
			var w: float = UP + (STOP - UP) * s
			return { "pose": { "tl": -0.12 + 0.4 * s, "hd": -0.4 + 0.45 * s, "fa1": w - g.pose.tl, "fa2": -0.1, "ba1": 0.6 - 0.9 * s, "ba2": -0.6,
				"hip": 63.0 - 9.0 * s, "ffx": 34.0 + 10.0 * s, "bfx": -30.0 - 6.0 * s }, "rate": 70.0 }
		if g.pin >= 0:
			_unpin(sim, g, true)   # the snap: they fly off the blade with everything it had
		if t < t4:
			var kk: float = (t - t3) / at.snap
			var j := 0.16 * sin(kk * PI * 3.0) * (1.0 - kk)
			return { "pose": { "tl": 0.28 + 0.12 * (1.0 - kk), "hd": 0.05, "fa1": STOP + j - g.pose.tl, "fa2": -0.1, "ba1": -0.3, "ba2": -0.6,
				"hip": 54.0, "ffx": 44.0, "bfx": -36.0 }, "rate": 60.0 }
		if t >= t4 + 27.0:
			_idle(sim, g)
		return { "pose": {}, "rate": 4.0 }
	if a.t < J + at.miss:   # a miss: he stays in the jab a moment
		return { "pose": _thrust(g, a, at), "rate": 60.0 }
	a.live = false
	if a.t >= J + at.miss + at.rec:
		_idle(sim, g)
	return { "pose": {}, "rate": 5.0 }


static func _thrust(g: Dictionary, a: Dictionary, at: Dictionary) -> Dictionary:
	var mm := _aim(g, _arrow(g, a, at.len)[1])
	return { "tl": mm.tl - 0.05, "hd": mm.hd + 0.05, "fa1": mm.w - g.pose.tl, "fa2": 0.0, "ba1": 1.4, "ba2": -0.65, "hip": mm.hip - 8.0,
		"ffx": 50.0, "bfx": -40.0 }


static func _skewer(sim: Dictionary, g: Dictionary, a: Dictionary, f: Dictionary, pt: Vector2) -> void:
	if _parried(sim, g, f, pt):
		return
	var at: Dictionary = A.ATK.pierce
	g.pose.fa1 = a.w_hit - g.pose.tl
	g.pose.fa2 = 0.0
	var dmg := snappedf(float(at.dmg) + _wpn_bonus(sim, g), 0.1)
	f.damage = minf(Ragdoll.cap(f), f.damage + dmg)
	g.cracks = 0
	f.merge({ "st": "hitstun", "st_t": 0, "move": "", "slide_hold": false, "push_arm": "fa", "dash_t": 0, "flip": 0,
		"fastfall": false, "carry": false, "parry_t": 0, "chain": 0, "hit": [], "confirm": 0, "float_t": 0 }, true)
	f.stun = 9999
	f.hurt = 9999
	f.hurt_n = 30
	f.hurt_kind = 2
	f.lock_by = -1
	g.pin = f.id
	a.pin0 = a.t
	a.w0 = a.w_hit
	a.tl0 = g.pose.tl
	_event(sim, "dg_hit", { "to": f.id, "x": pt.x, "y": pt.y, "dir": g.facing, "dmg": dmg, "kill": true, "move": "pierce",
		"damage": f.damage, "skewer": true })


## carried on the blade: their middle on the blade, held still, never through the floor
static func _hold_pin(sim: Dictionary, g: Dictionary) -> void:
	var f: Dictionary = sim.fighters[g.pin]
	if f.st != "hitstun":
		g.pin = -1
		return
	var b: Vector2 = (g.B.fa_lo as Transform2D) * Vector2(7.6, 92)
	f.x = b.x
	f.y = minf(b.y + 50.0, g.floor - 2.0)
	f.vx = 0.0
	f.vy = 0.0
	f.ground = false
	f.stun = maxi(f.stun, 2)
	f.R = preload("res://characters/fighter/body.gd").build_rig(f)


static func _unpin(sim: Dictionary, g: Dictionary, slam: bool) -> void:
	var f: Dictionary = sim.fighters[g.pin]
	g.pin = -1
	var at: Dictionary = A.ATK.pierce
	var ls := Ragdoll.launch_scale(f.damage, Ragdoll.cap(f))
	f.hurt = 0
	if slam:
		var kls := Ragdoll.kill_scale(f.damage, Ragdoll.cap(f))
		Ragdoll.start(sim, f, g.facing * at.kb * kls, at.down * kls, g.facing * 14.0, Ragdoll.rag_time(f.damage, Ragdoll.cap(f)), false)
		g.slam = { "id": f.id, "t": 0 }
	else:
		f.stun = 20


## thrown off the blade: hitting the floor hurts again, a crown of ink, and they rebound on
static func _slam_watch(sim: Dictionary, g: Dictionary) -> void:
	var w: Dictionary = g.slam
	w.t += 1
	var f: Dictionary = sim.fighters[w.id]
	if f.st != "ragdoll" or w.t > 72:
		g.slam = {}
		return
	if f.rag.get("floor_n", 0) <= 0:
		return
	g.slam = {}
	var at: Dictionary = A.ATK.pierce
	var ls := Ragdoll.launch_scale(f.damage, Ragdoll.cap(f))
	var dmg := snappedf(float(at.impact) + _wpn_bonus(sim, g), 0.1)
	f.damage = minf(Ragdoll.cap(f), f.damage + dmg)
	var up := Vector2(0.0, -at.bounce * (0.75 + 0.25 * ls))
	var v: Array = f.rag.v
	for i in v.size():
		v[i] = Vector2(v[i].x * at.carry, minf(v[i].y, 0.0)) + up
	f.rag.phase = "air"
	f.rag.still = 0
	var c := _centre_of(f)
	_event(sim, "dg_crown", { "x": c.x, "y": g.floor, "dmg": dmg, "to": f.id, "damage": f.damage })


# ---- NEW: the Wheel of Judgement

static func _wheel(sim: Dictionary, g: Dictionary, E: Dictionary, k: float) -> Dictionary:
	var a: Dictionary = g.atk
	var at: Dictionary = A.ATK.wheel
	a.t += k
	var P: Array = A.POSE.wheel
	if a.t < at.tele:
		if not E.is_empty():
			g.facing = int(signf(E.x - g.x)) if E.x != g.x else g.facing
		return { "pose": P[0], "rate": 14.0 }
	if not a.get("thrown", false):
		a.thrown = true
		var from: Vector2 = g.B.wheel
		var to_y: float = g.floor - 70.0
		if not E.is_empty():
			to_y = clampf(_centre_of(E).y, g.floor - 300.0, g.floor - 40.0)
		g.disc = { "p": from, "from": from, "to": Vector2(_clamp_x(g, g.x + g.facing * at.reach), to_y), "t": 0.0, "back": false,
			"hit": false, "rot": g.wheel_rot }
		_event(sim, "dg_throw", { "x": from.x, "y": from.y })
	if not g.disc.is_empty():   # he holds the throw, watching it, till it's home
		return { "pose": P[1], "rate": 20.0 }
	if not a.has("caught"):
		a.caught = a.t
	if a.t - a.caught >= at.rec:
		_idle(sim, g)
	return { "pose": {}, "rate": 6.0 }


static func _disc_step(sim: Dictionary, g: Dictionary, E: Dictionary, k: float) -> void:
	var d: Dictionary = g.disc
	var at: Dictionary = A.ATK.wheel
	d.t += k
	d.rot += 0.45 * k * (1.0 if (d.to.x - d.from.x) >= 0.0 else -1.0)
	if not d.back:
		var e := minf(1.0, d.t / at.out)
		var s := 1.0 - (1.0 - e) * (1.0 - e)   # flies out fast, slowing at the far end
		d.p = (d.from as Vector2).lerp(d.to, s) + Vector2(0, -60.0 * sin(PI * e))
		if e >= 1.0:
			d.back = true
			d.t = 0.0
			d.from2 = d.p
	else:
		var home: Vector2 = g.B.wheel
		var e := minf(1.0, d.t / at.back)
		var s := e * e
		d.p = (d.from2 as Vector2).lerp(home, s) + Vector2(0, 40.0 * sin(PI * e))
		if e >= 1.0:
			g.disc = {}
			g.wheel_rot = d.rot
			g.wheel_to = d.rot
			_event(sim, "dg_catch")
			return
	if not d.hit and not E.is_empty() and _open(E):
		if Rig.hurt_hit(Rig.hurt_shapes(E.R), d.p, at.r):
			d.hit = true
			if _parried(sim, g, E, d.p):
				if not g.disc.is_empty() and not d.back:   # knocked back to him at once
					d.back = true
					d.t = 0.0
					d.from2 = d.p
			else:
				_hit_fighter(sim, g, E, "wheel", d.p)


# ================================================================ taking hits

## a fighter's attack lands on him: his share of the damage (capped by his armour), barely shoved, never stunned. Worn
## down to WEAK% (or broken), kill blows finally send him flying
static func take_hit(sim: Dictionary, a: Dictionary, pt: Vector2, dmg: float) -> void:
	var g: Dictionary = sim.dg
	var mv: Dictionary = Moves.MOVES[a.move]
	var kd: int = a.facing
	a.mhit.append(ID)
	a.vx *= 0.3
	var broken: bool = g.st == "broken"
	var before: float = g.damage
	var take := dmg if broken else minf(A.HIT_CAP, snappedf(dmg * A.TAKE, 0.1))
	g.damage = minf(A.MAX, g.damage + take)
	g.shudder = 8.0
	var kill: bool = mv.get("kill", false)
	if a.st == "attack":
		a.confirm = State.F_CONFIRM
	var launch := Vector2.ZERO
	if kill and (before >= A.WEAK or broken):
		var share: float = A.LAUNCH[0] if broken and before < A.WEAK else A.LAUNCH[0] + (A.LAUNCH[1] - A.LAUNCH[0]) * clampf((before - A.WEAK) / maxf(1.0, A.MAX - A.WEAK), 0.0, 1.0)
		var ls := (1.0 + 1.755 * pow(minf(1.0, g.damage / A.MAX), 1.1)) * share
		if g.pin >= 0:
			_unpin(sim, g, false)
		g.disc = {}
		g.st = "rag"
		g.rag = { "t": 0, "left": int(60.0 * (0.2 + 1.3 * pow(minf(1.0, g.damage / A.MAX), 1.2)) * 1.1), "av": -kd * g.facing * 3.5 / 60.0, "ground": false }
		g.vx = kd * mv.kb * ls * 1.6
		g.vy = -maxf(260.0, mv.pop) * ls
		launch = Vector2(g.vx, g.vy)
		g.label_t = 0.0
	else:
		g.x = _clamp_x(g, g.x + kd * mv.kb * A.PUSH * 0.1)
		if kill:
			_say(g, "unshaken", 54)
	sim.events.append({ "type": "hit", "f": ID, "by": a.id, "x": pt.x, "y": pt.y, "move": a.move, "kill": kill, "dmg": take,
		"damage": g.damage, "combo": 0, "dir": kd, "launch": launch, "weight": int(mv.get("weight", 0)) })


## his regen: every REGEN_EVERY frames he heals REGEN%; the wheel snaps a full turn backwards
static func _regen(sim: Dictionary, g: Dictionary) -> void:
	g.regen_t += 1
	if g.regen_t < A.REGEN_EVERY:
		return
	g.regen_t = 0
	if g.damage <= 0.0 or g.st == "broken":
		return
	g.damage = maxf(0.0, snappedf(g.damage - A.REGEN, 0.1))
	g.regen_fx = 0.0
	g.wheel_to -= TAU
	_event(sim, "dg_regen")


# ---- NEW: Ascension

static func _ascend(sim: Dictionary, g: Dictionary) -> void:
	g.ascended = true
	g.ascending = true
	g.roared = false
	g.st = "roar"
	g.t = 0.0
	g.wheel_to += TAU * 2.0
	_say(g, "the General ascends", 100)
	_event(sim, "dg_ascend")


## the ascension roar: anyone near is thrown back off him (no damage)
static func _ascend_blast(sim: Dictionary, g: Dictionary, E: Dictionary) -> void:
	_event(sim, "dg_roar", { "x": g.B.centre.x, "y": g.B.centre.y })
	if E.is_empty() or not _open(E):
		return
	var c := _centre_of(E)
	if c.distance_to(g.B.centre) > A.ASCEND_R:
		return
	var dir: int = int(signf(E.x - g.x)) if E.x != g.x else g.facing
	E.merge({ "st": "hitstun", "st_t": 0, "move": "", "slide_hold": false, "dash_t": 0, "flip": 0, "fastfall": false, "parry_t": 0,
		"chain": 0, "hit": [], "confirm": 0, "float_t": 0 }, true)
	E.stun = 24
	E.vx = dir * A.ASCEND_KB
	E.vy = -A.ASCEND_POP
	E.ground = false
	E.knocked = true
	E.hurt_kind = 1


# ================================================================ his ragdoll and his fall

## worn down and sent flying: one heavy body that tumbles, bounces off the floor and walls and gets up. True when he fell
static func _rag_step(sim: Dictionary, g: Dictionary, map: Dictionary) -> bool:
	var r: Dictionary = g.rag
	r.t += 1
	r.left -= 1
	g.vy = minf(1600.0, g.vy + GRAV * DT)
	g.x += g.vx * DT
	g.y += g.vy * DT
	g.rot += r.av
	var c := Vector2(g.x, g.y - 160.0)
	var rad := A.RAD
	var over: bool = c.x >= g.x0 - 70.0 and c.x <= g.x1 + 80.0
	if over and c.y + rad > g.floor and c.y < g.floor + 40.0 and g.vy > 0.0:
		g.y -= c.y + rad - g.floor
		if g.vy > 320.0:
			g.vy *= -0.35
			r.av *= 0.5
			_event(sim, "dg_bounce", { "x": c.x, "y": g.floor })
		else:
			g.vy = 0.0
			r.ground = true
		g.vx *= 0.75
	if c.x + rad > g.x1 + 80.0 and c.y > g.floor - 1400.0 and g.x1 + 80.0 < Stage.get_map(sim.map_id).blocks[0][2]:
		g.x -= c.x + rad - (g.x1 + 80.0)
		if g.vx > 0.0:
			g.vx *= -0.55
			_event(sim, "dg_bounce", { "x": g.x1 + 80.0, "y": c.y })
	if r.ground:
		g.vx = maxf(0.0, g.vx - 900.0 * DT) if g.vx > 0.0 else minf(0.0, g.vx + 900.0 * DT)
		if not over:
			r.ground = false
		var flat := roundf((g.rot - PI / 2.0) / PI) * PI + PI / 2.0
		g.rot += (flat - g.rot) * (1.0 - exp(-10.0 * DT))
		r.av = 0.0
		if r.left <= 0:
			g.st = "getup"
			g.t = 0.0
			g.gy0 = g.y
			g.rot0 = g.rot
	if Stage.off_screen(map, c):
		_fall(sim, g)
		return true
	return false


## knocked off the screen: he falls, and his owner drops back into the round
static func _fall(sim: Dictionary, g: Dictionary) -> void:
	if g.pin >= 0:
		_unpin(sim, g, false)
	var c: Vector2 = g.B.centre if not g.B.is_empty() else Vector2(g.x, g.y - 160.0)
	_event(sim, "dg_falls", { "x": c.x, "y": c.y, "owner": g.owner })
	var o: Dictionary = sim.fighters[g.owner]
	if o.st == "dead":
		o.dead = 1   # back in next frame
	sim.dg = {}
