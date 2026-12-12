# Sword moveset (design, 2026-12-11)

Ray asked for a fresh sword moveset (the old rising slash / overhead / dash stab / spin / plunge kit goes), with every direction
and move type covered. The sheets: `previews/sword-moves-sheet.png` (where each hit lands, its hitbox, launch and frames) and
`previews/sword-combos-sheet.png` (routes that should work once built). Drawn by `game/tests/sword_sheet.py` from the real
hurt shapes (`game/tests/sword_shapes.gd`). Numbers are a first pass; Ray tunes them.

## The idea

- **The all-rounder:** medium speed (about a frame slower than the fists), medium damage, medium reach (about 35% longer).
- **KOs on different inputs than the fists** (Ray): side ground, up air, down air. The fists' KOs (uppercut, headbutt, flying
  kick) are a launcher, a launcher and a carry here. 3 KOs to the fists' 5; reach and 3 launchers make up for it.
- **Two swings, then your call** (Ray): Attack gives Draw Cut, Attack again gives Return Cut (a different swing, so spamming
  alternates). No auto finisher: after the two swings a direction + Attack picks the next move (side KO, up launcher, down
  trip). A third plain Attack starts over at Draw Cut (the string's reuse delay, so it never loops as a true combo).
- On the ground the direction is read on every press, not only the third: side + Attack from neutral is the Flash Cut raw
  (slow and parryable), up + Attack is Rising Moon raw (the anti-air).

## Moves

Damage is at a base-10 sword (the weapon's rolled damage scales it). Timing in frames.

| Move | Input | Role | Startup / active / recovery | Dmg | kb / pop |
|---|---|---|---|---|---|
| Draw Cut | Attack | light, 1st swing | 15 / 4 / 22 | 4 | 110 / 0 |
| Sweeping Cut | Attack again | light, 2nd swing | 16 / 4 / 24 | 4.5 | 140 / 0 |
| Flash Cut | Side + Attack | push, sideways | 9 / 3 / 20 | 5 | 420 / 0, slides 95 |
| Rising Moon | Up + Attack | launcher, anti-air | 18 / 6 / 26 | 5 | 30 / 780 (gap 90) |
| Riposte | Down + Attack | counter, then a light cut | 3 / 17 / 22 | 4 | 110 / 0 |
| Passing Slash | Attack in / out of a dash | light, dash in | 11 / 5 / 26 | 4 | 130 / 0 |
| Quickdraw | Attack while sliding | launcher, out of a slide | 7 / 6 / 22 | 4.5 | 60 / 760 (gap 75) |
| Crosscut | Attack in the air | light, two hits | 10 / 12 / 10 | 2+3 | 150 / 800 |
| Sky Draw | Side + Attack in the air | medium, carry | 13 / 5 / 16 | 5 | 220 / 280 |
| Zenith | Up + Attack in the air | ko, upward | 16 / 5 / 24 | 6.5 | 40 / 860 |
| Falling Cleave | Down + Attack in the air | ko, down and away | 18 / 6 / 22 | 6 | 420 / -380 |

Riposte: the active frames are its catch window; a hit from in front in the window is stopped dead mid-swing, they're held
24 frames, and the Riposte Cut comes out (startup 6, active 4, recovery 18; counts as the 1st swing, so the Sweeping Cut chains off it).
A whiff leaves you open for the recovery.

## v2 (Ray, 2026-12-11)

- Swings keep their full reach (hand to tip) but cover less angle; Draw Cut stays the wide cone.
- The 2nd swing is Sting: a long narrow oval starting a little over your own body, out to the Flash Cut's length. Flash Cut unchanged.
  (v3, Ray 2026-12-11: the 2nd swing is now the Sweeping Cut, a two-handed horizontal slash; same reach and numbers.)
- Zenith impales them on the point, holds them a beat, then flings them off (a KO).
- Neutral air is Crosscut (two big diagonal cuts, an X starting over your own body): the first hangs them, the second lifts them.
- Falling Cleave chops downward: from straight ahead down to under your feet.
- Shin Cutter is now the Riposte (down + Attack: a counter).
- The slide attack is the Quickdraw: while sliding the sword rides low at your hip, point back, as if sheathed (a new slide
  hold, the run carries it the same way); Attack draws it straight up from the floor in front over your head, knocking them up.
- Falling Cleave is an edgeguard read (a target launched off the edge falls faster than you can chase at full gravity).

## Combos (checked in the real sim: game/tests/test_sword.gd; the sheet was tests/sword_combos.py)

All true at 0%: Draw Cut > Sweeping Cut > Flash Cut · Draw > Sweeping Cut > Rising Moon > (short hop) Zenith · Riposte (catch) >
Sweeping Cut > Flash Cut · Riposte > Rising Moon > Zenith · Passing Slash > Sweeping Cut > Flash Cut · Quickdraw > Crosscut >
Zenith · Rising Moon > (jump) Zenith · Crosscut > Sky Draw. Edgeguard read: Falling Cleave.
Built (2026-12-11), each one a true combo at 0% in the game. Two numbers moved to get there: Crosscut's second hit lifts
harder (pop 480 > 800: at 480 they dropped below you and Zenith couldn't reach), and the Quickdraw lands closer (gap 100 >
75: from 100 Crosscut couldn't reach them). Zenith after Crosscut comes without a double jump (the jump rises past them),
drifting in; Quickdraw > Crosscut needs a slide that arrives (from close enough).

- v4 (Ray 2026-12-12): the Lunge Thrust is replaced by the **Flash Cut** (id sword_flash): a quick-draw level cut, the
  Sweeping Cut done fast (9 / 3 / 20), snapped back to the rear hip and drawn out flat; not a kill, it knocks them back
  sliding along the floor (push 95). Sprinting and dashing carry the sword at the hip like the slide.
