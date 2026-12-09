extends RefCounted
## The sword's moves: used instead of the fist versions while holding a sword (weapons/fists/moves.gd pick()). Same fields and
## rules as the fist table (its header explains them), plus:
##   share       the share of the weapon's damage a hit does (default: 1 for kill blows, 0.5 for the rest; Ray's rule)
##   grip        keyed swing: keys place the grip, the blade and the body (weapons/sword/sword.gd explains the keys)
##   two_hand    the off hand holds the grip too        blade_dir   which way the blade turns into the first key (1 / -1)
##   blade_abs   the blade held at this angle in the body frame (0 = point straight down)
##   fixed_pop   the pop is the same at any damage      keep_vx     no sideways push: they keep their own momentum
##   radial      knocked straight away from you (centre to centre), whichever side they're on; kb is the speed
##   cd          frames after the move ends (however it ended) before it can be used again; a press waits for it
##   plunge      the plunge stab: falls at this speed (px/s) while down + attack are held; impales the first one it meets
## Timing is in frames (the prototype's seconds x 60). Reach: the hitbox runs along the blade, guard to tip ("blade").

const H := PI / 2.0

const MOVES := {
	# ---------------------------------------------------------------- the string: rising slash > overhead
	# a quick bend, knees and hips dropping, the sword down low in front and turned over (edge up, tip near the floor); then the
	# body springs up and the cut sweeps up through them and on over the head. Knocks them straight up to a fixed height (178
	# px), just low enough that the overhead catches them coming down.
	"sword_rise": {
		"name": "rising slash", "air": false, "startup": 14, "active": 5, "recovery": 24, "link": 25, "next": 1,
		"hitbox": [["blade", 4]], "r": 6.0, "stun": 30, "kb": 0.0, "pop": 860.0, "fixed_pop": true, "keep_vx": true, "jc": true,
		"lunge": [9, 10, 98.0], "rec": 12.0, "weight": 1, "grip": true, "two_hand": true, "front": true, "blade_dir": 1,
		"keys": [
			{ "f": 8.4, "tl": 0.5, "hd": -0.3, "dx": -1.0, "fl1": -0.85, "fl2": 1.55, "bl1": 0.78, "bl2": 1.25, "ff": 0.15, "bf": 0.6,
				"arm": [-0.6, 0.7], "blade": -1.38, "twist": -1.0, "stop": true },
			{ "f": 14, "tl": 0.28, "hd": -0.2, "dx": 4.0, "fl1": -0.7, "fl2": 1.1, "bl1": 0.72, "bl2": 0.85, "arm": [-1.15, 0.85], "blade": -1.8 },
			{ "f": 16.4, "tl": 0.02, "hd": -0.12, "dx": 8.0, "fl1": -0.5, "fl2": 0.55, "bl1": 0.62, "bl2": 0.45, "bf": 0.85, "arm": [-2.0, 0.92], "blade": -2.55 },
			{ "f": 19.4, "tl": -0.2, "hd": -0.05, "dx": 10.0, "fl1": -0.35, "fl2": 0.25, "bl1": 0.55, "bl2": 0.2, "ff": 0.1, "bf": 1.0,
				"arm": [-2.75, 0.9], "blade": -3.15 },
			{ "f": 24.8, "tl": -0.22, "arm": [-2.85, 0.82], "blade": -3.4, "stop": true },
		],
	},
	# lifted slowly up in front and over the head till it lies back over the helmet (the tell: time to parry or dash out); the
	# instant it gets there it comes down, the hands driving forward with the blade trailing, the wrists whipping it over in
	# front of the face and on down into a deep lunge. A kill blow, sideways and a little down.
	"sword_over": {
		"name": "overhead slash", "air": false, "startup": 30, "active": 5, "recovery": 36, "next": 0, "hold": 10,
		"hitbox": [["blade", 4]], "r": 6.0, "stun": 30, "kb": 560.0, "pop": -70.0, "kill": true, "spin": -8.0, "tele": true,
		"lunge": [27, 8, 190.0], "rec": 10.0, "weight": 2, "grip": true, "two_hand": true, "front": true, "blade_dir": -1, "turn": true,
		"keys": [
			{ "f": 13.2, "tl": 0.0, "hd": 0.05, "dx": -2.0, "fl1": -0.55, "fl2": 0.55, "bl1": 0.45, "bl2": 0.7, "ff": 0.0, "bf": 0.45,
				"arm": [4.25, 0.78], "blade": 3.45, "twist": 1.0 },
			{ "f": 26.4, "tl": -0.22, "hd": 0.12, "dx": -5.0, "fl1": -0.62, "fl2": 0.65, "bl1": 0.42, "bl2": 0.85, "bf": 0.5,
				"arm": [3.7, 0.72], "blade": 1.95, "stop": true },
			{ "f": 28.2, "tl": 0.05, "hd": 0.0, "dx": 2.0, "fl1": -0.7, "fl2": 0.8, "bl1": 0.6, "bl2": 0.6, "arm": [3.95, 0.82], "blade": 2.55 },
			{ "f": 30, "tl": 0.32, "hd": -0.2, "dx": 8.0, "fl1": -0.8, "fl2": 0.95, "bl1": 0.8, "bl2": 0.3, "arm": [4.2, 0.92], "blade": 4.2 },
			{ "f": 33, "tl": 0.62, "hd": -0.36, "dx": 13.0, "fl1": -0.9, "fl2": 1.1, "bl1": 0.9, "bl2": 0.18, "ff": 0.0, "bf": 0.6,
				"arm": [4.8, 0.95], "blade": 5.05 },
			{ "f": 40.8, "arm": [4.88, 0.92], "blade": 5.12, "stop": true },
		],
	},
	# ---------------------------------------------------------------- out of a ground dash
	# drawn back to the hip (the blade comes forward over the top, never down through the floor), then a lunge driving it
	# straight out, the body stretched long behind it and the off arm flung back. A semi-kill: it ragdolls at half a full
	# kill's knockback (the sucker punch is 560 / 230), and only does half the weapon's damage, it's so fast. Ends the string.
	"sword_dash": {
		"name": "dash stab", "air": false, "startup": 10, "active": 6, "recovery": 26, "next": 0, "cd": 18, "share": 0.5,
		"hitbox": [["blade", 4]], "r": 6.0, "stun": 30, "kb": 280.0, "pop": 115.0, "kill": true, "spin": -5.0,
		"lunge": [0, 16, 390.0], "gap": 100.0, "rec": 14.0, "weight": 2, "grip": true, "free_arm": true, "blade_dir": 1,
		"keys": [
			{ "f": 6.7, "tl": 0.7, "hd": -0.45, "dx": 0.0, "sp": 0.0, "fl1": -0.95, "fl2": 1.35, "bl1": 0.75, "bl2": 0.85, "ff": 0.3, "bf": 0.6,
				"arm": [-0.46, 0.48], "blade": -1.45, "twist": 1.0 },
			{ "f": 11, "tl": 0.62, "hd": -0.4, "dx": 14.0, "sp": 7.0, "fl1": -1.0, "fl2": 0.6, "bl1": 0.95, "bl2": 0.15, "ff": 0.0, "bf": 0.7,
				"arm": [-1.56, 1.0], "blade": -1.57, "stop": true },
			{ "f": 17, "arm": [-1.54, 0.98], "blade": -1.55, "stop": true },
		],
	},
	# ---------------------------------------------------------------- aerials
	# neutral air: a one-handed twirl. The lead hand stays close in front of the chest and the sword spins one full turn round
	# it (top going forward) after a small cock back; the free arm out behind for balance, the legs tucked. Hits all round you
	# and knocks them straight away from you, whichever side they're on. No ragdoll.
	"sword_nair": {
		"name": "sword spin", "air": true, "startup": 8, "active": 12, "recovery": 14, "cd": 30,
		"hitbox": [["blade", 4]], "r": 6.0, "stun": 25, "kb": 430.0, "pop": 0.0, "radial": true,
		"grav": [0.55, 0.55], "land": 4, "rec": 14.0, "weight": 1, "grip": true, "free_arm": true,
		"keys": [
			{ "f": 8.4, "tl": 0.12, "hd": 0.02, "dx": 0.0, "fl1": -1.1, "fl2": 1.9, "bl1": -0.5, "bl2": 1.7, "ff": 0.4, "bf": 0.5,
				"arm": [-1.1, 0.45], "spin": -0.5, "stop": true },
			{ "f": 11.4, "arm": [-1.3, 0.5], "spin": 0.95 },
			{ "f": 14.4, "tl": 0.08, "arm": [-1.0, 0.47], "spin": 2.45 },
			{ "f": 17.4, "arm": [-0.85, 0.43], "spin": 3.95 },
			{ "f": 20.4, "tl": 0.12, "arm": [-1.1, 0.48], "spin": 5.45 },
			{ "f": 24.6, "arm": [-1.2, 0.5], "spin": TAU + 0.15, "stop": true },
		],
	},
	# down air: the blade turned point-down in both hands and driven under you as you plunge (1150 px/s while down + attack are
	# held). The first one it meets is impaled through the torso and carried down with you. It sticks in the floor: always a
	# 1.5 s pull-out (state "stuck"), two tugs, then it comes free; with someone pinned on it, a foot on their chest, and they're
	# kicked off it (sword_kick).
	"sword_dair": {
		"name": "plunge stab", "air": true, "startup": 11, "active": 6, "recovery": 16, "share": 0.5,
		"hitbox": [["blade", 4]], "r": 7.0, "stun": 30, "kb": 0.0, "pop": 0.0, "impale": true, "plunge": 1150.0,
		"grav": [0.4, 1.0], "land": 6, "rec": 14.0, "weight": 1, "blade_abs": 0.0, "two_hand_pose": true,
		"keys": [
			{ "f": 8, "e": "out", "tl": 0.05, "hd": 0.15, "fa1": -1.65, "fa2": -1.4, "fl1": -1.4, "fl2": 2.1, "bl1": -0.8, "bl2": 2.0,
				"ff": 0.5, "bf": 0.5, "dx": 0.0, "sp": 0.0 },
			{ "f": 12, "e": "out", "tl": 0.25, "hd": 0.35, "fa1": -0.5, "fa2": -0.1, "fl1": -1.2, "fl2": 1.9, "bl1": -0.5, "bl2": 1.8,
				"ff": 0.6, "bf": 0.6 },
		],
	},
	# the pull-out's kick: a kill blow at half strength off the planted sword (not picked by a press)
	"sword_kick": {
		"name": "pull-out kick", "air": false, "startup": 0, "active": 0, "recovery": 0, "share": 0.5,
		"hitbox": [], "r": 0.0, "stun": 30, "kb": 280.0, "pop": 115.0, "kill": true, "spin": -6.0, "weight": 2, "keys": [],
	},
}
