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
## Timing is in frames (the prototype's seconds x 60). Reach: the hitbox runs along the blade, guard to tip ("blade").

const H := PI / 2.0

const MOVES := {
	# ---------------------------------------------------------------- the two swings: Draw Cut > Sting
	# Draw Cut: from the guard both hands lift the sword over the front of the head, the blade laid back over the shoulder,
	# weight settling onto the back foot (the tell); then the front foot steps in and the hands drive forward and down, the
	# wrists snapping the blade over the top so it meets them out at full reach and cuts down through them on a diagonal,
	# ending low in front with the arms long. The wide cone (56 degrees above level to 24 below).
	"sword_draw": {
		"name": "draw cut", "air": false, "startup": 15, "active": 4, "recovery": 22, "link": 21, "next": 1, "share": 0.4,
		"hitbox": [["blade", 4]], "r": 6.0, "stun": 50, "kb": 110.0, "pop": 0.0, "lock": 108.0, "gap": 108.0, "push": 14.0,
		"lunge": [7, 8, 225.0], "rec": 11.0, "weight": 1, "reuse": 5, "group": "string", "hold": 5, "plant": true, "opener": true,
		"steps": [["f", 7, 14], ["b", 10, 19]], "grip": true, "two_hand": true, "front": true, "blade_dir": -1,
		"keys": [
			{ "f": 9, "tl": 0.16, "hd": 0.08, "dx": -2.5, "fl": [12.0, 22.5], "bl": [-15.0, 22.5], "ff": 0.0, "bf": 0.0,
				"arm": [-2.62, 0.76], "blade": -3.75, "twist": 1.0, "stop": true },
			{ "f": 11, "tl": 0.14, "dx": -3.0, "arm": [-2.68, 0.74], "blade": -3.85, "stop": true },
			{ "f": 13, "tl": 0.34, "hd": -0.1, "dx": 1.5, "fl": [15.0, 22.5], "bl": [-17.0, 23.0], "bf": 0.3,
				"arm": [-2.6, 0.82], "blade": -3.35 },
			{ "f": 15, "tl": 0.5, "hd": -0.28, "dx": 4.5, "fl": [16.0, 23.0], "bl": [-18.0, 23.5], "bf": 0.6,
				"arm": [-2.4, 0.95], "blade": -2.55 },
			{ "f": 19, "tl": 0.58, "hd": -0.35, "dx": 5.5, "arm": [-1.6, 0.95], "blade": -1.17 },
			{ "f": 24, "tl": 0.55, "hd": -0.3, "dx": 5.0, "arm": [-1.38, 0.86], "blade": -1.02, "stop": true },
		],
	},
	# Sting: both hands draw the sword back to the chest, elbows tucked, the point turned level on them at shoulder height and
	# the weight sitting back (the aim); then the front foot steps in and the arms drive it straight out along that line, the
	# body following the point, and it's drawn back the way it went. The long narrow line out to the Lunge Thrust's length.
	"sword_sting": {
		"name": "sting", "air": false, "startup": 16, "active": 4, "recovery": 24, "link": 22, "next": 2, "share": 0.45,
		"hitbox": [["blade", 4]], "r": 6.0, "stun": 50, "kb": 140.0, "pop": 0.0, "lock": 132.0, "gap": 132.0, "push": 16.0,
		"lunge": [9, 8, 225.0], "rec": 11.0, "weight": 1, "reuse": 5, "group": "string", "hold": 4, "plant": true,
		"steps": [["f", 9, 16], ["b", 12, 21]], "grip": true, "two_hand": true, "front": true,
		"keys": [
			{ "f": 8, "tl": 0.12, "hd": 0.05, "dx": -3.0, "fl": [13.0, 23.0], "bl": [-16.0, 22.5], "ff": 0.0, "bf": 0.0,
				"arm": [0.15, 0.26], "blade": -1.78, "twist": 1.0, "stop": true },
			{ "f": 11, "tl": 0.1, "dx": -3.5, "arm": [0.2, 0.24], "blade": -1.76, "stop": true },
			{ "f": 14, "tl": 0.36, "hd": -0.12, "dx": 1.5, "fl": [16.0, 23.0], "bl": [-17.0, 23.5], "bf": 0.4,
				"arm": [-1.2, 0.6], "blade": -1.64 },
			{ "f": 16, "tl": 0.55, "hd": -0.3, "dx": 5.0, "fl": [17.0, 23.0], "bl": [-19.0, 23.5], "bf": 0.7,
				"arm": [-1.55, 0.97], "blade": -1.57 },
			{ "f": 20, "tl": 0.6, "hd": -0.34, "dx": 6.0, "arm": [-1.57, 1.0], "blade": -1.57 },
			{ "f": 24, "tl": 0.5, "hd": -0.28, "dx": 5.0, "arm": [-1.5, 0.88], "blade": -1.55, "stop": true },
		],
	},
	# ---------------------------------------------------------------- ground enders and specials
	# Lunge Thrust (side + Attack; the string's ender): the off hand comes off the grip and reaches out at them, measuring,
	# while the sword hand draws back past the shoulder, the point level on them, and the weight sinks onto the back leg (the
	# tell); then the back leg drives, the front foot shoots out into a long low lunge, the sword arm punches the point
	# straight out at full stretch and the off arm flings back behind for balance. A kill blow, sideways and a little up.
	"sword_lunge": {
		"name": "lunge thrust", "air": false, "startup": 26, "active": 4, "recovery": 38, "share": 0.7,
		"hitbox": [["blade", 4]], "r": 8.0, "stun": 30, "kb": 540.0, "pop": 200.0, "kill": true, "spin": -6.0, "tele": true,
		"lunge": [18, 8, 345.0], "gap": 130.0, "rec": 9.0, "weight": 2, "reuse": 12, "hold": 6, "plant": true,
		"steps": [["f", 19, 26], ["b", 20, 27]], "grip": true, "off_keys": true, "front": true, "turn": true,
		"keys": [
			{ "f": 10, "tl": 0.08, "hd": 0.1, "dx": -4.0, "fl": [14.0, 22.0], "bl": [-17.0, 21.0], "ff": 0.0, "bf": 0.0,
				"arm": [1.35, 0.32], "blade": -1.62, "twist": 1.0, "off": [-1.92, 0.98], "stop": true },
			{ "f": 20, "tl": 0.02, "hd": 0.14, "dx": -6.0, "fl": [14.0, 21.0], "bl": [-17.0, 20.0],
				"arm": [1.42, 0.3], "blade": -1.62, "off": [-1.95, 1.0], "stop": true },
			{ "f": 24, "tl": 0.45, "hd": -0.15, "dx": 3.0, "fl": [19.0, 19.5], "bl": [-18.0, 21.5], "bf": 0.5,
				"arm": [-0.9, 0.55], "blade": -1.58, "off": [0.3, 0.8] },
			{ "f": 26, "tl": 0.72, "hd": -0.42, "dx": 9.0, "sp": 6.0, "fl": [19.5, 19.5], "bl": [-19.0, 21.5], "bf": 0.9,
				"arm": [-1.57, 1.0], "blade": -1.57, "off": [1.2, 0.95] },
			{ "f": 30, "tl": 0.78, "hd": -0.46, "dx": 10.0, "sp": 7.0, "arm": [-1.57, 1.0], "blade": -1.57, "off": [1.3, 0.97] },
			{ "f": 36, "tl": 0.68, "hd": -0.38, "dx": 9.0, "sp": 4.0, "arm": [-1.52, 0.92], "blade": -1.55, "off": [1.2, 0.9],
				"stop": true },
		],
	},
	# Rising Moon (up + Attack; the launcher and anti-air): the knees bend and both hands drop the sword low in front of the
	# front knee, turned edge-up, the point just off the floor ahead (the tell); then the front foot steps in, the blade meets
	# them low and the legs drive the body up as the hands sweep it up their front and on over the head, the body stretching
	# tall behind it, chin up. Pops them straight up (jump-cancel on hit for the Zenith).
	"sword_rising": {
		"name": "rising moon", "air": false, "startup": 18, "active": 6, "recovery": 26, "share": 0.5,
		"hitbox": [["blade", 4]], "r": 6.0, "stun": 46, "kb": 30.0, "pop": 780.0, "jc": true,
		"lunge": [12, 6, 440.0], "gap": 90.0, "rec": 10.0, "weight": 1, "reuse": 8, "hold": 4, "plant": true,
		"steps": [["f", 12, 18], ["b", 15, 24]], "grip": true, "two_hand": true, "front": true, "blade_dir": 1,
		"keys": [
			{ "f": 10, "tl": 0.5, "hd": -0.05, "dx": -1.0, "fl": [13.0, 19.0], "bl": [-15.0, 19.5], "ff": 0.0, "bf": 0.2,
				"arm": [0.15, 0.62], "blade": -1.32, "twist": -1.0, "stop": true },
			{ "f": 13, "tl": 0.52, "dx": -1.5, "fl": [13.0, 18.5], "bl": [-15.0, 19.0], "arm": [0.18, 0.6], "blade": -1.3,
				"stop": true },
			{ "f": 16, "tl": 0.4, "hd": -0.12, "dx": 2.5, "fl": [16.0, 21.0], "bl": [-16.0, 21.5], "bf": 0.4,
				"arm": [-0.8, 0.8], "blade": -1.36 },
			{ "f": 18, "tl": 0.32, "hd": -0.15, "dx": 4.0, "fl": [17.0, 22.0], "bl": [-17.0, 22.5], "bf": 0.55,
				"arm": [-1.3, 0.9], "blade": -1.5 },
			{ "f": 21, "tl": 0.16, "hd": 0.05, "dx": 4.5, "fl": [16.5, 23.0], "bl": [-16.5, 23.5], "bf": 0.75,
				"arm": [-2.05, 0.96], "blade": -2.25 },
			{ "f": 24, "tl": 0.02, "hd": 0.25, "dx": 5.0, "fl": [16.0, 23.5], "bl": [-16.0, 24.0], "bf": 0.9,
				"arm": [-2.85, 0.92], "blade": -3.15 },
			{ "f": 28, "tl": -0.04, "hd": 0.3, "dx": 5.0, "arm": [-3.0, 0.86], "blade": -3.4, "stop": true },
		],
	},
}
