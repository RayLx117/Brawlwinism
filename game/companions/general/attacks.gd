extends RefCounted
## The Divine General's numbers, attacks and poses (Ray tunes these). Times are in frames at 60 a second, on his own clock:
## his adapting speed-up runs it faster (general.gd). Ported from the prototype (DG, DG_ATK, DG_POSE), plus the upgrades
## marked NEW (docs/cards-and-companions.md).

## the general himself
const TAKE := 0.6          # share of a hit's damage % he takes
const HIT_CAP := 20.0      # armour: no single hit does more than this to him (after TAKE)
const MAX := 500.0         # his damage tops out here; kill blows ragdoll him only from WEAK
const WEAK := 500.0
const REGEN_EVERY := 420   # frames of real time (not sped up)...
const REGEN := 20.0        # ...between heals of this much damage
const SPEED_STEP := 0.1    # +10% speed for each full 100% damage he carries (+50% at 500%)
const WPN_SCALE := 1.25    # every hit he lands adds this much of his owner's weapon damage
const PUSH := 0.04         # share of a hit's knockback that shoves him
const LAUNCH := [0.55, 0.9]   # his ragdoll launch, as a share of a fighter's, at WEAK and at MAX
const WALK := 115.0        # px/s
const GAP := [21, 45]      # frames between attacks (random in this range)
const TURN := 21           # frames you can stay behind him before he turns round
const LEAP_CD := 156
const RAD := 95.0          # his ragdoll body's radius (one heavy body)
const SIT_OUT := 999999    # his owner's knock-out timer while he's in play (they come back when he falls)

## NEW, the Break (the skill route through him): every parried attack cracks his wheel; BREAK_AT cracks in a row (no hit on
## you in between) and he's broken: down on one knee for BROKEN frames, taking full damage with no armour, and kill blows
## ragdoll him at any damage (at LAUNCH[0])
const BREAK_AT := 3
const BROKEN := 150
## NEW, Ascension: the first time he reaches ASCEND% he rises: a roar that throws you back (ASCEND_KB, ASCEND_POP), the
## wheel catches fire, and he gains the Wheel of Judgement
const ASCEND := 250.0
const ASCEND_KB := 700.0
const ASCEND_POP := 420.0
const ASCEND_R := 330.0    # the roar's reach (px from his middle)

## his attacks. tele: frames the red zone shows before it strikes; air: frames in the air (leap, drop); act: live frames;
## rec: recovery. dmg / kb / pop: what a hit does to a fighter (the launch grows with their damage); every hit ragdolls
## except `stun` (popped up and hit-stunned for that many frames). tip: the limb the ink gathers on
const ATK := {
	"cleave": { "tele": 25, "act": 7, "rec": 33, "dmg": 14.0, "kb": 640.0, "pop": 320.0, "lunge": 70.0, "tip": "blade" },
	"backhand": { "tele": 19, "act": 6, "rec": 27, "dmg": 11.0, "kb": 560.0, "pop": 260.0, "tip": "fist", "back": true },
	"heaven": { "tele": 23, "act": 8, "rec": 36, "dmg": 13.0, "kb": 120.0, "pop": 980.0, "tip": "blade" },
	"quake": { "tele": 27, "act": 10, "rec": 42, "dmg": 9.0, "kb": 60.0, "pop": 720.0, "stun": 25, "wave": true, "stomp": true },
	"leap": { "tele": 24, "air": 33, "act": 7, "rec": 42, "dmg": 15.0, "kb": 420.0, "pop": 520.0, "wave": true },
	"drop": { "tele": 36, "air": 13, "act": 6, "rec": 54, "dmg": 0.0, "kb": 0.0, "pop": 0.0, "wave": true },
	# only straight after a quake that lands: steps in, hauls the sword back over his head, sweeps it round through them.
	# delay: frames after the stomp; step: px/s closing in; stand: px from them he plants; arc: how far round it sweeps
	"sweep": { "delay": 6, "tele": 28, "act": 10, "rec": 33, "dmg": 12.0, "kb": 680.0, "pop": 220.0, "step": 700.0, "stand": 300.0,
		"arc": 2.6, "tip": "blade" },
	# a red halo of thorns marks you while he winds the blade arm back; the aim locks for the last `lock` frames; a `gap`
	# beat, then the flash jab along a straight arrow (len, width px), live for `live` frames. A hit skewers you: lifted,
	# held, slammed down to a dead stop and thrown off into the floor (impact damage). A miss holds the jab `miss` frames
	"pierce": { "tele": 72, "lock": 13, "gap": 6, "len": 300.0, "width": 15.0, "live": 6, "miss": 18, "rec": 27, "dmg": 10.0,
		"impact": 6.0, "kb": 680.0, "down": 820.0, "bounce": 460.0, "carry": 0.55, "lunge": 190.0, "back": 130.0, "lift": 16,
		"hold": 42, "slam": 7, "snap": 10, "tip": "blade" },
	# NEW, the Wheel of Judgement (after Ascension): he tears the wheel off his crown and hurls it; it flies out at you along
	# the floor line, spinning, then swings back to him (a boomerang). Jump it or parry it; a hit ragdolls. out: frames out,
	# back: frames home; reach: px it flies; r: its hit radius
	"wheel": { "tele": 30, "out": 34, "back": 30, "rec": 24, "dmg": 12.0, "kb": 600.0, "pop": 380.0, "reach": 520.0, "r": 40.0 },
}

## the stance: heavy and wide, breathing slowly, arms hanging (the blade arm a touch forward), the scarf stirring. t in s
static func idle(t: float) -> Dictionary:
	var b := sin(t * 2.2)
	return { "tl": 0.06 + 0.02 * b, "hd": -0.04 + 0.03 * sin(t * 2.2 - 0.8), "fa1": -0.12 + 0.03 * b, "fa2": -0.25, "ba1": 0.1 - 0.03 * b,
		"ba2": -0.25, "hip": 60.0 - 1.2 * (0.5 + 0.5 * b), "ffx": 22.0, "ffy": 0.0, "bfx": -20.0, "bfy": 0.0, "dx": 0.0, "flare": 0.15 + 0.08 * sin(t * 1.3) }


## attack poses: [wind-up while the zone shows, the strike] (the recovery eases back to the stance)
const POSE := {
	"cleave": [{ "tl": -0.28, "hd": 0.08, "fa1": 2.45, "fa2": -1.3, "ba1": -1.0, "ba2": -0.35, "hip": 54.0, "ffx": 30.0, "bfx": -28.0, "flare": 0.9 },
		{ "tl": 0.5, "hd": -0.12, "fa1": -1.72, "fa2": -0.12, "ba1": 1.05, "ba2": -0.5, "hip": 50.0, "ffx": 40.0, "bfx": -30.0, "flare": 0.45 }],
	"backhand": [{ "tl": 0.42, "hd": 0.05, "ba1": -2.1, "ba2": -1.1, "fa1": -0.5, "fa2": -0.7, "hip": 56.0, "flare": 0.6 },
		{ "tl": -0.38, "hd": 0.22, "ba1": 2.05, "ba2": -0.08, "fa1": 0.35, "fa2": -0.5, "hip": 54.0, "bfx": -34.0, "ffx": 22.0, "flare": 0.85 }],
	"heaven": [{ "tl": 0.55, "hd": -0.3, "fa1": 0.95, "fa2": -0.35, "ba1": 0.6, "ba2": -0.5, "hip": 44.0, "ffx": 26.0, "bfx": -26.0, "flare": 0.25 },
		{ "tl": -0.18, "hd": -0.5, "fa1": -2.95, "fa2": -0.08, "ba1": 0.85, "ba2": -0.3, "hip": 66.0, "ffy": 3.0, "bfy": 6.0, "flare": 1.05 }],
	"quake": [{}, { "tl": 0.32, "hd": 0.2, "fa1": -0.55, "fa2": -0.5, "ba1": 0.75, "ba2": -0.6, "hip": 47.0, "ffx": 34.0, "ffy": 0.0, "bfx": -30.0, "bfy": 0.0, "flare": 0.9 }],
	"leap": [{ "tl": 0.55, "hd": -0.15, "fa1": 0.85, "fa2": -0.6, "ba1": 0.95, "ba2": -0.6, "hip": 42.0, "ffx": 24.0, "bfx": -24.0, "flare": 0.5 },
		{ "tl": 0.85, "hd": 0.25, "fa1": -0.75, "fa2": -0.25, "ba1": -0.35, "ba2": -0.3, "hip": 40.0, "ffx": 32.0, "bfx": -32.0, "flare": 0.3 }],
	"drop": [{ "tl": 0.05, "hd": -0.2, "fa1": -2.7, "fa2": -0.4, "ba1": 2.7, "ba2": 0.4, "hip": 58.0, "ffy": 12.0, "bfy": 6.0, "ffx": 22.0, "bfx": -14.0, "flare": 1.1 },
		{ "tl": 0.85, "hd": 0.25, "fa1": -0.75, "fa2": -0.25, "ba1": -0.35, "ba2": -0.3, "hip": 40.0, "ffx": 32.0, "bfx": -32.0, "flare": 0.3 }],
	# the wheel throw: the back arm reaches up for the crown and cocks it behind his head, then flings it out flat
	"wheel": [{ "tl": -0.3, "hd": -0.25, "ba1": -2.9, "ba2": -0.9, "fa1": 0.5, "fa2": -0.4, "hip": 56.0, "ffx": 28.0, "bfx": -30.0, "flare": 1.0 },
		{ "tl": 0.45, "hd": 0.1, "ba1": -1.45, "ba2": -0.05, "fa1": 0.9, "fa2": -0.3, "hip": 50.0, "ffx": 40.0, "bfx": -32.0, "flare": 0.7 }],
}
const AIR := { "tl": 0.05, "hd": -0.2, "fa1": -2.7, "fa2": -0.4, "ba1": 2.7, "ba2": 0.4, "hip": 58.0, "ffy": 12.0, "bfy": 6.0, "ffx": 22.0, "bfx": -14.0, "flare": 1.1 }
const KNEEL := { "tl": 0.85, "hd": 0.25, "fa1": -0.75, "fa2": -0.25, "ba1": -0.35, "ba2": -0.3, "hip": 40.0, "ffx": 32.0, "bfx": -32.0, "flare": 0.3 }
const ROAR := { "tl": -0.22, "hd": -0.55, "fa1": -1.2, "fa2": -0.9, "ba1": 1.2, "ba2": 0.9, "hip": 62.0, "ffx": 28.0, "bfx": -28.0, "flare": 1.25 }
const RAG := { "tl": -0.3, "hd": -0.3, "fa1": 1.3, "fa2": -0.4, "ba1": 2.0, "ba2": -0.3, "hip": 58.0, "ffx": 26.0, "ffy": 6.0, "bfx": -8.0, "bfy": 10.0, "flare": 0.4 }
## NEW, broken: down on one knee, the blade planted, head hung, the sword arm propping him up
const BROKE := { "tl": 0.7, "hd": 0.55, "fa1": -0.35, "fa2": -0.1, "ba1": 0.4, "ba2": -0.9, "hip": 34.0, "ffx": 30.0, "ffy": 0.0, "bfx": -34.0, "bfy": 0.0, "flare": 0.05 }


## the quake's charge, k 0..1 as the zone fills: the front knee lifting higher and higher, standing tall, leaning back
static func quake_lift(k: float) -> Dictionary:
	var c := k * k * (3.0 - 2.0 * k)
	return { "tl": 0.06 - 0.24 * c, "hd": -0.2 * c, "fa1": -0.12 + 0.95 * c, "fa2": -0.25 - 0.3 * c, "ba1": 0.1 - 1.15 * c,
		"ba2": -0.25 - 1.1 * c, "hip": 60.0 + 4.0 * c, "ffx": 22.0 - 6.0 * c, "ffy": 62.0 * c, "bfx": -16.0 + 4.0 * c, "bfy": 0.0, "flare": 0.2 + 0.6 * c }
