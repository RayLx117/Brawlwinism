# Brawlwinism in Godot: plan and progress

This is the living plan for rebuilding Brawlwinism in Godot. Read it first when picking the work up (after a context reset or in a
new session, on any machine): it says what is done, what is next, and the rules the code follows. Update it as things land.
All Godot work happens on the **`godot` branch** (main still has only the prototype docs until Ray says to publish).

**Status (2026-12-08, end of the first Godot session):** the game runs in Godot. Two fighters (you and the training bot) on the
Practice stage, with the full fist moveset, movement (walk/run, jumps, double jump, short hop, fast fall, dash, 8-way air dash,
slide, wall slide), parry, combo hitstun, kill-blow ragdolls, KO from the blast zones and respawn. The sim is deterministic and
rollback-ready (save, restore, checksum all tested). The fighters and the stage are drawn like the prototype: ink outlines,
watercolour stain, dry-brush shading, the liquid-ink goo border with the head crest, a contact shadow, graph paper and board-formed
concrete. Not there yet: effects, HUD, sounds, the sword, menus, more tests, tuning by feel. Each push to `godot` publishes a
test build to Ray's auto-updating .exe.

## Start here: next steps, in order

When Ray asks to continue (or "what's left?"), work down this list. Tick items off here as they land, and keep the
"Rules the code follows" below.

1. **Check the latest build.** `gh run list --repo RayLx117/Brawlwinism --branch godot --limit 3`. The first pushes of the core
   (commit eb17188 and the handoff commit after it) are also the first test of the fixed old-pack cleanup in
   `.github/workflows/build.yml`. If a run failed: `gh run view <id> --log-failed`.
2. **Finish matching the prototype's look.** Compare side by side every time: a prototype screenshot (Playwright, 1280 x 720,
   `window.__step(1/60, 30)`) next to a Godot one (`tests/capture.gd`), fighters cropped and upscaled 3x.
   - Stain fill (`view/textures.gd` `stain`) is lighter and patchier than the prototype's `stainTexture` (index.html, near line
     98); the red fighter reads pale pink instead of terracotta. Port the prototype function more literally and compare the
     textures themselves.
   - Stage (`view/stage_view.gd` vs the prototype's `buildBackdrop`): the 20 px minor grid lines don't show (the prototype's do);
     the "Practice" title should be bold italic with a visible brush underline; the Godot ground has diagonal hatching and
     perspective joint lines the prototype doesn't show; the prototype has a thick ink edge down the floor's open end (x 150) and
     down the wall's face. Check each against the prototype's code, not just the picture.
   - Goo border (`view/goo.gd`; core, liquid, crest, lag and slosh are ported). Still to port: drips forming on it and falling
     off, beads shed off the crest, flings at speed (prototype `dripsUpdate`, `startDrip`, `shedCrest`, `fling`, drops landing as
     motes); the red damage goo rising from the feet to the head, full only at 150% (prototype `botInk` red band and `redLevel`,
     the line work turning red as the tide passes it); the can't-be-hit shimmer (`drawShimmer`); the parry's white wash over the
     whole fighter including the border, without overlaps stacking brighter (`drawParryTint`; a CanvasGroup per fighter does it).
   - The air dash's spinning ink drill (`drawDrill`), the dazed dots while stunned, the swing "swoosh" trail.
3. **Effects** (a new `view/fx.gd`, driven only by sim events): ink motes, impact bursts scaled by hit strength, kill-blow
   telegraph motes gathering on the striking limb, dust on landing and jumping, dash streaks, directional screen shake (bigger on
   kills), the parry's yellow "cling" spark. Rules: no hitstop, no glows or digital gradients, ink and paper only.
4. **HUD and round flow:** the portrait HUD (head-and-shoulders bust in a dry-brush ring, damage % in big italic over the bottom
   of the circle; see docs/hud-and-feedback.md and previews/preview-portraits.png), the KO splash from the edge the fighter left
   by, respawn visuals. The sim already handles KO and respawn timing (`Fighter.RESPAWN`).
5. **Sounds** (real recorded CC0 sounds, never synth or bleeps). Put them in `game/audio/` with every source in
   `game/audio/CREDITS.md`; a `view/audio.gd` plays them from sim events with small pitch and volume variation. Sources already
   found (all CC0):
   - Kenney "Impact Sounds" and "RPG Audio" (kenney.nl, or the GitHub mirrors `Boyquotes/kenney-impact-sounds-for-godot` and
     `Boyquotes/kenney-rpg-audio-for-godot`): punches, body hits, footsteps, landings, cloth and whooshes.
   - OpenGameArt CC0 mirrors `zuujis-cc0/opengameart-sound-effect` and `-3`, `-4`, `-5`, `-8`, `-9`; `-8` has "medieval sound
     effects: weapon impacts" for the sword.
   - Skipped on purpose: bleepy synth packs, and a CC-BY gunshot pack (it would need credit).
   Convert to .ogg with ffmpeg, trim the silence, and keep the files small.
6. **More tests** (`game/tests/`, run by `run_all.gd`):
   - every move connects from its combo (the prototype's tests/moves.js does this);
   - the combo routes in docs/moveset.md (a brute-force search over input timing, like tests/knockdown.js);
   - movement numbers from the comments in `core/tuning.gd` (full jump about 188 px, ground dash about 112 px, air dash about
     140 px, slide about 170 px);
   - the up-air can't juggle forever;
   - a long rollback test: random inputs with hits, save, run, restore, replay, same checksum (`test_sim.gd` has the short one).
7. **Tune the feel** (Brawlhalla-lean, see "Movement targets"): play it (or Ray plays the test .exe) and tune `core/tuning.gd` and
   `core/moves.gd`. Record the final numbers in docs/controls-and-mechanics.md and docs/moveset.md.
8. **The sword moveset:** rising slash, overhead, dash stab, sword spin, plunge stab and the pull-out kick (the prototype's sword
   moves in `MOVES`, the held katana `drawHeldSword`, Ray's ink katana in reference/sword-ink.png). Build it on the same standard.
9. **docs/combat-standard.md:** the ruleset for every future move and weapon. It is written up for now in the header comment of
   `game/core/moves.gd` (fields, timing, hitboxes, keys and easings, feel); move it into the doc, together with the "Rules Ray
   set" in CLAUDE.md.
10. **Practice and pause menu:** Esc pauses, with hitboxes, the bot's mode, volume and the update channel. Already working: H
    toggles hitboxes, P switches the bot between dummy and parry, F11 toggles fullscreen.
11. **Later:** cards, weapons, rarity and the forge, card cooldowns, No Scope, the Divine General, a home menu, online play
    (rollback netcode on top of the sim's save, restore and checksum; both players must run the same build, see `build.json`).

## What Ray asked for

- Rebuild the game in Godot (4.7.2) and make it feel like "a full polished real game": punchy, direct, clean hits with clear,
  telegraphed hitboxes, good hit and combo effects, Brawlhalla-like polish and consistency (2026-12-08). "Make no mistakes."
- Overhaul all movement (walk/run, dash, air dash, slide, jumps, momentum) and all attacks (fists and the sword so far), keeping
  the concepts of the attacks. Animations with a real fighting feel; the characters may be refined (limbs/joints) without
  changing the style.
- No hitstop / freeze frames (there will be modes with more than 2 players).
- Real recorded sounds (no bit/synth sounds), "perfect for the game".
- The new standard becomes the ruleset for every future weapon and move (docs/combat-standard.md).
- The ink splash effects can wait ("we can figure out later"); the feel comes first.
- Auto-updating .exe: the downloaded .exe updates itself when we push (done). Later: an online mode, a test branch, and pushing
  updates to the .exes that are online.

## Where things are

```
game/                     the Godot project (open game/project.godot in Godot 4.7.2)
  boot/launcher.*         the updater: baked into the .exe, never changes with updates (see "Updates")
  main.tscn / main.gd     the game's entry scene (started by the launcher): runs the sim at 60 Hz, feeds the views
  core/                   the simulation: deterministic, no nodes, no drawing
    tuning.gd             movement numbers (Ray tunes these)
    moves.gd              the move table and the combat standard (frame data, keyframe tracks, hitboxes); pick() chooses a move
    fighter.gd            the fighter state machine: movement, attacks, parry, hitstun, ragdoll, KO, respawn
    combat.gd             hits from all fighters collected first, then applied (trades work); knockback, parry, kills
    ragdoll.gd            the limp body after a kill blow (sim state, seeded RNG)
    rig.gd / shapes.gd    the skeleton (bones from a pose) and the body-part shapes taken from the prototype
    poses.gd              idle, walk, sprint and every movement pose
    stage.gd              maps: floor, wall, open edge, solids, blast zones, spawns
    sim.gd                the whole game state as one Dictionary: create, step, save, restore, checksum
    input.gd / bot.gd     input packets; the training bot (dummy / parry)
  view/                   drawing, effects, HUD, audio: reads the sim, never changes it
    fighter_view.gd       the fighters: stain fill, brush outline, dry-brush shading, interpolation, hit flash and shake
    goo.gd                the liquid-ink border (core + liquid layers, head crest, lag, slosh)
    stage_view.gd         graph paper and the board-formed concrete floor and wall
    ink.gd / textures.gd  ink colours, brush paths, robust polygon fill; stain and dry-brush textures
    controls.gd           keyboard, mouse and controller into input packets
  audio/                  recorded CC0 sounds (audio/CREDITS.md lists every source); empty so far
  fonts/                  Gelasio (OFL): a Georgia-metric serif for the italic ink typography
  tests/                  headless tests (run_all.gd: test_boot, test_shapes, test_sim), drive.gd helpers, capture.gd
.github/workflows/build.yml   builds + publishes every push to main (live) and godot/test (test)
index.html                the HTML prototype: the reference for features and numbers not yet ported
```

## Running and testing

In a cloud session (Linux):
- Godot: `/home/user/tools/godot/Godot_v4.7.2-stable_linux.x86_64`, linked as `godot`. If it's missing (new container), download
  `Godot_v4.7.2-stable_linux.x86_64.zip` from github.com/godotengine/godot/releases (check SHA512-SUMS.txt). Export templates go in
  `~/.local/share/godot/export_templates/4.7.2.stable/` (only needed to export builds locally).
- Screenshots (Xvfb + software OpenGL): `xvfb-run -a -s "-screen 0 1280x720x24" godot --path game --rendering-driver opengl3
  --audio-driver Dummy --max-fps 60 --script res://tests/capture.gd -- scene=res://main.tscn frames=30 out=/path/shot.png`
  (frame rate under Xvfb is uncapped, so keep `--max-fps 60`).

On Ray's desktop (Windows): install Godot 4.7.2 stable (the standard build, not .NET) and use its path in place of `godot`.
Screenshots work the same way without `xvfb-run` (a window opens for a moment). Prototype screenshots need Node and Playwright:
`cd tests && npm init -y && npm i playwright && npx playwright install chromium`.

Everywhere:
- Import once after cloning: `godot --headless --path game --import`.
- Tests: `godot --headless --path game --script res://tests/run_all.gd` (CI runs these; a failure blocks the release). The
  runner also fails on any engine or script error, not just failed checks.
- Debug scenes: keep them out of commits (tests/_*.gd, deleted before committing).

## Rules the code follows

1. **Update-safe.** A content update replaces every file except the launcher and project.godot, so the game must not depend on
   anything only a new .exe can change: no `class_name` (new classes in a pack wouldn't register), no autoloads, no project
   settings it needs changed. Scripts reach each other with `preload("res://...")`; the input map and anything else are set up
   from code in main.gd.
2. **Rollback-ready (for online P2P with rollback netcode).** The game advances only in fixed 1/60 s steps; each step reads only
   the fighters' input packets (never the keyboard); both fighters run the same code; every bit of state that affects the outcome
   lives in the Sim and is covered by save/load/hash; randomness that affects gameplay comes from the Sim's seeded RNG.
   Cosmetic effects and sounds live in view/ and never feed back into the sim.
3. **Numbers in tables.** Movement and combat numbers live in core/tuning.gd and the move table, so Ray can tune them.
4. **Sim / view split.** core/ never touches nodes or drawing; view/ never changes game state. The sim reports what happened
   (hits, jumps, landings…) as events that the view turns into effects and sound.
5. **Show results.** After any visual change: screenshots / frame sheets, looked at before calling it done.

## Lessons (bugs already hit; don't repeat them)

- A texture made inside `_draw()` must be kept in a member variable. A local one is freed when `_draw()` returns and the draw
  call shows plain white (this turned the whole stage background white).
- Don't name script functions after Godot's global functions: a local `ease()` shadowed the global one and broke the move curves
  (moves.gd uses `curve()`).
- Give explicit types where `:=` would infer from a Variant (Dictionary values), or the script doesn't parse.
- Path strings have numbers glued to commands ("M-5,0"); shapes.gd's RegEx parser handles it and test_shapes checks the point
  counts. An earlier parser flattened every body part.
- `Geometry2D.clip_polygons` doesn't keep the input's winding, so never use winding to skip "holes". That silently dropped the
  dry-brush shading on half the parts. A shape minus a shifted copy of itself has no holes anyway.
- Self-crossing brush polygons don't triangulate; `Ink.fill` untangles them with `offset_polygon` first.
- GL Compatibility has no 2D MSAA: antialias with thin AA polylines along edges (`Ink.fill` does).
- Sample the dry-brush texture without mipmaps (a CanvasTexture with `TEXTURE_FILTER_LINEAR`), or the bristles blur to grey.
- In the build workflow, don't end a step on a `grep` that may match nothing: with pipefail it fails the build.

## Updates (launcher + CI)

- The .exe's main scene is `boot/launcher.tscn`. On start it fetches
  `https://github.com/RayLx117/Brawlwinism/releases/download/<channel>-latest/version.json`, downloads the pack it names if its
  version is newer than what the computer has, checks its SHA-256, mounts it with `ProjectSettings.load_resource_pack(…, true)`
  and starts `res://main.tscn`. Offline or on any failure it starts the newest pack it has, or the game inside the .exe.
- Channels: `test` (pushes to the `godot` / `test` branches) and `live` (pushes to main). The launcher defaults to `test`;
  C on the launcher screen switches. Stored in `user://update/state.json` (Windows: `%APPDATA%\Brawlwinism\update`).
- Ray's download: https://github.com/RayLx117/Brawlwinism/releases/download/test-latest/Brawlwinism.exe
- A pack only runs on the engine it was built with: `version.json` names the engine, and on a mismatch the launcher asks for a
  new .exe instead of downloading. Changing Godot versions = everyone downloads a new .exe once.
- CI (`.github/workflows/build.yml`): stamps `game/build.json` (run number, channel, commit), imports, runs the tests, exports
  the pack and the .exe, and publishes them on the channel's release (pack, exe, then version.json last).
- Tested end to end (2026-12-08) with a Linux export and a local server: update, up to date (no re-download), offline with a
  stored pack, offline fresh, damaged download rejected, engine mismatch.
- Later: online play must check that both players run the same build (`build.json` version / commit).

## Roadmap

- [x] Skeleton: project, fonts, launcher/updater, export presets, CI, test runner, screenshot tool
- [x] Core sim: fixed step, input packets, stage collision (floor, wall, open edge, solids), blast zones, seeded RNG,
      save/load/hash, restore-and-replay test, render interpolation
- [ ] Rig + rendering: part shapes from the prototype, ink outline, stain fill, dry-brush shading, goo border with the crest,
      contact shadow, graph-paper stage with the concrete floor and wall (done); stain and stage details, drips, red damage goo,
      shimmer, parry wash (next step 2)
- [ ] Movement overhaul (Brawlhalla-lean): built with the numbers in core/tuning.gd; still to tune by feel and test
- [ ] Combat framework + docs/combat-standard.md: keyed attacks with exact frame data, striking-part hitboxes swept between
      frames, knockback, hitstun, strings and combos, parry (built); effects, sounds and the doc still to do
- [ ] Moves: fist set built (jab, cross, uppercut, sucker punch, spin kick, dash punch, low kick, slide kick, split kick, flying
      kick, flip kick, stomp); sword set (rising slash, overhead, dash stab, sword spin, plunge stab + pull-out kick) not yet
- [ ] Damage, ragdoll kill blows, KO from the blast zones, respawn (built in the sim); portrait HUD with damage %, KO splash
- [ ] Practice: training bot (dummy / parry built; busy mode later), pause menu (hitboxes, bot parry, volume, channel)
- [ ] Sounds: recorded CC0 set (punches, kicks, whooshes, sword, landing/steps on concrete, slide, parry, KO)
- [ ] Later: cards / weapons / rarity / forge, card cooldowns, No Scope, Divine General, home menu, rollback test mode, online

## Movement targets (Brawlhalla-lean, agreed 2026-12-08)

Consistent, fixed-distance dashes; fast acceleration; strong air control; little momentum stacking; a short walk before the run.
Exact numbers live in core/tuning.gd and are listed in docs/controls-and-mechanics.md once tuned.

## Decisions

- Godot 4.7.2 stable, GDScript, GL Compatibility renderer (runs on the most hardware, and is what can be tested here). Its 2D
  MSAA isn't supported, so shapes get antialiased ink outlines instead.
- Game space stays 1280 × 720 (canvas_items stretch, aspect kept), stage numbers as in the prototype (floor y 540 from x 150,
  wall at x 1180).
- The HTML prototype remains in the repo as the reference until everything is ported.
