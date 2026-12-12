# Progress log

What's done and what's next, newest first. Details and file references for each item: `docs/godot-plan.md` ("Start here").

## Next (Ray, 2026-12-11)

- Home screen repaint (Ray, 2026-12-12; docs/home-art/README.md): all Gemini art in. Scene, reflection (made from the
  mountains), mist, painted glints, reeds (bending in slices), the birds back to the live bending V strokes (Ray: painted frames too choppy), menu underline and pointer, the logo
  (brush-wipe reveal and punch). The shore: still sand; every 7 s a wave runs up it (foam rim, thin water), slides back
  (lace left behind) and leaves a wet band that dries (home_view.gd _draw_shore; WAVE, REACH). Waiting for Ray's look.
- The sword (Ray: "build the sword moves", 2026-12-11; design docs/sword-moveset.md): all 11 moves built and every combo
  route tested in the real sim. Ray is going through the moves one by one (body and head movement on each); done: the
  ground string (Draw Cut, Sweeping Cut), the Flash Cut (side) and the sprint hold.
- Drowned Tower: Ray liked the faded, foggy look (previews/drowned-tower-painted.gif); Gemini redos (docs/stage-art/drowned.md
  critique in chat) are optional, and if any come back, ease stage_art_drowned.py FADE so it still looks the same. Open: a
  thunder sound (needs a recorded file), the name (no water any more).

## 2026-12-12: No Scope, Ray's pass

- Free to move with the rifle out: an aiming walk on the ground (tuning SNIPE_WALK; kneels only when still), full air
  control, jumps, fast fall, drop-through; no attacks, dashes or parries. Facing stays on the target.
- The 360: a double jump while aiming somersaults with the rifle (the spin turns it all); allowed only up to TRICK_BY
  (frame 18 of 42) so it has come round before the shot; it hits for 110% damage and 125% launch (TRICK_DMG, TRICK_KB).
- The shot line is the hitbox: from the very back of the stock straight down the barrel and out of the muzzle, using the
  arms as drawn (the arm fit moved to Rig.fit_arms, so the sim's rifle sits where it's painted); drawn under the fighters,
  so it runs behind the rifle. The muzzle flash sits on the bore (BORE).
- A big exit splat out of the target's back (fx_view EXIT_SPLAT: a dense stamp and 70 drops, 95 for the 360, that land
  on the stage).

## 2026-12-12: the pause menu, Ray's fixes

- A section (Practice Tools, Settings) is entered only with ok or a click, never right; hovering its rows doesn't enter it.
- Resume, Main Menu and Exit Game leave the right side blank.
- Up / down step at a steady rate (pause_view.gd MOVE_GAP 0.12 s, held or mashed), and the stick holds a direction until
  it's back past a lower line (controls.gd STICK_FALL), so it can't flicker into a run of presses.
- Every choice row (video settings, stage, colours) opens a drop-down of its values (an ink card: up / down, ok or a click
  picks, back / left / a click outside closes it unchanged; it scrolls past 8). Left goes back to the menu on every row but
  a level's bar (volume, shake), which keeps left / right. Switches flip with ok / a click. Host API: choices,
  choice_index, set_choice (main.gd; Video.options / index / set_index).

## 2026-12-12: Ray's sword pass, the Flash Cut and the sprint

- Sprinting (and the ground dash) carries the sword at the hip like the slide, both hands on it (Sword.RUN_HOLD, the
  trailing one-hand hold is gone).
- Side + Attack (and the string ender) is now the Flash Cut (sword_flash; the Lunge Thrust is gone): a quick-draw level
  cut, the Sweeping Cut done fast, from the rear hip out flat; knocks them back sliding along the floor (push 95, no
  kill). Out of a run it draws straight from the hip (a swing into a turned-round first key keeps a blade already pointing
  that way). Tests: the string ender slides them back on the floor; the combo routes still true.

## 2026-12-11: Ray's sword pass, the ground string

- Draw Cut: the body moves with the swing (weight back and up as it's raised, then the hips drop and the body leans in
  and down through the cut, head following). Then (Ray's 2nd note): a quick wind-up with the hands at the shoulder and the
  blade laid over the far shoulder behind the head (`far`), and a full-arm swing out over the top and down on the diagonal,
  so it comes from the other side to the Sweeping Cut (a two-part swing).
- Ray's 3rd note: both hands stay on the grip through both swings (two-handed swings keep the off hand there in their
  recovery too); the Draw Cut's hands come up to the chin with the blade laid diagonally over the shoulder, and the lead
  forearm and hand go behind the head with it (key `far_arm`); more foreshortening over the top for the diagonal.
- Bug: a side-on (shortened) blade carried into the next swing (any move without `len` keys kept the starting length).
  A swing's first key now defaults to full length, and outside swings the length recovers fast. Test added.
- Ray's 4th note: the Draw Cut's swing is in the elbows and shoulders, the wrist bending 15° at most (move field `wrist`,
  clamped in Sword.key_pose; the arm keys re-set so the forearms carry the blade).
- Level cuts (move `level`, the Sweeping Cut; Ray's 6th note): the grey slash is gone; the swing leaves the same ink
  hairlines and flecks as every other swing, and the sword itself turns in 3D (Sword.level / frame): as it points at you
  or away the whole sword, hilt and all, shortens and tips down (toward you) or up (away), its flat seen nearly edge-on
  (LEVEL_K 0.3), its curve flattened (LEVEL_CURVE 0.4). The hitbox, the back hand's grip and the hairlines follow it.
- Sting replaced by the Sweeping Cut (id still sword_sting): a two-handed horizontal slash drawn side-on with `len`
  (blade level behind the rear hip, round flat at waist height, wrapping behind the lead shoulder, back round to guard);
  new key `far` draws the blade behind the body; the torso turns with it (`sp`, move `twist`). Same reach and numbers.

## 2026-12-11: the new sword, aerials and combos

- Crosscut: two diagonal cuts in an X (multi-hit windows, `hits`); Sky Draw: a horizontal draw from the hip; Zenith: run
  through overhead, carried on the point (eased in, `pin_off`), flicked off into a kill fling (`impale`, `fling_at`);
  Falling Cleave: hauled over the head, chopped down to under the feet, a spike kill.
- Every route in docs/sword-moveset.md is a true combo in test_sword.gd (a route search in the real sim). Tuned for it:
  Crosscut's second hit pop 480 > 800, Quickdraw gap 100 > 75.
- docs/moveset.md sword section rewritten for the new kit; combat standard rule 10 (multi-hit, counters, openers, routes
  tested).

## 2026-12-11: the new sword, first two swings

- Old sword kit removed (rising slash, overhead, dash stab, spin, plunge stab, pull-out kick); the impale kept as
  weapons/sword/impale.gd. Sword input routing: Moves._sword_pick (direction read on every ground press).
- Draw Cut: raise over the head (blade laid back), step in, two-handed diagonal cut through them at reach, stops just
  under level. Sting: hands drawn to the chest with the point on them, then a two-handed straight thrust at shoulder height.
- Keyed sword swings can plant the feet (`plant`, `steps`) and key legs by ankle (fl / bl); planted feet pin the body's
  lift (ly) to 0 (a lunge's speed was sinking the feet up to 8 px into the floor).
- Lunge Thrust: off hand reaching out to measure while the sword hand cocks back, then a long low one-handed lunge, off arm
  flung back (one-handed swings can key the free arm: `off_keys`, `off`). Rising Moon: blade low in front edge-up, steps
  in, meets them at the knees and sweeps up their front over the head (gap 90, was 84 on the sheet: the hilt sank into
  their guard). Draw Cut is an `opener`: a plain press after Sting waits for the move's end and the reuse (no loop).
- Riposte: a crouched hasso (hands by the lead shoulder, blade upright); a hit from in front in its window is caught in
  combat.gd (`catch`, `stagger`, `counter`: no damage, the attacker held "parried" 24 f, practice label "riposted") and
  the Riposte Cut comes down across them. Passing Slash: one hand, the trailing blade up over the shoulder and whipped
  through head height as the dash skids in. Quickdraw: a new slide stance (Sword.SLIDE_HOLD: sword at the hip as if
  sheathed); the draw turns the blade round the hips, shown side-on by a new blade length (`len` keys, f.sl in the sim:
  shortens toward you, flips to point ahead), then cuts up from their shins as you rise. tests/review.gd: bot_script,
  bot_wpn.

## 2026-12-11: Drowned Tower painted (Gemini's art in)

- [x] tests/stage_art_drowned.py: Gemini's images (docs/stage-art/drowned/gemini/) -> stages/art/drowned/ (sheet cut, sky and
      tower darkened, green keyed, black to transparency, six lightning bolts).
- [x] Tower faces as painted surfaces; sky, city lights, far/near city, two fog layers, low buildings as `image:` layers
      (.png or .webp, backdrop_view.art()); the code-drawn night layers removed.
- [x] Painted mast (lamp blink drawn); painted city uplight and beacon bloom in light_view; lit windows as added light in
      two painted panes; strikes use the painted bolts, never the same one twice running.

## 2026-12-11: Drowned Tower at night (Ray's second pass)

- [x] No water (water_view.gd removed). Stage 30% wider again: 1200 px (block 40..1240), camera box -480..1760.
- [x] Night: `night` sky (dark washes, cloud undersides lit by the city, city haze low at the horizon); map `dark` turns
      the HUD title pale and draws the rain and bolt in light.
- [x] City in fog: `city_haze` / `city_far` / `city_mid` / `lowrise` layers. Few, abstract buildings (soft washes, lights as
      soft dabs in loose bands), heavy layered mist between the layers (only the lights pierce the furthest), and no roof
      above the tower's (the city shows past the tower's edges). Low buildings stand just past each end.
- [x] stages/tower_view.gd (map `tower`): big tower windows, two lit; the beacon mast at the back of the roof with a
      blinking red lamp. stages/light_view.gd: additive light: the city's uplight, the beacon's red glow on the roof, the
      lightning lighting the stage.
- [x] Gemini asset plan with prompts: docs/stage-art/drowned.md; surface sheet docs/stage-sheet/drowned-surface-sheet.png
      (tests/stage_sheet_drowned.py make / cut).
- Note: captures under Xvfb need `--fixed-fps 60` (software rendering is slow, so real-time effects skip past frames).

## 2026-12-11: Drowned Tower (Ray picked it from the Mesa mock-ups)

- [x] Map "mesa" is now "drowned" / Drowned Tower; the block is 35% wider (920 px) and the camera box grew with it.
      Cold concrete paint.
- [x] Backdrop (code-drawn): `storm` sky (flat cloud-bank washes, heavier overhead), `drowned_far` / `drowned_near` towers
      standing in the flood with broken tops, gutted windows, reflections and ripples.
- [x] stages/water_view.gd (map `water`): the flood over the foot of the tower, a slow swell, drifting ripples, a lap line.
- [x] stages/weather_view.gd (map `weather`): faint wind-slanted rain behind the ground, gusts (harder lean, pale spray
      streaks), lightning now and then (a far forked ink bolt and two paper-white flashes of the sky). View only.
- Note: a big stain-texture fill shows the texture's tiling; big areas get flat washes instead.

## 2026-12-11: new stage, Mesa

- [x] Map "mesa" (stages/stage.gd): one medium block (680 wide) in the middle, cliffs running down off the screen, both
      sides walls (wall slide / jump, ledge pop). No platforms. Placeholder look (paper, default concrete).
- [x] Map `turn` (5 on Mesa): the vanishing x runs ahead of the camera (ground_view.gd look()), so a side face turns into
      view on the side the camera leans toward.
- [x] Practice Tools: a Stage row (Practice / Mesa; `Stage.played()` skips test-only maps). Switching rebuilds the views and
      restarts the round (main.gd set_map); remembered in settings.
- [x] Fix: fighter shadows skip sliver pieces cut at a floor's end (triangulation errors at a block's edge).

## 2026-12-11: pause menu, second pass

- [x] Menu: Resume, Practice Tools, Settings, Main Menu, Exit Game. Practice Tools: Round (Restart Round, Select Cards,
      Bot's Cards) and Training (the switches, both colours). Settings: Video, Audio, Help (Controls), under small headings.
      Exit Game asks "Exit the game?" (No picked first; B / Esc = No). Back from the card screens lands on their row.

## 2026-12-11: painted Practice stage (Gemini art)

- [x] Surface sheet for painting (docs/stage-sheet/, tests/stage_sheet.py make / cut): every face unfolded at 2 px per game
      px plus bleed; the cutter trims the painter's box outlines and scales each piece back to size.
- [x] Practice uses Ray's painted pieces (stages/art/practice/; map `art` + `surfaces` in stage.gd): tops and fronts laid
      over their world rect, side faces unfolded across their depth (they narrow as the camera turns). Faces with no
      painting keep the concrete (the lab map). Code ink edges and shade bands stay; the code's joint marks are off on
      painted faces.
- [x] Backdrop: Ray's 4 painted layers (`image:<name>` kind): sky 0.85, far blocks 0.65, mid city 0.45, near pillars 0.25.
- Note: Gemini's sheet came back at 1600 x 900 (pieces upscaled 2.4x, a bit soft); a 3840 x 2160 sheet drops straight in
  (tests/stage_sheet.py cut).
- [x] Backdrop faded (a layer's 3rd number is its strength: far 0.6, mid 0.55, near 0.45).
- [x] Platforms in true perspective (ground_view.gd `_slab_edge`): both ends lean toward vx, so the tops narrow toward
      the back instead of fanning out.
- Next: Ray's feedback on the painted stage.

## 2026-12-11: pause menu overhaul

- [x] Pause menu is one sheet split in two: the menu on the left (Resume, Restart Round, Select Cards, Bot's Cards,
      Practice, Video, Audio, Controls, Main Menu), the picked section's rows on the right (previewed while browsing; ok /
      right enters, B / Esc backs out). No bumper tabs, so no clash with the card screens' Q/E bumper tabs.
- [x] Video section (ui/video.gd): Display mode (Fullscreen = exclusive, Windowed Fullscreen = borderless, Windowed),
      Resolution (windowed only, sizes that fit the screen), Monitor (only with 2+), VSync, Frame rate cap, Screen shake
      (scales the camera kick), Show FPS (HUD top right). Saved in settings.json under "video", applied at start. F11 flips
      Windowed / Windowed Fullscreen and saves too.
- [x] New .exe icon (Ray's cracked-helmet knight): game/icon.ico baked into the .exe at export (modify_resources on),
      game/icon.png for the window and taskbar (main.gd sets it at start, so it updates with the pack). The .exe file's own
      icon only changes with a freshly downloaded .exe.
- Next: Ray's feedback on the new pause menu.

## 2026-12-11: swing effects

- [x] The fists' black teardrop swoosh is gone. Fists, kicks and the headbutt now leave the sword's thin fading ink
      hairlines: 9 points spread along each live hitbox capsule (out to its end past the tip) trail lines while the hitbox
      is live, filled in between frames (fx_view.gd `_limbs`, HAIR_LIMB: lower speed threshold than the sword's).
- [x] Ray: the jab's and split kick's lines ran out ahead of them. Moves with `"swing": "split"` (moves.gd: jab, nair, dash punch) now
      part the air instead: 3 curved ink lines a side open at the fist or foot's face and stream back along the limb's
      sides, fading and drifting outward (fx_view.gd `_split`, SPLIT table). All fist effects follow the arms as drawn
      (fighter_view.gd `_fit_arms`), and the hairlines no longer reach past the tip.
- [x] Impacts: the ink star and spikes are gone (Ray: too spiky, like ferrofluid); a hit throws only the ink drops (and
      kicks the camera).
- [x] Drops land only on real surfaces: each step checks the path against the map's floors and platforms (from above),
      walls and ceilings (fx_view.gd `_surface_hit`) and splats flat along what it meets; one that meets nothing falls on out
      of sight (no more splats in mid-air next to a platform). Test: tests/test_fx.gd.
- [x] Tried a puddle-drop ink splash with white KO lightning; Ray: forget it, removed. Impacts are drops only again.
- [x] Ray picked E (splatter stamp) from the sample sheet (previews/impact-samples.png, tests/impact_sheet.gd): each hit
      stamps an ink blot with a spatter of dots thrown along the hit (a few back), spreading fast and fading (~0.12 s light,
      0.25 s kill); kill blows stamp bigger with long streaks (fx_view.gd `_draw_stamp`, SPLAT table). The drops still fly.
- [x] Ray: max 75% opacity, even at the start: the stamps draw solid into a CanvasGroup shown at SPLAT.alpha (overlaps
      stay at 75%); the flying and landed drops too. Four ways for it to vanish instead of fading (SPLAT.vanish: shrink,
      hollow, dry, scatter); slow-motion GIFs in previews/stamps/ (tests/stamp_gif.gd + stamp_gif.py). In game: scatter (Ray, 2026-12-11).

## 2026-12-10: shadows and the run's feet

- [x] Run and sprint: feet land flat and stay flat, the heel peels up first (poses.gd GAIT land_ff / mid_ff 0, new `peel`).
- [x] Cast shadows (stages/shadow_view.gd): a lamp up and left of each map (map `light`, else LAMP) throws every fighter's
      painted silhouette (and the held sword) onto the floor's top under them, raking longer the further from it; clipped to
      that floor, one flat wash, fading with height; ragdolls too. Platforms cast a shade band on the floor (ground_view.gd
      `_platform_shade`); a fighter standing in it darkens (Shadow.SHADE). The General keeps his own blob shadow.
- [x] Grounded animations: dash punch keeps both soles on the floor (feet.gd `plant: "skid"`: feet ride the skid, one floor
      line; back leg keyed within reach); slide rests the trailing knee, shin, foot and back hand on the floor; crouch up on
      the ball of the back foot (STANCE crouch_roll / crouch_wide); crouch walk a wider base.
- [x] Slide legs re-posed with moderate joint bends (no deep fold) so the painted parts stay joined: lead leg out along
      the floor toe up, trailing knee raised with its foot under the lead knee. The round contact shadow is gone (the cast
      shadow replaces it).
- [x] Ray: the back leg in the slide and crouch still looked wrong. Slide: the back leg now lies out along the floor just
      behind the lead leg. Crouch: a low lunge, the back leg stretched out behind with its foot flat (STANCE crouch_wide /
      crouch_drop / crouch_roll; it used to fold so far the knee sat under its own ankle); the low kick's back-leg keys
      match it.
- [x] KO skull over the portrait: Ray's new watercolour skull (ui/skull.png), sized by DEATH.w.
- [x] Crouch: the back knee bends at a right angle, the calf lifted just so the ball of the foot rests on the floor
      (poses.gd `_crouch_back_leg`, STANCE crouch_knee / crouch_roll).
- [x] Crouch, Ray's final: hips at the old crouch height (crouch_drop), the back thigh straight up and down, knee at 95°,
      the foot pointed on from the shin bent only 15° (STANCE crouch_knee / crouch_point); its toe reaches a little past the
      floor line onto the ground's top face while the body stays on the front foot (idle sets ly).
- [x] Crouch walk keeps that back leg (thigh down, knee 95, foot 15), its toe dragging along the floor while the front foot
      steps; the walk rides at the crouch's height (GAIT.crouch height 21.5).
- [x] Slide and dash-slide (poses.gd `_slide`): the back leg folded under the lead leg, its shin flat on the floor and the
      foot pointed like the crouch's; both fists up in the stance's guard (no arm over the face, no hand on the floor).
- [x] Ragdolls with the painted parts (ragdoll.gd): collision radii sized to the paint (head point at the helmet's middle,
      HEAD_C); righting itself mid-air lands on floors instead of sinking through; the get-up eases onto the floor (no pop)
      and picks a standing spot at least STAND_EDGE in from the floor's end (no sliding off edges); joint angles blend the
      short way round; an extra joint pass after hard landings; the first skid puff comes as the slide starts; a body
      flung under a drop-through platform no longer gets torn between the platform and the fling's ball.
- Next (Ray, 2026-12-11): swing and impact effects (fx/fx_view.gd: the swing swoosh, the ink impact star and spikes). Wait for Ray's details before building.

## 2026-12-10: Ray's painted skins

- [x] Fighters are drawn with Ray's painted parts (characters/skins/: one PNG per part, front and back limbs apart, 8 colours:
      slate blue, terracotta rose, moss green, ochre gold, dusty violet, seafoam teal, crimson rust, warm ash). skins.gd pins
      each image to its bone by two pixels (PIN table: tune there); the goo border hugs the paint's outline; the HUD bust uses
      it too (reddening with damage). View only: the sim's shapes and hurtboxes are unchanged. The old vector part drawing
      (stain fill, bristles) is gone from the fighter. Rebuild the PNGs from Ray's files: tests/skins_import.py (6 colours
      from Ray's PNGs; crimson rust, warm ash and seafoam's hips cut from the labelled sheets). Preview: tests/parts_sheet.gd
      (ref= puts the stance beside Ray's put-together).
- [x] Pause menu: "Your colour" and "Bot's colour" rows (left / right, ok or a click steps; kept in settings.json).
- [x] Ray's fixes: every part at one shared size (Skins.PX, as painted; never stretched to a bone), placed by a pixel and the
      direction it hangs; fists' wrists on the arched line; the back hand's punches stay behind the body; the goo border is
      off for now (fighter_view.gd GOO_BORDER, also the HUD bust's goo and the drips).
- [x] Fists slid back over the forearms' ends (more overlap at the wrist); on screen the arms hang from higher up the painted
      chest and a little shorter (fighter_view.gd ARM_RAISE / ARM_LEN, view only, hitboxes unchanged), so the cross comes from
      the shoulder.
- [x] Faint box round the heads gone: skins.gd pads every image with a clear 8 px margin (PAD), draws it untiled
      (CanvasTexture, repeat off) and clears near-invisible cut-out specks.
- Next: Ray is listing further updates (new session).

## 2026-12-09: the rest of the overhaul (Ray: fists, then the sword at the fists' pace, then everything else)

- [x] Fists: the slowdown left the flying kick (21 frames) hitting off a short hop only if pressed on one exact frame. Now
      16/5/27 with lighter gravity in its wind-up (grav 0.45): pressed 3-6 frames into a short hop it hits someone
      standing. The light aerials stay at 10 (12 lost late presses off a short hop). test_air_moves checks both.
- [x] Sword moves re-timed to the fists' pace (weapons/sword/moves.gd; wind-up keys stretched to the new startup, the rest
      shifted, lunge distances kept): rising slash 14/5/24 (link 25; the overhead still catches them coming down), overhead
      30/5/36 (hold 10), dash stab 10/6/26 with `gap` 100 (its lunge used to carry you past them and stab the air behind),
      sword spin 8/12/14, plunge stab 11/6/16. review.gd takes `wpn=sword`. Captures checked: the string kills, the dash
      stab lands from 150-300 px, the spin knocks them away.
- [x] Effects 1, from the prototype (characters/fighter/goo.gd, view only): the **red damage tide** on the goo border,
      rising from the feet to past the head along the body's own up axis (feet-first even mid-tumble), slow to start and
      full only at 150% (prototype `redLevel`); the **can't-be-hit shimmer** while ragdolled (including the get-up): the
      border flickers pale, two pale bands sweep across it, four-point glints ride round it; fades in fast, out faster.
      Hard-edged washes instead of the prototype's gradient (no digital gradients). The parry's wash was already there.
- [x] Effects 2, **drips** (goo.gd `drips`, prototype `dripsUpdate`): every 0.8-2.3 s a bead swells on the underside of a
      body part's liquid and lets go, or (30%) a bead slips off the head's crest and falls behind; moving fast, ink flings
      off the side the slosh drags toward. Drops fall as teardrops and splat into motes on whatever floor they reach
      (Stage.landing); red ones more often the more damage. View only, its own randomness.
- [x] Sounds (audio/audio_view.gd; Kenney CC0 recordings, CREDITS.md): footsteps on concrete as each foot comes down in the
      walk / run (from the gait phase, louder and lower the faster), landings (a soft thud and a step, scaled by how hard),
      a cloth rustle on jumps, double jumps, wall jumps, dashes and slides (plus a light whoosh on the air dodge), sword hits
      cut with a knife slice over the punch, a knock-out a deep heavy hit and a thud.
- [x] HUD and round flow: the **KO splash** (fx_view.gd `_ko`, prototype `blastSplash`): a heavy spray of ink thrown in from
      the edge of the view they left by (70 drops, red for 20-80% of them with their damage), raining onto the floors, and a
      big jolt of the view inward. The HUD portraits, damage % with red goo and the KO skull were already there.
      review.gd `bot_y=` puts the dummy past a knock-out line to see it.
- Known, not new: "Invalid polygon data, triangulation failed" prints once during some kill captures (also before today).
- [x] Pause menu: it already had every row of the prototype's (bar its dev-only Rollback Test). Added **Volume** (a "level"
      row: ten ink dashes; left / right step it a tenth, ok or a click steps it up and wraps, a click on the bar sets it
      there), kept in user://settings.json, so the test and main builds each keep their own. tests/capture.gd `pause=N`
      opens the menu with row N picked.
- [x] Stage polish 1 (Ray: "continue polishing everything... and bringing it over"): the stage name is bold italic with
      its brush underline (art direction; the old underline never rendered), via MI.title like the menus; the skyline towers
      get light ink roof lines (and on their stepped tops) and rooftop silhouettes: water tanks on legs, antenna masts.
- [x] **The Divine General** in Godot (game/companions/general/; the card is playable now): the whole prototype boss
      (entrance drop onto his owner, the owner sits out, the walk-and-pick AI, cleave / backhand / heaven / quake + sweep /
      leap / pierce with its crown of thorns, skewer and slam, the 60% intake capped at 20, regen, the speed-up, ragdoll at
      500%, wins and falls) in the deterministic sim, plus three upgrades: **Break** (three parries in a row: down on a
      knee, no armour, launchable), **Ascension** (at 250%: a roar that throws you back, the wheel burns) and the **Wheel of
      Judgement** (the burning wheel thrown as a boomerang; parry it back). Drawn from the prototype's art (his SVG parts with
      curves, the gold wheel, scarf, zones, goo border with the red rising, regen shimmer), sounds from the recordings, the
      camera keeps him and his wheel in view, his portrait flies into his owner's HUD slot. test_general (18 checks,
      rollback replay with him in play). His draw was 26 ms a frame at first; the wheel's and parts' shapes are now kept
      (cache), about 6 ms. tests/capture.gd `dg=1` brings him.
- [x] Ray, 2026-12-10: "some of the sounds are rough": only the swings stay (fighters' swings, the air dodge, the sword
      pulled out, the General's pierce and wheel throw); hits, thuds, parries, steps, landings, cloth and slashes removed
      with their files. The pause menu lost controller control: the stick was only read when the fight built an input
      packet, never while paused; controls.gd now reads the pads every drawn frame (menus included). Still dead for Ray: the
      stick was read only through polling Godot's connected-pads list; now the stick's own motion events are kept and read
      (either source), and a held stick repeats in the menus (after 0.4 s, every 0.11 s). test_menus checks it paused.
- [x] HUD final touches (Ray, 2026-12-10: "get the hud transferred over, don't worry too much about polishing it"), from the
      prototype: **card cooldown badges** round each portrait (ui/portrait_view.gd `_badges`: a small round card face per card
      on cooldown, orbiting from the top round the outside, a brush ring unwinding as it runs out, popping in and out); the
      **parry and air-dash cooldown rings** over the head, with a pop when ready, and the **dazed dots** circling the head
      while stunned (fighter_view.gd `_cooldowns`). tests/capture.gd `cd=1` shows all three. Checked against the stage notes
      in godot-plan.md: the grid lines and ink edges already show; left as is.
- [x] Ray: ragdolls fly straight and bounce round the whole stage at high damage, like Smash / Brawlhalla (a first try
      that only tuned the skeleton's bounces didn't hold: a sucker punch into the wall at mid damage just dropped them).
      **The fling** (animations/fling.gd): a kill blow sends the body's centre as one ball (light gravity at launch building
      back, bounces keep their speed, by damage in the FLING table) and the skeleton follows it (ragdoll.gd `_follow`), so
      walls and floors throw it back across the stage. At full damage (150%) and past it every bounce leaves fast and it lasts
      till the KO; below, it settles and hands back to the skeleton (wall pins only under 50%). **Damage caps at 200%**
      (`max_dmg` per fighter, for cards later); launches are unchanged up to 150% and grow exponentially over the last 50%
      (x1.2 at 175%, x2.6 at 200%). The red goo now fills at the cap. Camera lead capped at 280 px (camera_view.gd LEAD_MAX)
      so the hardest launches don't jerk the view. test_ragdoll_fly: 27 launches at 150% all KO, the sucker string into the
      wall at 100 / 150 / 200% goes across and out, 0% and 60% land and get up, launch scale over the last 50%, rollback.
- [x] Ray: "1-150% doesn't change much" and "wall bounces shouldn't extend the ragdoll": kill blows get their own wider
      curve (Ragdoll.kill_scale, KILL_MIN / KILL_POW: x0.5 at 0%, x0.93 at 50%, x1.73 at 100%, x2.75 at 150% as before, x7.2
      at 200%); other hits keep launch_scale. The ragdoll lasts rag_time(damage) exactly (0.2 s at 0%, 1.5 s at 150%, 2 s at
      200%): then up off the floor, or righted mid-air; bounces, pins and sliding no longer hold it, only a knockdown (the
      headbutt's kind) waits to land. Sucker string into the wall: drops near it to 50%, back across to x 688 at 75%, x 225 at
      100%, KO from 125%. test_ragdoll_fly checks the exact length over 15 launches.
- [x] Ray: "too much like bouncy balls": the fling is now a **momentum** number (fling.gd): it starts at the kill blow's
      launch speed (so it grows with damage), halves every 0.55 s, and each surface the body runs into mirrors its direction
      and takes 15% of it; gravity bends the path more as it runs down (30% of gravity at 1500 px/s and up); under 220 px/s
      the skeleton lands it. No more minimum bounce speeds or wall pins: a body punched into a wall is thrown back off it.
      Sucker string into the wall: back to x 898 at 50%, x 566 at 100%, x 72 at 150% (out 3.5 s in), out at 200%.
- [x] Ray: "still bouncing off the ground really hard": floors and ceilings now keep the momentum along them (95%) and
      send back only 30% of what ran into them (fling.gd floor_keep / floor_up), so a body skims and slides along the ground
      (rebound about 20 px); walls keep the mirror-and-lose-15% rule.
- [x] Ray: only a dash, a parry (the player's input) or being hit cuts an attack short: landing no longer cancels an
      aerial, it plays out on the ground (move.gd `land`; the move tables' unused `land` lag removed). test_air_moves checks
      it. The flying kick is quicker: 13/5/22 (was 16/5/27), keys scaled to match; it still hits off a short hop.
- Next: the port and overhaul are done. From now on only add and fix what Ray asks for (Ray, 2026-12-10: no new weapon cards or
      other work on our own; that was only filler for the overnight brief).

## 2026-12-09: fist attack overhaul (Ray's brief)

Ray: the fist attacks are too fast and zippy; pace them, make them real swings with really good fighting animation; redesign
a move or its hitbox where that's clearly better. Ground strings should lock the target in like Roblox combat-game M1 chains
(punch, punch, uppercut): the light hits put the target in the right spot so the whole chain lands (re-chaining with
abilities: later). A critic subagent grades each attack until it honestly calls it polished; its findings feed the rules
for future attacks. When its points look excessive, Ray gets a GIF and decides. Plan okayed: 1 critic, 2 combo lock,
3 re-pace and re-animate each fist move (jab, cross, the 3 finishers, low kick / dash punch / slide kick, the 4 aerials).

- [x] Step 1, the critic: `.claude/agents/attack-critic.md` (Opus, read-only; premise "what is wrong or lacking, or what
      would make it better?" until POLISHED; findings rated must / should / nice with frame evidence, a concrete fix and a
      candidate rule). Its packet: `tests/review.gd` (scripted input vs a standing bot, hitboxes shown, frames + per-frame
      JSON) and `tests/review_sheet.py` (frame sheet with phase strips, a spacing / hitstun trace, real-speed and
      quarter-speed GIFs). `docs/combat-standard.md` holds the rules it grows (rule 1: strings are true combos from any
      chaining press, +3 frames). Calibration on the old string (docs/reviews/old-string-calibration.md; previews
      review-old-string-*): NOT YET, combo F: the target is free 9 frames before the uppercut, every hit lands with the bodies
      overlapping, 6-7 frame startups with no visible wind-up, the cross is a mirrored jab, no follow-through.
- [x] Step 2, the combo lock (core/tuning.gd LOCK_*, move fields `lock` and `gap`, move.gd `locker`): a light string hit
      (jab, cross, low kick, dash punch) locks the target: while the attacker keeps attacking on the floor it's eased onto
      the spot the running move lands at (`gap`, centre to centre: jab / cross 90, uppercut 52, sucker 80, spin kick 85),
      moving with the attacker's steps, hanging if off the floor; it lets go when the attacker stops, the stun ends or they
      end up far off the spot. A lunge stops at its move's gap. Fist keys can now give a fist target (`fa`/`ba` [x, y] from
      the shoulder, IK). First pass of the string: jab 9 / cross 11 / finishers 18 frames of startup with load keys and
      follow-through. Ray's v44 rule kept: light hits are true combos, a finisher only when pressed in rhythm (a late one
      can be parried); combat-standard rules 1-2. test_hits: the lock's spot, the whole string from 55 / 90 / 102 px with
      every finisher and no free frame, the lock letting go, a late finisher leaving a gap.
- [x] Step 3, critic rounds (commits 890975b, 4c71c4a, 9f81505). The lock was reworked from the critic's notes: it never
      pulls the target in or carries it; each locked hit shoves it by `push` (a separate decaying `lock_v`) and it is only
      eased OUT if closer than the next move's gap; lunges close the rest, stop dead at the move's gap (never past it in a
      frame) and end dead when their window ends (`skid` keeps sliding, `arrive` lands the lunge on the contact frame).
      Chain windows come from the stun (`Moves.chain_after`). Jab 9/3/14, cross 11/3/16, uppercut 18/4/28 (gap 69, drop
      step), sucker 18/4/30 (gap 92), spin kick 18/5/28 (gap 88): critic POLISHED for jab, cross, uppercut, sucker. Low kick
      9/3/15 keeps the crouch; new LEGS flinch (hit below the hips; hurt_kind 3); dash punch 7/4/17 arrives on contact; slide
      kick lies back with the leg rising. Aerials re-paced (flip kick 7/6/13, flying kick 13/5/19). Knockdown: no bounce,
      lies flat, then rises into the stance as control returns (ragdoll.gd; affects every kill blow). review.gd `noimg=1`
      for quick headless sweeps.
- Open for Ray: slide kick > flip kick > flying kick does not connect (it didn't before this overhaul either): the 13-frame
  flying kick comes too late after the flip kick's pop. Ray's call: faster flying kick, a lower pop, or drop the route.
- [x] Final critic pass (one combined review; commit 3e85dcf): the stomp floors a standing target and rebounds you off
      (`floor_kb`, `rebound`), aerial drift arrives at its `gap` (flying kick lands at 88 px, was 55), the flip kick cuts
      your rise (`rise_cap`), the LEGS flinch arm flung up, the knockdown stops on flat and the get-up sits up (Poses.GETUP).
      Accepted rules 3-8 written into docs/combat-standard.md. Moveset GIFs shown to Ray.
- Open for Ray: the air route above, and how long a knockdown leaves you down (combat-standard "Open for Ray").
- [x] Ray: remove the critic (it didn't do well enough); Ray is the critic. Removed the agent (.claude/agents/attack-critic.md),
      docs/reviews/ and the calibration previews; combat-standard's review loop now ends with Ray. The capture tools stay
      (tests/review.gd, review_sheet.py) for the GIFs shown to Ray.
- [x] Ray's notes 1: the front foot no longer lifts in the string (move field `plant`, Rig.plant_front: the front leg
      reaches down, and if it can't, the straight rear leg swings further back; test_hits checks it); a subtle torso turn on
      the 1-2 (`twist` 0.5: the other shoulder draws back as the punching one drives); the uppercut is now a boxer's rocket:
      a long glide in to 60 px, a deep knee-led bob under their chest, then the fist leaves the belly straight up as the
      body springs off both feet (hop 470, pop 820).
- [x] Ray's notes 2: the string no longer skates. Planted feet (animations/feet.gd, move fields `plant` and `steps`): each
      foot holds its spot on the floor while the body moves over it, and steps only in its window, matched to the arm
      (jab: front foot in with the punch, rear foot drags up after; cross: pivot on the rear foot, front foot steps with the
      drive, rear foot drags up after; uppercut: front then rear on the glide); both soles stay on one floor line (a wide
      stance sinks the hips a little). The body sway (dx) is about +/-5 now (was up to 13). The whole combo moves forward:
      each hit shoves them 14-16 px and the next punch steps in to its spacing (jab 82, cross 86; lock spot 92).
      Rig.plant_front replaced by feet.gd.
- [x] Ray's brief (scheduled): **slower, less spammy fist attacks.** Every fist move re-timed (weapons/fists/moves.gd: the
      wind-up keys stretched to the new startup, the contact key still on the first active frame, the follow-through to
      the new hold; lunge and step windows with them, lunge distances kept). The string: jab 11/3/17 (link 17), cross
      13/3/20 (link 18), finishers 24 frames of wind-up (uppercut 24/4/34, sucker 24/4/36, spin kick 24/5/34). First press
      to the end of the finisher's follow-through: 72 frames, 1.2 s (was 59, so about 22% slower); a light punch's swing
      (wind-up + strike) 14 frames. Others: dash punch 9/4/20, low kick 11/3/18, slide kick 6/7/19, nair 8/7/14, uair
      8/6/15, flying kick 17/5/23, stomp 19/8/17. Hitstun rebalanced so the light hits stay true combos (combat-standard
      rule 1): jab 43, cross 43 (a finisher up to 10 frames past the link still lands), dash punch 47, low kick 44; slide
      kick 49, nair 32, uair 27. **Reuse delay** (move field `reuse`, `group`): light 4, medium 6, kill blows 10 frames
      before the same move again; the ground string shares one (after a finisher the next jab waits 10). A press in the
      delay is held and comes out when it ends; chained hits never wait (combat-standard rule 9). test_hits: a finisher 7
      frames past the link lands, 14 late leaves a gap; the jab mashed through a finisher waits its delay; a nair pressed
      again early comes out after its delay. 420 checks pass. GIFs of the string and every other fist move sent to Ray.
- [x] Ray's notes 3: **another 25% slower, longer stun** ("time to think about their inputs and possible combos while doing
      the combo"), and **the headbutt replaces the spin kick** (same short knockdown). Every fist move re-timed again: jab
      14/3/21 (link 21), cross 16/3/25 (link 22), uppercut 30/4/42, sucker 30/4/45, headbutt 30/4/42; dash punch 11/4/25,
      low kick 14/3/22, slide kick 8/7/24, nair 10/7/18, uair 10/6/19, flying kick 21/5/29, stomp 24/8/21. The combo: 88
      frames, 1.47 s (was 72). Stun: jab 59, cross 57, dash punch 64, low kick 60 (the cross can be pressed up to 10 frames
      after the jab ends and still combos; a finisher up to 12 past the link), slide kick 61, nair 40, uair 34. Reuse: light
      5, medium 8, kill blows 12. The headbutt (moves.gd `headbutt`, hitbox limb `hd`: forehead to mid head, Rig.BROW_TIP /
      HEAD_MID): grabs the collar on a short glide in, rears back chin up while the ink gathers on the head, then the rear
      leg drives and the forehead snaps into their face; lands at 56 px, kb 280 so they're swept clear of the clinch.
      test_hits: the string with the headbutt from 55 / 90 / 102 px (feet planted), finisher 12 late lands / 20 late gaps.
- Next: Ray's feedback on the pace and the headbutt.

## 2026-12-09: ragdoll overhaul (Ray's brief, plan okayed)

Ray: ragdolls don't flop well with the environment (stiff, arms prop them up); they should "fly" with the torso leading and the
limbs and head dragging along by the velocity; fall flat on floors (like the headbutt), smash flat into walls; collisions throw
debris coloured by the surface hit (different per stage). Debris is a shared ("memorized") mechanic for future stuff.

- [x] Torso-led flight (animations/ragdoll.gd): the body turns its back into the flight (LEAD spring, the hit's spin dies into
      it); the head and limbs are floppy springs (JOINT_K / JOINT_DAMP) dragged toward TRAIL (jackknifed, limbs out in front)
      by speed (DRAG_SPEED); knockdowns are swept with a third of the drag; the neck has a limit (NECK).
- [x] Collisions by the torso and head only (`Ragdoll.core`); a limb past a floor or wall folds onto it (elbow / knee, hand /
      foot, wrist / ankle: `_fold`). Floors: a soft bounce only past FLOOR_BOUNCE (450 px/s, keeping 0.3), else flat (FLAT
      pose, limbs along the body). Walls: past SPLAT (450 px/s) the body slams flat on it (upright or upside down, SMASH
      pose: arms up along the wall), held 9-20 frames sliding a little, then peels off (PEEL) and drops; slower it bounces
      (0.3). Before: a wall hit rebounded at 0.82 and slid the body across the whole stage. Fixed on the way: the "slid off
      the edge" check measured from the root, which swings below the floor once the body lies flat, so a knockdown skidded on
      with no friction.
- [x] Stage debris, shared (stages/stage.gd `Stage.debris`, `paint`, `surface_color`; fx/debris_view.gd, owned by fx_view):
      chips of the surface (its colour, darker breaks, an ink edge) that tumble, hop once and lie a moment, ink specks, and a
      dust puff in the surface's colour; more and bigger the harder. Maps take a `paint` (top / side / front); the ground is
      drawn in it (ground_view.gd), so a differently painted stage throws its own debris colour.
- [x] tests/test_ragdoll.gd: back leads in flight; lands flat with the torso on the floor and no limb through it; a hard wall
      hit sticks (never through), peels away and drops near the wall, with debris off the wall's face in its colour; a soft
      one bounces; a knockdown never bounces and gets up; save / restore replays exactly. 435 checks pass. review.gd `dmg=`.
- Next: Ray's feedback on the ragdolls (GIFs sent).

## 2026-12-09: ragdoll physics v2 (Ray: "everything looks rough")

Ray: debris drops straight down instead of flying off the surface; limbs overlap and fold weirdly; the headbutt's arm flails
up; ground bounces float above the floor while spinning. Wanted: real collision keeping ~80% momentum with ~20% friction
making them toss and turn; "legit good physics" for the skeleton against surfaces at any angle.

- [x] animations/ragdoll.gd rebuilt as a skeleton of 17 points (position-based physics, 3 sub-steps x 4 passes): a rigid
      torso outline (pelvis, belly, chest, neck), the head on the neck, arms (elbow, wrist) and legs (knee, ankle, toe) hung
      off the shoulder and hips. Bones keep their lengths; joint ranges (ELBOW, KNEE, HIP, NECK, ANKLE, SHOULDER: an arm
      never swings far behind the back) with weak muscle tone toward limp (the head slouches forward so the back lies flat).
      Every joint push turns the limb and the body it hangs off by their shares and never moves the body as a whole, so
      nothing gains speed from nothing; an energy check takes back anything the solve added.
- [x] Every point meets the stage itself (blocks and platforms, out the face it came in by): a bounce only past BOUNCE_V
      (260 px/s, keeping 0.3; 0.12 off walls) and Coulomb friction scaled by how hard it hit (MU_HIT 0.25 on impacts,
      MU_SLIDE 0.55 resting): a glancing landing keeps ~70% of its speed six frames later, then tumbles and slides to rest.
      Limbs drag a little in the air (DRAG) so the torso leads. A hard wall hit (PIN, 600 px/s) pins it flat there 8-18
      frames (gravity light, pressed in), then it slides down and slumps. Each frame the points become the rig's pose and
      turn, so the body draws as always; getting up starts from the pose it came to rest in.
- [x] Debris (fx/debris_view.gd): chips burst off the surface (350-950 px/s in a cone round its normal, plus 40% of the body's
      skid along it, which `Stage.debris` now carries as `vt`), slow hard in the air and fade and shrink within 0.25-0.5 s;
      bigger, darker breaks with a bolder ink edge; dust rolls out along the surface. Nothing lands or lies on the floor.
- [x] tests/test_ragdoll.gd rewritten: bone lengths, joint ranges, nothing in the floor or the wall, a glancing landing keeps
      most of its speed, rest lying flat with the torso on the floor, a hard wall hit pins (a soft one doesn't), debris off
      the wall's face with the skid, a knockdown stays down and gets up, save / restore replays exactly. 440 checks pass.
- [x] Ray: the head stays back once a landing throws it back, until they get up. The neck's muscle tone (the forward
      slouch) only works in the air; once the body has hit the floor (`rag.landed`) the neck goes slack within its range.
      test_camera's random fight runs 60 s instead of 40 (its seeds stopped producing a KO in 40 s after the physics change).
- [x] Ray: small dust while a body slides. Shared like debris: `Stage.skid(sim, at, n, vt, src)` (every SKID_EVERY = 3
      frames while the torso or head slides faster than SKID_V = 80 px/s, from the trailing contact) and
      `debris_view.dust`: 1-3 low puffs of the surface's colour rolling back off the slide, the odd grit chip.
      review.gd now ages the effects one 60 Hz frame per sim frame (they aged by render time before, so captured dust and
      debris died several times too fast in GIFs; the game was never affected).
- [x] Speed pass (Ray okayed; rollback re-runs frames, so the sim must stay cheap). tests/_perf.gd benchmarks both fighters
      ragdolled for their first second: 1.5-1.8 ms a frame before, 1.0-1.2 ms now (worst frame 3.8-5.5 ms -> 2.6 ms; an
      idle frame is ~0.36 ms). How: the torso kept rigid by one best-fit turn about its mass centre (`_rigid`) instead of 15
      bone links; joint limits every other pass; 2 passes in open air (ITER_AIR) and 4 near the stage; only the blocks and
      platforms near the body are checked (`_near`); a body lying still on the floor for 8 frames sleeps (no physics till
      it gets up); lookup tables in the hot loops. A landing keeps ~80% of its speed on average (test: mean over 12 launches
      instead of one chaotic one).
- Ray: no more GIFs unless asked (still look at captures before calling things done). Netcode is hybrid: fight outcomes
  rolled back exactly, looks view-only (CLAUDE.md key decisions).
- Next: the fist moves overhaul (the next section).

## 2026-12-09: overnight session (Ray asleep; pre-approved, no questions)

Ray's brief: polish the attacks and hit feel until they feel great (pace, combos, balance, animation), finish the sword's
moves, then port everything from the prototype (main menu and its animation, pause menu, practice tool menus kept close to
Ray's design, the cards and their designs), polish all of it, then new weapon cards. Decisions are logged here with reasons.

- [x] Hit feel 1 (sim): **ground hits push the target a set distance** (move field `push`, px: jab 24, cross 34, low kick 22)
      instead of 5-9 px (kb 110 against KNOCK_FRICTION 1300 barely moved them, so strings walked the attacker into them); a
      **lunge stops** 44 px (T.LUNGE_STOP) short of anyone standing in front of you; a combo hit **turns the target to face
      the hit**; the **reaction depends on where it lands** (head: snapped back, `RECOIL`; body: doubled over, `GUT`;
      launchers: `LAUNCH`), snaps in within a frame and overshoots 30% (HURT_WHIP) before settling; heavier hits hold it 3
      frames longer each. tests/test_hits.gd (push distance, facing, the whole string with each finisher on a dummy, the
      lunge stop).
- [x] Hit feel 2 (view): **fx/fx_view.gd**, all ink: a brush swoosh along the striking fist/foot (solid head, dry bristle
      tail that catches up once the strike is over), a jagged ink star at the contact point that shrinks into its points
      while spikes fly off along the hit, ink drops that splat where they land, ink streaks drawn in onto the limb through a
      kill blow's wind-up, short ink ticks back at the attacker on a parry. Sized by weight (light / medium / heavy / kill).
      Tried and dropped: a paper-white core in the star (read as a hole in the body), a brush crescent (with the spikes it
      read as a wheel), a gradient wash under the swoosh (digital).
- [x] Hit feel 3: **camera kick** (camera_view.gd `kick`): every hit jolts the view along it (1.5 / 2.5 / 4 / 9 px for light
      to kill, dying away in 0.16 s with one bounce); it's a tiny punch in, so it can never show past the camera edge.
- [x] Hit feel 4: **recorded sounds** (audio/audio_view.gd, audio/CREDITS.md, all CC0): Kenney punch impacts (light,
      heavy), a body thud under kill blows, a metal cling on a parry, and swing whooshes cut from MedicineStorm's katana
      foley (deeper and louder the heavier the move). Pitch and volume vary a little; never the same file twice running.
- [x] Sword 1: **the sword in Godot** (weapons/sword/). Ray's ink katana (the prototype's traced paths baked to sword.png),
      held in the lead fist and drawn under it; stances from the prototype (two-handed guard, trailing while running, one hand
      in the air); every swing ported from the prototype with its keys (times x 60): **rising slash > overhead** (the string:
      a fixed 178 px pop, then the slow over-the-head tell and a kill blow), **dash stab** (semi-kill, half damage, 0.3 s
      cooldown; re-keyed so the blade comes forward over the top instead of down through the floor), **sword spin** (neutral
      air, one turn round the fist, knocks anyone straight away from you, either side), **plunge stab** (down air, falls at
      1150 px/s while down + attack are held, impales the first one it meets and carries them down on their back, sticks
      41 px into a solid floor, then always the 1.5 s pull-out: two heaves, wrench free; with someone on it a foot on their
      chest and a kick off it, a half-strength kill blow). Weapon damage: share x the weapon's damage (10 for now; kill blows
      full, the rest half, Ray's prototype rule). Move cooldowns (`cd`) live in the sim. Practice: **G** toggles your sword,
      **B** the bot's. The blade never shows through a floor (cut at the surface); grit and ink thrown up where it goes in,
      the view jolts, a thud. tests/test_sword.gd (the string kills, dash stab and cooldown, spin hits behind, the whole
      plunge, rollback replay).
- [x] Sword 2: **Ray's sword trails** from the prototype (21 invisible points along the blade each leave a thin fading ink
      hairline while the hitbox is live, filled in between frames; slow movement draws nothing) and **ink shed** off a fast
      blade (fx_view.gd HAIR / SHED); sword moves no longer use the fist swoosh. The **sword parry** stance (blade upright
      in front, the off forearm bracing it, a quick shake as it comes up). Fixed: chaining the overhead straight out of the
      rising slash looped the blade all the way round (a small turn into the first key now always takes the short way).
- [x] HUD portraits (ui/portrait_view.gd): ink bust per fighter in a dry-brush ring, damage % with red goo rising, KO skull.
- [x] Pause menu (ui/pause_view.gd, Esc / Start): the prototype's paper sheet, practice switches (bot parries, hitboxes, no
      card cooldowns, damage numbers), Controls pop-up, Main Menu; practice labels and damage numbers (ui/practice_view.gd).
- [x] Home screen (ui/home/): the painted lake scene with live water, mist, reeds and birds; the brush title painted on.
- [x] Cards (cards/*.gd data files, ui/cards_view.gd, ui/forge_view.gd, ui/card_ink.gd): Select Cards / Bot's Cards screen
      (Q / E or LB / RB switch tabs) and the forge, ported from the prototype. Weapon copies roll modifiers (cards/mods.gd).
- [x] Modifiers in the sim (cards/effects.gd, drawn by cards/effects_view.gd): stats (run speed, wind-up, recovery, reach)
      and hooks (on hit, guard break, on parry, anchor, on swing; echoes, ghosts, bleed, pools, waves). tests/test_effects.gd.
- [x] **No Scope** passive (cards/no_scope_shot.gd sim, cards/no_scope_view.gd art): while an enemy is ragdolled a crosshair
      marks them; X (Snipe) whips the rifle over the back onto the shoulder as the fighter kneels and aims, fires for 20%
      and relaunches them (a parry blocks it); 10 s cooldown (off with "No card cooldowns"); a hit cancels the shot.
      tests/test_no_scope.gd.

Next (waiting for Ray): card cooldown badges on the HUD, Divine General gameplay.

## 2026-12-09: third session (the overhaul begins)

- [x] Rig v2.5 approved by Ray ("made the characters look a little better with more joints").
- Ray: "overhaul the game, literally everything needs to look and feel really really good", in sections Ray approves one at a
  time. Order agreed: dynamic camera first (Ray asked for it), then 1. ground movement (stance, walk > run, stop, turn,
  crouch), 2. air (take-off, double jump, short hop, fast fall, landing), 3. dashes (ground, air dash drill, slide, wall slide
  and jump), 4. hit feel on the jab and cross (readable wind-up, clear strike, hit reaction, knockback arc, screen kick, a
  recorded punch; no hitstop), approved before it spreads, 5. the other fist moves, 6. effects, 7. sounds, 8. HUD and round
  flow, 9. stage polish, 10. pause menu. Each step: frame sheets and a clip for Ray, a commit to `test`.
- Camera decisions (Ray): dynamic like Brawlhalla; closest zoom 1.2 (on Practice the whole floor still fits, so it barely
  moves); the movement must be smooth; a hidden hard camera edge per stage, with the knock-out lines beyond it so fighters can
  be off-screen and recover. Made a rule for every stage (CLAUDE.md, key decisions).
- Proposed for Practice (waiting for Ray's okay): camera edge x -160..1280, y -90..720 (16:9, fully zoomed out 0.89);
  knock-out lines 240 px past it (left -400, top -330, bottom 960, right 1520; today -110 / -150 / 880 / 1390, so KOs need
  more knockback until the hit-feel section retunes it); off-screen bubbles at the screen edge (an ink ring with a small copy
  of the fighter, pointing at them, shrinking with distance).
- Ray: "too specific a question, go ahead and make those changes, I'll say if I want them adjusted"; push each step to test
  as it lands. So the Practice numbers above are in.
- [x] Camera 1: the stage rule in code. stage.gd maps have `camera` (the hidden edge) and `offscreen` (room past it), the
      knock-out lines are derived from them (`blast_box`); tests/test_stage.gd checks every map follows the rule. The stage is
      drawn over the whole camera edge + 40 px: stage_view.gd (paper and grid, now smooth mipmapped textures so the lines keep
      their weight at any zoom and don't flicker when the camera moves), ground_view.gd (the concrete, stretched to the area),
      vignette_view.gd (screen-fixed). The stage name moved to ui/hud_view.gd on a CanvasLayer.
- [x] Camera 2: stages/camera_view.gd, the smooth dynamic camera. Frames where the fighters stand (not their animation), plus
      where a launched / knocked-back fighter is headed (LEAD 0.2 s), with room round them (PAD_X 330, PAD_UP / PAD_DOWN 170);
      at rest the lowest fighter's feet sit 70% down the screen (a full jump on Practice doesn't move it). Zoom 1.2 at most,
      the whole camera edge at least. Smooth: targets softened (0.08 s) then a critically damped spring (pan 0.3 s sideways,
      0.45 s up/down; zoom out 0.25 s, back in 0.85 s); the position is a 0..1 share of the room the edge leaves, so it
      eases into the edge instead of stopping dead. main.gd moves `world` to the view; the frame-sheet tool holds the old
      fixed view (`camera.fixed`). tests/test_camera.gd: a 2400-frame random fight at 60 and 144 Hz never shows past the edge,
      keeps the zoom in range, and never accelerates more than 4000 px/s² (measured 2800; a snap would be tens of thousands);
      framing close / far; a teleport turns the camera smoothly.
- [x] Camera 3: off-screen bubbles (ui/offscreen_view.gd on the HUD layer). A fighter whose body is out of view shows in a
      bubble at the screen edge: paper disc washed in their colour, a live small copy of them (fighter_view.draw_fighter now
      draws onto any canvas through an extra transform; clipped to the disc), a hand-brushed ensō ring and a brush flick
      pointing at them; it shrinks toward the knock-out line and its ink runs red near it; pops in and out (0.14 s).
- [x] Camera 4: test_camera also launches a fighter with a real kill blow (zooms out within 1/3 s, smooth); clip for Ray
      (walk apart and back, double jump, a recovery from off the screen, a launch to a KO and the respawn).
- [x] Ray: camera good, "work on the next step".
- [x] Ground 1: the fighting stance (animations/poses.gd, `STANCE` table + `idle()`). Wider and lower (front foot 13 ahead,
      back foot 15 behind, hips 23.5 above the floor), the body leaning in (0.34) with the pelvis tucked and the chest rolled
      forward, the head level; a real guard: the front fist forward at chin height, the back fist by the face, both arms
      solved with IK from fist targets and the wrists turned so the knuckles face the opponent. The bounce ripples up the body
      (legs, then hips, chest, arms, head, each a little later). Every attack blends from this pose. frames.gd: the fixed
      camera is set once the game is ready (it silently did nothing before).
- [x] Ray: stance okay, "clean up movement and animations as much as possible and make the movement feel nice for a fighting
      game". Ray also asked for shorter questions: one line on what's next, the checklist, then "Should I continue?".
- [x] Ground 2: the run cycle with planted feet (animations/poses.gd `GAIT` table + `gait()`). Each foot is placed on the
      floor and stays put while the body passes over it (leg IK to the foothold); the cycle turns with the distance travelled
      (fighter_anim.gd `gait_step`), so nothing slides. Walk (the first steps): guard up, swaying, heel-to-toe steps. Run: on
      the balls of the feet, a moment in the air each step (new rig key `ly` lifts the body), arms pumping against the legs,
      lean 0.7. `gait_s` eases walk > run. Pose smoothing is now an inertial blend (fighter_anim.gd `source`): a change of state
      eases out over a moment, but within one the pose follows its target exactly (a smoothed foot would lag and slide).
      tests/test_gait.gd: planted feet slide under 0.25 px at walk / mid / run speed and under 1 px in the sim; legs never
      over-reach; the run leaves the floor.
- [x] Ground 3: start, stop and turn (fighter_anim.gd, poses.gd `SKID` + `skid()`). Setting off, the first step is
      full-length (MIN_STRIDE) and starts with the back foot stepping through (`gait_start`). Letting go: a skid (sunk low,
      leading foot braced out, leaning back against the slide) that eases into the stance exactly. Turning round at speed: the
      turn stays instant (Brawlhalla), and a 6-frame pivot skid (`TURN_HOLD`) leans hard into the new way before the run
      picks up; the run's posture holds through it. test_gait: the stop settles exactly into the stance, the turn pivots.
- [x] Ground 4: crouch. The crouch and the crouch walk run on the same gait: a third `GAIT.crouch` column blended in by how
      far into the crouch (crouch_k), so the feet stay planted all the way down and back up. A low, guarded step-drag (new
      `spread`: the front foot's steps stay forward, the back foot's back; the walk has a little too). test_gait covers it.
- [x] Ground 5: tests/test_ground.gd locks the feel in ranges: standstill to full run in 8 frames (5 of them the walk), a
      stop from a run in 13 px / 6 frames, a turn at a run back to full speed in 11 frames after sliding on 8 px, the crouch
      walk at 110 px/s. Clip and sheets for Ray: previews/ground-movement.mp4, ground-run-cycle.png, ground-stop.png,
      ground-turn.png. The numbers themselves are unchanged (core/tuning.gd); only the animation was rebuilt.
- Ray: tone the run's arm swing down a lot ("more like a hustle"); and a dash into a sprint should give a short leaning
  sprint boost for a few steps.
- [x] Hustle arms: the run's arm pump is short and quick (swing 0.38 rad, elbows tucked at -1.55..-1.95), `GAIT.run`.
- [x] Sprint boost: a ground dash that ends with the same direction still held bursts into a sprint at 430 px/s (the
      dash's last frame is about that fast, so there's no bump), held then easing back to the 340 run over 0.6 s (about 35
      frames above the run). Letting go, turning, crouching, leaving the floor or getting hit ends it. Tuning:
      `SPRINT_BOOST_SPEED`, `SPRINT_BOOST_TIME` (core/tuning.gd); sim state `boost_t`, ease `move.gd boost_k`. The look: a
      `GAIT.sprint` column blended in by the boost left: lean 1.0, the head dipped into it, quicker, longer, flatter steps,
      the hustle pump set further back. test_ground and test_gait cover it. Clip: previews/sprint-boost.mp4.
- [x] Ray: "continue to the next step" (hustle arms and sprint boost okay). For the air, Ray: "big overhaul, add mechanics
      that feel good and allow for good air combos similar to Brawlhalla ... whatever you see fit for a super good and
      rewarding fighting game. Also spend a lot of time cleaning up the air dash: it should look and feel really polished."
- [x] Air 1: take-off and the arc (animations/poses.gd `AIR` table + `air()`, built from ankle and fist targets like the
      stance). Columns: takeoff (legs driven straight, toes pointed, arms thrown up; the first 7 frames of a ground jump, looks
      only), rise (lead knee up, back leg trailing), apex (gathered small), fall (legs reaching for the floor, back arm out for
      balance). Sim keys `arc` (−1 rising .. 1 falling) and `drift` are smoothed (fighter_anim.gd `air_step`), so a short hop,
      a hit or an air dash ending eases the pose round; drift leans into it and swings the legs back, mirrored on an air
      turn. `leap` counts frames since a ground jump. The respawn and ragdoll recovery use the same air pose.
      Preview: previews/air-jump-arc.png.
- Revised air plan agreed: 2 double jump and short hop, 3 fast fall and landing, 4 air-dash feel, 5 air-dash look, 6 combo
  tools (chase dash, cancels, hit float), 7 fair juggles (combo scaling, steering the launch, being hit refills the double
  jump and air dash), 8 tests and a clip. Ray: keep 1 double jump; extra jumps will come from cards.
- [x] Air 2: the double jump in three beats (fighter_anim.gd `FLIP_PUSH / TUCK / SPIN / OPEN`, shares of FLIP_TIME): the legs
      kick down off the air, it balls up tight (poses.gd `TUCK`, tighter) and turns over once forward (quick to start, soft to
      settle), then opens out into the fall. The short hop drops the push-off pose the moment the rise is cut.
      Preview: previews/air-double-jump.png.
- [x] Air 3: fast fall and landing. The fast fall snaps into its stamp pose (blend rate 40). Landings soak up the impact by
      how hard you came down (state.gd `LAND_SOFT` 250 .. `LAND_HARD` 1400 px/s -> `land_k`): all at once on the contact frame,
      easing back up over 10 frames (`LAND_SQUASH`); out of a fast fall right down into a crouch, a short hop barely bends. It
      goes through the stance / gait crouch, so a running landing keeps its feet planted. On landing the legs plant at once
      (their blend offset is dropped) while the body eases in. Looks only: you can act on the first frame.
      Preview: previews/air-landings.png (rows: fast fall, full jump, short hop, running jump).
- [x] Air 4: the air-dash feel (core/tuning.gd, characters/fighter/move.gd `airdash_speed` / `airdash_up`, dash.gd
      `end_airdash` / `snap8`). A burst: it leaves at about 1300 px/s and eases off (`AIR_DASH_EASE` 2) to the 420 exit speed,
      the same ~140 px every way (the up / down part gets a small boost worked out once in state.gd, fading to
      `AIR_DASH_UP_KEEP` at the end, so up, down and diagonal dashes match the sideways one and exit smoothly). Gravity eases
      back in over `AIR_DASH_FLOAT` 0.1 s, so it rolls over into the fall instead of dropping. Attack or double jump out of
      it from frame 5 (`AIR_DASH_CANCEL`; an attack pressed earlier is buffered): the aerial comes out with the dash's speed,
      anything over the exit speed braking off at `AIR_DASH_BRAKE`. A stick's aim snaps to the 8 ways. Shift pressed up to
      2 frames before the direction (`SHIFT_GRACE`) still dashes instead of parrying (the parry's cooldown is given back;
      event `parry_cancel`). Cooldown 1.5 -> 1.0 s.
- [x] Air 5: the air-dash look. Three shapes (poses.gd `DASH_CHARGE` sideways, shoulder first with the lead fist at the chin;
      `DASH_RISE` up / up-forward, the lead arm reaching past the face; `DASH_DIVE` down / down-forward, feet first like a dive
      kick, back knee tucked, arms up). The whole body turns to the dash (fighter_anim.gd `dash_rot`: head first going up
      or along, feet first going down, `DASH_TILT` 0.8 of the way) taking the short way round, snaps into the shape and opens
      out from 60% through (`DASH_OPEN`). The old one stiff plank pose and the head-first down dash are gone. A dry-brush
      ink streak trails it (fighter_view.gd `_draw_trail`, view only): a point per frame, dark loaded middle, bristle grain
      along it, splitting hairs at the edges, drying out from the tail over `TRAIL_LIFE` 14 frames. Drawn as quads with
      draw_primitive (a pointed tail broke polygon triangulation). Preview: previews/air-dodge-roll.png (columns: side, up,
      up-forward, down-forward, down).
- Ray (after Air 5): the prototype's spinning ink-drill dash was liked; make it a really polished spin. And the rules:
  the ground dash is a dash with movement input, no invulnerability; the only ground "dodge" is the parry. The air dodge
  (Shift + a direction in the air) is a quick, really polished spin that gives directional velocity and invulnerability while
  in it. Shift with no direction parries, on the ground and in the air. (Ray also checked: the prototype's main menu, pause
  menu, cards, forge etc. are all still in index.html, waiting to be ported.)
- [x] Dodge 1: the air dodge can't be hit for the whole of it (hitboxes/combat.gd `can_be_hit`); attacking or jumping out of
      it ends it. With hitboxes shown (H), its hurtboxes are greyed out. tests/test_air.gd: a jab passes through the air
      dodge, lands in the air without it, and lands on a ground dash.
- [x] Dodge 2 look: Ray turned down the flat 2D spin ("no spinning 2d things, it should have its own frames"); from four
  mocks (roll, smear, ghosts, burst) Ray picked the Ink Roll with Ink Ghost after-images.
- [x] Dodge 2.1, the roll frames (animations/fighter_anim.gd `ROLL_*`, poses.gd `ROLL_TIGHT` / `ROLL_OPEN`): snaps into a
  ball, squeezes tight through one forward somersault (paced like the dodge's speed), flings open as it comes round. The Air 5
  shapes (DASH_CHARGE / RISE / DIVE) and the turn to the dash line are gone.
- [x] Dodge 2.2, the ink wheel (fighter_view.gd `_ink_wheel`, `WHEEL_*`): a dry-brush crescent wheeling round the ball,
  fat at its tip just ahead of the turn, a thin echo inside, speed hairs back along the dodge; dries away as the roll opens.
  The old dash streak is removed. `_stroke` is the shared dry-brush stroke (draw_primitive quads, so it can curl).
- [x] Dodge 2.3, the ink ghosts (fighter_view.gd `GHOST_*`): two pale wash copies of the body 2 and 5 sim frames behind it,
  each in its own CanvasGroup behind the fighter so it fades as one flat wash; they dry out over 8 frames after the dodge.
- [x] Dodge 2.4: checked all 8 directions, both facings (previews/air-dodge-roll.png, air-dodge-directions.png; the old
  air-dash.png is gone). Waiting on Ray's feedback on the dodge; carrying on meanwhile (Ray: "just keep working").
- [x] Air 6, the combo tools (core/tuning.gd "combos"): a combo hit gives the attacker `confirm` (0.4 s). Shift + a direction
  in it is the chase dash (state "chase", dash.gd `chase`): 8 frames, about 95 px, any of 8 ways (even up off the floor),
  ignores the air dash's cooldown and charge, one per hit, and can be hit (no dodge). Looks: the ground dash lunge turned along
  its line, speed hairs only (no roll / wheel / ghosts, which mean the dodge). Cancels on hit (attack.gd `cancel_ok`, moves
  with jc, once the hit frames are over): jump, a tap of down (fast fall), the chase dash. Hit float: an aerial that hits cuts
  the attacker's fall to -90 px/s and eases gravity back in over 0.22 s (`float_n` = the ease's length). Tests in test_air.
- [x] Air 7, fair juggles (hitboxes/combat.gd `stun_for`, tuning "being knocked about"): each hit of a combo after the first
  stuns 10% less, down to 45% of the move's hitstun, so a chase-dash loop runs out (test); being hit gives back the double
  jump and the air dash (its cooldown still runs); knocked through the air you can bend your flight (`steer`, 650 px/s²).
- [x] Air 8 (tests/test_air_moves.gd): full jump 188, short hop (let go at once) 34 px (tuning says "about a third": that's a
  short tap, not an instant release; Ray may want SHORT_HOP_V up), double jump 156, the dodge 131-141 px every way, no speed
  snap out of it, attack / double jump out of it at frame 5. Fixed on the way: holding down out of a down dodge snapped
  straight into the fast fall's 900 px/s kick; a fast fall started while gravity eases back in now builds up instead.
  Preview: previews/air-combo.png (slide kick > chase dash up > up-air).
- [x] Ray: fast fall top speed bonus halved (FAST_FALL = MAX_FALL + 210 = 1290 px/s, was 1500). The 900 px/s kick is unchanged.
- Air overhaul done; WAITING for Ray's feedback on the dodge and the combo tools. Next after that: overhaul step 3, dashes
  (the ground dash), then hit feel (jab and cross first).
- Ray (dashes step): ground and air dashes are fine as they are; look only at the slide and the wall slide / climb. The slide
  should be a good speed boost, and an air dash diagonally into the ground should go into an even faster slide. Contact with
  walls and edges should look cleaner. And overhaul the stage system: pseudo-3D stages with 2D fighters on them, like
  Brawlhalla. Plan okayed: Stage 1 shapes as data, 2 pseudo-3D look, 3 depth behind (parallax), 4 Practice gets two
  drop-through platforms; Slide 1-3 (feel, dash-slide, look); Wall 1-3 (contact, kick-off and climb, ledges; tests and clip).
- [x] Stage 1, shapes as data (stages/stage.gd): a map is `blocks` (solid boxes: top = floor, sides = walls, underside =
      ceiling; where blocks touch doesn't count) and `platforms` (drop-through). `Stage.geo(m)` works out the tops, faces
      (with the way each looks, so walls face either way) and ceilings once. Collision is general: move.gd (walls by
      `sweep_x`, ceilings, landing on the first floor crossed), body.gd (the body kept off any wall face; `wall_n` = the way
      the wall faces, so wall slide and wall jump work on both sides), ragdoll.gd (bounces off any face, lands on any
      floor), sim.gd (the safety net pushes out the nearest way that isn't into another block), the contact shadow. Drop-through:
      standing on a platform, a press of down drops you (`DROP_TIME`; holding down the fast fall joins after `DROP_FALL_WAIT`);
      holding down in the air falls through them. Spawns are [x, y, facing]. A test-only "lab" map has every shape;
      test_stage drives it (walls both ways, the ceiling, platforms up / onto / through, random fights never inside a block).
      Practice is the same two blocks: random fights give identical positions to before.
- [x] Stage 2, the pseudo-3D look (stages/ground_view.gd, rewritten for any map): every block is drawn as a 3D shape of
      board-formed concrete. The depth rule: the collision shapes are the walk plane; a top surface runs from a front lip D
      (20 px) below the floor line to D above it, so feet stand on a line set into it; a side face looking toward the
      vanishing x shows from its front edge to its back edge with the wall's collision line down its middle (half-depth
      SIDE_K 0.045 per px from the vanishing x, at most SIDE_MAX 32 px); a side looking away shows no depth, so its drawn edge
      IS the collision line (a foot at an open edge or a hand on the cliff meets the ink exactly); undersides never show; a
      block standing on another meets its top. The vanishing x is the camera's middle (main.gd `_look` -> `ground.look`), so
      the blocks turn as the camera moves. The concrete is painted once into three world-space textures (front, top, side;
      SubViewports, `_bake`) and the faces are filled from them, redrawn only when the vanishing x moves (about 0.8 ms on
      Practice). Drop-through platforms are thin slabs (top PD 11 px each way, PT 14 px thick) with a soft shadow under them.
      Preview: previews/stage-3d.png (Practice from two camera positions; the test map with a pillar, a floating block and
      platforms).
- [x] Stage 3, depth behind (stages/backdrop_view.gd): a map's `backdrop` lists layers [kind, depth], back to front; a layer
      at depth p moves (1 - p) as far as the stage and zooms z^(1 - p) (parallax, `look`). Each is painted once. Practice:
      the graph-paper sheet (0.7), a far brutalist skyline (0.5) and the concrete frame of a training hall (0.25), in the
      fighters' watercolour stain texture (tide lines, paper gaps) laid on pale, fading into mist toward the floor (stacked
      paper-coloured washes). stage_view.gd now just holds backdrop, vignette and ground and passes the view on (`look`).
      The contact shadow sits on the floor's top surface and is cut off where the floor ends. test_stage checks every
      backdrop layer is a known kind at a depth in 0..1. Preview: previews/stage-backdrop.png.
- [x] Stage 4: Practice has two drop-through platforms, 140 px up (a full jump of 188 lands on them): x 280-510 and
      790-1020; the respawn drop-in points moved between them (600 and 700). Running + down on one is still a slide; standing
      or walking + down drops through. Preview: previews/stage-practice-platforms.png.
- [x] Slide 1, the feel (core/tuning.gd "slide", dash.gd `start_slide` / `slide_speed` / `slide_carry`): a burst out of a run
      or a dash at 760 px/s easing off (SLIDE_EASE 2) to 430 over 0.44 s, about 240 px (was 620 -> 230, 170 px, then up into
      the plain run). Still holding the way at its end it hands straight into the sprint boost (same speed, no bump); let go
      and it skids to a stop. A slide jump keeps the slide's speed, and so does sliding off a ledge (a carry up to
      SLIDE_JUMP_KEEP 560 px/s, bleeding off at CARRY_DRAG; `carry_top` = the speed a carry holds, the air dash's is its exit
      speed). SLIDE_COOLDOWN 0.35 s after a slide, so chaining slides can't beat the run.
- [x] Slide 2, the dash-slide: an air dash diagonally down into the floor becomes a faster slide (DASH_SLIDE_SPEED 950, 0.5 s,
      about 300 px). A straight-down air dash into the floor is now a hard landing on the spot (it used to turn into a sideways
      ground dash). tests/test_slide.gd covers all of it.
- [x] Slide 3, the look (poses.gd `SLIDE` / `SLIDE_LOW`, fighter_anim.gd `slide_down`): drops in at once (rate 45), rides laid
      back on the hip with the lead heel skimming the floor (toe up), the back leg folded under, the back hand trailing on the
      floor behind and the lead fist in guard; the faster it goes the lower and flatter (SLIDE_LOW at the dash-slide's speed).
      Over its last 8 frames (`SLIDE_RISE`) it eases up into the run, the body rising with it (`slide_k` follows), so nothing
      pops. Out of the dodge's roll into a dash-slide, the ball stays tucked while it turns upright the short way, then
      opens into the slide. Preview: previews/slide.png (top: out of a run; bottom: the dash-slide).
- [x] Wall 1, the catch (move.gd wall slide, body.gd `keep_off_walls`, poses.gd `WALLCATCH`): fixed the brake bug (the brake
      only cancelled gravity, so a fall onto a wall kept its speed all the way down); now the wall holds you up and a fast fall
      is caught at WALL_SLIDE_BRAKE 4000 px/s² (about 0.25 s from a full fall) down to the slide speed. Catching the wall
      squashes the body for 9 frames (elbows give, knees fold, head ducks), harder the faster you came in (`wall_in` across or
      the fall, full at 700 px/s). Contact works on any face either way round (Practice's back wall, the lab pillar's
      right face); on a side face you can see, the hands meet its middle (the walk plane), on a hidden one its drawn edge.
      tests/test_wall.gd.
- [x] Wall 2, the kick, the climb and the edges: a wall jump away from the wall (`KICK_IN` -> `KICK_OUT`, 16 frames,
      `WALL_KICK`) turns round at once with both feet planted on the wall behind, knees folded, then drives off with the legs
      long behind and the arms thrown forward like a dive, easing into the jump. A climb (holding toward the wall) now stays
      facing the wall (it used to flip away for a frame) and shows `CLIMB_PUSH` -> `CLIMB_REACH`: front knee up, then the
      front hand reaching high and the back leg driving down. Corner pop (move.gd `ledge_pop`, LEDGE_POP 30 px): topping out
      just under a floor's corner (or falling past it), holding toward it, hops you up and over onto the floor instead of
      snagging on the lip. Balance (move.gd `teetering`, poses.gd `teeter`): standing still facing out over an open edge (no
      wall beyond), within TEETER_REACH 14 px, the weight goes onto the back foot, the front toes lift over nothing and both
      arms wheel backwards.
- [x] Wall 3: tests/test_wall.gd (the catch both ways, the slide speed cap, kick vs climb facing, the corner pop from 120 and
      140 px under the cliff's top, balance only facing an open edge). Previews: previews/walls.png (catch and kick off, climb
      twice and pop over, balance at the edge) and previews/walls.mp4 (the same three, 60 fps).
- [x] Ray: the wall's back edge line vanished now and then while moving; the left edge should have the brush line too; brush
      splintering and stylization around the edges. Cause: the back edge was a 2-point stroke whose wobble seed came from its x
      (which moves with the camera); some seeds twisted it into a bow-tie that wouldn't fill. Now every ground and platform
      edge is `Ink.dry_stroke` (art/ink.gd): 6 bristle lanes, merged into one ragged swelling line where it's loaded, the outer
      lanes breaking into dashes where it runs dry, free ends breaking into a fan of bristles past the end (+ a fleck or two);
      noise from world position, seeds per block (steady while the camera turns), strips it triangulates itself (can't fail).
      A side face's back corner is now bold (LIP x 0.85). The lip's middle stays solid; it splinters past open corners only.
      tests/test_edges.gd (a full line at every camera position, 800 strokes never thin, the break really fans out). Preview:
      previews/stage-edges.png. Also: rule 1 changed, Ray okays only major steps now (CLAUDE.md).
- [x] Ray: the new edges made it feel frame-laggy. They were: every camera move redrew the ground, rebuilding ~30 dry strokes
      in GDScript (47 ms a redraw, was 5). Now each stroke's mesh is built once, lying flat, and cached by seed, width and
      length (in 4/8/16 px steps); a redraw turns, stretches (<1.5%) and moves it onto its edge with one draw call; its soft
      edge is a transparent fringe in the mesh (no AA polylines); at most 2 new shapes are built a redraw (others borrow a
      neighbouring length for a frame); the ground redraws only when an edge would move 0.25 px. Panning: 1.1-1.4 ms a
      redraw (as before the edges), rare 3-8 ms when a stroke is rebuilt.
- Dashes step (slide, walls, stages) done; WAITING for Ray's feedback on the stages, the slide and the walls. Next after that:
  hit feel (jab and cross first).

## 2026-12-08: second session (overhaul steps 11-13)

- Ray's branch naming: **main** = the live .exe, **test** = the test .exe. All work now goes to the `test` branch (moved off
  `godot`, which is now old); only "push to main" merges test into main.
- [x] 11a. Godot files moved into system folders (no code changes; tests pass, sim checksums identical):
      `core/` (sim loop, tuning), `characters/` (fighter, rig, shapes, bot, fighter_view, goo), `animations/` (poses, ragdoll),
      `weapons/fists/` (moves), `hitboxes/` (combat), `stages/` (stage, stage_view), `ui/` (controls), `netcode/` (input),
      `art/` (ink, textures), `cards/` (empty, README with the data-file rule).
- [x] 11b. `fighter.gd` split into `characters/fighter/` (fighter, state, move, jump, dash, attack, body, ko, fighter_view, goo)
      and `animations/fighter_anim.gd`. Word-for-word move; checksums identical.
- [x] 12. CLAUDE.md cut down to the rules, key decisions and the folder map; the old prototype guide is now
      docs/prototype-guide.md; godot-plan.md paths and branch name fixed.
- Ray's new order: the rig (joints, slimmer proportions, then a jab preview) comes BEFORE the movement/hitbox overhaul.
- [x] 13. Test build is "Brawlwinism Test" (Brawlwinism-Test.exe, own save/settings folder), main is "Brawlwinism"
      (Brawlwinism.exe); each .exe stays on its own channel (the launcher's C switch is gone); live builds are tagged v<n>.
      The old test Brawlwinism.exe still updates, but Ray should switch to Brawlwinism-Test.exe.
- [x] Rig v1 (slim and tall) shown to Ray: rejected ("doesn't look good"). Keep the old dimensions.
- [~] Rig v2: the original bulky body, head and legs (old lengths), slim arms with no forearm spikes, and more joints: a wrist
      (the hand is its own part, keys fa3/ba3) and a three-piece spine, chest > abdomen > hips (tl shared 0.15/0.35/0.5, extra
      bends ch/ab/hp). The chest has its own ink edge (Ray: "a separate line look"); the abdomen reaches down over the hips so
      they flow as one piece (the hips only tilt the legs). New keys default to 0, so every pose and move looks as before.
      Preview: previews/rig-v2-jab.png, previews/rig-v2-before-after.png.
- [~] Rig v2.1 (Ray: slim arms looked goofy): arms bulkier, the upper arm bulkier than the forearm; the front leg is drawn in
      front of the hips/abdomen (its thigh flows out of the belly), the back leg behind.
- [~] Rig v2.2 (Ray: finger lines, 2 little knuckle spikes, more shading on the limbs): the fist is 15% bigger so its detail
      reads (two knuckle spikes on the striking face, a finger curl line, finger gaps, the thumb; lighter shading on the hand),
      ink accents on the arms, heavier dry-brush shading on arms and legs.
- [~] Rig v2.3 (Ray: upper arm looked like a stick; hands: no markings besides shading, knuckles as 2 shallow spikes): the upper
      arm has a broad rounded shoulder (deltoid) tapering to the elbow; the fist is plain (shading only) and its striking face is
      two shallow points (FIST_TIP 0,12).
- [~] Rig v2.4 (Ray: hands ugly, less puffy, spikier, Knuckles-inspired; no thumb line, shading marks instead): a compact
      squared fist with two sharp solid-ink knuckle spikes on the striking face, a shading accent and two hatch marks.
      Previews: rig-v2-jab.png, rig-v2-before-after.png, rig-v2-closeup-4k.png (rendered at 4K: `--resolution 3840x2160`, Xvfb
      screen 3840x2160; slow, so only a few frames).
- [~] Rig v2.5 (Ray: dislikes the blocky solid marks; likes thin bristle-brush lines for shading): every solid "deco" mark on the
      body is now a "bristle" stroke (shapes.gd), drawn by fighter_view.gd `_bristle` as five fine hairs side by side with
      staggered ends so the tail splinters. Only the knuckle spikes stay solid ink (they're shape, not marking). Rule for later
      art: shading marks are bristle hairlines, never solid blocks. Waiting for Ray.
- Next: WAITING for Ray's feedback on the rig preview. Don't animate anything else until Ray okays the model; then the movement
  and hitbox overhaul, one section at a time.

## 2026-12-08: state at the end of the first Godot session

Overhaul order (Ray's rules 11-16) and where each stands:

- [ ] 11. Folders by system (characters, weapons, animations, hitboxes, cards, stages, UI, netcode). Not yet: the code is split
      only into `game/core/` (simulation) and `game/view/` (drawing). Needs a reorganisation plan.
- [ ] 12. Folder map in CLAUDE.md. After 11.
- [~] 13. Branches and EXEs. Done: the `godot` branch builds the test EXE, main builds the live EXE, and the auto-updating
      launcher updates either in place (CI: `.github/workflows/build.yml`). Not yet: the branch is named `godot`, not `dev`;
      the test build shares the name and save/settings folder with the main one (rule 9); no version tags on main (rule 10).
- [x] 14. Core game ported to Godot: movement, the fist moveset, parry, combos, kill ragdolls, KO and respawn, training bot,
      deterministic rollback-ready sim, fighters and stage drawn like the prototype. Tests pass; CI builds pass.
- [ ] 15. Movement and hitbox overhaul, one section at a time. A first Brawlhalla-lean version exists (numbers in
      `game/core/tuning.gd`, moves in `game/core/moves.gd`); not yet tuned or tested by feel.
- [ ] 16. Rig: joints and slimmer proportions in the same art style, then a jab preview for Ray. Not started. (Note: the
      current CLAUDE.md look notes say "chibi, short limbs"; rule 16 changes that.)

Also open (from godot-plan.md): finish matching the prototype's look (stain, stage details, drips, red damage goo, shimmer,
parry wash), effects, HUD, recorded sounds, more tests, the sword moveset, docs/combat-standard.md, pause menu, cards later.
