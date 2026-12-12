extends RefCounted
## Every movement number in one place, so they're easy to tune. Speeds in px/s, accelerations in px/s², times in seconds (turned
## into whole frames with F() where the sim counts frames). Game space is 1280 × 720; a fighter stands about 105 px tall.
## The attack numbers (frame data, damage, knockback) live with each move in moves.gd.

const FPS := 60
const DT := 1.0 / FPS
static func F(seconds: float) -> int:   # seconds -> whole frames
	return int(round(seconds * FPS))

const S := 1.25   # rig units -> px

# ---- ground
const RUN_SPEED := 340.0        # top speed on the ground
const WALK_SPEED := 200.0       # the first steps: a short guarded walk...
const WALK_TIME := 0.1          # ...for this long, then it opens into the run (Brawlhalla-lean: barely any ramp)
const GROUND_ACCEL := 3200.0    # speeding up toward the target speed
const GROUND_TURN := 5200.0     # pushing against your own motion (skid and turn)
const GROUND_FRICTION := 3600.0 # no input: stops from a full run in under 0.1 s
const SNIPE_WALK := 200.0       # No Scope: walking with the rifle up (px/s)
const CROUCH_SPEED := 110.0
const CROUCH_ACCEL := 2000.0

# ---- air
const AIR_SPEED := 330.0
const AIR_ACCEL := 2900.0       # strong air control
const AIR_FRICTION := 650.0     # no input in the air: drift slows gently
const GRAVITY := 2600.0
const JUMP_V := 990.0           # full jump: 188 px high, 0.38 s to the top
const DOUBLE_JUMP_V := 900.0    # the somersault double jump: 156 px
const SHORT_HOP_V := 330.0      # let go of jump while rising: the rise is cut to this (a short hop is about a third)
const MAX_FALL := 1080.0
const FAST_FALL := MAX_FALL + 210.0   # fast fall top speed: half the old 420 px/s bonus over MAX_FALL (Ray, 2026-12-09)
const FAST_FALL_KICK := 900.0   # fast fall starts at once at this speed (down, near or past the top of the jump)
const FAST_FALL_FROM := -260.0  # ...only once rising slower than this
const AIR_JUMPS := 1
const COYOTE := 0.083           # jump still allowed this long after running off an edge
const JUMP_BUFFER := 0.1        # a jump pressed this long before it's possible still happens
const FLIP_TIME := 0.5          # the double jump's somersault

# ---- dashes (Shift + direction). Fixed: always the same burst and distance, whatever speed you had (no stacking)
const DASH_TIME := 0.15         # ground dash: 9 frames, 1150 -> 340 px/s, about 112 px, and you come out of it running
const DASH_SPEED := 1150.0
const DASH_END_SPEED := RUN_SPEED
const DASH_COOLDOWN := 0.3
const DASH_GRACE := 0.12        # attacking / sliding this soon after a ground dash still counts as out of the dash
const SPRINT_BOOST_SPEED := 430.0  # still holding the way you dashed as it ends: you burst out at this speed (the dash's last
const SPRINT_BOOST_TIME := 0.6     # frame is about this fast), easing back to the run over this long (3-4 steps). Letting go,
                                   # turning, crouching or leaving the floor ends it
const AIR_DASH_TIME := 0.18     # air dash: any of 8 ways, 11 frames, about 140 px whichever way; no gravity during it.
const AIR_DASH_SPEED := 1490.0  # a burst: it leaves at about this speed...
const AIR_DASH_EASE := 2.0      # ...and eases off (higher = sharper burst, longer glide)...
const AIR_DASH_EXIT := 420.0    # ...to this, the speed kept after it ("carry"): held until you land or push the other way...
const CARRY_DRAG := 110.0       # ...bleeding off only this slowly
const AIR_DASH_UP_KEEP := 0.6   # share of the exit speed kept up / down (the vertical part fades into it through the dash)
const AIR_DASH_FLOAT := 0.1     # gravity comes back over this long after it, so it rolls over into the fall
const AIR_DASH_CANCEL := 0.08   # attack or double jump out of it from this far in (frame 5)
const AIR_DASH_BRAKE := 3000.0  # cancelled early: the extra speed over the exit speed bleeds off this fast
const AIR_DASH_COOLDOWN := 1.0
const AIR_DASHES := 1           # per time in the air (landing or a wall gives it back)

# ---- combos (Air 6): land a combo hit and you can follow it up
const CONFIRM_TIME := 0.4       # after a combo hit lands: this long to chase it (one chase dash per hit)
const CHASE_TIME := 0.13        # chase dash (Shift + direction): 8 frames, about 95 px, any of 8 ways, even on cooldown or
const CHASE_SPEED := 1250.0     # with the air dash spent. It's no dodge: you can be hit out of it. Eases to AIR_DASH_EXIT
const CHASE_CANCEL := 0.05      # attack or jump out of it from frame 3
const HIT_FLOAT := 0.22         # an aerial that hits holds you up there: your fall is cut to HIT_FLOAT_VY and gravity eases
const HIT_FLOAT_VY := -90.0     # back in over HIT_FLOAT, so you stay level with them for the next hit

# ---- slide (down while running, or during / just after a ground dash): a speed boost
const SLIDE_SPEED := 760.0      # bursts out at this...
const SLIDE_END_SPEED := 430.0  # ...easing off (SLIDE_EASE) to this (the sprint boost's speed)...
const SLIDE_TIME := 0.44        # ...over this long (about 240 px). Still holding the way you slide, it rolls straight into
const SLIDE_EASE := 2.0         # the sprint boost; let go and you skid to a stop
const SLIDE_MIN_ENTRY := 0.8    # share of the run speed needed to start a slide from a run
const SLIDE_COOLDOWN := 0.35    # after a slide ends, before the next (no chaining slides faster than the run)
const SLIDE_JUMP_KEEP := 560.0  # jumping out of a slide or sliding off a ledge: you keep its speed up to this, bleeding off
                                # only at CARRY_DRAG
const DASH_SLIDE_SPEED := 950.0 # an air dash diagonally down into the floor: an even faster slide...
const DASH_SLIDE_TIME := 0.5    # ...that lasts a little longer (about 300 px)

# ---- drop-through platforms (press down standing on one)
const DROP_TIME := 0.15         # platforms are ignored this long after dropping (you fall about 30 px clear of it)
const DROP_FALL_WAIT := 0.1     # still holding down, the fast fall kicks in this long into the drop

# ---- walls (Ray's numbers from the prototype)
const WALL_SLIDE_V0 := 70.0     # slide speed at first...
const WALL_SLIDE_ACC := 190.0   # ...growing this much per second on the wall...
const WALL_SLIDE_MAX := 900.0
const WALL_SLIDE_BRAKE := 4000.0   # a fast fall onto the wall is caught over a moment (on top of cancelling gravity)
const WALL_GRIP := 0.1          # jump grace after leaving the wall
const WALL_SPARK_WARN := 380.0  # sparks start (yellow)...
const WALL_LOCK := 560.0        # ...and from here the wall won't give you a jump any more (red)
const WALL_JUMP_V := 820.0
const WALL_JUMP_OFF := 430.0    # kicking off the wall
const WALL_JUMP_UP := 150.0     # jumping up it (holding toward the wall)
const LEDGE_POP := 30.0         # feet this far under a floor's corner, holding toward it and not going to clear it: popped up over
const LEDGE_POP_CLEAR := 16.0   # ...to this high over the floor (px)
const LEDGE_POP_SPEED := 330.0  # ...carried over the corner at least this fast
const TEETER_REACH := 14.0      # standing still this close to an open edge, facing it: arms wheeling for balance (looks only)

# ---- being knocked about
const LUNGE_STOP := 44.0        # px centre to centre: an attack's lunge stops this close to someone in front of you
const KNOCK_FRICTION := 1300.0  # sliding to a stop along the floor after a hit
const KNOCK_AIR_DRAG := 0.4     # airborne after a hit: speed kept per second (0.4 = keeps 40% after 1 s)
const KNOCK_STEER := 650.0      # px/s²: knocked through the air, you can bend your flight a little (hold a direction)
const STUN_DECAY := 0.1         # fair juggles: each hit of a combo after the first stuns this share less...
const STUN_FLOOR := 0.45        # ...down to this share of the move's hitstun, so every combo ends
# the combo lock (ground strings, like a combat game's M1 chain): while a string hit's stun lasts and the attacker keeps
# attacking, the target hangs if off the floor and is eased out if closer than the running move's gap (never pulled in:
# the lunge closes the distance), so the next hit lands where it should
const LOCK_RATE := 14.0         # per second: how fast a too-close target is eased out onto the spot
const LOCK_MAX := 700.0         # px/s: never faster than this
const LOCK_GRAV := 0.15         # a locked target off the floor hangs: gravity times this...
const LOCK_FALL := 90.0         # ...and falling no faster than this (px/s)
const LOCK_LEASH := 70.0        # the lock lets go if they end up this much further than the spot (a wall, a teleport)

# ---- parry (Shift with no direction)
const PARRY_WINDOW := 0.32
const PARRY_STUN := 1.5         # a successful parry stuns the attacker this long
const PARRY_MISS_LOCK := 0.3    # a missed parry leaves you stuck this long
const PARRY_COOLDOWN := 3.0     # starts once the window ends; a success resets it
const SHIFT_GRACE := 2          # frames: Shift pressed a moment before the direction still dashes (not a parry)
