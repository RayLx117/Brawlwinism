# Brawlwinism: project guide for Claude

Ray is building **Brawlwinism**, a 2D platform fighter with an inky, dry-brush, watercolor look, in **Godot 4.7.2** (project in
`game/`). The HTML prototype `index.html` (v44) stays as the reference for features and numbers until each one is ported; its
old guide is `docs/prototype-guide.md`. Refer to Ray as they/them.

**Start of a session:** read `docs/progress-log.md` (done and next), then `docs/godot-plan.md` ("Start here", how to run and
test Godot, lessons from bugs already hit).

## Ray's standing rules (2026-12-08; these win over anything else)

1. When Ray gives input, just do it: no plan, no asking for an okay (2026-12-10). Ask only if a real split between two
   ways to build it turns up while building (rare).
2. Small sections, one piece at a time; commit after each step.
3. Keep CLAUDE.md short: the folder map, these rules, key decisions.
4. Find code through the folder map below, not by scanning the whole project.
5. Keep the progress log (`docs/progress-log.md`: done and next) so a new session picks up where the last one stopped.
6. Cards are data-driven: each card its own small data file, not custom code.
7. Remind Ray to /clear between tasks.
8. All changes go to the **`test`** branch, which builds the test .exe (it updates in place).
9. The test build has its own name ("Brawlwinism Test") and its own save and settings folder.
10. Only on "push to main": merge `test` into `main`, tag a version number, and that updates the main .exe ("Brawlwinism").

When showing progress, give Ray a quick checklist: ✅ done, 👉 the step waiting for an okay, ⬜ later; no "Should I continue?" for
work Ray already asked for

**Overhaul order:**
- ✅ Folders by system, small files, one job each.
- ✅ Folder map in this file.
- ✅ Main and test branches, each with its own .exe.
- ✅ Core game ported to Godot (movement and a fight running).
- ✅ Rig the character (more joints, same art style; v2.5 approved 2026-12-09).
- ✅ Dynamic camera with hidden camera edges and off-screen bubbles (2026-12-09).
- Overhaul everything, one section at a time, each approved before the next: ground movement, air, dashes, hit feel (jab and
  cross first), the other fist moves, effects, sounds, HUD, stage polish, pause menu (`docs/progress-log.md`).

## Key decisions (Ray's answers)

- No hitstop (there will be modes with more than 2 players); make hits "punchier" instead. Hits are direct, clear and somewhat
  telegraphed; animations have a real fighting feel.
- Movement leans Brawlhalla: fixed-distance dashes, strong air control, little momentum stacking, short walk-to-run.
- Real recorded sounds, never bit/synth.
- **Rule for every stage:** each map is built with a hidden camera edge (a box the camera never looks past) and its art
  covers that whole box; the knock-out lines sit beyond it, so fighters can be off-screen and still recover (like Brawlhalla).
  The camera is dynamic and smooth, zooms in to 1.2 at most, and on small stages barely moves.
- The new combat system is the ruleset for every future weapon and move.
- **Stage debris is a shared mechanic** (2026-12-09): anything that hits the stage hard (ragdolls now; weapons, projectiles,
  hazards later) calls `Stage.debris(sim, at, n, v, src, vt)` (and `Stage.skid` while sliding along it); `fx/debris_view.gd` throws chips and dust in the hit surface's
  colours (the map's `paint`, which the ground is drawn in too). Use it for every future impact on the stage.
- Ragdolls are a skeleton of points with real contacts (`animations/ragdoll.gd`): bones keep length, joints keep a body's
  range (limp, never folding into itself), hits keep most momentum with friction making them tumble, land flat. Kill blows
  **fling** (2026-12-10, `animations/fling.gd`): the body's centre is thrown by a decaying **momentum** (starts at the
  launch speed, by damage); each surface it hits mirrors its direction and takes 15%; nobody stays put against a wall. Damage
  caps at 200% (`f.max_dmg`, cards may raise it); kill blows spread
  widely from 0% to 150% and grow exponentially over the last 50% (`Ragdoll.kill_scale`). A ragdoll lasts by damage alone
  (`Ragdoll.rag_time`), never longer for bounces or walls; only a knockdown (the headbutt) waits to land.
- Ink splash effects can wait; feel first. Online mode later, so everything is built rollback-ready now. Netcode is hybrid
  (Ray, 2026-12-09): what decides fights (positions, hitboxes, damage, KOs) is rolled back and must match exactly; looks
  (effects, dust, debris, sounds) are view-only and may differ between players. If cross-machine float math proves a problem,
  the ragdoll's limbs may become view-only too, keeping only the body's path in the sim.
- The look: ink on paper, bold dry-brush strokes, watercolor stain fills, the liquid-ink goo border; no glows, digital
  gradients or flat vector UI (`docs/art-direction.md`).

## How Ray likes to work

- Build only what Ray asks for (the port is done: from 2026-12-10 only Ray's requests and fixes, nothing on our own); small visual polish that supports the request is welcome (say what you added).
- Don't ask about small specifics (exact numbers, sizes, placements): pick sensibly, say what you picked, Ray adjusts later.
  Push each step to `test` as it lands, so the test .exe always has the latest work.
- Ray tunes numbers: keep them in tables (`core/tuning.gd`, the move table).
- Look at results visually (frame sheets, captures) after any visual change before calling it done, but don't send Ray
  GIFs or screenshots unless asked (2026-12-09).
- Iterate on corrections literally. When Ray says "remove", remove it fully.
- Keep replies short, lead with the result, mention the tests you ran. Only push what builds and passes the tests.
- Recaps: one short line per thing done (a few words each), no explanations (2026-12-10).
- Gemini is on the table for art (2026-12-11): when painted assets (PNGs, textures, layers) would beat code-drawn ones, ask
  Ray and give a ready-to-paste Gemini prompt (exact sizes, a template sheet to paint over when layout matters, like
  `tests/stage_sheet.py`); critique what comes back (size, alignment, resolution, style) and ask for a redo when needed.

## Folder map (`game/`)

Sim files (deterministic game state, no nodes or drawing) and view files (drawing only, never change game state) sit together
by system; view files are named `*_view.gd`, plus `goo.gd`, `art/` and `ui/`.

```
main.gd / main.tscn          entry scene: runs the sim at 60 Hz and feeds the views
boot/                        launcher / auto-updater baked into the .exe (never changes with updates)
core/
  sim.gd                     the whole game state: create, step, save, restore, checksum
  tuning.gd                  movement and timing numbers (Ray tunes these)
characters/
  rig.gd / shapes.gd         the skeleton (bones from a pose) and the body-part shapes
  bot.gd                     the training bot (dummy / parry)
  skins/                     Ray's painted parts per colour (<colour>/<part>.png); skins.gd the colours and the PIN table
                             (where each image sits on its bone), outlines for the goo
  fighter/
    fighter.gd               a fighter's state (create) and its frame (step): reads the input, runs the parts below
    state.gd                 shared constants, set_state, events for the view
    move.gd                  walk/run, air control, gravity, wall slide, landing, floor collision
    jump.gd                  jump, double jump, wall jump, jump-cancel, short hop
    dash.gd                  ground dash, air dash, parry, slide
    attack.gd                starting and running attacks, the live hitbox
    body.gd                  building the rig, keeping the body out of walls
    ko.gd                    knock-out and respawn
    fighter_view.gd          drawing a fighter: each bone's painted skin part, the hit flash / parry wash
    goo.gd                   the liquid-ink goo border
animations/
  poses.gd                   idle, walk, sprint and every movement pose
  fighter_anim.gd            the pose each state wants, attack key tracks, spins
  ragdoll.gd                 the limp body after a kill blow: a point skeleton with joint limits, contacts, friction
  fling.gd                   a kill blow's flight: the body's centre thrown by a decaying momentum (the FLING table)
weapons/
  fists/moves.gd             the fist moveset table and the combat standard; pick() chooses a move (sword moves merged in)
  sword/sword.gd             the held katana: grip, stances, keyed swings, blade points; sword.png is Ray's traced sword
  sword/moves.gd             the sword moveset (docs/sword-moveset.md; being built: Draw Cut > Sting so far)
  sword/impale.gd            someone run through on the blade: carried on it, then let go
hitboxes/
  combat.gd                  all hits collected, then applied together: knockback, parry, kills
stages/
  stage.gd                   maps as blocks + drop-through platforms; camera edge, knock-out lines, spawns (the stage rule);
                             surface `paint` and Stage.debris (the shared debris event)
  stage_view.gd              holds the backdrop, vignette and ground; passes the camera's view on
  backdrop_view.gd           the depth behind: the paper and parallax layers (skyline, hall)
  ground_view.gd             every block and platform as pseudo-3D concrete (the depth rule)
  vignette_view.gd           the soft corner darkening (fixed on the screen)
  camera_view.gd             the smooth dynamic camera (max zoom 1.2, never past the camera edge)
  art/<map>/                  Ray's painted surfaces and backdrop layers (cut by tests/stage_sheet.py; map `surfaces`)
  shadow_view.gd             the stage lamp (map `light`): cast shadows' projection, platform shade (fighters and ground use it)
fx/
  fx_view.gd                 hit effects from sim events: swing swoosh, ink impact star and spikes, drops, telegraph, parry
  debris_view.gd             stage debris (shared): chips and dust in the hit surface's paint, from Stage.debris events
companions/general/          the Divine General (companion card): general.gd the boss in the sim (AI, attacks, Break,
                             Ascension, Wheel of Judgement), attacks.gd his numbers and poses, rig.gd his bones and hurt
                             shapes, shapes.gd his parts; general_view.gd draws him (and his HUD bust)
cards/                       one small data file per card (sword, no_scope, divine_general) + art/
  cards.gd / mods.gd         the card list; weapon copies, modifier rolls and their stats
  effects.gd                 modifier effects in the sim (stats and hooks); effects_view.gd draws them
  no_scope_shot.gd           the No Scope passive: snipe state, rifle pose, the shot; no_scope_view.gd draws it
netcode/
  input.gd                   input packets (all the sim ever reads)
ui/
  controls.gd                keyboard, mouse and controller into input packets
  hud_view.gd                everything fixed on the screen (the stage name, portraits)
  portrait_view.gd           a fighter's HUD portrait and damage %
  offscreen_view.gd          the off-screen bubbles (a small live copy of a fighter out of view)
  pause_view.gd              the pause menu (menu left; Practice Tools / Settings sections right; Exit Game confirm); practice_view.gd the practice labels and damage numbers
  video.gd                   the video settings (display mode, resolution, vsync, fps cap, shake, FPS counter): values, apply
  cards_view.gd / forge_view.gd   Select Cards screen and the forge; card_ink.gd draws cards
  menu_ink.gd / type.gd      shared menu drawing and text; home/ the home screen (art/ Ray's painted layers, cut from
                             docs/home-art/ by tests/home_cut.py; the waves run up still sand)
art/
  ink.gd / textures.gd       ink colours, brush paths, polygon fill; stain and dry-brush textures
audio/
  audio_view.gd              plays the recorded sounds (CREDITS.md) from sim events
fonts/                       Gelasio fonts
tests/                       headless tests (run_all.gd), drive.gd helpers, capture.gd screenshots;
                             review.gd + review_sheet.py: attack captures for Ray (sheet, trace, GIFs)
```

Outside `game/`: `docs/` (plan, progress log, art direction, moveset, mechanics, `combat-standard.md` the rules for every
attack), `reference/` (Ray's images), `index.html` and
`tests/` (the HTML prototype and its Playwright scripts), `.github/workflows/build.yml` (builds the .exes).

## Guardrails

- **Update-safe:** no `class_name`, no autoloads; scripts reach each other with `preload("res://...")`.
- **Rollback-ready:** fixed 1/60 s steps; the sim reads only input packets; both fighters run the same code; all outcome state
  lives in the sim (saved, restored, hashed); gameplay randomness uses the sim's seeded RNG; view code never feeds back.
- After gameplay changes: `godot --headless --path game --script res://tests/run_all.gd` (all PASS).
