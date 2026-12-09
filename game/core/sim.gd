extends RefCounted
## The game itself: one plain Dictionary holding everything that can affect the outcome (fighters, frame, rng), stepped in fixed
## 1/60 s frames from one input packet per fighter. Given the same state and the same packets it always does exactly the same
## thing, which is what rollback netcode is built on: save() / restore() / checksum() are all it needs.
## sim.events lists what happened this frame (hits, jumps, KOs...) for the views and sounds; it is output, not state.

const Fighter = preload("res://characters/fighter/fighter.gd")
const Combat = preload("res://hitboxes/combat.gd")
const Stage = preload("res://stages/stage.gd")
const Effects = preload("res://cards/effects.gd")
const General = preload("res://companions/general/general.gd")

const SEED := 0x2F6E2B1


static func create(map_id := "practice", players := 2, seed := SEED) -> Dictionary:
	var map := Stage.get_map(map_id)
	var s := { "frame": 0, "rng": seed if seed != 0 else SEED, "map_id": map_id, "fighters": [], "events": [] }
	for i in players:
		s.fighters.append(Fighter.create(i, map))
	Effects.init(s)
	return s


static func step(s: Dictionary, inputs: Array) -> void:
	s.frame += 1
	s.events = []
	for i in s.fighters.size():
		Fighter.step(s, s.fighters[i], inputs[i] if i < inputs.size() else PackedInt32Array([0, 0, 0, 0]))
	General.step(s)   # the Divine General, while he's in play (companions/general/)
	Combat.resolve(s)
	Effects.step(s)   # what weapon modifiers leave running: echoes, ghost swings, bleeding, puddles, shockwaves
	for f in s.fighters:
		keep_out_of_solids(s, f)


## the safety net: anything that ends up inside solid ground (a bad angle, a glitch) is pushed out the nearest way: up onto its
## top, or out through an open side a little each frame. Feet are what's checked, or a ragdoll's middle.
static func keep_out_of_solids(s: Dictionary, f: Dictionary) -> void:
	if f.st == "dead" or f.R.is_empty():
		return
	var map := Stage.get_map(s.map_id)
	var rag: bool = f.st == "ragdoll"
	var p: Vector2 = f.R.centre if rag else Vector2(f.x, f.y)
	var margin := 16.0 if rag else 2.0
	for b in map.blocks:
		if p.x <= b[0] or p.x >= b[2] or p.y <= b[1] + margin or p.y >= b[3]:
			continue
		# the nearest way out that isn't into another block: up onto its top, or out of a side
		var up: float = p.y - b[1] if not Stage.solid_at(map, Vector2(p.x, b[1] - 1.0)) else INF
		var left: float = p.x - b[0] if not Stage.solid_at(map, Vector2(b[0] - 1.0, p.y)) else INF
		var right: float = b[2] - p.x if not Stage.solid_at(map, Vector2(b[2] + 1.0, p.y)) else INF
		if left < up and left <= right:
			f.x -= minf(left + 2.0, 10.0)
			f.vx = minf(f.vx, 0.0)
		elif right < up:
			f.x += minf(right + 2.0, 10.0)
			f.vx = maxf(f.vx, 0.0)
		elif rag:
			f.y -= up - margin
			f.vy = minf(f.vy, 0.0)
		else:
			f.y = b[1]
			f.vy = minf(f.vy, 0.0)
			f.ground = true
		f.R = Fighter.build_rig(f)
		return


static func save(s: Dictionary) -> Dictionary:
	return s.duplicate(true)


static func restore(s: Dictionary, saved: Dictionary) -> void:
	var c := saved.duplicate(true)
	s.clear()
	s.merge(c)


## a fingerprint of the whole game state (events left out: they're output)
static func checksum(s: Dictionary) -> String:
	var copy := s.duplicate()
	copy.erase("events")
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	ctx.update(var_to_bytes(copy))
	return ctx.finish().hex_encode()
