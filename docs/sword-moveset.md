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

| Move | Input | Role | Startup / active / recovery | Dmg | kb / pop |
|---|---|---|---|---|---|
| Draw Cut | Attack | light, 1st swing | 15 / 4 / 22 | 4 | 110 / 0 |
| Sting | Attack again | light, 2nd swing | 16 / 4 / 24 | 4.5 | 140 / 0 |
| Lunge Thrust | Side + Attack | ko, sideways | 26 / 4 / 38 | 7 | 540 / 200 |
| Rising Moon | Up + Attack | launcher, anti-air | 18 / 6 / 26 | 5 | 30 / 780 |
| Shin Cutter | Down + Attack (crouched) | launcher, low | 15 / 5 / 24 | 4.5 | 130 / 600 |
| Passing Slash | Attack in / out of a dash | light, dash in | 11 / 5 / 26 | 4 | 130 / 0 |
| Slide Upcut | Attack while sliding | launcher, out of a slide | 9 / 6 / 24 | 4.5 | 120 / 740 |
| Crosscut | Attack in the air | light, two hits | 10 / 12 / 10 | 2+3 | 150 / 480 |
| Sky Draw | Side + Attack in the air | medium, carry | 13 / 5 / 16 | 5 | 220 / 280 |
| Zenith | Up + Attack in the air | ko, upward | 16 / 5 / 24 | 6.5 | 40 / 860 |
| Falling Cleave | Down + Attack in the air | ko, down and away | 18 / 6 / 22 | 6 | 420 / -380 |

## v2 (Ray, 2026-12-11)

- Swings keep their full reach (hand to tip) but cover less angle; Draw Cut stays the wide cone.
- The 2nd swing is Sting: a long narrow oval starting a little over your own body, out to the Lunge Thrust's length. Lunge Thrust unchanged.
- Zenith impales them on the point, holds them a beat, then flings them off (a KO).
- Neutral air is Crosscut (two big diagonal cuts, an X starting over your own body): the first hangs them, the second lifts them.
- Falling Cleave chops downward: from straight ahead down to under your feet.
- Falling Cleave is an edgeguard read (a target launched off the edge falls faster than you can chase at full gravity).

## Combos (tests/sword_combos.py plays each one frame by frame with the game's numbers)

All true at 0%: Draw Cut > Sting > Lunge Thrust · Draw > Sting > Rising Moon > (short hop) Zenith · Draw > Sting > Shin
Cutter > (short hop) Sky Draw · Passing Slash > Sting > Lunge Thrust · Slide Upcut > Crosscut > Zenith · Rising Moon > (jump)
Zenith · Crosscut > Sky Draw · Shin Cutter > Crosscut > Zenith. Edgeguard read: Falling Cleave.
Tight ones to watch when built: Slide Upcut and Shin Cutter routes into Zenith (2-3 frames of stun to spare).
