extends RefCounted
## The fling (Ray, 2026-12-10): a kill blow tosses the body by its **momentum**, a number for how fast it's being thrown
## round. It starts at the launch's speed (kill blows launch harder the more damage: Ragdoll.kill_scale) and dies away over
## time. The body's centre flies as one ball at that speed; a surface it runs into flips its direction (mirrored off the
## surface, like a real body glancing off) and takes 15% of the momentum; a floor or ceiling mostly keeps it going along it,
## only a little of what ran into it coming back (it skims and slides along the ground instead of popping up). So a body
## punched into a wall is thrown straight back off it, never left standing there, and a corner only sends it back out, a
## little slower each time.
## Gravity bends the path more as the momentum runs down (a straight line out that curves late). Under `release` the
## skeleton (ragdoll.gd) has it again and lands it as always. The skeleton hangs off the ball the whole time, its limbs
## flopping round it. How long the ragdoll lasts is the ragdoll's (by damage only). Sim state (g.fl): saved, restored, hashed.

const T = preload("res://core/tuning.gd")

## Ray tunes these
const FLING := {
	"r": 18.0,              # px: the ball's radius (the torso)
	"sub": 8,               # sub-steps per frame (fast flights never pass through a platform)
	"hit_loss": 0.15,       # share of the momentum a wall it runs into takes (it's mirrored off it)
	"floor_up": 0.3,        # floors and ceilings: the part of its speed into them comes back off only this much...
	"floor_keep": 0.95,     # ...while the part along them is kept this much (it skims and slides, never pops up high)
	"half_life": 0.55,      # s: the momentum halves this often as it flies
	"grav_low": 0.3,        # share of gravity while the momentum is at grav_m and up...
	"grav_m": 1500.0,       # px/s: ...full gravity at 0, in between along the way
	"fall_e": 0.2,          # the falling part of its speed (what gravity added) bounces off a surface with this share
	"release": 220.0,       # px/s: momentum under this and the skeleton has it back
	"down_from": 0.66,      # share of full damage: a knockdown flings only from here (else it falls flat as always)
	"debris_v": 260.0,      # px/s: an impact this hard throws debris
}


## start: the ball at the body's centre, its momentum the launch's speed
static func start(g: Dictionary, c: Vector2, v: Vector2, damage: float, full: float, _cap: float, down: bool) -> void:
	var u := clampf(damage / full, 0.0, 1.0)
	var m := v.length()
	var on := (not down or u >= float(FLING.down_from)) and m > float(FLING.release)
	g.fl = { "on": on, "c": c, "v": v, "m": m, "d": v / m if m > 0.0 else Vector2.RIGHT, "fall": Vector2.ZERO }


## one frame of the ball. Returns the hardest impact { at, n, v, vt } (or {}), for debris
static func step(_sim: Dictionary, g: Dictionary, map: Dictionary, _t: int) -> Dictionary:
	var fl: Dictionary = g.fl
	var n_sub: int = FLING.sub
	var h := T.DT / n_sub
	var r: float = FLING.r
	var c: Vector2 = fl.c
	var d: Vector2 = fl.d
	var m: float = fl.m
	var fall: Vector2 = fl.fall
	var decay := pow(0.5, h / float(FLING.half_life))
	var best := {}
	for s in n_sub:
		m *= decay
		var gk := lerpf(1.0, float(FLING.grav_low), clampf(m / float(FLING.grav_m), 0.0, 1.0))
		fall.y = minf(fall.y + T.GRAVITY * gk * h, 2600.0)
		var was := c
		c += (d * m + fall) * h
		var hit := _collide(map, c, was, r)
		if hit.is_empty():
			continue
		c = hit.c
		var n: Vector2 = hit.n
		var into := -(d * m + fall).dot(n)
		var dn := d.dot(n)
		if dn < 0.0 and absf(n.x) > 0.5:   # ran into a wall: mirrored off it, a share of the momentum lost
			d = (d - 2.0 * dn * n).normalized()
			m *= 1.0 - float(FLING.hit_loss)
		elif dn < 0.0:   # a floor or ceiling: it keeps going along it, only a little of the speed into it comes back
			var mv := d * m
			var vn := mv.dot(n)
			mv = (mv - n * vn) * float(FLING.floor_keep) - n * vn * float(FLING.floor_up)
			m = mv.length()
			d = mv / m if m > 0.0 else d
		var fn := fall.dot(n)
		if fn < 0.0:   # the falling part bounces only a little (what it is resting or sliding on holds it)
			fall -= (1.0 + float(FLING.fall_e)) * fn * n
		if into > float(FLING.debris_v) and (best.is_empty() or into > best.v):
			best = { "at": c - n * r, "n": n, "v": into, "vt": (d * m + fall) - n * (d * m + fall).dot(n) }
	fl.c = c
	fl.d = d
	fl.m = m
	fl.fall = fall
	fl.v = d * m + fall
	if m < float(FLING.release):
		fl.on = false   # thrown out of it: the skeleton falls and lands from here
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
