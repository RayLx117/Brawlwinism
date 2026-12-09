extends RefCounted
## Kill blows: the body goes limp and flies with the hit, keeping its momentum, bouncing off the floor and the wall, then rights
## itself mid-air or gets up off the floor. Damage only goes up (to 150%): the more damaged, the longer the ragdoll lasts
## (0.2 s undamaged, 1.5 s at max) and the harder kill blows launch you. Deaths come only from leaving the screen.

const T = preload("res://core/tuning.gd")
const Rig = preload("res://characters/rig.gd")
const Poses = preload("res://animations/poses.gd")
const Stage = preload("res://stages/stage.gd")

const MAX_DAMAGE := 150.0
const LAUNCH_GROW := 1.755   # how much damage adds to knockback: at max damage, launches are 1 + this times as strong
const GETUP := 0.45          # seconds from the end of the ragdoll to control: flat the first half, rolling upright the second
const MAX_FALL := 1600.0


static func rag_time(damage: float) -> float:
	return 0.2 + 1.3 * pow(minf(1.0, damage / MAX_DAMAGE), 1.2)


static func launch_scale(damage: float) -> float:
	return 1.0 + LAUNCH_GROW * pow(minf(1.0, damage / MAX_DAMAGE), 1.1)


## sim rng: a 32-bit xorshift, part of the game state (so rollback replays it exactly). Returns 0..1
static func rand(sim: Dictionary) -> float:
	var x: int = sim.rng
	x ^= (x << 13) & 0xFFFFFFFF
	x ^= x >> 17
	x ^= (x << 5) & 0xFFFFFFFF
	sim.rng = x
	return float(x) / 4294967296.0


static func _kick_joints(sim: Dictionary, f: Dictionary, amt: float) -> void:
	for k in Rig.KEYS:
		if k != "dx" and k != "sp":
			f.rag.pv[k] = float(f.rag.pv.get(k, 0.0)) + (rand(sim) - 0.5) * amt


static func start(sim: Dictionary, f: Dictionary, vx: float, vy: float, av: float, secs: float, down: bool) -> void:
	f.merge({ "st": "ragdoll", "st_t": 0, "move": "", "dash_t": 0, "slide_hold": false, "wall_slide": false, "flip": 0,
		"carry": false, "stun": 0, "parry_t": 0, "fastfall": false, "land_t": 0, "hurt": 0, "knocked": false, "chain": 0,
		"push_arm": "fa", "hit": [] }, true)
	f.rag = { "t": 0, "av": av, "pv": {}, "phase": "air", "left": T.F(secs), "down": down, "flat": NAN, "gt": 0 }
	_kick_joints(sim, f, 16.0)
	f.vx = vx
	f.vy = vy
	f.ground = false


static func step(sim: Dictionary, f: Dictionary, map: Dictionary) -> void:
	var dt := T.DT
	var g: Dictionary = f.rag
	g.t += 1
	g.left -= 1
	var under_y := Stage.floor_below(map, f.x, f.y - 40.0)
	if g.phase == "ground" and (is_nan(under_y) or under_y - f.y > 40.0):
		g.phase = "air"   # slid off the edge
	# (on the floor, a slide still going finishes first: the get-up never cuts it dead)
	if g.left <= 0 and ((g.phase == "air" and not g.down) or (g.phase == "ground" and absf(f.vx) < 20.0)):
		g.phase = "recover" if g.phase == "air" else "getup"
		g.gt = 0
	if g.phase == "recover":   # snap upright mid-air and fall normally from there
		f.vy = minf(T.MAX_FALL, f.vy + T.GRAVITY * dt)
		f.x += f.vx * dt
		f.y += f.vy * dt
		f.vx *= pow(0.3, dt)
		var k := 1.0 - exp(-28.0 * dt)
		f.rot = wrapf(f.rot, -PI, PI) * (1.0 - k)
		_ease_pose(f, Poses.air(clampf(f.vy / 700.0, -1.0, 1.0), 0.0, 0.0), k)
		if absf(f.rot) < 0.08:
			f.rot = 0.0
			f.rag = {}
			f.st = "free"
			f.st_t = 0
			f.knocked = true   # drifting till they steer
			var under := Stage.floor_below(map, f.x, f.y - 8.0)
			if not is_nan(under) and f.y > under:
				f.y = under   # (righted just under a floor line: back on top, so the landing catches it)
		return
	if g.phase == "getup":   # lie there a beat, then roll upright into the stance, reaching it as control returns
		g.gt += 1
		var n := T.F(GETUP)
		var half := n / 2
		f.vx = 0.0
		f.vy = 0.0
		if g.gt <= half:   # still flat: the limbs settle (no actionable-looking pose before control returns)
			var flat := roundf((f.rot - PI / 2.0) / PI) * PI + PI / 2.0
			f.rot += (flat - f.rot) * (1.0 - exp(-20.0 * dt))
			_ease_pose(f, Poses.LIMP, 1.0 - exp(-6.0 * dt))
			if g.gt == half:
				g.rot0 = wrapf(f.rot, -PI, PI)
				g.pose0 = f.pose.duplicate()
		else:   # sit up off the back (knees tucked, a hand planted), then stand into the stance: a body getting up
			var u := float(g.gt - half) / float(n - half)
			var a: Dictionary = g.pose0
			var b: Dictionary = Poses.GETUP
			var r0: float = g.rot0
			var r1: float = g.rot0 * 0.45
			if u >= 0.5:
				a = Poses.GETUP
				b = Poses.idle(f.time * dt)
				r0 = r1
				r1 = 0.0
			var w := fmod(u, 0.5) * 2.0 if u < 1.0 else 1.0
			var sm := w * w * (3.0 - 2.0 * w)
			f.rot = lerpf(r0, r1, sm)
			for q in Rig.KEYS:
				f.pose[q] = lerpf(float(a[q]), float(b[q]), sm)
		if g.gt >= n:
			f.rag = {}
			f.st = "free"
			f.st_t = 0
			f.rot = 0.0
			var fy := Stage.floor_below(map, f.x, f.y - 8.0)
			f.y = fy if not is_nan(fy) else f.y
			f.ground = true
		return
	# flying: momentum is kept, only gravity acts
	f.vy = minf(MAX_FALL, f.vy + T.GRAVITY * dt)
	f.x += f.vx * dt
	f.y += f.vy * dt
	var sp := Vector2(f.vx, f.vy).length()
	if g.phase == "ground":   # skidding along the floor: barely any friction while limp (a knockdown slams down and stays put)
		# (a knockdown: about 50 px on its back, Ray's spec; a limp skid slows hard once its time is up, then gets up)
		var fr := 300.0 if g.down else (1400.0 if g.left <= 0 else 260.0)
		f.vx = maxf(0.0, f.vx - fr * dt) if f.vx > 0.0 else minf(0.0, f.vx + fr * dt)
		var flat := roundf((f.rot - PI / 2.0) / PI) * PI + PI / 2.0
		var k := 140.0 if g.down else 60.0   # (a knockdown settles flat on its back at once, no rocking)
		g.av += ((flat - f.rot) * k - g.av * (24.0 if g.down else 9.0)) * dt
	elif g.down:   # knockdown: swept a quarter turn onto the back and held there till it lands
		if is_nan(g.flat):
			g.flat = f.rot + signf(g.av if g.av != 0.0 else -1.0) * PI / 2.0
		g.av += ((g.flat - f.rot) * 70.0 - g.av * 17.0) * dt   # (damped: lands flat, never rocks past it head first)
		if signf(g.flat - f.rot) != signf(g.flat - (f.rot + g.av * dt)):
			f.rot = g.flat   # (crossing flat this frame: stop on it)
			g.av = 0.0
	else:   # the spin follows the flight: faster the faster you're going, tumbling backwards over the hit
		var away: float = f.vx * f.facing
		var want := (signf(away) if away != 0.0 else -1.0) * minf(16.0, 3.0 + sp / 120.0)
		g.av += (want - g.av) * (1.0 - exp(-3.0 * dt))
	f.rot += g.av * dt
	# limbs: floppy springs toward a sprawl, flung back against the direction of travel at speed
	var stream := minf(1.0, sp / 900.0)
	for q in Rig.KEYS:
		if q == "dx" or q == "sp":
			f.pose[q] *= 1.0 - minf(1.0, 10.0 * dt)
			continue
		var tgt: float = Poses.LIMP[q]
		if q == "fa1" or q == "ba1":
			tgt += -1.6 * stream
		elif q == "fl1" or q == "bl1":
			tgt += 0.5 * stream
		var v: float = g.pv.get(q, 0.0)
		var acc: float = 55.0 * (tgt - f.pose[q]) - 4.5 * v
		v += acc * dt
		g.pv[q] = v
		f.pose[q] += v * dt


static func _ease_pose(f: Dictionary, target: Dictionary, k: float) -> void:
	for q in Rig.KEYS:
		f.pose[q] += (target[q] - f.pose[q]) * k


## after the rig is built: bounce off walls and floors, and keep the lowest point on the floor once it settles
static func collide(sim: Dictionary, f: Dictionary, map: Dictionary) -> void:
	var g: Dictionary = f.rag
	if g.is_empty() or g.phase == "recover":
		return
	var box := Rig.bounds(f.R)
	var moved := false
	if g.phase != "getup":
		for fc in Stage.geo(map).faces:
			var fx: float = fc[0]
			var n: int = fc[3]
			var mid := box.get_center().y
			if mid <= fc[1] + Stage.CLIFF_GRACE or mid >= fc[2]:
				continue
			var pen: float = (box.end.x - fx) if n < 0 else (fx - box.position.x)
			if pen <= 0.0 or (n < 0 and f.x >= fx) or (n > 0 and f.x <= fx):
				continue
			f.x += pen * n
			box.position.x += pen * n
			moved = true
			if f.vx * n < 0.0:
				_impact(sim, f, Vector2(fx, mid), Vector2(n, 0), absf(f.vx))
				f.vx = -f.vx * 0.82
	# the floor under it: the first one below the middle of the body (drop-through platforms catch a limp body too)
	var fy := Stage.floor_below(map, f.x, box.get_center().y)
	if not is_nan(fy):
		var pen: float = box.end.y - fy
		if g.phase == "getup":
			f.y -= pen
			moved = true
		elif pen > 0.0:
			f.y -= pen
			moved = true
			if f.vy > 0.0:
				if f.vy > (99999.0 if g.down else 220.0):   # (a knockdown slams flat: never bounces)
					_impact(sim, f, Vector2(f.x, fy), Vector2(0, -1), f.vy)
					f.vy = -f.vy * 0.62
					g.phase = "air"
				else:
					f.vy = 0.0
					if g.phase != "ground":
						sim.events.append({ "type": "thud", "f": f.id, "x": f.x, "y": fy })
					g.phase = "ground"
	if moved:
		f.R = Rig.build(f.x, f.y, f.facing, f.pose, f.rot)


## a bounce: a fresh jolt through the limbs, and the view splashes ink there
static func _impact(sim: Dictionary, f: Dictionary, at: Vector2, n: Vector2, v: float) -> void:
	_kick_joints(sim, f, 8.0 + v / 60.0)
	f.rag.av = f.rag.av * 0.6 + (rand(sim) - 0.5) * 4.0
	sim.events.append({ "type": "bounce", "f": f.id, "x": at.x, "y": at.y, "n": n, "v": v })
