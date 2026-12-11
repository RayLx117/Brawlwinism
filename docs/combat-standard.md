# Combat standard

The rules every attack follows, fists and every future weapon. The field reference (timing, hitboxes, keys, easings) lives in
the header comment of `game/weapons/fists/moves.gd`; this file holds the *why*: what makes an attack good. It grows from Ray's
reviews (below): a note that holds up across moves becomes a rule here, dated.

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
   pressed in rhythm (buffered, or up to about 12 frames past the link frame): a late one leaves a gap they can parry (Ray's
   v44 rule: kill blows are telegraphed and parryable). Checked on the review trace: the purple hitstun bar reaches the
   next HIT. (2026-12-09)
2. **The combo lock holds the target; it never pulls them in or carries them** (move fields `lock`, `push`, `gap`;
   core/tuning.gd LOCK_*). A light string hit holds the target in front of you while you keep attacking on the floor
   (hanging if they're off it). Each locked hit shoves them back its `push`, and the next move's lunge closes it again;
   they're only eased *out* if closer than the running move's `gap`. Ray: "the light punches position the target in the
   right spot for the next hit." (2026-12-09)
3. **Contact at reach, never overlapping.** A hit lands at the striking limb's reach (the move's `gap`, centre to centre:
   about tip reach + 12-15 px for head and torso strikes; kicks measured against the body part they hit). From the hit to
   the end of recovery the bodies never pass through each other; in the air the attacker never rises or falls through the
   target (a stomp rebounds off them, a juggle cuts your own rise so they pop clear above).
4. **Lunges and drifts arrive, then stop dead.** A lunge stops at its gap (never past it in one frame) and ends dead when
   its window ends (`skid` only where a slide is the point). A carried speed is spread over the startup (`arrive`) so it
   lands on the contact frame. An aerial's drift obeys the same rule and doesn't speed back up after the hit. A step over
   about 10 px is keyed in the legs. Nothing moves the target before the hit lands.
   Ground strings use planted feet (`plant`, `steps`): a foot never slides with the body; it holds its spot and steps
   in its window, matched to the arm throwing (lead hand: front foot steps in, rear drags up; rear hand: pivot on the rear
   foot, then it drags up). A string moves forward a little with every hit. (Ray, 2026-12-09)
5. **Keys: drive, contact, through.** The contact key sits on the first active frame (linear easing in), the driving key
   (legs, hips) a frame or two before it, the follow-through about 2 frames after; the follow-through sits inside the hold,
   before the link. Light hits have about 11+ frames of startup (counted from the movement input for dash and slide moves)
   and a wind-up you can tell from the stance on a still frame. A move started from a posture (crouch, slide) keeps its
   height.
6. **Reactions read the hit.** The flinch is picked by where it lands (head, body, legs); a launcher is reviewed with its
   follow-up. Flinches never point a limb at the attacker at strike height: a fighter that can't act never shows an
   actionable pose.
7. **Knockdowns land flat and get up like a body.** (Ragdolls in general, Ray 2026-12-09: a skeleton with real contacts: the
   torso leads the flight and the limbs drag; joints keep a body's range so it's limp but never folds weirdly; a landing
   keeps most of its momentum and friction makes it tumble to rest flat; a hard hit into a wall pins it flat for a beat;
   every hard contact throws debris off the surface in its colours, Stage.debris.) A floor-level kill (the headbutt, a stomp on someone standing) never
   bounces or rotates past flat; it lies a beat, then sits up (knees tucked, a hand planted) before standing into the
   stance as control returns.
8. **Chain windows come from the stun** (`Moves.chain_after`): a light hit's window after it ends is its hitstun (after one
   step of combo decay) minus the rest of its frames and the next hit's startup, minus 3 spare.

9. **Paced, with time to think** (Ray, 2026-12-09: "time to think about their inputs and possible combos while doing the
   combo"). The ground string runs about 1.5 s from the first press to the end of the finisher's follow-through (jab 14
   frames of startup, the next hit at the link); kill blows wind up slowest (30 frames on the ground). Light hits stun
   long enough that the next press has about 10 frames after the move ends and still combos; a finisher up to 12 frames
   past the link. Every move has a `reuse` delay before the same move again, scaled by its value (light 5, medium 8, kill
   blows 12; the ground string shares one, so after a finisher the next jab waits 12). It must never read as a cooldown:
   a press during it is held and comes out the frame it ends, and a chained string hit never waits.

10. **Weapons follow the same rules, plus** (the sword, 2026-12-11): a move with several hits gives each its own window
   (`hits`: each can override damage, stun and launch; the hit list resets per window). A counter (`catch`) stops a hit
   from in front dead (no damage), holds the attacker (`stagger`) and answers with its `counter` move. A string's opener
   (`opener`) never chains from a link, so a plain press can't loop the string. Every combo route a weapon's design lists
   is a test in the real sim (a true combo at 0%), not only on the sheet.

Rules 3-8: from the fist overhaul (2026-12-09).

**Open for Ray:** how long a knockdown leaves you down. A downed fighter can't be hit and has no wake-up option, and the
time down grows with damage (`rag_time`), so the attacker's advantage climbs from about +30 frames towards +100. Options:
a fixed knockdown time, or a few invulnerable frames on the get-up.

## The review loop (every attack)

Ray is the critic (2026-12-09).
1. Capture: `tests/review.gd` (scripted input against a standing bot; frames + a per-frame JSON log), then
   `tests/review_sheet.py` (frame sheet, spacing trace, real-speed and quarter-speed GIFs). Commands in the scripts' headers.
2. Check it against these rules (sheet and trace), fix what breaks them, then show Ray the GIFs.
3. Ray's notes go in; notes that apply beyond the one move become rules above.
