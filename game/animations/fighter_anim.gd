extends RefCounted
## A fighter's animation: the pose each state wants, attack key tracks, and whole-body spins.

const Feet = preload("res://animations/feet.gd")
const T = preload("res://core/tuning.gd")
const Rig = preload("res://characters/rig.gd")
const Poses = preload("res://animations/poses.gd")
const Moves = preload("res://weapons/fists/moves.gd")
const Move = preload("res://characters/fighter/move.gd")
const State = preload("res://characters/fighter/state.gd")
const Sword = preload("res://weapons/sword/sword.gd")
const Impale = preload("res://weapons/sword/impale.gd")
const NoScope = preload("res://cards/no_scope_shot.gd")

const WRAP := ["fa1", "ba1", "fl1", "bl1"]   # joints that can swing all the way round
const LEGS := ["fl1", "fl2", "bl1", "bl2", "ff", "bf", "ly"]
const GAIT_EASE := 12.0                     # how quickly the walk opens into the run (per second)
const TURN_HOLD := 6                        # frames the turn-round skid shows (the turn itself is instant)
const TAKEOFF := 7                          # frames the jump's push-off shows (looks only: the jump leaves at once)
const FLIP_PUSH := 0.14                     # the double jump, as shares of FLIP_TIME: the legs kick down off the air...
const FLIP_TUCK := [0.04, 0.2]              # ...ball up...
const FLIP_SPIN := [0.08, 0.7]              # ...turn over once...
const FLIP_OPEN := [0.58, 0.9]              # ...and open out into the fall
const ROLL_TUCK := 0.09                     # the air dodge's ink roll, as shares of the dodge: balled up by here...
const ROLL_SQUEEZE := [0.15, 0.7]           # ...squeezed tightest through the fastest part of the turn...
const ROLL_TURN := 0.82                     # ...comes all the way round by here (pacing the distance covered)...
const ROLL_OPEN := [0.62, 1.0]              # ...and flings open as it comes round
const SLIDE_RISE := 8                       # frames: the end of a slide eases up into the run
const CHASE_TILT := 0.8                     # the chase dash: the lunge turns this share of the way to its line
const ARC_V := 700.0                        # px/s up / down that counts as fully rising / falling
const ARC_EASE := 16.0                      # how quickly the arc's pose follows a sudden change of speed (per second)
const DRIFT_EASE := 9.0
const HURT_WHIP := 0.3                      # a hit's reaction overshoots this share past its pose on the first frames


static func base_pose(f: Dictionary) -> Dictionary:
	var secs: float = f.time * T.DT
	if f.ground:
		var c: float = f.crouch_k
		var k := minf(1.0, absf(f.vx) / lerpf(90.0, T.CROUCH_SPEED * 0.6, c))
		c = maxf(c, landing(f))   # the knees soaking up a landing (the gait's feet stay planted through it)
		var target := Poses.idle(secs, c)
		if braking(f):
			var along := signf(f.vx * f.facing) if f.turn_t == 0 else -1.0
			var sk := maxf(absf(f.vx) / T.RUN_SPEED, float(f.turn_t) / TURN_HOLD)
			target = Poses.skid(secs, along, minf(1.0, sk))
		elif k > 0.0:
			target = Poses.mix(target, Poses.gait(f.run, f.vx, f.gait_s, c, boost(f)), k)
		if f.teeter > 0.01:
			target = Poses.mix(target, Poses.teeter(secs), f.teeter)
		return target
	var take := 1.0 - smoothstep(0.0, float(TAKEOFF), float(f.leap)) if f.leap < TAKEOFF else 0.0
	return Poses.air(f.arc, f.drift, take)


## the gait's clock: walk (0) to run (1) eases with the speed, and the cycle turns with the distance travelled (backwards when
## moving against the way you face), so planted feet stay put
static func gait_step(f: Dictionary) -> void:
	var sp := absf(f.vx)
	var s_to := clampf((sp - T.WALK_SPEED) / (T.RUN_SPEED - T.WALK_SPEED), 0.0, 1.0)
	if f.walk_t >= T.F(T.WALK_TIME):
		s_to = 1.0   # past the first steps (or turned round mid-run): the run's posture holds even while the speed passes 0
	s_to *= 1.0 - f.crouch_k
	f.gait_s += (s_to - f.gait_s) * (1.0 - exp(-GAIT_EASE * T.DT))
	if f.facing != f.face_prev and f.ground and f.st == "free" and sp > T.WALK_SPEED:
		f.turn_t = TURN_HOLD   # turned round at speed: the pivot shows for a moment
	elif f.turn_t > 0:
		f.turn_t -= 1
	f.face_prev = f.facing
	if not f.ground or f.st != "free":
		f.turn_t = 0
		return
	if sp < 1.0 or braking(f):
		f.run = Poses.gait_start(f.gait_s, f.crouch_k)   # the next step sets off from the stance: the back foot steps through first
		return
	var stride := Poses.gait_stride(sp, f.gait_s, f.crouch_k, boost(f)) * Rig.S
	f.run = fposmod(f.run + TAU * f.vx * f.facing * T.DT / stride, TAU)


## how deep the landing's knee bend is now: all at once on the impact, then easing back up
static func landing(f: Dictionary) -> float:
	if f.squash <= 0:
		return 0.0
	var u := float(f.squash) / State.LAND_SQUASH   # 1 on the impact -> 0
	return f.land_k * u * u * (3.0 - 2.0 * u)


## how far through the air dodge (0..1)
static func roll_u(f: Dictionary) -> float:
	return 1.0 - float(f.dash_t) / State.F_AIR_DASH


## the air dodge's roll: its share of the turn at u, front-loaded like the dodge's speed, after a beat to ball up
static func roll_turn(u: float) -> float:
	var v := clampf(u / ROLL_TURN, 0.0, 1.0)
	return 0.5 * v * v * (3.0 - 2.0 * v) + 0.5 * (1.0 - pow(1.0 - v, 2.2))   # balls up before it really turns


## how far through the double jump's somersault (0..1)
static func flip_e(f: Dictionary) -> float:
	return 1.0 - float(f.flip) / T.F(T.FLIP_TIME)


## the jump's arc and drift, smoothed so a sudden change of speed (a short hop, a hit, an air dash ending) eases the pose
## round instead of snapping it
static func air_step(f: Dictionary) -> void:
	var arc := clampf(f.vy / ARC_V, -1.0, 1.0)
	var drift := clampf(f.vx * f.facing / T.AIR_SPEED, -1.0, 1.0)
	if f.ground:
		f.arc = arc
		f.drift = 0.0
		return
	if f.facing != f.face_prev:
		f.drift = -f.drift   # turned round: the drift is the other way round to the body now
	if f.leap < 2:
		f.arc = arc   # off the floor: straight into the rise
	f.arc += (arc - f.arc) * (1.0 - exp(-ARC_EASE * T.DT))
	f.drift += (drift - f.drift) * (1.0 - exp(-DRIFT_EASE * T.DT))


## the dash sprint's share of the gait (0 = the normal run)
static func boost(f: Dictionary) -> float:
	return Move.boost_k(f) if f.boost_t > 0 else 0.0


## how far down in the slide the body is: 1 riding it, easing back up to 0 over its last SLIDE_RISE frames (so it rises
## into the run instead of popping up)
static func slide_down(f: Dictionary) -> float:
	if f.st != "slide":
		return 0.0
	return smoothstep(0.0, float(SLIDE_RISE), float(f.slide_t))


## sliding to a stop with no direction held, or pushing against the slide (turning round): the skid, not the gait
static func braking(f: Dictionary) -> bool:
	if not f.ground or f.crouch_k > 0.5:
		return false
	if f.turn_t > 0:
		return true
	return absf(f.vx) >= 1.0 and (f.walk_t == 0 or f.vx * f.facing < 0.0)


## where the pose's smoothing comes from: a change of source (state, ground / air, ...) is eased out over a moment; within one
## source the pose follows its target exactly (a planted foot must not lag behind)
static func source(f: Dictionary) -> String:
	match f.st:
		"free":
			if f.ground:
				return "free_g_skid" if braking(f) else "free_g"
			return "free_a" + ("_ff" if f.fastfall else "") + ("_w" if f.wall_slide else "") + ("_k" if f.wall_kick > 0 else "")
		"hitstun":
			return "hit_%d_%d_%d" % [int(f.hurt > 0), f.hurt_kind, f.combo]
		"snipe":   # (kneeling, standing and the air each ease into the next)
			return "snipe_k" if NoScope.kneeling(f) else ("snipe_g" if f.ground else "snipe_a")
	return f.st


static func animate(f: Dictionary) -> void:
	if not (f.st == "attack" and f.ground and Moves.MOVES[f.move].get("plant", false)):
		Feet.clear(f)   # (planted feet only hold through a planted ground string)
	var dt := T.DT
	var secs: float = f.time * T.DT
	air_step(f)
	var target := base_pose(f)
	gait_step(f)
	var rate := 20.0
	match f.st:
		"free":
			if f.leap < TAKEOFF and not f.ground:
				rate = 34.0   # the push-off snaps out of the stance
			if f.fastfall and not f.ground:
				target = Poses.FASTFALL
				rate = 40.0
			if f.wall_slide:   # the faster the slide, the more the trailing foot digs in and the head ducks
				var k := minf(1.0, f.vy / 600.0)
				target = Poses.WALLSLIDE.duplicate()
				target.hd += 0.25 * k
				target.tl += 0.08 * k
				if f.wall_sq > 0:   # the catch: all at once on the impact, easing back out
					var u := float(f.wall_sq) / State.WALL_SQUASH
					target = Poses.mix(target, Poses.WALLCATCH, f.wall_k * u * u * (3.0 - 2.0 * u))
					rate = 48.0
			if f.wall_kick > 0 and not f.ground and not f.wall_slide:   # the wall jump's push off the wall
				var u := 1.0 - float(f.wall_kick) / State.WALL_KICK
				var push: Dictionary
				if f.wall_climb:   # reach up the wall, the back leg driving down off it
					push = Poses.mix(Poses.CLIMB_PUSH, Poses.CLIMB_REACH, smoothstep(0.0, 0.3, u))
				else:   # both feet on the wall behind, driving off: coiled, then stretched out like a dive
					push = Poses.mix(Poses.KICK_IN, Poses.KICK_OUT, smoothstep(0.0, 0.3, u))
				target = Poses.mix(push, target, smoothstep(0.4, 1.0, u))
				rate = 60.0
			if f.flip > 0:   # the double jump: kick off the air, ball up and turn over, open out to the fall
				var e := flip_e(f)
				target = Poses.air(f.arc, f.drift, 1.0 - smoothstep(0.0, FLIP_PUSH, e))
				target = Poses.mix(target, Poses.TUCK, smoothstep(FLIP_TUCK[0], FLIP_TUCK[1], e) * (1.0 - smoothstep(FLIP_OPEN[0], FLIP_OPEN[1], e)))
				rate = 34.0
			if f.squash > 0 and f.ground:
				rate = 48.0   # the impact lands on the first frame
		"dash":
			target = Poses.DASH
			rate = 40.0
		"airdash":   # the ink roll: snaps into a ball, squeezes tight through the turn, flings open as it comes round
			var u := roll_u(f)
			target = Poses.mix(target, Poses.TUCK, smoothstep(0.0, ROLL_TUCK, u))
			target = Poses.mix(target, Poses.ROLL_TIGHT, sin(PI * clampf((u - ROLL_SQUEEZE[0]) / (ROLL_SQUEEZE[1] - ROLL_SQUEEZE[0]), 0.0, 1.0)))
			target = Poses.mix(target, Poses.ROLL_OPEN, smoothstep(ROLL_OPEN[0], ROLL_OPEN[1], u))
			rate = 70.0
		"chase":   # the chase dash: a lunge after them, thrown along its line (no roll: it's no dodge)
			target = Poses.DASH
			rate = 45.0
		"slide":   # drops in at once, rides (lower and flatter the faster it goes), and eases up into the run at its end
			var low := clampf((absf(f.vx) - T.SLIDE_SPEED) / (T.DASH_SLIDE_SPEED - T.SLIDE_SPEED), 0.0, 1.0)
			target = Poses.mix(target, Poses.mix(Poses.SLIDE, Poses.SLIDE_LOW, low), slide_down(f))
			if f.rot != 0.0:   # out of the dodge's roll: still balled up while it turns upright, then it opens into the slide
				target = Poses.mix(target, Poses.TUCK, minf(1.0, absf(wrapf(f.rot, -PI, PI)) / 1.2))
			rate = 45.0
		"land":
			target = Poses.mix(target, Poses.idle(secs, 0.8), minf(1.0, f.land_t / 4.0))
			rate = 30.0
		"parry":
			target = Poses.parry(target, f.st_t * T.DT)
			rate = 75.0
		"parrylock":
			target = Poses.over(target, Poses.XGUARD)
			target.tl = 0.02
			target.hd = 0.2
		"parried":
			target = Poses.parried(target, f.st_t * T.DT)
		"snipe":   # No Scope: the rifle whipped over the back and shouldered on the target (the sword put away meanwhile); the
			# legs walk and jump as usual, and a double jump somersaults with the rifle up (the 360: spin turns it all)
			if f.flip > 0:
				var e := flip_e(f)
				target = Poses.air(f.arc, f.drift, 1.0 - smoothstep(0.0, FLIP_PUSH, e))
				target = Poses.mix(target, Poses.TUCK, smoothstep(FLIP_TUCK[0], FLIP_TUCK[1], e) * (1.0 - smoothstep(FLIP_OPEN[0], FLIP_OPEN[1], e)))
			if not (f.snipe as Dictionary).is_empty():
				target = NoScope.pose(f, target, func(q: Dictionary) -> Dictionary:
					var g := f.duplicate()
					g.pose = q
					g.rot = 0.0   # (aimed as if upright)
					return preload("res://characters/fighter/body.gd").build_rig(g))
				rate = 45.0
		"hitstun":
			if f.hurt > 0:
				var hk: Dictionary = [Poses.RECOIL, Poses.LAUNCH, Poses.GUT, Poses.LEGS][f.hurt_kind]
				# snapped there in a frame, a little past it (the whip), then held and let go
				var over := 1.0 + HURT_WHIP * clampf(float(f.hurt - (f.hurt_n - 4)) / 4.0, 0.0, 1.0)
				target = Poses.mix(target, Poses.over(target, hk), minf(1.0, f.hurt / 7.0) * over)
				rate = 70.0
			else:
				target = Poses.mix(target, Poses.over(target, Poses.DAZED), 0.7)
		"attack":
			animate_attack(f, target)
			f.src = "attack"
			spin(f)
			return
		"pinned":   # run through on someone's blade (Impale.place puts the body where it's held)
			Impale.pinned_pose(f)
			f.src = "pinned"
			if f.wpn != "":
				Sword.turn_wrist(f, NAN, 30.0)
			return
	var held := []   # holding a weapon: its stance for this target, and where the wrist turns it
	if f.wpn != "" and f.st != "snipe":
		held = Sword.hold(f, target)
		target = held[0]
	# inertial blend: on a change of source, the gap between the pose and the new target is kept as an offset that dies away
	var src := source(f)
	if src != f.src:
		f.src = src
		for key in Rig.KEYS:
			var d: float = f.pose[key] - target[key]
			if key in WRAP:
				d = wrapf(d, -PI, PI)   # swing back the short way round after an over-the-top swing
			if key in LEGS and f.ground and f.squash == State.LAND_SQUASH:
				d = 0.0
			if f.wall_kick == State.WALL_KICK and not f.wall_climb:
				d = 0.0   # kicked off a wall: turned round at once, the feet are on the wall and the push is now   # just landed: the feet are on the floor now and take the landing at once; the body eases in
			f.off[key] = d
	var k := exp(-rate * dt)
	for key in Rig.KEYS:
		f.off[key] *= k
		f.pose[key] = target[key] + f.off[key]
	f.stretch += (1.0 - f.stretch) * (1.0 - exp(-14.0 * dt))
	if not held.is_empty():
		Sword.turn_wrist(f, held[1], held[2])
	spin(f)


## an attack's body: keyed exactly through the wind-up and the strike, then eased back to the stance through the recovery
static func animate_attack(f: Dictionary, base: Dictionary) -> void:
	var mv: Dictionary = Moves.MOVES[f.move]
	if f.wpn != "":
		var held := Sword.hold(f, base)
		var keyed: bool = mv.get("grip", false) and float(f.mt) <= Sword.keys_last(f)
		_attack_body(f, mv, held[0], not keyed)
		if keyed and Sword.key_pose(f, mv, float(f.mt)):   # a keyed swing sets the arms and the wrist itself
			if mv.get("free_arm", false):   # the free arm out behind for balance
				f.pose.ba1 = 1.05 - f.pose.tl
				f.pose.ba2 = -0.45
			if mv.get("plant", false) and f.ground:   # the feet hold their spots under the keyed legs
				Feet.apply(f, mv, f.mt, mv.startup + mv.active + mv.recovery)
			return
		Sword.turn_wrist(f, held[1], held[2])
		if mv.get("two_hand_pose", false) or (mv.get("grip", false) and mv.get("two_hand", false)):   # both hands on the grip
			# (a two-handed swing keeps them there through its recovery too)
			var reach: float = preload("res://cards/effects.gd").reach(f)
			Sword.off_hand(f.pose, Sword.arm_abs(f.pose) + f.sw, f.tw, reach * f.sl, Sword.level(mv, float(f.mt), f.sl, reach))
		return
	_attack_body(f, mv, base)


static func _attack_body(f: Dictionary, mv: Dictionary, base: Dictionary, feet := true) -> void:
	var tracks: Dictionary = Moves.TRACKS[f.move]
	var t: int = f.mt
	if mv.get("crouch", false):
		base = Poses.idle(f.time * T.DT, 1.0)
	if mv.get("slide", false) and f.ground:
		base = Poses.SLIDE
	if t < Moves.keys_end(mv):
		for key in Rig.KEYS:
			if tracks.has(key):
				f.pose[key] = Moves.track_value(tracks[key], t, f.mfrom[key])
			else:
				f.pose[key] += (base[key] - f.pose[key]) * (1.0 - exp(-20.0 * T.DT))
		if tracks.has("st"):
			f.stretch = Moves.track_value(tracks.st, t, f.mfrom.st)
		if feet and mv.get("plant", false) and f.ground:
			Feet.apply(f, mv, t, mv.startup + mv.active + mv.recovery)
		return
	var k := 1.0 - exp(-float(mv.rec) * T.DT)
	for key in Rig.KEYS:
		var d: float = base[key] - f.pose[key]
		if key in WRAP:
			d = wrapf(d, -PI, PI)
		f.pose[key] += d * k
	f.stretch += (1.0 - f.stretch) * (1.0 - exp(-14.0 * T.DT))
	if mv.get("plant", false) and f.ground:
		Feet.apply(f, mv, t, mv.startup + mv.active + mv.recovery)


## whole-body turns: the somersaults on the double jump and the air dodge; otherwise settling upright
static func spin(f: Dictionary) -> void:
	var dt := T.DT
	if f.st in ["free", "snipe"] and f.flip > 0:
		var u := clampf((flip_e(f) - FLIP_SPIN[0]) / (FLIP_SPIN[1] - FLIP_SPIN[0]), 0.0, 1.0)
		f.rot = TAU * (0.5 * u * u * (3.0 - 2.0 * u) + 0.5 * (1.0 - pow(1.0 - u, 2.4)))   # gets going quickly, settles softly
	elif f.st == "chase":   # the lunge leans along the chase's line: head first up or across, diving head first down
		var aim := CHASE_TILT * atan2(f.dash_v.y, absf(f.dash_v.x))
		f.rot += wrapf(aim - f.rot, -PI, PI) * (1.0 - exp(-40.0 * dt))
	elif f.st == "airdash":   # one forward somersault (rot is in the body's frame, so forward is the way it faces)
		f.rot = TAU * roll_turn(roll_u(f))
	elif f.st == "slide" and f.rot != 0.0:   # the dodge's roll landed into a dash-slide: the ball turns upright quickly (the
		f.rot = wrapf(f.rot, -PI, PI) * exp(-32.0 * dt)   # short way round), staying balled up till it has (see animate)
		if absf(f.rot) < 0.01:
			f.rot = 0.0
	else:
		f.rot = wrapf(f.rot, -PI, PI) * exp(-14.0 * dt)
		if absf(f.rot) < 0.002:
			f.rot = 0.0
