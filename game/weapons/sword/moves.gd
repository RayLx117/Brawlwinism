extends RefCounted
## The sword's moves: used instead of the fist versions while holding a sword (weapons/fists/moves.gd pick()). Same fields and
## rules as the fist table (its header explains them), plus:
##   share       the share of the weapon's damage a hit does (default: 1 for kill blows, 0.5 for the rest; Ray's rule)
##   grip        keyed swing: keys place the grip, the blade and the body (weapons/sword/sword.gd explains the keys)
##   two_hand    the off hand holds the grip too (through the recovery as well)
##   blade_dir   which way the blade turns into the first key (1 / -1)
##   wrist       the most the wrist bends off the forearm line in the keyed swing (radians): the swing is in the arms
##   level       a level cut swung flat round the body: the sword (hilt and all) turns in 3D as it points at you and away (sword.gd level)
##   blade_abs   the blade held at this angle in the body frame (0 = point straight down)
##   fixed_pop   the pop is the same at any damage      keep_vx     no sideways push: they keep their own momentum
##   impale      a kill blow that runs them through: carried on the point until the move's fling_at frame, then flung off
##               as the kill (weapons/sword/impale.gd)
##   radial      knocked straight away from you (centre to centre), whichever side they're on; kb is the speed
##   cd          frames after the move ends (however it ended) before it can be used again; a press waits for it
## Timing is in frames (the prototype's seconds x 60). Reach: the hitbox runs along the blade, guard to tip ("blade").

const H := PI / 2.0

const MOVES := {
	# ---------------------------------------------------------------- the two swings: Draw Cut > Sweeping Cut
	# Draw Cut (Attack): a quick wind-up, the hands meeting at the shoulder with the elbows bent and the blade laid back over the
	# far shoulder behind the head (`far`), the weight back; then the front foot steps in and the arms swing it out at full
	# stretch over the top and down through them on the diagonal, the hips dropping and the body leaning in, ending low in
	# front on the near side (where the Sweeping Cut picks it up and brings it back the other way).
	"sword_draw": {
		"name": "draw cut", "air": false, "startup": 15, "active": 4, "recovery": 22, "link": 21, "next": 1, "share": 0.4,
		"hitbox": [["blade", 4]], "r": 6.0, "stun": 50, "kb": 110.0, "pop": 0.0, "lock": 108.0, "gap": 108.0, "push": 14.0,
		"lunge": [7, 8, 225.0], "rec": 11.0, "weight": 1, "reuse": 5, "group": "string", "hold": 5, "plant": true, "opener": true,
		"steps": [["f", 7, 14], ["b", 10, 19]], "grip": true, "two_hand": true, "front": true, "blade_dir": -1, "wrist": 0.26,
		"keys": [
			{ "f": 4, "tl": -0.06, "hd": 0.05, "dx": -2.0, "fl": [12.0, 23.5], "bl": [-14.0, 23.5], "ff": 0.0, "bf": 0.0,
				"arm": [-2.3, 0.4], "blade": -3.55, "twist": 1.0, "len": 0.9, "sp": -1.5, "far": true, "far_arm": true },
			{ "f": 7, "tl": -0.14, "hd": 0.08, "dx": -4.0, "fl": [12.0, 24.6], "bl": [-13.0, 24.4],
				"arm": [-2.45, 0.36], "blade": -3.73, "len": 0.85, "sp": -3.0, "stop": true },
			{ "f": 10, "tl": -0.16, "hd": 0.09, "dx": -4.5, "arm": [-2.5, 0.35], "blade": -3.78, "sp": -3.2, "stop": true },
			{ "f": 12, "tl": 0.06, "hd": 0.02, "dx": -1.0, "fl": [14.5, 23.6], "bl": [-16.0, 23.8], "bf": 0.3,
				"arm": [-2.85, 0.7], "blade": -3.45, "len": 0.55, "sp": -0.5, "far": false, "far_arm": false },
			{ "f": 15, "tl": 0.5, "hd": -0.2, "dx": 5.0, "fl": [16.5, 21.6], "bl": [-18.5, 22.2], "bf": 0.6,
				"arm": [-2.25, 0.98], "blade": -2.35, "len": 1.0, "sp": 3.0 },
			{ "f": 19, "tl": 0.72, "hd": -0.3, "dx": 6.5, "fl": [17.0, 20.4], "bl": [-19.5, 21.0], "arm": [-1.2, 0.98],
				"blade": -1.3, "sp": 4.0 },
			{ "f": 24, "tl": 0.66, "hd": -0.32, "dx": 6.0, "fl": [17.0, 20.6], "bl": [-19.5, 21.2], "arm": [-0.95, 0.92],
				"blade": -1.1, "sp": 3.0, "stop": true },
		],
	},
	# Sweeping Cut (the 2nd swing; id sword_sting): a two-handed horizontal cut. Out of the Draw Cut the hands sweep back past
	# the rear hip, the blade turning round level behind you (drawn side-on: it shortens toward you and points back) as the
	# torso winds away and the weight settles back; then the front foot steps in, the hips and shoulders turn through, and
	# the blade comes round flat at chest height (short as it turns toward the target, full length at contact), carries on
	# across, and wraps round past the lead shoulder behind you (`far`: drawn behind the body), the body leaning into it.
	"sword_sting": {
		"name": "sweeping cut", "air": false, "startup": 16, "active": 4, "recovery": 24, "link": 22, "next": 2, "share": 0.45,
		"hitbox": [["blade", 4]], "r": 6.0, "stun": 50, "kb": 140.0, "pop": 0.0, "lock": 132.0, "gap": 132.0, "push": 16.0,
		"lunge": [9, 8, 225.0], "rec": 11.0, "weight": 1, "reuse": 5, "group": "string", "hold": 4, "plant": true,
		"steps": [["f", 9, 16], ["b", 12, 21]], "grip": true, "two_hand": true, "front": true, "twist": 0.8, "level": true,
		"keys": [
			{ "f": 4, "tl": 0.3, "hd": -0.1, "dx": 2.0, "arm": [-0.4, 0.55], "blade": -1.3, "len": 0.5, "twist": 1.0, "sp": -1.0 },
			{ "f": 8, "tl": -0.04, "hd": 0.08, "dx": -3.5, "fl": [13.0, 22.8], "bl": [-15.0, 23.0], "ff": 0.0, "bf": 0.0,
				"arm": [0.55, 0.42], "blade": -1.4, "len": -0.95, "sp": -4.0, "stop": true },
			{ "f": 11, "tl": -0.07, "hd": 0.1, "dx": -4.0, "fl": [13.0, 22.6], "bl": [-14.5, 22.8], "arm": [0.62, 0.4],
				"blade": -1.36, "len": -1.0, "sp": -4.5, "stop": true },
			{ "f": 14, "tl": 0.22, "hd": -0.04, "dx": 1.0, "fl": [16.0, 23.0], "bl": [-17.0, 23.5], "bf": 0.4,
				"arm": [-0.55, 0.62], "blade": -1.5, "len": -0.2, "sp": 0.0 },
			{ "f": 16, "tl": 0.48, "hd": -0.14, "dx": 5.5, "fl": [17.0, 21.6], "bl": [-19.0, 22.2], "bf": 0.7,
				"arm": [-1.38, 0.96], "blade": -1.57, "len": 1.0, "sp": 4.5 },
			{ "f": 18, "tl": 0.54, "hd": -0.18, "dx": 6.5, "arm": [-1.25, 0.82], "blade": -1.6, "len": 0.45, "sp": 5.0 },
			{ "f": 20, "tl": 0.5, "hd": -0.2, "dx": 6.5, "fl": [17.0, 21.4], "bl": [-19.0, 22.0], "arm": [-1.7, 0.6],
				"blade": -1.45, "len": -0.45, "sp": 4.0, "far": true },
			{ "f": 25, "tl": 0.36, "hd": -0.16, "dx": 5.0, "arm": [-2.05, 0.5], "blade": -1.3, "len": -0.85, "sp": 3.0,
				"stop": true },
			{ "f": 30, "tl": 0.26, "hd": -0.1, "dx": 3.5, "arm": [-1.75, 0.5], "blade": -1.75, "len": -0.15, "sp": 1.0 },
			{ "f": 32, "tl": 0.2, "hd": -0.06, "dx": 2.5, "arm": [-1.55, 0.5], "blade": -2.05, "len": 0.45, "sp": 0.0,
				"far": false },
			{ "f": 36, "tl": 0.12, "hd": 0.0, "dx": 1.0, "arm": [-1.35, 0.5], "blade": -2.05, "len": 1.0, "stop": true },
		],
	},
	# ---------------------------------------------------------------- ground enders and specials
	# Flash Cut (side + Attack; the string's ender; Ray 2026-12-12, replacing the Lunge Thrust): a quick-draw level cut, the
	# Sweeping Cut done fast. Both hands snap the sword back to the rear hip (the blade lying back along the side, as if
	# sheathed), the hips whip round and it's drawn out flat at waist height, short as it turns at them and full length at
	# contact, then wraps past the lead shoulder behind you and back to guard. Not a kill: it knocks them back, sliding
	# along the floor (push).
	"sword_flash": {
		"name": "flash cut", "air": false, "startup": 9, "active": 3, "recovery": 20, "share": 0.5,
		"hitbox": [["blade", 4]], "r": 6.0, "stun": 26, "kb": 420.0, "pop": 0.0, "push": 95.0,
		"lunge": [3, 6, 300.0], "gap": 120.0, "rec": 12.0, "weight": 1, "reuse": 8, "hold": 3, "plant": true,
		"steps": [["f", 4, 9], ["b", 6, 12]], "grip": true, "two_hand": true, "front": true, "twist": 0.8, "level": true,
		"keys": [
			{ "f": 3, "tl": -0.03, "hd": 0.07, "dx": -3.0, "fl": [13.0, 22.8], "bl": [-15.0, 23.0], "ff": 0.0, "bf": 0.0,
				"arm": [0.55, 0.42], "blade": -1.4, "len": -0.95, "twist": 1.0, "sp": -4.0, "stop": true },
			{ "f": 5, "tl": -0.05, "hd": 0.08, "dx": -3.5, "arm": [0.6, 0.4], "blade": -1.38, "len": -1.0, "sp": -4.5, "stop": true },
			{ "f": 7, "tl": 0.24, "hd": -0.05, "dx": 1.5, "fl": [16.0, 22.8], "bl": [-17.5, 23.2], "bf": 0.4,
				"arm": [-0.55, 0.62], "blade": -1.5, "len": -0.2, "sp": 0.5 },
			{ "f": 9, "tl": 0.52, "hd": -0.16, "dx": 6.5, "fl": [17.5, 21.4], "bl": [-19.5, 22.0], "bf": 0.8,
				"arm": [-1.4, 0.98], "blade": -1.57, "len": 1.0, "sp": 5.0 },
			{ "f": 11, "tl": 0.56, "hd": -0.2, "dx": 7.0, "arm": [-1.25, 0.84], "blade": -1.6, "len": 0.45, "sp": 5.5 },
			{ "f": 13, "tl": 0.5, "hd": -0.2, "dx": 6.5, "arm": [-1.68, 0.6], "blade": -1.45, "len": -0.42, "sp": 4.5,
				"far": true },
			{ "f": 17, "tl": 0.36, "hd": -0.15, "dx": 5.0, "arm": [-2.0, 0.5], "blade": -1.3, "len": -0.82, "sp": 3.0,
				"stop": true },
			{ "f": 22, "tl": 0.24, "hd": -0.09, "dx": 3.0, "arm": [-1.75, 0.5], "blade": -1.75, "len": -0.15, "sp": 1.0 },
			{ "f": 24, "tl": 0.18, "hd": -0.05, "dx": 2.0, "arm": [-1.55, 0.5], "blade": -2.05, "len": 0.45, "sp": 0.0,
				"far": false },
			{ "f": 28, "tl": 0.1, "hd": 0.0, "dx": 1.0, "arm": [-1.35, 0.5], "blade": -2.05, "len": 1.0, "stop": true },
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
	# Riposte (down + Attack; a counter): the knees bend, the weight goes back and both hands draw the sword up by the lead
	# shoulder, the blade standing upright and a touch back (a crouched hasso): waiting. A hit from in front in that window (its active frames) is caught on
	# the blade, the attacker held off balance (stagger), and the Riposte Cut comes straight out. A whiff leaves you open
	# through the recovery.
	"sword_riposte": {
		"name": "riposte", "air": false, "startup": 3, "active": 17, "recovery": 22, "hitbox": [], "r": 0.0, "stun": 0, "kb": 0.0,
		"pop": 0.0, "catch": true, "stagger": 24, "counter": "sword_riposte_cut", "rec": 9.0, "weight": 1, "reuse": 8,
		"hold": 1, "plant": true, "grip": true, "two_hand": true, "blade_dir": -1,
		"keys": [
			{ "f": 3, "tl": 0.3, "hd": 0.02, "dx": -3.0, "fl": [13.0, 19.0], "bl": [-16.0, 19.5], "ff": 0.0, "bf": 0.15,
				"arm": [-2.65, 0.26], "blade": -3.36, "twist": 1.0, "stop": true },
			{ "f": 12, "tl": 0.31, "dx": -3.3, "arm": [-2.68, 0.25], "blade": -3.4, "stop": true },
			{ "f": 20, "tl": 0.3, "dx": -3.0, "arm": [-2.65, 0.26], "blade": -3.36, "stop": true },
		],
	},
	# the Riposte Cut (not picked by a press: the Riposte's counter): straight out of the stance, the blade tips back over the
	# shoulder as the front foot steps in, and the hands throw it forward and down across them on a short diagonal. Counts as the 1st swing:
	# the Sweeping Cut chains off it.
	"sword_riposte_cut": {
		"name": "riposte cut", "air": false, "startup": 6, "active": 4, "recovery": 18, "link": 14, "next": 1, "share": 0.4,
		"hitbox": [["blade", 4]], "r": 6.0, "stun": 54, "kb": 110.0, "pop": 0.0, "lock": 110.0, "gap": 110.0, "push": 14.0,
		"lunge": [0, 6, 500.0], "rec": 11.0, "weight": 1, "hold": 4, "plant": true, "steps": [["f", 0, 6], ["b", 5, 13]],
		"grip": true, "two_hand": true, "front": true, "blade_dir": -1,
		"keys": [
			{ "f": 4, "tl": 0.36, "hd": -0.1, "dx": 1.0, "fl": [16.0, 21.5], "bl": [-17.0, 22.0], "bf": 0.4,
				"arm": [-2.55, 0.7], "blade": -3.6, "twist": 1.0 },
			{ "f": 6, "tl": 0.48, "hd": -0.25, "dx": 4.0, "fl": [16.5, 22.5], "bl": [-18.0, 23.0], "bf": 0.6,
				"arm": [-2.15, 0.93], "blade": -2.35 },
			{ "f": 10, "tl": 0.55, "hd": -0.3, "dx": 5.0, "arm": [-1.55, 0.95], "blade": -1.32 },
			{ "f": 14, "tl": 0.52, "hd": -0.28, "dx": 4.5, "arm": [-1.35, 0.86], "blade": -1.15, "stop": true },
		],
	},
	# Passing Slash (Attack in or just out of a dash): one hand. The trailing blade comes up behind and over the lead shoulder
	# as the dash carries you in, the free arm reaching forward; then the arm whips it over and forward in a flat, slightly
	# falling arc at head height as the rear leg drives, the free arm swinging back for balance, and the run's speed skids
	# out under you. Counts as the 1st swing: the Sweeping Cut chains off it.
	"sword_passing": {
		"name": "passing slash", "air": false, "startup": 11, "active": 5, "recovery": 26, "link": 21, "next": 1, "share": 0.4,
		"hitbox": [["blade", 4]], "r": 6.0, "stun": 52, "kb": 130.0, "pop": 0.0, "lock": 112.0, "gap": 112.0, "push": 12.0,
		"lunge": [0, 15, 360.0], "skid": true, "arrive": true, "rec": 11.0, "weight": 1, "reuse": 8, "hold": 5, "plant": "skid",
		"grip": true, "off_keys": true, "front": true, "blade_dir": 1,
		"keys": [
			{ "f": 5, "tl": 0.45, "hd": -0.2, "dx": 0.0, "sp": 0.0, "fl": [16.0, 21.0], "bl": [-17.0, 19.5], "ff": 0.0, "bf": 0.5,
				"arm": [2.5, 0.62], "blade": 2.75, "twist": 1.0, "off": [-1.3, 0.75] },
			{ "f": 8, "tl": 0.5, "hd": -0.28, "dx": 3.0, "arm": [3.4, 0.8], "blade": 3.35, "off": [-0.3, 0.78] },
			{ "f": 11, "tl": 0.6, "hd": -0.4, "dx": 6.0, "sp": 5.0, "fl": [18.0, 21.5], "bl": [-20.0, 19.5], "bf": 0.6,
				"arm": [4.33, 0.97], "blade": 4.33, "off": [1.0, 0.92] },
			{ "f": 16, "tl": 0.62, "hd": -0.42, "dx": 9.0, "sp": 6.0, "arm": [5.03, 0.97], "blade": 5.03, "off": [1.15, 0.94] },
			{ "f": 21, "tl": 0.5, "hd": -0.32, "dx": 7.0, "sp": 3.0, "arm": [5.25, 0.9], "blade": 5.3, "off": [1.0, 0.9],
				"stop": true },
		],
	},
	# Quickdraw (Attack while sliding): drawn from the hip. The hand pulls the hilt forward as the blade turns round the hips
	# (seen side-on it shortens as it swings toward you and comes out pointing ahead, edge turning up), the off hand at the
	# hip as if holding the scabbard; it meets them low and the body rises out of the slide as the arm sweeps the cut up
	# through them and over, the off arm swinging back. Knocks them up (jump-cancel on hit).
	"sword_quickdraw": {
		"name": "quickdraw", "air": false, "startup": 7, "active": 6, "recovery": 22, "share": 0.45,
		"hitbox": [["blade", 4]], "r": 6.0, "stun": 46, "kb": 60.0, "pop": 760.0, "jc": true,
		"lunge": [0, 8, 525.0], "skid": true, "arrive": true, "gap": 75.0, "rec": 10.0, "weight": 1, "reuse": 8, "hold": 4,
		"plant": "skid", "grip": true, "off_keys": true, "front": true, "blade_dir": -1,
		"keys": [
			{ "f": 3, "tl": 0.25, "hd": -0.1, "dx": 0.0, "arm": [-0.45, 0.55], "blade": 1.72, "len": 0.5, "twist": 1.0,
				"off": [0.3, 0.45] },
			{ "f": 5, "tl": 0.36, "hd": -0.2, "dx": 2.0, "fl": [16.0, 16.5], "bl": [-12.0, 17.5], "ff": 0.0, "bf": 0.5,
				"arm": [-1.05, 0.8], "blade": 1.72, "len": -0.55, "twist": 0.0, "off": [0.4, 0.5] },
			{ "f": 7, "tl": 0.3, "hd": -0.2, "dx": 4.0, "fl": [17.0, 19.5], "bl": [-14.0, 20.5], "bf": 0.6,
				"arm": [-1.45, 0.95], "blade": 1.68, "len": -1.0, "twist": -1.0, "off": [0.8, 0.8] },
			{ "f": 10, "tl": 0.12, "hd": 0.05, "dx": 5.0, "fl": [16.5, 21.5], "bl": [-15.0, 22.5], "bf": 0.8,
				"arm": [-2.0, 0.97], "blade": 1.1, "off": [1.1, 0.9] },
			{ "f": 13, "tl": -0.02, "hd": 0.25, "dx": 5.0, "fl": [16.0, 23.5], "bl": [-15.5, 24.0], "bf": 0.9,
				"arm": [-2.65, 0.95], "blade": 0.31, "off": [1.2, 0.92] },
			{ "f": 17, "tl": -0.05, "hd": 0.3, "dx": 5.0, "arm": [-2.9, 0.88], "blade": 0.02, "off": [1.1, 0.88], "stop": true },
		],
	},
	# ---------------------------------------------------------------- aerials
	# Crosscut (Attack in the air): one hand, two cuts in an X. The blade is cocked up over the shoulder, the free arm out in
	# front, knees tucked; it comes over and down through them on a diagonal (the first hit hangs them), the wrist turns the
	# edge up at the bottom, and it cuts back up through them on the other diagonal (the second lifts them away).
	"sword_nair": {
		"name": "crosscut", "air": true, "startup": 10, "active": 12, "recovery": 10, "share": 0.2,
		"hitbox": [["blade", 4]], "r": 6.0, "stun": 30, "kb": 30.0, "pop": 0.0, "lock": 100.0, "push": 6.0,
		"hits": [
			{ "at": 10, "n": 4 },
			{ "at": 18, "n": 4, "share": 0.3, "stun": 46, "kb": 150.0, "pop": 800.0, "lock": null, "push": null },
		],
		"grav": [0.55, 0.55], "rec": 14.0, "weight": 1, "reuse": 5, "hold": 3, "grip": true, "off_keys": true, "front": true,
		"blade_dir": -1,
		"keys": [
			{ "f": 6, "tl": 0.15, "hd": 0.05, "fl": [9.0, 15.0], "bl": [-6.0, 17.0], "ff": 0.4, "bf": 0.5,
				"arm": [-3.0, 0.75], "blade": -3.5, "twist": 1.0, "off": [-1.2, 0.7] },
			{ "f": 8, "tl": 0.3, "hd": -0.05, "arm": [-2.7, 0.9], "blade": -2.95, "off": [-0.3, 0.75] },
			{ "f": 10, "tl": 0.42, "hd": -0.2, "arm": [-2.3, 0.97], "blade": -2.4, "off": [0.6, 0.85] },
			{ "f": 13, "tl": 0.55, "hd": -0.3, "fl": [11.0, 16.0], "bl": [-5.0, 18.0], "arm": [-1.25, 0.95], "blade": -0.95,
				"off": [1.0, 0.9] },
			{ "f": 16, "tl": 0.5, "arm": [-1.1, 0.9], "blade": -0.75, "twist": -1.0, "stop": true },
			{ "f": 18, "tl": 0.35, "hd": -0.1, "arm": [-1.35, 0.97], "blade": -1.15, "off": [0.7, 0.85] },
			{ "f": 21, "tl": 0.1, "hd": 0.15, "fl": [9.0, 15.0], "bl": [-6.0, 17.0], "arm": [-2.4, 0.97], "blade": -2.35,
				"off": [0.5, 0.85] },
			{ "f": 25, "tl": 0.05, "hd": 0.15, "arm": [-2.6, 0.9], "blade": -2.6, "stop": true },
		],
	},
	# Sky Draw (side + Attack in the air): one hand, a draw round the body. The sword hand drops back to the rear hip, the blade
	# lying back along the side, the free arm reaching at them; then the hips turn and the arm sweeps it round level (side-on
	# it shortens toward you and comes out ahead) and on through them from just above level to just below, carrying them.
	"sword_sair": {
		"name": "sky draw", "air": true, "startup": 13, "active": 5, "recovery": 16, "share": 0.5,
		"hitbox": [["blade", 4]], "r": 6.0, "stun": 54, "kb": 220.0, "pop": 280.0, "gap": 118.0, "turn": true,
		"float": [80.0, 330.0, 0.7], "grav": [0.5, 0.6], "rec": 14.0, "weight": 1, "reuse": 8, "hold": 4, "grip": true,
		"off_keys": true, "front": true, "blade_dir": 1,
		"keys": [
			{ "f": 8, "tl": 0.08, "hd": 0.05, "fl": [10.0, 14.0], "bl": [-8.0, 16.0], "ff": 0.4, "bf": 0.5,
				"arm": [0.9, 0.5], "blade": 1.75, "len": 1.0, "twist": 1.0, "off": [-1.4, 0.75], "stop": true },
			{ "f": 11, "tl": 0.25, "hd": -0.05, "arm": [-0.45, 0.62], "blade": 1.25, "len": 0.25, "off": [-0.4, 0.7] },
			{ "f": 13, "tl": 0.4, "hd": -0.2, "fl": [13.0, 16.0], "bl": [-9.0, 18.0], "arm": [-1.25, 0.95], "blade": 1.15,
				"len": -1.0, "off": [0.6, 0.85] },
			{ "f": 18, "tl": 0.5, "hd": -0.28, "arm": [-1.75, 0.97], "blade": 1.96, "off": [1.0, 0.9] },
			{ "f": 22, "tl": 0.45, "hd": -0.24, "arm": [-1.65, 0.9], "blade": 2.15, "off": [0.9, 0.88], "stop": true },
		],
	},
	# Zenith (up + Attack in the air): both hands pull the sword down in front of the belly, the point up past the face,
	# knees tucked under (the coil); then the whole body uncoils upward, legs driving down long and toes pointed, the arms
	# punching the point straight up overhead. Whoever it meets is run through and held up on it (12 frames or so), then the
	# wrists flick it forward and they're flung off it, up: a kill blow.
	"sword_uair": {
		"name": "zenith", "air": true, "startup": 16, "active": 5, "recovery": 24, "share": 0.65,
		"hitbox": [["blade", 4]], "r": 9.0, "stun": 30, "kb": 40.0, "pop": 860.0, "kill": true, "spin": -6.0, "impale": true,
		"fling_at": 31, "grav": [0.5, 0.45], "rec": 12.0, "tele": true, "weight": 2, "reuse": 12, "hold": 19, "grip": true,
		"two_hand": true, "blade_dir": -1,
		"keys": [
			{ "f": 8, "tl": 0.3, "hd": 0.1, "fl": [8.0, 12.0], "bl": [-6.0, 14.0], "ff": 0.4, "bf": 0.5,
				"arm": [-0.4, 0.36], "blade": -3.0, "twist": 1.0 },
			{ "f": 11, "tl": 0.32, "hd": 0.14, "arm": [-0.35, 0.33], "blade": -3.05, "stop": true },
			{ "f": 14, "tl": 0.12, "hd": 0.25, "fl": [6.0, 19.0], "bl": [-5.0, 20.0], "ff": 0.5, "bf": 0.55,
				"arm": [-2.6, 0.72], "blade": -3.06 },
			{ "f": 16, "tl": -0.04, "hd": 0.32, "fl": [4.0, 23.0], "bl": [-4.0, 24.0], "ff": 0.6, "bf": 0.6,
				"arm": [-3.02, 0.97], "blade": -3.08 },
			{ "f": 21, "tl": -0.05, "hd": 0.33, "arm": [-3.04, 0.98], "blade": -3.09 },
			{ "f": 30, "tl": -0.02, "hd": 0.3, "fl": [6.0, 21.0], "bl": [-5.0, 22.0], "arm": [-3.0, 0.95], "blade": -3.1,
				"stop": true },
			{ "f": 33, "tl": 0.25, "hd": 0.15, "arm": [-2.55, 0.97], "blade": -2.45 },
			{ "f": 40, "tl": 0.2, "hd": 0.1, "fl": [8.0, 16.0], "bl": [-6.0, 17.0], "arm": [-2.3, 0.9], "blade": -2.25,
				"stop": true },
		],
	},
	# Falling Cleave (down + Attack in the air; the edgeguard): both hands haul the sword up over the head, the blade laid
	# far back, the body leaning back with the knees tucked (the tell); then it's chopped down in front, from level ahead
	# to straight under your feet, the body folding over it and the knees snapping up out of its way. A spike kill (on
	# someone standing: floored instead, like the stomp).
	"sword_dair": {
		"name": "falling cleave", "air": true, "startup": 18, "active": 6, "recovery": 22, "share": 0.6,
		"hitbox": [["blade", 4]], "r": 6.0, "stun": 30, "kb": 420.0, "pop": -380.0, "kill": true, "spin": 6.0,
		"floor_kb": 250.0, "grav": [0.45, 0.8], "rec": 12.0, "tele": true, "weight": 2, "reuse": 12, "hold": 4, "grip": true,
		"two_hand": true, "front": true, "blade_dir": -1,
		"keys": [
			{ "f": 10, "tl": -0.1, "hd": 0.15, "fl": [9.0, 15.0], "bl": [-7.0, 16.0], "ff": 0.4, "bf": 0.5,
				"arm": [-2.9, 0.72], "blade": -3.9, "twist": 1.0 },
			{ "f": 14, "tl": -0.14, "hd": 0.18, "arm": [-2.95, 0.7], "blade": -4.0, "stop": true },
			{ "f": 16, "tl": 0.28, "hd": -0.05, "arm": [-2.4, 0.9], "blade": -2.65 },
			{ "f": 18, "tl": 0.6, "hd": -0.3, "fl": [12.0, 11.0], "bl": [-4.0, 12.0], "arm": [-1.7, 0.97], "blade": -1.64 },
			{ "f": 24, "tl": 0.95, "hd": -0.5, "arm": [-0.35, 0.95], "blade": 0.14 },
			{ "f": 28, "tl": 0.9, "hd": -0.45, "arm": [-0.2, 0.9], "blade": 0.25, "stop": true },
		],
	},
}
