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
- On the ground the direction is read on every press, not only the third: side + Attack from neutral is the Lunge Thrust raw
  (slow and parryable), up + Attack is Rising Moon raw (the anti-air).

## Moves

Damage is at a base-10 sword (the weapon's rolled damage scales it). Timing in frames.

| Move | Input | Role | Startup / active / recovery | Dmg | kb / pop | Gap |
|---|---|---|---|---|---|---|
| Draw Cut | Attack | light, 1st swing | 15 / 4 / 22 | 4 | 110 / 0 | 110 |
| Return Cut | Attack again | light, 2nd swing | 16 / 4 / 24 | 4.5 | 140 / 0 | 112 |
| Lunge Thrust | side + Attack | **KO** sideways | 26 / 4 / 38 | 7 | 540 / 200 | 130 |
| Rising Moon | up + Attack | launcher, anti-air, jc | 18 / 6 / 26 | 5 | 60 / 760 | 96 |
| Shin Cutter | down + Attack (crouched) | launcher, low, jc | 15 / 5 / 24 | 4.5 | 130 / 400 | 116 |
| Passing Slash | Attack in / out of a dash | light, counts as the 1st swing | 11 / 5 / 26 | 4 | 130 / 0 | 120 |
| Slide Upcut | Attack while sliding | launcher, jc | 9 / 6 / 24 | 4.5 | 160 / 720 | 104 |
| Crescent | Attack in the air | light, hits both sides | 11 / 8 / 18 | 4 | 160 / 320 | 96 |
| Sky Draw | side + Attack in the air | medium carry | 13 / 5 / 20 | 5 | 280 / 260 | 118 |
| Zenith | up + Attack in the air | **KO** upward | 16 / 5 / 24 | 6.5 | 60 / 820 | above |
| Falling Cleave | down + Attack in the air | **KO** down and away (floors them on the floor) | 20 / 6 / 22 | 6 | 420 / -380 | below |

## Combos to check once built

Draw Cut > Return Cut > Lunge Thrust (in rhythm) · Draw > Return > Rising Moon > jump > Zenith · Draw > Return > Shin Cutter >
jump > Sky Draw > Falling Cleave (edge) · Passing Slash > Return Cut > any · Slide Upcut > jump > Crescent > Zenith · Rising
Moon > jump > Zenith · Crescent > Sky Draw > Falling Cleave (edge) · Shin Cutter > jump > Crescent > Sky Draw.
Watch for loops: Sky Draw > Sky Draw and Crescent > Crescent must not true-combo (stun shorter than the move's own frames).
