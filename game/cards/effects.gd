extends RefCounted
## Weapon modifiers in the sim, ported from the prototype's wpnHit / WEAPON_FX / wpnWorldStep. A fighter holding a weapon card
## has its copy's totals in f.wst (cards/mods.gd stats(): dmg, the common stat %s, has = the special modifiers). Rollback-ready:
## everything lasting lives in the sim (sim.wfx, the fighter's own fields), counts in frames, and chance uses the sim's rng.
##   stats    Light: run speed · Quick: wind-ups run faster · Steady: shorter recovery after a miss · Long: the blade's reach
##   on a hit Keen, Executioner, Opener, Riposte, Momentum, Skyborne scale the damage; Heavy (and Rending on a kill blow) the
##            knockback; Dazing the stun; Life Steal heals; Bleeding Ink, Echo, Splash, Ink Pool, Thunderclap leave effects
##   parries  Guard Breaker goes through one (every 5 s); Mirror sends the blocked hit's damage back
##   KO       Anchor: the first launch off the screen each round stops dead instead
##   swings   Phantom: a ghost of each swing strikes again 0.3 s later for half damage
## The view reads sim.wfx (cards/effects_view.gd) and the "proc" / "wdmg" events (labels and damage numbers).

const T = preload("res://core/tuning.gd")
const Mods = preload("res://cards/mods.gd")
const Moves = preload("res://weapons/fists/moves.gd")
const Rig = preload("res://characters/rig.gd")
const Stage = preload("res://stages/stage.gd")
const Ragdoll = preload("res://animations/ragdoll.gd")
const State = preload("res://characters/fighter/state.gd")

const FATE := ["keen", "heavy", "lifesteal", "executioner", "momentum", "skyborne", "bleed", "dazing", "echo", "rending", "splash",
	"inkpool", "thunderclap"]
const OPENER := 180        # frames without landing a hit before Opener doubles the next
const RIPOSTE := 60        # frames after a parry that Riposte lasts
const ECHO_DELAY := 8      # the echo strikes this long after the hit
const GUARD_BREAK_CD := 300
const BLEED := 180         # Bleeding Ink: frames of +1% a second
const DAZE := 9            # Dazing: extra stun frames
const POOL := 240          # Ink Pool: how long a puddle lasts
const POOL_R := 80.0       # its half width
const POOL_SLOW := 0.6     # run speed in one
const SPLASH := 3.0        # Splash: damage to anyone else within SPLASH_R
const SPLASH_R := 170.0
const WAVE_SPEED := 1050.0 # Thunderclap: the crests' speed along the floor, their life, damage and pop
const WAVE_LIFE := 30
const WAVE_DMG := 4.0
const WAVE_POP := 320.0
const WAVE_STUN := 21
const GHOST := 18          # Phantom: frames before the ghost swing strikes (plus half the move's active frames)
const GHOST_FADE := 13     # frames the ghost stays drawn after it strikes


static func init(sim: Dictionary) -> void:
	sim.wfx = { "echo": [], "ghost": [], "pool": [], "wave": [] }


static func armed(f: Dictionary) -> bool:
	return f.wpn != "" and not (f.wst as Dictionary).is_empty()


static func has(f: Dictionary, key: String) -> bool:
	return armed(f) and (f.wst.has as Dictionary).has(key)


static func stat(f: Dictionary, key: String) -> float:
	return float(f.wst.get(key, 0.0)) if armed(f) else 0.0


# ---- stats

## top run speed: Light, and slowed in an Ink Pool
static func run_k(sim: Dictionary, f: Dictionary) -> float:
	var k := 1.0 + stat(f, "light") / 100.0
	if f.ground and in_pool(sim, f):
		k *= POOL_SLOW
	return k


## how fast an attack's wind-up runs: Quick (a cursed one slows it)
static func wind_k(f: Dictionary) -> float:
	return 1.0 / maxf(0.4, 1.0 - stat(f, "quick") / 100.0)


## the blade's length: Long
static func reach(f: Dictionary) -> float:
	return maxf(0.5, 1.0 + stat(f, "long") / 100.0)


## the frame a move ends on: Steady cuts the recovery after a miss
static func move_end(f: Dictionary, mv: Dictionary) -> int:
	var tot := Moves.total(mv)
	var k := maxf(0.2, 1.0 - stat(f, "steady") / 100.0)
	if k == 1.0 or not (f.mhit as Array).is_empty():
		return tot
	var act_end: int = mv.startup + mv.active
	return act_end + int(round((tot - act_end) * k))


## one frame of an attack's wind-up at Quick's speed: an extra frame now and then, or (cursed) one held; never past the
## first active frame
static func wind(f: Dictionary, mv: Dictionary) -> void:
	var k := wind_k(f)
	if k == 1.0 or f.mt >= int(mv.startup):
		return
	f.qacc += k - 1.0
	if f.qacc >= 1.0:
		f.qacc -= 1.0
		if f.mt < int(mv.startup):
			f.mt += 1
	elif f.qacc <= -1.0:
		f.mt -= 1
		f.qacc += 1.0


static func in_pool(sim: Dictionary, f: Dictionary) -> bool:
	for p in sim.wfx.pool:
		if absf(f.x - p.x) < POOL_R and absf(f.y - p.y) < 6.0:
			return true
	return false


# ---- hits

static func _hittable(o: Dictionary) -> bool:
	return not (o.st in ["ragdoll", "dead", "airdash"])


## a label over fighter f (the practice tool shows it)
static func proc(sim: Dictionary, f: Dictionary, text: String, at: Vector2) -> void:
	sim.events.append({ "type": "proc", "f": f.id, "text": text, "x": at.x, "y": at.y })


## damage straight onto o (no launch), with a number
static func add_damage(sim: Dictionary, o: Dictionary, d: float, by: int, at: Vector2) -> void:
	o.damage = minf(Ragdoll.MAX_DAMAGE, o.damage + d)
	sim.events.append({ "type": "wdmg", "f": o.id, "by": by, "dmg": d, "x": at.x, "y": at.y, "damage": o.damage })


static func _centre(o: Dictionary) -> Vector2:
	return o.R.centre if o.R.has("centre") else Vector2(o.x, o.y - 50.0)


## a's weapon hit lands on b for base damage (the move's share of the weapon's): the damage after its modifiers, the knockback
## and extra stun they give, and their side effects. -> { dmg, kb (times), stun (extra frames) }
static func on_hit(sim: Dictionary, a: Dictionary, b: Dictionary, mv: Dictionary, pt: Vector2, base: float) -> Dictionary:
	var hs: Dictionary = (a.wst.has as Dictionary).duplicate()
	var keen := stat(a, "keen")
	var heavy := stat(a, "heavy")
	var steal := stat(a, "lifesteal")
	if hs.has("fate") and Ragdoll.rand(sim) < 0.1:   # Wheel of Fate: this hit borrows a random other modifier
		var k: String = FATE[mini(FATE.size() - 1, int(Ragdoll.rand(sim) * FATE.size()))]
		match k:
			"keen":
				keen += float(Mods.MOD.keen.base)
			"heavy":
				heavy += float(Mods.MOD.heavy.base)
			"lifesteal":
				steal = minf(float(Mods.MOD.lifesteal.cap), steal + float(Mods.MOD.lifesteal.base))
			_:
				hs[k] = true
		proc(sim, a, "Wheel of Fate: " + String(Mods.MOD[k].name), pt)
	var m := 1.0 + keen / 100.0
	if hs.has("executioner") and b.damage > 100.0:
		m *= 1.25
	if hs.has("opener") and a.time - a.last_hit >= OPENER:
		m *= 2.0
	if hs.has("riposte") and a.time - a.parry_at <= RIPOSTE:
		m *= 1.5
	if hs.has("momentum"):
		m *= 1.0 + 0.5 * minf(1.0, absf(a.vx) / T.DASH_SPEED)
	if hs.has("skyborne") and not a.ground:
		m *= 1.2
	var dmg := roundf(base * m * 10.0) / 10.0
	a.last_hit = a.time
	if steal > 0.0:   # Life Steal heals your own damage
		a.damage = maxf(0.0, a.damage - dmg * steal / 100.0)
	if hs.has("bleed"):
		b.bleed = BLEED
	a.whits += 1
	if hs.has("echo") and a.whits % 3 == 0:
		sim.wfx.echo.append({ "t": ECHO_DELAY, "f": b.id, "by": a.id, "dmg": dmg, "x": pt.x, "y": pt.y })
	if hs.has("splash"):   # ink sprayed off the hit: a little to anyone else close by
		sim.events.append({ "type": "splash", "f": a.id, "x": pt.x, "y": pt.y })
		for o in sim.fighters:
			if o.id != a.id and o.id != b.id and _hittable(o) and _centre(o).distance_to(pt) < SPLASH_R:
				add_damage(sim, o, SPLASH, a.id, _centre(o))
	var kill: bool = mv.get("kill", false)
	var map := Stage.get_map(sim.map_id)
	if kill and hs.has("inkpool"):   # a puddle on the floor under them
		var fy := Stage.floor_below(map, b.x, b.y - 20.0)
		if not is_nan(fy):
			sim.wfx.pool.append({ "x": b.x, "y": fy, "t": POOL })
	if kill and hs.has("thunderclap"):   # crests racing both ways along the floor
		var fy := Stage.floor_below(map, a.x, a.y - 20.0)
		if not is_nan(fy):
			for d in [-1, 1]:
				sim.wfx.wave.append({ "x": a.x + d * 30.0, "y": fy, "dir": d, "t": 0, "by": a.id, "hit": [] })
			sim.events.append({ "type": "thunderclap", "f": a.id, "x": a.x, "y": fy })
	return { "dmg": dmg, "kb": (1.0 + heavy / 100.0) * (1.25 if kill and hs.has("rending") else 1.0), "stun": DAZE if hs.has("dazing") else 0 }


## a's attack meets b's parry: Guard Breaker goes straight through it (true), once every 5 s
static func guard_break(sim: Dictionary, a: Dictionary, pt: Vector2) -> bool:
	if not has(a, "guardbreak") or a.time < a.gb_at:
		return false
	a.gb_at = a.time + GUARD_BREAK_CD
	proc(sim, a, "Guard Breaker", pt)
	return true


## b parried a's attack (move mv): remembered for Riposte; Mirror sends its damage back
static func on_parry(sim: Dictionary, b: Dictionary, a: Dictionary, mv: Dictionary, pt: Vector2) -> void:
	b.parry_at = b.time
	if not has(b, "mirror"):
		return
	var d: float = float(mv.dmg) if mv.has("dmg") else float(a.wpn_dmg) * float(mv.get("share", 1.0 if mv.get("kill", false) else 0.5))
	add_damage(sim, a, d, b.id, _centre(a))
	proc(sim, b, "Mirror", pt)


## f is past a knock-out line: Anchor stops them dead inside the camera edge instead, once a round (true = saved)
static func anchor(sim: Dictionary, f: Dictionary, map: Dictionary) -> bool:
	if not has(f, "anchor") or f.anchor_used:
		return false
	f.anchor_used = true
	var box := Stage.camera_box(map)
	f.x = clampf(f.x, box.position.x + 70.0, box.end.x - 70.0)
	f.y = clampf(f.y, box.position.y + 140.0, box.end.y - 30.0)
	f.vx = 0.0
	f.vy = 0.0
	f.rot = 0.0
	if f.st == "ragdoll":
		f.rag = {}
	State.set_state(f, "free")
	f.ground = false
	f.knocked = false
	f.R = preload("res://characters/fighter/body.gd").build_rig(f)
	f.R_prev = f.R
	proc(sim, f, "Anchor", _centre(f))
	return true


## a weapon attack's first active frame: Phantom keeps a copy of the strike to swing again
static func on_swing(sim: Dictionary, f: Dictionary) -> void:
	if not has(f, "phantom") or f.move == "":
		return
	var mv: Dictionary = Moves.MOVES[f.move]
	if mv.has("dmg") or f.mt != int(mv.startup) or (f.hit as Array).is_empty():
		return
	var dmg := float(f.wpn_dmg) * float(mv.get("share", 1.0 if mv.get("kill", false) else 0.5))
	sim.wfx.ghost.append({ "t": GHOST + int(mv.active) / 2, "caps": (f.hit as Array).duplicate(true), "by": f.id, "dmg": dmg / 2.0 })


static func _caps_hit(caps: Array, o: Dictionary):
	var shapes := Rig.hurt_shapes(o.R)
	for c in caps:
		var p0: Vector2 = c[0]
		var p1: Vector2 = c[1]
		var n := maxi(1, ceili(p0.distance_to(p1) / 3.0))
		for i in n + 1:
			var q := p0.lerp(p1, float(i) / n)
			if Rig.hurt_hit(shapes, q, c[2]):
				return q
	return null


# ---- every frame: echoes, ghost swings, bleeding, puddles, shockwaves

static func step(sim: Dictionary) -> void:
	if not sim.has("wfx"):
		init(sim)
	var W: Dictionary = sim.wfx
	for i in range(W.echo.size() - 1, -1, -1):
		var e: Dictionary = W.echo[i]
		e.t -= 1
		if e.t <= 0:
			var o: Dictionary = sim.fighters[e.f]
			if o.st != "dead":
				add_damage(sim, o, e.dmg, e.by, Vector2(e.x, e.y))
				proc(sim, sim.fighters[e.by], "Echo", Vector2(e.x, e.y))
			W.echo.remove_at(i)
	for i in range(W.ghost.size() - 1, -1, -1):
		var g: Dictionary = W.ghost[i]
		g.t -= 1
		if g.t == 0:   # the ghost swing: half damage to anyone in it now
			for o in sim.fighters:
				if o.id != g.by and _hittable(o) and o.R.has("centre"):
					var q = _caps_hit(g.caps, o)
					if q != null:
						add_damage(sim, o, g.dmg, g.by, q)
			sim.events.append({ "type": "phantom", "f": g.by })
		if g.t < -GHOST_FADE:
			W.ghost.remove_at(i)
	for f in sim.fighters:   # Bleeding Ink: +1% a second
		if f.bleed > 0:
			f.bleed -= 1
			if f.st != "dead":
				f.damage = minf(Ragdoll.MAX_DAMAGE, f.damage + 1.0 / 60.0)
	for i in range(W.pool.size() - 1, -1, -1):
		W.pool[i].t -= 1
		if W.pool[i].t <= 0:
			W.pool.remove_at(i)
	var map := Stage.get_map(sim.map_id)
	for i in range(W.wave.size() - 1, -1, -1):   # Thunderclap: 4% and a pop to anyone on the floor a crest passes
		var w: Dictionary = W.wave[i]
		w.t += 1
		w.x += w.dir * WAVE_SPEED * T.DT
		for o in sim.fighters:
			if o.id != w.by and not (o.id in w.hit) and _hittable(o) and o.ground and absf(o.x - w.x) < 30.0 and absf(o.y - w.y) < 8.0:
				w.hit.append(o.id)
				add_damage(sim, o, WAVE_DMG, w.by, Vector2(o.x, w.y - 30.0))
				o.merge({ "st": "hitstun", "st_t": 0, "move": "", "slide_hold": false, "push_arm": "fa", "dash_t": 0, "flip": 0,
					"fastfall": false, "carry": false, "parry_t": 0, "chain": 0, "hit": [], "confirm": 0, "float_t": 0 }, true)
				o.stun = WAVE_STUN
				o.hurt = State.HURT_FRAMES
				o.hurt_n = o.hurt
				o.hurt_kind = 1
				o.knocked = true
				o.vy = -WAVE_POP
				o.ground = false
		if w.t > WAVE_LIFE or is_nan(Stage.floor_at(map, w.x, w.y, 2.0)):
			W.wave.remove_at(i)
