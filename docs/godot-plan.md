# Brawlwinism in Godot: plan and progress

This is the living plan for rebuilding Brawlwinism in Godot. Read it first when picking the work up (after a context reset or in a
new session): it says what is done, what is next, and the rules the code follows. Update the checklist as things land.

**Status (2026-12-08):** project skeleton, auto-updating launcher and CI done; next is the deterministic core sim.

## What Ray asked for

- Rebuild the game in Godot (4.7.2) and make it feel like "a full polished real game": punchy, direct, clean hits with clear,
  telegraphed hitboxes, good hit and combo effects, Brawlhalla-like polish and consistency (2026-12-08).
- Overhaul all movement (walk/run, dash, air dash, slide, jumps, momentum) and all attacks (fists and the sword so far), keeping
  the concepts of the attacks. Animations with a real fighting feel; the characters may be refined (limbs/joints) without
  changing the style.
- No hitstop / freeze frames (there will be modes with more than 2 players).
- Real recorded sounds (no bit/synth sounds).
- The new standard becomes the ruleset for every future weapon and move (docs/combat-standard.md).
- The ink splash effects can wait ("we can figure out later"); the feel comes first.
- Auto-updating .exe: the downloaded .exe updates itself when we push. Later: an online mode, a test branch, and pushing updates
  to the .exes that are online.

## Where things are

```
game/                     the Godot project (open game/project.godot in Godot 4.7.2)
  boot/launcher.*         the updater: baked into the .exe, never changes with updates (see "Updates")
  main.tscn / main.gd     the game's entry scene (started by the launcher)
  core/                   the simulation: deterministic, no nodes, no drawing (tuning, input, fighter, moves, rig, sim)
  view/                   drawing, effects, HUD, audio: reads the sim, never changes it
  audio/                  recorded CC0 sounds (audio/CREDITS.md lists every source)
  fonts/                  Gelasio (OFL): a Georgia-metric serif for the italic ink typography
  tests/                  headless tests (run_all.gd) and the screenshot tool (capture.gd)
.github/workflows/build.yml   builds + publishes every push to main (live) and godot/test (test)
index.html                the HTML prototype: the reference for features and numbers not yet ported
```

## Running and testing (in a cloud session)

- Godot: `/home/user/tools/godot/Godot_v4.7.2-stable_linux.x86_64`, linked as `godot`. If it's missing (new container), download
  `Godot_v4.7.2-stable_linux.x86_64.zip` from github.com/godotengine/godot/releases (check SHA512-SUMS.txt). Export templates go in
  `~/.local/share/godot/export_templates/4.7.2.stable/` (only needed to export builds locally).
- Import once after cloning: `godot --headless --path game --import`.
- Tests: `godot --headless --path game --script res://tests/run_all.gd` (CI runs these; a failure blocks the release).
- Screenshots (Xvfb + software OpenGL): `xvfb-run -a -s "-screen 0 1280x720x24" godot --path game --rendering-driver opengl3
  --audio-driver Dummy --script res://tests/capture.gd -- scene=res://main.tscn frames=30 out=/path/shot.png`.
- Frame rate under Xvfb is uncapped: pass `--max-fps 60` when timing matters.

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

## Updates (launcher + CI)

- The .exe's main scene is `boot/launcher.tscn`. On start it fetches
  `https://github.com/RayLx117/Brawlwinism/releases/download/<channel>-latest/version.json`, downloads the pack it names if its
  version is newer than what the computer has, checks its SHA-256, mounts it with `ProjectSettings.load_resource_pack(…, true)`
  and starts `res://main.tscn`. Offline or on any failure it starts the newest pack it has, or the game inside the .exe.
- Channels: `test` (pushes to the `godot` / `test` branches) and `live` (pushes to main). The launcher defaults to `test`;
  C on the launcher screen switches. Stored in `user://update/state.json` (Windows: `%APPDATA%\Brawlwinism\update`).
- A pack only runs on the engine it was built with: `version.json` names the engine, and on a mismatch the launcher asks for a
  new .exe instead of downloading. Changing Godot versions = everyone downloads a new .exe once.
- CI (`.github/workflows/build.yml`): stamps `game/build.json` (run number, channel, commit), imports, runs the tests, exports
  the pack and the .exe, and publishes them on the channel's release (pack, exe, then version.json last).
- Tested end to end (2026-12-08) with a Linux export and a local server: update, up to date (no re-download), offline with a
  stored pack, offline fresh, damaged download rejected, engine mismatch.
- Later: online play must check that both players run the same build (`build.json` version / commit).

## Roadmap

- [x] Skeleton: project, fonts, launcher/updater, export presets, CI, test runner, screenshot tool
- [ ] Core sim: fixed step, input packets, stage collision (floor, wall, open edge, solids), blast zones, seeded RNG,
      save/load/hash, sync test, render interpolation
- [ ] Rig + rendering: part shapes from the prototype (helm, torso, limbs, fists, feet), refined for readable strikes; ink
      outline + colour fill; graph-paper stage with the concrete floor and wall
- [ ] Movement overhaul (Brawlhalla-lean): see "Movement targets"
- [ ] Combat framework + docs/combat-standard.md: keyed attacks with exact frame data, striking-part hitboxes swept between
      frames, knockback (base + growth), hitstun, strings and combos, parry, hit reactions and effects, sounds; no hitstop
- [ ] Moves: fist set (jab, cross, uppercut, sucker punch, spin kick, dash punch, low kick, slide kick, split kick, flying kick,
      flip kick, stomp) and sword set (rising slash, overhead, dash stab, sword spin, plunge stab + pull-out kick)
- [ ] Damage, ragdoll kill blows, KO from the blast zones, respawn; portrait HUD with damage %
- [ ] Practice: training bot (dummy / parry / busy), pause menu (hitboxes, bot parry, volume, channel), controls
- [ ] Sounds: recorded CC0 set (punches, kicks, whooshes, sword, landing/steps on concrete, slide, parry, KO)
- [ ] Later: cards / weapons / rarity / forge, card cooldowns, No Scope, Divine General, home menu, rollback test mode, online

## Movement targets (Brawlhalla-lean, agreed 2026-12-08)

Consistent, fixed-distance dashes; fast acceleration; strong air control; little momentum stacking; a short walk before the run.
Exact numbers live in core/tuning.gd and are listed in docs/controls-and-mechanics.md once built.

## Decisions

- Godot 4.7.2 stable, GDScript, GL Compatibility renderer (runs on the most hardware, and is what can be tested here). Its 2D
  MSAA isn't supported, so shapes get antialiased ink outlines instead.
- Game space stays 1280 × 720 (canvas_items stretch, aspect kept), stage numbers as in the prototype (floor y 540 from x 150,
  wall at x 1180).
- The HTML prototype remains in the repo as the reference until everything is ported.
