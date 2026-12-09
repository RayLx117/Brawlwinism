# Combat standard

The rules every attack follows, fists and every future weapon. The field reference (timing, hitboxes, keys, easings) lives in
the header comment of `game/weapons/fists/moves.gd`; this file holds the *why*: what makes an attack good. It grows from the
attack critic's reviews (below): a finding that holds up across moves becomes a rule here, dated.

## Ray's decisions

- No hitstop (modes will have more than 2 players). Hits are made "punchy" instead: direct, clear, somewhat telegraphed.
- Animations have a real fighting feel: real swings, weight, follow-through. Paced, never zippy (2026-12-09).
- Ground strings work like Roblox combat games' M1 chains (Ray's example: punch, punch, uppercut): the light hits lock the
  target into the right spot in front of you, so the whole chain lands; it never slips past them (2026-12-09).
- Movement and air leans Brawlhalla. Real recorded sounds. The ink-on-paper look (`docs/art-direction.md`).
- Rollback-ready: all of it is sim data and deterministic; views only draw.

## Rules

1. **Light string hits are true combos; finishers only in rhythm.** A light hit's hitstun (after combo decay) covers the next
   light hit pressed at *any* frame that still chains, plus 3 spare. A finisher (a kill blow) lands for sure only when it's
   pressed in rhythm (buffered, or up to about 7 frames past the link frame): a late one leaves a gap they can parry (Ray's
   v44 rule: kill blows are telegraphed and parryable). Checked on the review trace: the purple hitstun bar reaches the
   next HIT. (2026-12-09; the critic's calibration found the old cross left 9 free frames before the uppercut.)
2. **The combo lock holds the target; it never pulls them in or carries them** (move fields `lock`, `push`, `gap`;
   core/tuning.gd LOCK_*). A light string hit holds the target in front of you while you keep attacking on the floor
   (hanging if they're off it). Each locked hit shoves them back its `push`, and the next move's lunge closes it again;
   they're only eased *out* if closer than the running move's `gap`. Ray: "the light punches position the target in the
   right spot for the next hit." (2026-12-09, reworked from the critic's rounds)
3. **Contact at reach, never overlapping.** A hit lands at the striking limb's reach (the move's `gap`, centre to centre:
   about tip reach + 12-15 px for head and torso strikes; kicks measured against the body part they hit). From the hit to
   the end of recovery the bodies never pass through each other; in the air the attacker never rises or falls through the
   target (a stomp rebounds off them, a juggle cuts your own rise so they pop clear above).
4. **Lunges and drifts arrive, then stop dead.** A lunge stops at its gap (never past it in one frame) and ends dead when
   its window ends (`skid` only where a slide is the point). A carried speed is spread over the startup (`arrive`) so it
   lands on the contact frame. An aerial's drift obeys the same rule and doesn't speed back up after the hit. A step over
   about 10 px is keyed in the legs. Nothing moves the target before the hit lands.
5. **Keys: drive, contact, through.** The contact key sits on the first active frame (linear easing in), the driving key
   (legs, hips) a frame or two before it, the follow-through about 2 frames after; the follow-through sits inside the hold,
   before the link. Light hits have about 9+ frames of startup (counted from the movement input for dash and slide moves)
   and a wind-up you can tell from the stance on a still frame. A move started from a posture (crouch, slide) keeps its
   height.
6. **Reactions read the hit.** The flinch is picked by where it lands (head, body, legs); a launcher is reviewed with its
   follow-up. Flinches never point a limb at the attacker at strike height: a fighter that can't act never shows an
   actionable pose.
7. **Knockdowns land flat and get up like a body.** A floor-level kill (spin kick, a stomp on someone standing) never
   bounces or rotates past flat; it lies a beat, then sits up (knees tucked, a hand planted) before standing into the
   stance as control returns.
8. **Chain windows come from the stun** (`Moves.chain_after`): a light hit's window after it ends is its hitstun (after one
   step of combo decay) minus the rest of its frames and the next hit's startup, minus 3 spare.

Rules 3-8 come from the critic's reviews of the fists (2026-12-09; docs/reviews/).

**Open for Ray:** how long a knockdown leaves you down. A downed fighter can't be hit and has no wake-up option, and the
time down grows with damage (`rag_time`), so the attacker's advantage climbs from about +30 frames towards +100. Options:
a fixed knockdown time, or a few invulnerable frames on the get-up.

## The review loop (every attack)

1. Capture: `tests/review.gd` (scripted input against a standing bot, hitboxes shown; frames + a per-frame JSON log), then
   `tests/review_sheet.py` (frame sheet, spacing trace, real-speed and quarter-speed GIFs). Commands in the scripts' headers.
2. The **attack critic** (`.claude/agents/attack-critic.md`, Opus) grades it from the sheet, trace, move table and this file:
   "what is wrong or lacking, or what would make it better?", until it honestly answers POLISHED. Up to about 4 rounds per
   move; Ray (2026-12-09): only send a move when it's a finished product, and keep the rounds few.
3. When the critic's points start to look excessive (mostly "nice" items, or a change Ray might not want), Ray gets the GIF
   and the points and decides before they go in.
4. Ray sees the result (sheet + clip), the move is committed to `test`, and findings that apply beyond this move become
   rules above.
