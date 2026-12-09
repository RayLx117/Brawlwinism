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

1. **A string is a true combo.** Each hit's hitstun (after combo decay) lasts until the next hit's first live frame when
   the next press comes at *any* frame that still chains (up to the end of this move's recovery), plus 3 spare frames.
   Checked on the review trace: the purple hitstun bar reaches the next HIT. (2026-12-09, critic calibration: today's
   cross leaves the target free for 9 frames before the uppercut lands; its 16-frame stun never grew with the uppercut's
   16-frame startup.)

**Candidate rules** (from the critic's calibration review of the old string, 2026-12-09; confirmed or dropped as the moves
are reworked):
- At contact the bodies don't overlap: a hit lands at the striking limb's full reach (about 90-100 px between centres for
  fists); lunge and push keep every string hit at the same gap, and the target never drifts out of the next move's reach
  during its startup (the gap line on the trace stays flat between hits).
- Light string hits have about 9+ frames of startup and a wind-up key you can tell from the stance on a still frame.
- A rear-hand or heavy strike keys the legs (rear-leg drive, heel up) and turns the hips a frame before the arm lands.
- Every strike has a key past contact (follow-through) before the recovery eases back to the stance.

*(More rules land here as the critic's findings are accepted.)*

## The review loop (every attack)

1. Capture: `tests/review.gd` (scripted input against a standing bot, hitboxes shown; frames + a per-frame JSON log), then
   `tests/review_sheet.py` (frame sheet, spacing trace, real-speed and quarter-speed GIFs). Commands in the scripts' headers.
2. The **attack critic** (`.claude/agents/attack-critic.md`, Opus) grades it from the sheet, trace, move table and this file:
   "what is wrong or lacking, or what would make it better?", until it honestly answers POLISHED. Up to about 4 rounds per
   move; each round's fixes go in, then it checks them.
3. When the critic's points start to look excessive (mostly "nice" items, or a change Ray might not want), Ray gets the GIF
   and the points and decides before they go in.
4. Ray sees the result (sheet + clip), the move is committed to `test`, and findings that apply beyond this move become
   rules above.
