extends RefCounted
## Knock-outs and respawning.

const T = preload("res://core/tuning.gd")
const Poses = preload("res://animations/poses.gd")
const State = preload("res://characters/fighter/state.gd")
const Body = preload("res://characters/fighter/body.gd")


static func ko(sim: Dictionary, f: Dictionary) -> void:
	var c: Vector2 = f.R.centre if f.R.has("centre") else Vector2(f.x, f.y - 50.0)
	var benched: bool = sim.get("dg", {}).get("owner", -1) == f.id   # the Divine General's owner, sent off by his landing
	if not benched:
		State.event(sim, "ko", f, { "at": c, "damage": f.damage })
	preload("res://weapons/sword/impale.gd").clear(sim, f)
	f.st = "dead"
	f.dead = f.respawn
	f.rag = {}
	f.hit = []
	f.vx = 0.0
	f.vy = 0.0
	if f.dead <= 0 and not benched:   # (his owner sits out until he falls: fighter.gd)
		respawn(sim, f)


static func respawn(sim: Dictionary, f: Dictionary) -> void:
	f.merge({ "x": f.home[0], "y": f.home[1], "vx": 0.0, "vy": 0.0, "ground": false, "st": "free", "st_t": 0, "move": "",
		"rot": 0.0, "stretch": 1.0, "flip": 0, "wall_t": 0.0, "wall_slide": false, "wall_touch": false, "wall_sq": 0, "wall_kick": 0, "carry": false, "rag": {},
		"dead": 0, "damage": 0.0, "bleed": 0, "snipe": {}, "stun": 0, "hurt": 0, "parry_t": 0, "combo": 0, "knocked": false, "fastfall": false, "drop": 0,
		"slide_hold": false, "slide_k": 0.0, "chain": 0, "arc": 1.0, "drift": 0.0, "leap": 99, "jumps": T.AIR_JUMPS, "airdashes": T.AIR_DASHES,
		"cds": {}, "sw": 0.0, "tw": 1.0, "sw_prev": 0.0, "tw_prev": 1.0, "sl": 1.0, "sl_prev": 1.0, "fling": {}, "pin_off": Vector2.ZERO, "mgrip": [] }, true)
	preload("res://weapons/sword/impale.gd").clear(sim, f)
	f.pose = Poses.air(1.0, 0.0, 0.0)
	f.R = Body.build_rig(f)
	f.R_prev = f.R
	State.event(sim, "respawn", f)
