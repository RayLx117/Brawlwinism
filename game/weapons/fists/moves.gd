extends RefCounted
## Every attack, and the rules all attacks follow (docs/combat-standard.md explains them in full).
##
## Timing is in frames (60 a second), counted from the frame the move starts (t = 0):
##   startup   frames before it can hit: the hitbox is live from t = startup...
##   active    ...for this many frames...
##   recovery  ...then this many frames before you can act again. Total = startup + active + recovery.
##   link      in a string: a press buffered during the move chains into the next hit from this frame (string moves only)
##   next      where in the string the next press goes (1 = cross, 2 = finisher, 0 = the string is over)
## The hit:
##   hitbox    [[limb, points from the tip], ...]: the striking part, a capsule of radius r along the fist and forearm
##             (fa/ba, 2 points) or the foot and shin (fl/bl, 3 points). Live frames are also tested along the path the tip
##             swept since the last frame, so a fast swing can't skip past anyone.
##   dmg       % added      stun   frames of hitstun (combo hits)      kb / pop   sideways / upward launch, px/s (pop < 0 spikes)
##   push      a combo hit on someone on the floor (no pop): they slide back this many px (more the more damaged they are)
##   lock      a string hit: locks them while you keep attacking (core/tuning.gd LOCK_*): they hang if off the floor, and are
##             eased out if closer than your running move's gap; never pulled in or carried along (this is their spot, px)
##   push      ...and a locked hit shoves them back this far (px); the next move's lunge closes it again
##   gap       the spacing a move lands at (centre to centre, px; default its lock): its lunge stops dead there (an aerial:
##             its drift never closes inside it before the hit, and doesn't speed back up after it)
##   twist     the torso turns into the punch: the other shoulder draws back this share of the shoulder push (sp)
##   plant     planted feet (animations/feet.gd): each foot holds its spot on the floor while the body moves over it, both
##             soles on the floor; steps [[foot "f"/"b", from, to], ...] are when a foot glides to its keyed spot
##   skid      the lunge's speed slides on after its window (otherwise it ends dead: planted, no slide into them)
##   arrive    the carried speed is spread over the startup so it lands on the gap on the contact frame (the dash punch)
##   kill      a kill blow: the target ragdolls and the launch grows with their damage (spin: how fast they tumble)
##   down      a knockdown kill: swept flat onto the floor, never a launch (lsk: how much damage grows its launch)
##   floor_kb  a spike kill on someone standing floors them instead (a knockdown, swept this fast away from you)
##   rise_cap  an aerial that hits cuts your own rise to this (px/s up), so a juggle pops them clear above you
##   rebound   an aerial that kills bounces you up off them this fast (px/s), never through them
##   two_sided knocks them away from you whichever side they're on    front: only hits in front of you
##   jc        on hit, jump straight out once the hit frames are over (the attack ends: you're free in the air)
## Movement:
##   lunge     [from frame, frames, speed]: ground attacks plant you, only the lunge moves you
##   hop       the attacker leaves the floor at the strike (the uppercut)
##   float     aerials drift a little toward their direction at the strike: [vx toward facing (added, capped at vx_cap), vy]
##   grav      aerials: gravity multiplier [during startup, during active]
##   land      aerials: landing on the floor ends the move with this many frames of landing lag
## Look (view only):
##   swing     the swing effect (fx/fx_view.gd): "split" = air parting around the striking limb; otherwise ink hairlines
## Animation (keys): the body is keyed, frame by frame. Each key is { f: frame, e: easing into it, channels... }; a channel holds
##   its last key until the hit frames are over, and the recovery eases everything back to the stance at rate rec (per second).
##   Channels: tl hd dx sp ff bf, fa1 fa2 ba1 ba2 fl1 fl2 bl1 bl2 (angles, see rig.gd), fl / bl = [x, y] ankle target from the hip
##   (solved by IK), fa / ba = [x, y] fist target from the shoulder, forward and down, along the chest as keyed so far (IK;
##   the arm reaches 36.75 at full stretch), st = rear-leg stretch. Channels a move never keys follow the stance as usual.
##   Easings: lin, in (speeds up: loading), out (fast then settles: strikes), io (smooth), snap (jumps there at once).
##   The key on the first active frame is the contact pose (reached "lin" from a driving key the frame before); the last key
##   must sit before startup + active + hold (keys_end), where the recovery takes over.
##   The first key starts from wherever the body was when the move began, so moves flow out of anything.
## Feel:
##   tele      a kill blow's telegraph: ink gathers on the striking limb through the wind-up
##   weight    0 light, 1 medium, 2 heavy: which swing / impact sounds and how big the impact effects are
##   reuse     frames after the move ends before the same move can start again (not a chained string hit): less spam,
##             scaled by the move's value (light 4, medium 6, kill blows 10). A press in the delay is held, never dropped,
##             so it only reads as a touch more recovery. A chained press skips it
##   group     moves sharing one reuse delay (the ground string: after a finisher, the next jab waits its delay)
##   hits      several hits in one move: [{ at: frame, n: frames, then any hit fields (share stun kb pop lock push ...; null
##             drops one) }];
##             the hitbox is live only in the windows, and each window can hit the same fighter again (Crosscut)
##   opener    starts a string: a press during another move never chains into it; it comes out once that move ends, after
##             its reuse delay (the sword's Draw Cut, so Draw Cut > Sweeping Cut never loops as a true combo)

const H := PI / 2.0
const GUARD_FA := { "fa1": -0.15, "fa2": -2.1 }
const GUARD_BA := { "ba1": -0.15, "ba2": -2.1 }

## every move: the fists' below, plus each weapon's table merged in at start-up (weapons/sword/moves.gd)
static var MOVES := {
	# ---------------------------------------------------------------- ground string: jab > cross > finisher
	# the jab: a clear load (weight settles back, hips turn a touch away, the lead fist draws to the cheek), then the front
	# foot steps in as the lead shoulder rolls and the fist shoots straight out at head height, the rear fist tight at the
	# chin; the body rolls on through behind the fist at full reach, then it comes back along the same line, the rear foot
	# dragging up after the step
	"jab": {
		"name": "jab", "air": false, "startup": 14, "active": 3, "recovery": 21, "link": 21, "next": 1,
		"hitbox": [["fa", 2]], "r": 7.0, "dmg": 2.5, "stun": 59, "kb": 110.0, "pop": 0.0, "lock": 92.0, "gap": 82.0, "push": 14.0, "jc": true,
		"lunge": [6, 9, 114.0], "rec": 11.0, "weight": 0, "reuse": 5, "group": "string", "hold": 8, "plant": true, "twist": 0.5, "steps": [["f", 6, 14], ["b", 16, 24]], "swing": "split",
		"keys": [
			{ "f": 8, "e": "io", "tl": 0.2, "hp": -0.08, "hd": -0.25, "dx": -2.0, "sp": -1.5, "fa": [14.0, -6.0], "fa3": -0.3,
				"ba": [12.0, -8.0], "fl": [12.0, 22.0], "bl": [-15.0, 22.0], "bf": 0.0, "st": 1.0 },
			{ "f": 13, "e": "io", "tl": 0.36, "hp": 0.0, "dx": 1.5, "sp": 2.0, "fa": [27.0, -4.0], "fa3": -0.1 },
			{ "f": 14, "e": "lin", "tl": 0.52, "hd": -0.45, "dx": 4.5, "sp": 6.0, "fa": [37.0, -5.0], "fa3": 0.0, "ba": [11.0, -9.0],
				"fl": [16.0, 23.0], "bl": [-17.0, 23.5], "bf": 0.45, "st": 1.0 },
			{ "f": 18, "e": "out", "tl": 0.56, "dx": 5.0, "fa": [37.0, -4.0] },
			{ "f": 24, "e": "io", "tl": 0.44, "dx": 3.0, "sp": 3.0, "fa": [31.0, 0.0], "fa3": -0.1, "bl": [-14.5, 23.0], "bf": 0.2, "st": 1.0 },
		],
	},
	# the cross: the rear fist cocks back by the ear as the hips turn away and the knees load; the front foot steps, the hips
	# drive round a frame ahead of the shoulder off the rear foot (heel up, rear leg straightening), the rear fist goes
	# straight through at head height and the lead fist snaps back to the chin; the body keeps rolling through behind the
	# fist at full reach before it all comes home
	"cross": {
		"name": "cross", "air": false, "startup": 16, "active": 3, "recovery": 25, "link": 22, "next": 2,
		"hitbox": [["ba", 2]], "r": 7.0, "dmg": 3.5, "stun": 57, "kb": 150.0, "pop": 0.0, "lock": 92.0, "gap": 86.0, "push": 16.0, "jc": true,
		"lunge": [9, 9, 132.0], "rec": 10.0, "weight": 1, "reuse": 8, "group": "string", "push_arm": "ba", "hold": 10, "plant": true, "twist": 0.5,
		"steps": [["f", 11, 16], ["b", 20, 28]],
		"keys": [
			{ "f": 10, "e": "io", "tl": 0.2, "hp": -0.16, "hd": -0.22, "dx": -2.5, "sp": 0.0, "ba": [6.0, -6.0], "ba3": -0.3,
				"fa": [23.0, -3.0], "fl": [13.0, 22.0], "bl": [-15.5, 22.0], "bf": 0.0, "st": 1.0 },
			{ "f": 15, "e": "io", "tl": 0.46, "hp": 0.1, "dx": 2.0, "bf": 0.7, "st": 1.05, "ba": [19.0, -7.0] },
			{ "f": 16, "e": "lin", "tl": 0.62, "hd": -0.7, "dx": 5.0, "sp": 7.0, "ba": [37.0, -5.0], "ba3": 0.0, "fa": [11.0, -9.0],
				"fl": [16.0, 22.5], "bl": [-18.0, 23.5], "bf": 0.95, "st": 1.08 },
			{ "f": 20, "e": "out", "tl": 0.7, "hp": 0.2, "dx": 6.0, "bf": 1.0, "st": 1.1, "ba": [37.0, -4.0] },
			{ "f": 27, "e": "io", "tl": 0.55, "hp": 0.05, "dx": 4.0, "sp": 4.0, "ba": [32.0, 0.0], "ba3": -0.1, "bl": [-15.0, 23.0],
				"bf": 0.5, "st": 1.12 },
		],
	},
	# neutral finisher: the boxer's rocket. Slips in close on a long glide (feet planted), bobbing down low under their guard,
	# knees deep, head tucked, the lead fist dropped to the belly and the rear fist guarding the chin; held a beat while the
	# ink gathers. Then the legs fire all at once off both feet: the fist leaves from the centre of the body and goes
	# straight up past their chin like a rocket, the whole body springing up behind it and on into the air
	"uppercut": {
		"name": "uppercut", "air": false, "startup": 30, "active": 4, "recovery": 42, "next": 0,
		"hitbox": [["fa", 2]], "r": 8.0, "dmg": 6.0, "stun": 33, "kb": 300.0, "pop": 820.0, "kill": true, "spin": -7.5,
		"gap": 60.0, "lunge": [5, 16, 232.0], "hop": 470.0, "rec": 12.0, "tele": true, "weight": 2, "reuse": 12, "group": "string", "hold": 11, "plant": true,
		"steps": [["f", 4, 14], ["b", 11, 21]],
		"keys": [
			{ "f": 6, "e": "io", "tl": 0.45, "hd": -0.15, "dx": 0.0, "sp": 0.0, "fa": [8.0, 9.0], "ba": [10.0, -6.0],
				"fl": [16.0, 19.5], "bl": [-17.0, 20.5], "ff": 0.0, "bf": 0.2 },
			{ "f": 15, "e": "io", "tl": 0.5, "hd": 0.25, "dx": 0.0, "fa": [3.0, 15.0], "fa3": -0.2, "ba": [9.0, -3.0],
				"fl": [16.0, 13.0], "bl": [-17.0, 13.5], "bf": 0.1 },
			{ "f": 25, "e": "lin", "tl": 0.54, "hd": 0.3, "dx": -1.0, "fa": [1.0, 16.5], "fl": [15.5, 12.0], "bl": [-16.5, 12.5] },
			{ "f": 29, "e": "in", "tl": 0.32, "hd": -0.05, "dx": 4.0, "fa": [6.0, 6.0], "ba": [6.0, 2.0],
				"fl": [12.0, 20.0], "bl": [-13.0, 20.5], "ff": 0.3, "bf": 0.7 },
			{ "f": 30, "e": "lin", "tl": -0.02, "hd": -0.35, "dx": 7.0, "sp": 3.0, "fa": [14.0, -18.0], "fa3": 0.0, "ba": [-2.0, 12.0],
				"fl": [9.0, 23.5], "bl": [-11.0, 23.5], "ff": 0.9, "bf": 1.0 },
			{ "f": 32, "e": "out", "tl": -0.22, "hd": -0.45, "dx": 7.0, "fa": [6.0, -35.0] },
			{ "f": 39, "e": "io", "tl": -0.3, "hd": -0.3, "fa": [3.0, -33.0], "fa3": 0.2, "ba": [6.0, 4.0],
				"fl": [10.0, 21.0], "bl": [-12.0, 19.0], "ff": 0.5, "bf": 0.7 },
		],
	},
	# side finisher: an overhand haymaker. The lead fist cocks high behind the head while the rear arm reaches out to measure,
	# held as the front foot reaches out on a long step; the hips and rear leg drive, then it comes over the top to the face
	# with the body thrown in behind it, down through the target and on across the body
	"sucker": {
		"name": "sucker punch", "air": false, "startup": 30, "active": 4, "recovery": 45, "next": 0,
		"hitbox": [["fa", 2]], "r": 8.0, "dmg": 5.5, "stun": 30, "kb": 560.0, "pop": 230.0, "kill": true, "spin": -9.0,
		"gap": 92.0, "lunge": [16, 14, 189.0], "rec": 11.0, "tele": true, "weight": 2, "reuse": 12, "group": "string", "hold": 11, "turn": true, "plant": true,
		"steps": [["f", 16, 25], ["b", 31, 40]],
		"keys": [
			{ "f": 16, "e": "io", "tl": -0.38, "hd": 0.08, "dx": -3.0, "sp": 0.0, "fa1": 2.75 + 0.38, "fa2": -0.55, "ba": [24.0, -3.0],
				"fl": [8.5, 22.0], "bl": [-12.5, 22.0], "ff": 0.0, "bf": 0.0 },
			{ "f": 21, "e": "io", "fl": [20.0, 22.5] },
			{ "f": 26, "e": "lin", "tl": -0.44, "dx": -4.0, "fa1": 2.88 + 0.44, "fl": [20.0, 22.5], "bl": [-20.0, 24.0], "bf": 0.8 },
			{ "f": 29, "e": "io", "tl": 0.2, "dx": 1.0, "fa1": 3.0, "bl1": 0.8, "bl2": 0.25, "bf": 0.6, "bl": null },
			{ "f": 30, "e": "lin", "tl": 0.5, "hd": -0.3, "dx": 5.0, "sp": 6.0, "fa1": 4.05, "fa2": -0.1, "ba1": 0.95, "ba2": -0.55,
				"fl1": -0.75, "fl2": 0.95, "ff": 0.0, "bf": 0.5, "fl": null },
			{ "f": 32, "e": "out", "tl": 0.62, "hd": -0.32, "dx": 6.0, "fa1": TAU - 1.5 - 0.62 },
			{ "f": 37, "e": "lin", "fa1": TAU - 1.3 - 0.62, "tl": 0.68, "dx": 6.5 },
			{ "f": 42, "e": "io", "fa1": TAU - 0.75 - 0.7, "fa2": -0.45, "tl": 0.7, "hd": -0.25, "sp": 3.0 },
		],
	},
	# down finisher: the headbutt, a knockdown. Both hands reach out and grab them by the collar on a short glide in (feet
	# planted); held a beat while the ink gathers on the head, the body rears back, chin up, pulling them in. Then the rear
	# leg drives, the hands yank them onto it and the forehead snaps down and through their face, the whole body pitching in
	# behind it; the hands let go with a shove as it comes back. Swept flat onto the floor, never a launch.
	"headbutt": {
		"name": "headbutt", "air": false, "startup": 30, "active": 4, "recovery": 42, "next": 0,
		"hitbox": [["hd", 2]], "r": 9.0, "dmg": 6.0, "stun": 30, "kb": 280.0, "pop": 230.0, "kill": true, "down": true, "lsk": 0.25,
		"spin": -4.5, "gap": 56.0, "lunge": [3, 12, 260.0], "rec": 11.0, "tele": true, "weight": 2, "reuse": 12, "group": "string",
		"hold": 11, "plant": true, "steps": [["f", 3, 12], ["b", 10, 18]],
		"keys": [
			{ "f": 8, "e": "io", "tl": 0.15, "hd": -0.05, "dx": 0.0, "sp": 2.0, "fa": [33.0, -11.0], "fa3": 0.3, "ba": [31.0, -9.0],
				"ba3": 0.3, "fl": [15.0, 22.0], "bl": [-16.0, 22.0], "ff": 0.0, "bf": 0.2, "st": 1.0 },
			{ "f": 18, "e": "io", "tl": -0.38, "hd": -0.3, "dx": -4.5, "sp": 0.0, "fa": [29.0, -14.0], "ba": [27.0, -12.0],
				"fl": [14.0, 20.5], "bl": [-16.0, 20.5], "bf": 0.1 },
			{ "f": 26, "e": "lin", "tl": -0.5, "hd": -0.38, "dx": -6.0, "fa": [28.0, -15.0], "ba": [26.0, -13.0],
				"fl": [14.0, 20.0], "bl": [-16.0, 20.0] },
			{ "f": 29, "e": "in", "tl": -0.05, "hd": 0.05, "dx": 0.0, "fa": [24.0, -11.0], "ba": [22.0, -9.0],
				"fl": [15.0, 21.5], "bl": [-17.5, 22.5], "bf": 0.6, "st": 1.05 },
			{ "f": 30, "e": "lin", "tl": 0.45, "hd": 0.45, "dx": 6.0, "sp": 3.0, "fa": [19.0, -6.0], "ba": [17.0, -4.0],
				"fl": [16.0, 22.5], "bl": [-19.0, 23.5], "bf": 0.9, "st": 1.1 },
			{ "f": 33, "e": "out", "tl": 0.58, "hd": 0.52, "dx": 7.5, "fa": [16.0, -3.0], "ba": [14.0, -1.0] },
			{ "f": 41, "e": "io", "tl": 0.35, "hd": 0.2, "dx": 4.5, "sp": 4.0, "fa": [31.0, -2.0], "fa3": 0.0, "ba": [28.0, 0.0],
				"ba3": 0.0, "bl": [-16.0, 23.0], "bf": 0.4, "st": 1.05 },
		],
	},
	# ---------------------------------------------------------------- out of movement
	# out of a ground dash: the dash's speed carries into a long lunging straight. Low and leaning, the lead fist cocked at the
	# cheek as the front foot reaches out; the rear leg drives straight, the fist goes through at head height with the body
	# stretched out behind it and the rear fist guarding, then the rear foot drags up as it comes back
	"dash_punch": {
		"name": "dash punch", "air": false, "startup": 11, "active": 4, "recovery": 25, "link": 21, "next": 1,
		"hitbox": [["fa", 2]], "r": 7.0, "dmg": 3.0, "stun": 64, "kb": 210.0, "pop": 0.0, "lock": 100.0, "push": 12.0, "jc": true,
		"lunge": [0, 15, 286.0], "skid": true, "arrive": true, "rec": 11.0, "weight": 1, "reuse": 8, "hold": 10, "plant": "skid", "swing": "split",
		"keys": [
			{ "f": 5, "e": "io", "tl": 0.5, "hd": -0.3, "dx": 0.0, "sp": 0.0, "fa": [14.0, -4.0], "fa3": -0.3, "ba": [12.0, -7.0],
				"fl": [16.0, 21.0], "bl": [-17.0, 19.0], "ff": 0.0, "bf": 0.55, "st": 1.05 },
			{ "f": 10, "e": "io", "tl": 0.55, "dx": 6.0, "sp": 3.0, "fa": [26.0, -4.0], "fa3": -0.1 },
			{ "f": 11, "e": "lin", "tl": 0.62, "hd": -0.45, "dx": 12.0, "sp": 7.0, "fa": [37.0, -4.0], "fa3": 0.0, "ba": [11.0, -9.0],
				"fl": [18.0, 21.5], "bl": [-20.0, 19.0], "ff": 0.0, "bf": 0.6, "st": 1.15 },
			{ "f": 15, "e": "out", "tl": 0.66, "dx": 14.0, "fa": [37.0, -3.0], "st": 1.34 },
			{ "f": 21, "e": "io", "tl": 0.48, "dx": 9.0, "sp": 3.0, "fa": [31.0, 0.0], "fa3": -0.1, "bl": [-15.0, 20.0], "bf": 0.35, "st": 1.05 },
		],
	},
	# crouching: a short snap kick to the shin, staying low. The lead knee starts up and chambers under the body as the
	# weight sinks onto the planted rear leg (kept at crouch depth), then the foot snaps out along the floor with the body
	# easing back against it, holds, and folds back into the crouch
	"low_kick": {
		"name": "low kick", "air": false, "startup": 14, "active": 3, "recovery": 22, "link": 21, "next": 1,
		"hitbox": [["fl", 3]], "r": 7.0, "dmg": 2.0, "stun": 60, "kb": 100.0, "pop": 0.0, "lock": 92.0, "push": 8.0, "jc": true,
		"lunge": [5, 8, 75.0], "rec": 12.0, "weight": 0, "reuse": 5, "crouch": true, "hold": 6,
		"keys": [
			{ "f": 3, "e": "io", "tl": 0.72, "fl": [8.0, 9.0], "ff": 0.3 },
			{ "f": 8, "e": "io", "tl": 0.6, "hd": -0.45, "dx": -3.0, "sp": 0.0, "fa": [20.0, -3.0], "ba": [12.0, -8.0],
				"fl": [6.0, 6.0], "ff": 0.5 },
			{ "f": 13, "e": "io", "tl": 0.52, "dx": 0.0, "fl": [14.0, 8.0], "ff": 0.3 },
			{ "f": 14, "e": "lin", "tl": 0.45, "hd": -0.35, "dx": 4.0, "fl": [27.0, 10.5], "ff": -0.15, "fa": [18.0, -4.0] },
			{ "f": 17, "e": "out", "tl": 0.42, "dx": 5.0, "fl": [28.5, 11.0] },
			{ "f": 22, "e": "io", "tl": 0.6, "dx": 2.0, "fl": [11.0, 10.5], "ff": 0.1 },
		],
	},
	# out of a slide: the lead knee folds in, then the foot flicks up off the floor and lifts them, the body laid right back,
	# and keeps rising after the contact. The slide carries on
	"slide_kick": {
		"name": "slide kick", "air": false, "startup": 8, "active": 7, "recovery": 24, "next": 0,
		"hitbox": [["fl", 3]], "r": 8.0, "dmg": 3.0, "stun": 61, "kb": 200.0, "pop": 760.0, "jc": true,
		"rec": 12.0, "weight": 1, "reuse": 8, "slide": true, "keep": 0.6, "hold": 9,
		"keys": [
			{ "f": 5, "e": "io", "fl2": 1.4, "ff": 0.25, "tl": -0.25, "hd": 0.15 },
			{ "f": 7, "e": "io", "fl1": -1.4, "fl2": 0.7, "tl": -0.6, "hd": 0.4, "fa1": 0.8, "fa2": -0.7, "ba1": 1.8, "ba2": -0.4 },
			{ "f": 8, "e": "lin", "fl1": -2.03, "fl2": 0.0, "ff": -0.75, "bl1": -0.95, "bl2": 2.45, "tl": -1.0, "hd": 0.6,
				"fa1": 1.2, "fa2": -0.6, "ba1": 2.2, "ba2": -0.1 },
			{ "f": 13, "e": "out", "fl1": -2.5, "ff": -0.95, "tl": -1.25, "hd": 0.7 },
			{ "f": 17, "e": "lin", "fl1": -2.52, "tl": -1.25 },
			{ "f": 23, "e": "io", "fl1": -1.7, "fl2": 0.3, "tl": -0.9, "hd": 0.45 },
		],
	},
	# ---------------------------------------------------------------- aerials (picked by the direction held)
	# neutral: both knees tuck up tight, then both legs shoot out at once, arms thrown up and back: hits whoever is on
	# either side; the split opens a touch further past the contact before the legs gather again
	"nair": {
		"name": "split kick", "air": true, "startup": 10, "active": 7, "recovery": 18,
		"hitbox": [["fl", 3], ["bl", 3]], "r": 8.0, "dmg": 2.5, "stun": 40, "kb": 150.0, "pop": 300.0, "two_sided": true, "jc": true,
		"grav": [0.5, 0.5], "rec": 14.0, "weight": 0, "reuse": 5, "hold": 8, "swing": "split",
		"keys": [
			{ "f": 6, "e": "io", "fl1": -1.3, "fl2": 2.3, "bl1": -1.0, "bl2": 2.2, "ff": 0.4, "bf": 0.4, "tl": -0.15, "hd": 0.05,
				"fa1": -1.6, "fa2": -1.4, "ba1": -1.6, "ba2": -1.4, "dx": 0.0, "sp": 0.0 },
			{ "f": 9, "e": "io", "fl1": -1.4, "fl2": 1.2, "bl1": 0.3, "bl2": 1.1, "tl": 0.1, "fa1": -1.6, "ba1": -1.4 },
			{ "f": 10, "e": "lin", "fl1": -1.5, "fl2": 0.04, "ff": -0.05, "bl1": 1.45, "bl2": 0.06, "bf": 1.4, "tl": 0.02, "hd": 0.0,
				"fa1": -2.5, "fa2": -0.6, "ba1": -2.2, "ba2": -0.7 },
			{ "f": 13, "e": "out", "fl1": -1.62, "bl1": 1.58, "fa1": -2.65, "ba1": -2.35 },
			{ "f": 24, "e": "io", "fl1": -1.2, "fl2": 0.9, "bl1": 0.9, "bl2": 0.9, "tl": 0.1 },
		],
	},
	# side: the flying kick, a slightly weaker kill blow. Chambered tight (knee to the chest, held while the ink gathers),
	# then the lead leg drives out with the body laid back behind it, and the body keeps laying back past the contact
	"fair": {
		"name": "flying kick", "air": true, "startup": 13, "active": 5, "recovery": 22,
		"hitbox": [["fl", 3]], "r": 8.0, "dmg": 5.0, "stun": 30, "kb": 520.0, "pop": 300.0, "kill": true, "spin": -8.0, "gap": 88.0,
		"grav": [0.45, 0.55], "rec": 12.0, "tele": true, "weight": 2, "reuse": 12, "hold": 9, "turn": true,
		"float": [200.0, 520.0, 0.4],
		"keys": [
			{ "f": 7, "e": "io", "fl1": -1.45, "fl2": 2.3, "ff": 0.3, "bl1": -0.7, "bl2": 1.9, "bf": 0.4, "tl": -0.15, "hd": 0.05,
				"fa1": -0.9, "fa2": -1.9, "ba1": -0.5, "ba2": -2.0, "dx": 0.0, "sp": 0.0 },
			{ "f": 10, "e": "lin", "fl1": -1.55, "fl2": 2.4, "tl": -0.2 },
			{ "f": 12, "e": "io", "fl1": -1.6, "fl2": 1.3, "tl": -0.5, "hd": 0.3, "fa1": 0.2, "ba1": 0.4 },
			{ "f": 13, "e": "lin", "fl1": -1.62, "fl2": 0.02, "ff": -0.05, "bl1": -0.35, "bl2": 1.5, "bf": 0.3, "tl": -0.85, "hd": 0.6,
				"dx": 6.0, "fa1": 1.0, "fa2": -0.4, "ba1": 1.25, "ba2": -0.5 },
			{ "f": 17, "e": "out", "tl": -0.98, "hd": 0.68, "dx": 7.0, "fl1": -1.68 },
			{ "f": 24, "e": "io", "tl": -0.6, "fl1": -1.4, "fl2": 0.6, "bl1": -0.5 },
		],
	},
	# up: the flip kick, a juggle. The knee comes up as the body leans in, then the lead leg swings up in front of the face
	# and on over the head
	"uair": {
		"name": "flip kick", "air": true, "startup": 10, "active": 6, "recovery": 19,
		"hitbox": [["fl", 3]], "r": 8.0, "dmg": 3.5, "stun": 34, "kb": 60.0, "pop": 720.0, "jc": true, "rise_cap": 250.0,
		"grav": [0.6, 0.6], "rec": 14.0, "weight": 1, "reuse": 8, "float_up": -250.0, "hold": 8,
		"keys": [
			{ "f": 6, "e": "io", "fl1": -1.2, "fl2": 2.1, "ff": 0.4, "bl1": -0.5, "bl2": 1.6, "bf": 0.5, "tl": 0.22,
				"fa1": 0.2, "fa2": -1.6, "ba1": 0.4, "ba2": -1.6, "dx": 0.0, "sp": 0.0 },
			{ "f": 9, "e": "io", "fl1": -1.95, "fl2": 0.6, "tl": 0.0, "hd": -0.15 },
			{ "f": 10, "e": "lin", "fl1": -2.6, "fl2": 0.05, "ff": -1.1, "bl1": 0.3, "bl2": 0.5, "bf": 0.6, "tl": -0.3, "hd": -0.3,
				"fa1": 0.6, "fa2": -0.3, "ba1": 0.8, "ba2": -0.3 },
			{ "f": 12, "e": "out", "fl1": -2.95, "ff": -1.35, "tl": -0.45, "hd": -0.35, "fa1": 0.7, "ba1": 0.9, "bl1": 0.35 },
			{ "f": 23, "e": "io", "fl1": -2.3, "fl2": 0.5, "tl": -0.2 },
		],
	},
	# down: the stomp, a kill spike. Both knees hauled up to the chest with the arms high, a clear hang, then both feet
	# drive straight down together and stay driven through the floor line
	"dair": {
		"name": "stomp", "air": true, "startup": 24, "active": 8, "recovery": 21,
		"hitbox": [["fl", 3], ["bl", 3]], "r": 9.0, "dmg": 5.5, "stun": 30, "kb": 90.0, "pop": -760.0, "kill": true, "spin": 6.0,
		"floor_kb": 250.0, "rebound": 350.0, "grav": [0.25, 1.0], "rec": 14.0, "tele": true, "weight": 2, "reuse": 12, "hold": 5,
		"float_down": 520.0, "hang": 80.0,
		"keys": [
			{ "f": 16, "e": "io", "fl1": -1.45, "fl2": 2.3, "ff": 0.3, "bl1": -1.25, "bl2": 2.2, "bf": 0.3, "tl": 0.05, "hd": 0.1,
				"fa1": -2.5, "fa2": -0.9, "ba1": -2.3, "ba2": -0.8, "dx": 0.0, "sp": 0.0 },
			{ "f": 20, "e": "lin", "fl1": -1.52, "bl1": -1.32, "fa1": -2.6 },
			{ "f": 23, "e": "io", "fl1": -0.8, "fl2": 1.1, "bl1": -0.7, "bl2": 1.1, "tl": 0.12, "fa1": -2.65 },
			{ "f": 24, "e": "lin", "fl1": 0.06, "fl2": 0.02, "ff": 0.05, "bl1": -0.12, "bl2": 0.06, "bf": 0.1, "tl": 0.18, "hd": 0.2,
				"fa1": -2.7, "fa2": -0.3, "ba1": -2.4, "ba2": -0.4 },
			{ "f": 28, "e": "out", "tl": 0.24, "fa1": -2.8, "ba1": -2.55 },
		],
	},
}

## channels a move can key besides the pose keys
const EXTRA := ["st"]

static var TRACKS := {}   # move -> { channel: [[frame, value, easing], ...] } (built once)


static func _static_init() -> void:
	var Rig = preload("res://characters/rig.gd")
	var STANCE: Dictionary = preload("res://animations/poses.gd").STANCE
	var sword: Dictionary = preload("res://weapons/sword/moves.gd").MOVES
	for id in sword:
		MOVES[id] = sword[id].duplicate(true)   # (a const table is read-only)
	for id in MOVES:
		var mv: Dictionary = MOVES[id]
		if mv.has("hits"):   # each hit window as a whole move (at_hit)
			var ws := []
			for w in mv.hits:
				var m: Dictionary = mv.duplicate()
				m.erase("hits")
				for k in w:   # (null: this hit doesn't have that field)
					if w[k] == null:
						m.erase(k)
					else:
						m[k] = w[k]
				ws.append(m)
			mv["_hits"] = ws
		var tr := {}
		if mv.get("grip", false):   # keyed by the grip (weapons/sword/sword.gd), not by joint
			TRACKS[id] = tr
			continue
		var held := { "tl": STANCE.lean, "hp": STANCE.pelvis, "ab": STANCE.belly, "ch": STANCE.chest }   # the spine so far
		for key in mv.keys:
			var k: Dictionary = key.duplicate()
			for c in held:
				if k.has(c):
					held[c] = float(k[c])
			# IK goals become angles: arms from a fist target (from the shoulder, along the chest as keyed so far)...
			for arm in ["fa", "ba"]:
				if k.has(arm) and k[arm] is Array:
					var chest: float = held.tl + held.hp + held.ab + held.ch
					var a: Vector2 = Rig.arm_ik(chest, Vector2(k[arm][0], k[arm][1]))
					k[arm + "1"] = a.x
					k[arm + "2"] = a.y
					k.erase(arm)
			# ...legs from an ankle target (no torso dependence)
			for leg in ["fl", "bl"]:
				if k.has(leg):
					if k[leg] != null:
						var a: Vector2 = Rig.leg_ik(k[leg][0], k[leg][1])
						k[leg + "1"] = a.x
						k[leg + "2"] = a.y
					k.erase(leg)
			for ch in k:
				if ch == "f" or ch == "e":
					continue
				if not tr.has(ch):
					tr[ch] = []
				tr[ch].append([int(k.f), float(k[ch]), String(k.get("e", "io"))])
		TRACKS[id] = tr


## how long after a move ends a press still carries its string on (frames): a light string hit (lock, chaining into a light
## hit) only as long as its stun (as the 2nd hit of a combo, after decay) still covers that next hit, +3 spare (so a press that chains always combos); otherwise -1:
## State.COMBO_GAP (a late finisher still comes out, but they're free first: kill blows are parryable out of rhythm)
static func chain_after(id: String) -> int:
	var mv: Dictionary = MOVES.get(id, {})
	if mv.has("lock") and int(mv.get("next", 0)) == 1:
		var stun := int(round(float(mv.stun) * (1.0 - preload("res://core/tuning.gd").STUN_DECAY)))   # (as hit 2 of a combo)
		return maxi(0, stun - (total(mv) - int(mv.startup)) - int(MOVES.cross.startup) - 3)
	return -1


## the spacing (centre to centre, px) a move lands at: its `gap`, else its `lock`, else the fallback
static func gap(mv: Dictionary, fallback: float) -> float:
	return float(mv.get("gap", mv.get("lock", fallback)))


## a move with several hits (`hits`: [{ at, n, and any hit fields: share stun kb pop lock push ... }]): the move as it hits at
## frame t (its window's fields over the move's), or {} between windows. A move without `hits` is itself all through.
static func at_hit(mv: Dictionary, t: int) -> Dictionary:
	if not mv.has("_hits"):
		return mv
	for w in mv._hits:
		if t >= int(w.at) and t < int(w.at) + int(w.n):
			return w
	return {}


static func total(mv: Dictionary) -> int:
	return mv.startup + mv.active + mv.recovery


## the frame the keyed part of the move ends and the recovery starts easing back to the stance
static func keys_end(mv: Dictionary) -> int:
	return mv.startup + mv.active + int(mv.get("hold", 1))


static func curve(u: float, e: String) -> float:
	u = clampf(u, 0.0, 1.0)
	match e:
		"lin": return u
		"in": return u * u
		"out": return 1.0 - (1.0 - u) * (1.0 - u)
		"snap": return 1.0
		_: return u * u * (3.0 - 2.0 * u)


## the move's value for one channel at frame t, starting from v0 (the body when the move began)
static func track_value(track: Array, t: int, v0: float) -> float:
	var f0 := 0
	var a := v0
	for k in track:
		var f1: int = k[0]
		if t < f1:
			var u := float(t - f0) / float(maxi(1, f1 - f0))
			return a + (float(k[1]) - a) * curve(u, k[2])
		f0 = f1
		a = k[1]
	return a


## which move a press brings out. ctx: { ground, slide, dash (in or just out of a ground dash), crouch, dir (-1/0/1), up, down,
## chain (the string's next step: 0 jab, 1 cross, 2 finisher), wpn (the weapon held, "" for fists) }
static func pick(ctx: Dictionary) -> String:
	if ctx.get("wpn", "") == "sword":   # the sword's own kit (docs/sword-moveset.md); a move not built yet stays the fists'
		var id := _sword_pick(ctx)
		if MOVES.has(id):
			return id
	if not ctx.ground:
		if ctx.down and not ctx.up:
			return "dair"
		if ctx.up:
			return "uair"
		if ctx.dir != 0:
			return "fair"
		return "nair"
	if ctx.slide:
		return "slide_kick"
	match ctx.chain:
		1:
			return "cross"
		2:
			if ctx.down:
				return "headbutt"
			if ctx.dir != 0:
				return "sucker"
			return "uppercut"
	if ctx.dash:
		return "dash_punch"
	if ctx.crouch:
		return "low_kick"
	return "jab"


## the sword: two swings (Draw Cut, Sweeping Cut), then your call by direction; on the ground the direction is read on every press
static func _sword_pick(ctx: Dictionary) -> String:
	if not ctx.ground:
		if ctx.down and not ctx.up:
			return "sword_dair"
		if ctx.up:
			return "sword_uair"
		if ctx.dir != 0:
			return "sword_sair"
		return "sword_nair"
	if ctx.slide:
		return "sword_quickdraw"
	if ctx.up:
		return "sword_rising"
	if ctx.down or ctx.crouch:
		return "sword_riposte"
	if ctx.dir != 0 and ctx.chain != 0:
		return "sword_flash"   # (a direction held into a string press: the ender)
	if ctx.dash:
		return "sword_passing"
	if ctx.dir != 0:
		return "sword_flash"
	if ctx.chain == 1:
		return "sword_sting"
	return "sword_draw"
