extends RefCounted
## The fling (Ray, 2026-12-10): a kill blow sends the body's centre flying as one ball, like Smash or Brawlhalla: a straight
## line out that bends late (light gravity at launch, building back), bouncing off floors, walls and ceilings and keeping
## its speed. The skeleton (ragdoll.gd) hangs off the ball: its limbs flop round it, but the ball decides where the body goes.
## How hard it flies and bounces grows with damage up to `full` (max damage - 50); at full damage and past it no stage can
## stop it: every bounce leaves the surface at least min_out fast (and min_run sideways off a floor). How long it lasts is
## the ragdoll's (by damage only). Below that it bounces less each time and, once it's rolling slowly on a floor, hands back to the skeleton,
## which lands and gets up. Sim state (g.fl in f.rag): saved, restored, hashed.

const T = preload("res://core/tuning.gd")
const Stage = preload("res://stages/stage.gd")

## Ray tunes these. Each pair: [at 0% damage, at full damage]; past full (the last 50%) the "over" value is reached at max.
const FLING := {
	"r": 18.0,                    # px: the ball's radius (the torso)
	"sub": 8,                     # sub-steps per frame (fast flights never pass through a platform)
	"e_floor": [0.35, 0.85, 0.96],   # share of its speed into a floor or ceiling it bounces back with
	"e_wall": [0.35, 0.9, 0.97],     # ...into a wall
	"keep": [0.6, 0.97, 0.99],       # share of its speed along the surface kept through a bounce
	"grav": [1.0, 0.5, 0.3],         # gravity at launch (share of the usual)...
	"grav_ramp": 0.7,                # ...back to full over this many seconds
	"min_out": [0.0, 1150.0, 1700.0],   # px/s off any surface (full damage and past it only)
	"min_run": [0.0, 1050.0, 1600.0],   # px/s sideways off a floor (full damage and past it only)
	"release": 280.0,             # px/s: below this, touching a floor, it's the skeleton's again (below full damage)
	"pin_below": 50.0,            # % damage: a hard hit into a wall pins the body there below this (the skeleton does it)
	"pin_v": 600.0,               # px/s into the wall for a pin
	"down_from": 0.66,            # share of full: a knockdown flings only from here (else it falls flat as always)
	"debris_v": 260.0,            # px/s: an impact this hard throws debris
}


## a FLING value: u = damage / full (0..1), o = how far into the last 50% (0..1)
static func val(key: String, u: float, o: float) -> float:
	var r: Array = FLING[key]
	return lerpf(float(r[0]), float(r[1]), u) if o <= 0.0 else lerpf(float(r[1]), float(r[2]), o)


## start: the ball at the body's centre with its launch speed
static func start(g: Dictionary, c: Vector2, v: Vector2, damage: float, full: float, cap: float, down: bool) -> void:
	var u := clampf(damage / full, 0.0, 1.0)
	var o := clampf((damage - full) / maxf(1.0, cap - full), 0.0, 1.0)
	var on := not down or u >= float(FLING.down_from)
	g.fl = { "on": on, "c": c, "v": v, "u": u, "o": o, "endless": damage >= full - 0.001,
		"dir": 1 if v.x > 0.0 else -1, "pin_ok": damage < float(FLING.pin_below) and not down }


## one frame of the ball. Returns the hardest impact { at, n, v, vt } (or {}), for debris
static func step(sim: Dictionary, g: Dictionary, map: Dictionary, t: int) -> Dictionary:
	var fl: Dictionary = g.fl
	var u: float = fl.u
	var o: float = fl.o
	var n_sub: int = FLING.sub
	var h := T.DT / n_sub
	var ramp := clampf(t * T.DT / float(FLING.grav_ramp), 0.0, 1.0)
	var gk := lerpf(val("grav", u, o), 1.0, ramp * ramp)
	var r: float = FLING.r
	var c: Vector2 = fl.c
	var v: Vector2 = fl.v
	var best := {}
	var on_floor := false
	for s in n_sub:
		v.y = minf(v.y + T.GRAVITY * gk * h, 2600.0)
		var was := c
		c += v * h
		var hit := _collide(map, c, was, r)
		if hit.is_empty():
			continue
		c = hit.c
		var n: Vector2 = hit.n
		var into := -v.dot(n)
		if into <= 0.0:
			continue
		if n.y < -0.5:
			on_floor = true
		var wall := absf(n.x) > 0.5
		if wall and fl.pin_ok and into > float(FLING.pin_v):   # a light body pinned flat on the wall: the skeleton does that
			fl.on = false
			fl.c = c
			fl.v = v
			return { "pin": n, "at": c - n * r, "n": n, "v": into, "vt": Vector2.ZERO }
		var e := val("e_wall", u, o) if wall else val("e_floor", u, o)
		var vt := (v + n * into) * val("keep", u, o)
		var out := e * into
		if fl.endless:
			out = maxf(out, val("min_out", u, o))
		v = vt + n * out
		if fl.endless and n.y < -0.5:   # off a floor: keep going the way it was, never bouncing on the spot
			var run := val("min_run", u, o)
			if absf(v.x) < run:
				v.x = (signf(v.x) if absf(v.x) > 1.0 else float(fl.dir)) * run
		if absf(v.x) > 1.0:
			fl.dir = 1 if v.x > 0.0 else -1
		if into > float(FLING.debris_v) and (best.is_empty() or into > best.v):
			best = { "at": c - n * r, "n": n, "v": into, "vt": vt }
	fl.c = c
	fl.v = v
	if on_floor and not fl.endless and v.length() < float(FLING.release):
		fl.on = false   # rolling to a stop: the skeleton lands it
	return best


## the ball against the stage's blocks (all faces) and platforms (from above): { c, n } or {}
static func _collide(map: Dictionary, q: Vector2, was: Vector2, r: float) -> Dictionary:
	var out := {}
	for b in map.blocks:
		var ex0: float = b[0] - r
		var ey0: float = b[1] - r
		var ex1: float = b[2] + r
		var ey1: float = b[3] + r
		if q.x <= ex0 or q.x >= ex1 or q.y <= ey0 or q.y >= ey1:
			continue
		var side := -1
		if was.y <= ey0 + 0.01:
			side = 0
		elif was.y >= ey1 - 0.01:
			side = 1
		elif was.x <= ex0 + 0.01:
			side = 2
		elif was.x >= ex1 - 0.01:
			side = 3
		else:   # (already inside: out the nearest face)
			var pens := [q.y - ey0, ey1 - q.y, q.x - ex0, ex1 - q.x]
			side = pens.find(pens.min())
		if side == 0:
			q.y = ey0
			out = { "c": q, "n": Vector2(0, -1) }
		elif side == 1:
			q.y = ey1
			out = { "c": q, "n": Vector2(0, 1) }
		elif side == 2:
			q.x = ex0
			out = { "c": q, "n": Vector2(-1, 0) }
		else:
			q.x = ex1
			out = { "c": q, "n": Vector2(1, 0) }
	for pl in map.platforms:
		if q.x >= pl[0] and q.x <= pl[1] and was.y + r <= pl[2] + 0.01 and q.y + r > pl[2]:
			q.y = pl[2] - r
			out = { "c": q, "n": Vector2(0, -1) }
	return out
