extends RefCounted
## Planted feet for ground attacks (move field `plant`): each foot holds its spot on the floor while the body moves over it
## (a lunge, a weight shift keyed with dx), and only moves in the move's step windows (`steps`: [foot, from, to] frames, the
## foot gliding to its keyed spot by `to`) and over the last SETTLE frames (back to the keyed stance, so the next state takes
## over without a pop). Both soles stay on one floor line: a wide stance sinks the hips a little rather than lifting a foot.
## The spots are sim state (f.feet: world x of the front and back ankle), carried across a chained string.
## `plant: "skid"` (a move that slides on its momentum, the dash punch): the feet ride along with the body at their keyed
## spots, sliding on the floor, but still both soles on one floor line (no foot hanging in the air).

const Rig = preload("res://characters/rig.gd")

const S := Rig.S
const SETTLE := 8
const SINK := 4.0   # the most the hips sink under the keyed height to keep a stretched foot planted (rig units)


## the lowest point of a sole below its ankle, for a foot at this angle (rig units)
static func _low(ang: float) -> float:
	var m := -1e9
	for p in Rig.SOLE:
		m = maxf(m, p.rotated(ang).y)
	return m


static func clear(f: Dictionary) -> void:
	if not f.feet.is_empty():
		f.feet = []


## after the move's keys have set f.pose for frame t (of total): hold the feet, step them, re-solve both legs
static func apply(f: Dictionary, mv: Dictionary, t: int, total: int) -> void:
	var q: Dictionary = f.pose
	q.ly = 0.0   # planted: the soles are on the floor line (a lunge's speed must not read as a walk's bob)
	var st: float = f.stretch
	var legs := Rig._legs(Transform2D(Vector2(S, 0), Vector2(0, S), Vector2.ZERO), q, st)
	var ft := [(legs.f_ft as Transform2D).origin / S, (legs.b_ft as Transform2D).origin / S]   # keyed ankles (units)
	var ang := [float(q.ff), float(q.bf)]
	var dx: float = q.dx
	var side := ["f", "b"]
	if f.feet.is_empty():
		f.feet = [f.x + f.facing * (dx + ft[0].x) * S, f.x + f.facing * (dx + ft[1].x) * S]
	var skid: bool = mv.get("plant") is String and mv.plant == "skid"
	for i in 2:   # stepping: the foot glides to its keyed spot by the window's end
		if skid:
			f.feet[i] = f.x + f.facing * (dx + ft[i].x) * S
			continue
		var win := []
		for s in mv.get("steps", []):
			if s[0] == side[i] and t >= int(s[1]) and t <= int(s[2]):
				win = s
		if win.is_empty() and t >= total - SETTLE:
			win = [side[i], total - SETTLE, total]
		if not win.is_empty():
			var want: float = f.x + f.facing * (dx + ft[i].x) * S
			f.feet[i] += (want - f.feet[i]) / float(int(win[2]) - t + 1)
	# the floor line (below the hips, units): the keyed one, raised as needed so a held foot still reaches it
	var lean: float = q.tl * Rig.SPINE[0] + q.hp
	var hips := [Rig.HIP.rotated(lean), Vector2(-Rig.HIP.x, Rig.HIP.y).rotated(lean)]
	var reach := [Rig.LEN_UPPER_LEG + Rig.LEN_LOWER_LEG - 0.1, (Rig.LEN_UPPER_LEG + Rig.LEN_LOWER_LEG) * st - 0.1]
	var keyed := maxf(ft[0].y + _low(ang[0]), ft[1].y + _low(ang[1]))
	for i in 2:   # (never deeper than a leg reaches straight down: a rear heel up raises the floor, the rear knee gives)
		keyed = minf(keyed, hips[i].y + reach[i] + _low(ang[i]))
	var floor_y := keyed
	var ax := [0.0, 0.0]
	for i in 2:
		ax[i] = (f.feet[i] - f.x) * f.facing / S - dx
		# too far for the deepest sink allowed: the foot is dragged along (it never tears the leg off)
		var dy: float = keyed - SINK - _low(ang[i]) - hips[i].y
		var most := sqrt(maxf(0.0, reach[i] * reach[i] - dy * dy))
		var rel: float = clampf(ax[i] - hips[i].x, -most, most)
		if rel != ax[i] - hips[i].x:
			ax[i] = hips[i].x + rel
			f.feet[i] = f.x + f.facing * (dx + ax[i]) * S
		floor_y = minf(floor_y, hips[i].y + sqrt(maxf(0.0, reach[i] * reach[i] - rel * rel)) + _low(ang[i]))
	var a := Rig.leg_ik(ax[0] - hips[0].x, floor_y - _low(ang[0]) - hips[0].y)
	q.fl1 = a.x
	q.fl2 = a.y
	var b := Rig.leg_ik((ax[1] - hips[1].x) / st, (floor_y - _low(ang[1]) - hips[1].y) / st)
	q.bl1 = b.x
	q.bl2 = b.y
