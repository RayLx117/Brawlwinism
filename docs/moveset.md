# Moveset (v44)

Every attack is on the one attack button (J/X). The move is picked by state and the direction held when the attack starts (`pickMove`). Ray asked Claude to design these and tunes the numbers; edit them in the `MOVES` table in `index.html`, not by redesigning.

## Design rules from Ray

- The game should be somewhat competitive, with combo opportunities.
- Every hit is **telegraphed but rewarding**. Kill blows have long, readable wind-ups (they can be parried, which is why they show "not a true combo"). While a kill blow winds up, ink motes gather on the striking limb, and a dry-brush swoosh follows the arc. A kill hit gives a small screen kick, with no hit-pause.
- Side aerials are not air punches; they're slightly weaker kill hits.
- Aerials float you a little toward their direction. Keep the float subtle.
- Ground attacks plant you; only lunges move you.
- Landing cancels an aerial, with short landing lag.
- Jump-cancel (`jc`): if a ground attack hits, you can jump out after its active frames. Jumping ends the attack, so you can act in the air right away.

## Moves

Damage was halved for every unarmed hit in v48 (Ray's plan: weapons and enhancements will hit harder later). Times are in seconds. "Kill" means `ragdoll: true`: the target ragdolls and launch grows with damage.

| Move | Input | Wind | Active | End | Dmg % | KB / Pop | Notes |
|---|---|---|---|---|---|---|---|
| jab | J | .11 | .08 | .44 | 2.5 | 110 / 0 | Lunge 250, stun .42, jc |
| cross | J again | .12 | .08 | .48 | 3.5 | 150 / 0 | True combo off the jab. Lunge 280, stun .3, jc |
| uppercut | 3rd J, neutral | .27 | .12 | .72 | 6 | 340 / 780 | Kill, launches up. Sinks into a coil, then explodes up; the attacker hops (370) |
| sucker punch | 3rd J + ←/→ | .26 | .10 | .74 | 5.5 | 560 / 230 | Kill, horizontal. Overhand haymaker cocked behind the head, lunge 330 |
| headbutt | 3rd J + ↓ | .50 | .07 | 1.27 | 6 | 280 / 230 | Knockdown, not a launcher; details below (replaced the spin kick, Ray 2026-12-09) |
| dash punch | J during/just after a ground dash | .07 | .09 | .44 | 3 | 210 / 60 | Keeps the dash speed (lunge 430), then cross and finisher. jc |
| low kick | J while crouching | .06 | .07 | .34 | 2 | 100 / 0 | Then cross and finisher. jc |
| slide kick | J while sliding | .05 | .22 | .46 | 3 | 120 / 760 | Launcher: pops them up and the slide carries on (keep .9). jc |
| split kick | J in the air | .07 | .14 | .34 | 2.5 | 150 / 300 | Hits both sides (both legs) |
| flying kick | J + ←/→ in the air | .16 | .10 | .50 | 5 | 520 / 300 | Kill, about 0.6 of the uppercut's launch. Floats you forward (+200 vx) |
| flip kick | J + ↑ in the air | .08 | .12 | .36 | 3.5 | 60 / 720 | Juggle pop; floats you up. Stun 0.4 s (was 0.55): shorter than the fastest flip kick follow-up (0.44 s), so it can't loop into itself forever |
| stomp | J + ↓ in the air | .20 | .14 | .50 | 5.5 | 90 / −760 | Kill spike that bounces grounded targets. Hangs a beat, then drops; fast fall is off during it |

## Headbutt (down finisher)

Ray (2026-12-09): the spin kick was replaced by a headbutt with the same short knockdown.
- Both hands grab the collar on a short glide in (feet planted), then the body rears back, chin up, as the ink gathers on
  the head; the rear leg drives and the forehead snaps down into their face, the hands yanking them onto it, then letting
  go with a shove. The hitbox is the forehead to the middle of the head (`hd`, r 9). Lands at 56 px, centre to centre.
- **On hit it's a knockdown (`down: true`):** swept flat onto their back without bouncing, ragdoll time equal to the normal
  kill-hit time at that damage, launch barely growing with damage (`lsk` 0.25), then they get up.

## Verified combo routes

- jab > cross (true combo) > any finisher. Finishers are parryable, so they show "not a true combo".
- dash punch or low kick > cross > finisher.
- slide kick > flip kick (wide window) > flying kick. Flip kick > flip kick no longer true-combos: Ray cut its stun to stop the infinite up-air loop.
- split kick > flying kick (tight window).
- The kill checks at 140% all died: flying kick, sucker punch, uppercut, and stomp off the edge.

## MOVES fields (cheat sheet)

| Field | What it does |
|---|---|
| `name`, `limb` | Display name, and the striking limb: `fa`/`ba` arms, `fl`/`bl` legs. |
| `limbs` | Several hitting limbs. |
| `r` | Hit capsule radius. |
| `wind`, `act`, `hold`, `link`, `end` | Timings: wind-up, active frames, pose hold after the strike, earliest next string hit (9 ends the string), recovery done. |
| `lunge`, `lungeT` | Forward push. |
| `stun`, `damage`, `kb`, `pop` | Hitstun, damage %, sideways knockback, upward pop (negative is a spike). |
| `ragdoll`, `spin` | A kill blow, with ragdoll spin. |
| `tele` | Telegraph motes during the wind-up. |
| `jc` | Jump-cancel on hit. |
| `next` | Where in the string this sends you. |
| `air`, `float(f)`, `gravW`, `gravK`, `landLag` | Aerials. |
| `hop`, `up`, `slide`, `keep` | Special movement. |
| `lsK`, `down`, `tip`, `stretchAt(pt)` | Launch-scale softening, knockdown, foot/shin-only hitbox, rear-leg stretch over time. |
| `pose(ph, tg, t, pt)` | Sets the body for phase 0 (wind), 1 (strike) or 2 (recovery) and returns how fast it snaps there. `pt` is the move's own time. |
| `wpnShare` | How much of a weapon's damage the move does. Default: 1 for kill blows (`ragdoll`), 0.5 for everything else (Ray's rule). |
| `cd` | A per-move cooldown (not shown anywhere, and not a card cooldown): after the move ends, however it ended, it can't be used again for `cd` s. A press during it does nothing but stays buffered (0.16 s), so it fires the moment it's ready. Kept in `pl.moveReady`. |
| `radial` | Knockback straight away from the attacker (centre to centre), whichever side the target is on; `kb` is the speed. On the floor, a downward hit only shoves them along it. |
| `keepVx`, `fixedPop` | No sideways push (they keep their own momentum); the pop is the same at any damage. |
| `keys`, `twoHand`, `front`, `sweep`, `lungeAt`, `bladeDir`, `recRate` | Keyed sword swings (see below). A key can give `spin` (the blade's turn from wherever it started) instead of `blade`. |

## Sword moves

The sword has its own moveset (Ray, 2026-12-11): the design, numbers and combo routes are in `docs/sword-moveset.md`, the
moves in `game/weapons/sword/moves.gd` (field notes in its header and in `weapons/fists/moves.gd`). Unbuilt inputs fall back
to the fists' moves (`Moves._sword_pick`).

| Move | Input | Notes |
|---|---|---|
| Draw Cut | Attack | Quick wind-up: hands at the chin (the lead forearm behind the head with the blade), blade laid over the far shoulder behind the head; then a full-arm swing over the top and down through them on the diagonal, ending low in front. The swing is in the arms: the wrist bends 15° at most (`wrist`). An `opener`: never chains from a link. |
| Sweeping Cut | Attack again | Two-handed horizontal slash: hands swept back past the rear hip (blade level behind), then the hips turn through and it comes round flat at waist height, wrapping behind the lead shoulder (`far`) and back round to guard. The sword turns in 3D as it swings at you and away, hilt and all (`level`). |
| Flash Cut | Side + Attack (also the string ender) | A quick-draw level cut: both hands snap the sword back to the rear hip and draw it out flat at waist height, wrapping past the lead shoulder. Knocks them back sliding along the floor (not a kill). |
| Rising Moon | Up + Attack | Blade low in front edge-up; meets them at the knees and sweeps up over the head. Launcher, jump-cancel on hit. |
| Riposte | Down + Attack | Crouched hasso; a hit from in front in its window is caught (no damage, they're held) and the Riposte Cut comes down. |
| Passing Slash | Attack out of a dash | One hand, the trailing blade up over the shoulder and whipped through head height as the dash skids in. |
| Quickdraw | Attack while sliding | Slide stance: sword at the hip as if sheathed. Drawn round the hips and cut up from their shins. Launcher. |
| Crosscut | Attack in the air | Two big diagonal cuts, an X over your own body (`hits` windows): the first hangs them, the second lifts them. |
| Sky Draw | Side + Attack in the air | A horizontal draw from the hip across them at reach. |
| Zenith | Up + Attack in the air | Runs them through overhead (`impale`), holds them a beat on the point, then flicks them off (`fling_at`): a kill. |
| Falling Cleave | Down + Attack in the air | Hauled up over the head, then chopped from straight ahead down under your feet. A spike kill (edgeguard). |

**Keyed swings** (`weapons/sword/sword.gd`, moves with `grip`): each move is a short keyframed path in `keys`; values follow
smooth curves, `stop` brings one to rest. A key gives `arm` (the grip's direction from the shoulder, body frame: 0 down, -π/2
forward, ±π up, and its reach share), `blade` (angle, turned at the wrist) or `spin`, `twist` (edge as drawn 1, turned over
-1), `len` (signed blade length: shortens toward you, below 0 it points the other way; how a 2D draw turns round the hips),
`off` (the free arm, with `off_keys`), `far` (the blade on the far side of the body: drawn behind it, held until a later key says otherwise), `far_arm` (the lead forearm and hand behind the head too), and the body (`tl hd dx sp`, legs by bend or by ankle `fl`/`bl`, feet `ff bf`).
