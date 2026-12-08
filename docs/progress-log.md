# Progress log

What's done and what's next, newest first. Details and file references for each item: `docs/godot-plan.md` ("Start here").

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
