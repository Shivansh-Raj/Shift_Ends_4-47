# BAD OMEN: The Shift. Design refinement pass (rev 1)

**Status:** recommendations with defaults. Implementation proceeds on the defaults unless you override one.
Companion to `docs/office/PLAN.md`. This pass does two things:
- (1) settles your four clarifications as concrete design;
- (2) evaluates the master concept critically and lists every *remaining* gameplay decision that would change the architecture, each with a recommended default.

Narrative proposals are marked **[narrative default]**. They live in content (JSON), so changing them later costs words, not code.

---

## 1. Your four clarifications, made concrete

### 1.1 Ticket 0445 and employee ID 0447 stay distinct

| | **Employee ID 0447** | **Ticket 0445** |
|---|---|---|
| What it is | *Who he is*: badge, lanyard, wristband, HR file, place cards | *Where the queue is*: the NOW SERVING board, ticket stubs, the ticket machine's chime |
| Canon source | Doc 18: "0447 is their wristband and badge: 04:47, the minute they went down" | Prologue p10: the board counts 0444… 0445… 0446…; the concept's "NOW SERVING: 0445" |
| In play | Policies can address him by ID late in the night ("Employee 0447 is to remain seated"). In the 1:00 meeting **an attendee wears ID 0447**. | The board reads **NOW SERVING 0445** from the start of the shift. It advances only at narrative milestones (0445 → 0446 → 0447). A ticket stub **0445** is the evidence object behind the side mystery. |
| Mystery question | "Why do the records say I've been here before?" | "Who is 0445, and why is the company still serving them?" |

**[narrative default] The numbers are minutes.** The board does not count customers; it counts **4:45, 4:46, 4:47**. The wall clocks say 11 PM, but the board has said 4:45 all along. The whole shift lives inside the last minutes before the collapse, stretched by an exhausted mind.
- The player can notice this early (the board and clocks disagree) but can only understand it late.
- When the board reaches **0447**, it is his turn: the chair.
- This keeps the two numbers doing different jobs (queue/time vs identity) and connects 0445 to the 4:47 timeline without merging anything.

**Architecture impact:**
- `content/narrative.json` holds `employee_id: "0447"` and `ticket_number: "0445"` as **separate constants**; nothing hard-codes either.
- `WorldState.narrative.now_serving` is a state value, changed only by a `serve_next` effect.
- The board, the PA and the ticket machine render from it.

### 1.2 Azrael and Malice stay under consideration

**Evaluation.** In the redesign they fit *better* than in the runner, because the new central conflict is exactly theirs:

| | Malice ("One more hour, champ. Who needs sleep?") | Azrael ("Noted. Go home. Lie down.") |
|---|---|---|
| Doc 03 truth | Refusal (of stopping, of dying) | Acceptance |
| New-game alignment | Pushes **Task Focus**: finish, keep going, ignore it | Pushes **rest and compliance**: take the break, sit when told |
| The irony that makes it horror | The company also says "stay" (overtime) | The company also says "remain seated" |

- Neither voice is the employee's own decision. That decision is what the endings are about (doc 03: "the Anomaly is the decision").
- **The canon timing is perfect:** they first appear in the prologue at p11 (the match) and p12 (the folded notepad), *during* the 4:44 stall. So the cheapest strong option is to bring them in **only in the final hour** as the two voices at the decision point.
- **Options:** (a) drop them; (b) voices throughout the night (text barks); (c) voices only from 4:44; (d) the runner-style shoulder figures with powers.
- **Recommendation:** decide after the slice playtest. Prototype (b)/(c) cheaply as **text-only barks** in Phase 9. Reject (d): its comic tone and powers fight the quiet menace.
- **Hard rule if kept:** they argue *priorities*, never *answers*. They never say which instruction is legitimate.

**Architecture impact:** none beyond the planned bark channel (the `LineDirector` refactor with speaker ids). No new system. They are not in the slice.

### 1.3 The Usher: courteous, seemingly helpful, absolute

**Behaviour rules** (go into his spec and dialogue data):
1. **Never discourteous.** No threats, no raised voice, no running. Every line is service language: "Good evening." "May I see your ticket?" "Thank you." "No hurry."
2. **Absolute.** No bargaining, no exceptions, no forgetting. Once a review fails, seating *will* happen; the only variable is how calmly. A violation stays on the ledger until reviewed.
3. **Seemingly helpful.** He offers help that is *genuinely correct*: "The external tray is to your right." "Your meeting is in 307."
   - Accepting help is an action. It works, and it is logged ("Assisted by Facilities, 00:52").
   - Repeated assistance raises his attention to you, and the review card notes it.
   - *The horror is that compliance feels good.*
4. **His sanction is framed as care:** "You look tired. Please, have a seat." The house lights fade like a theatre. He never causes harm (doc 18, fix 2, preserved).
5. **He holds doors for you** (canon), including doors you would rather not go through.

**Architecture impact:**
- An `offer_help` beat in his REVIEW/PATROL states (the dialogue box plus an `accept_help` action).
- A `counter.usher_assists`.
- His lines live in data.

### 1.4 The 11 PM progression connects to the 4:47 collapse

**[narrative default] The night is the prologue, lived.** The comic is split, not rewritten:

| Prologue panels | Where they go |
|---|---|
| **p01–p05** (the late floor, "RE: RE: RE: FW: URGENT", the list, the posters, the vending machine and the cold coin) | **The opening.** The comic plays to p05, then hands off to the desk at **23:00**. (p01's wall clock is re-timed from 23:58 to 23:00: one value in `config/prologue.json`.) |
| 23:00 → 04:44 | **Gameplay:** the hours of the concept (late shift, policy revision, mandatory meeting, performance review, extended overtime, final assignments). |
| **p06** "It has been 4:44 for a while." | **Gameplay event:** at 04:44 the clock **stalls**. Clocks stop advancing, assignments keep arriving, deadlines can no longer be met: the final stage. |
| **p07–p12** (the printer spitting PLEASE REMAIN SEATED, the colleague-shapes, "RE: you … Please remain seated", the board counting, the match, the notepad) | **Live in-game beats during the stall**, staged in the office you have learned all night. The player experiences what the comic would have shown. If the companions are kept, this is where they arrive. |
| **p13** 4:47, the head on the arms | **The chair at 04:47:** the final decision (sit, refuse, or the third way). |
| **p14–p16** (the guard's torch, the kind voice, the Waiting Room) | **Endings material** (the Usher's origin; the Waiting Room as the place you are taken). |

**The ending archetypes stay** (doc 18): WAKE (someone holding his hand; choosing a different life), SLEEP (gentle; "Noted. Thank you."), REWRITE (he becomes the one who tells the next all-nighter "No hurry. Go home.").

- **The full original prologue stays playable** behind a flag until the new cut is approved. This follows your rule: nothing is retired before its replacement is verified.
- **The Waiting Room corridor:** an *intrusion* space during the night (certain doors, the chair sittings) and the final-stage destination. It is not the start.

**Architecture impact (material):**
- `Clock` needs a **stall mode** (the displayed and deadline time freezes at a set minute while the scheduler continues on an internal "beat" timeline).
- `PanelSequence` must be playable *in-game* for single panels or ranges (the existing player already supports ranges and replay; the `play_sequence` effect takes a panel range).
- `Prologue` gains a "range" parameter.

---

## 2. Critical evaluation of the concept

### 2.1 Genuinely strong (keep, build around)
- **Policy as horror.** Rules that change *how* you may do the same job, with a polite paper trail. This is original and systemic.
- **The forged notice.** An instruction whose legitimacy is the puzzle. It is cheap to produce and endlessly variable.
- **Polite enforcement.** The Usher's manners, the theatre house-light seating.
- **The audit.** Being told, in corporate language, exactly what you did wrong at 00:56. This is the game's signature moment and its shareable artefact.
- **The 9 AM deadline that was never the real one** (it was 4:47). The reveal recontextualises every "before 9" email.

### 2.2 Generic (de-emphasise or give a mechanic)
- "Shadows resemble colleagues", "familiar voices distorted", "strange sounds": standard sanity-horror dressing. Use them only as Composure *presentation*. Never make them the content of an encounter.
- A "sanity bar". Already avoided: Composure is never shown as a meter. It is read from the world.
- Generic "investigate the knocking from a locked room" side tasks. Keep only those that tie to 0445/0447, the policies or the queue.

### 2.3 Repetition risk, and the fix
**Risk:** print → walk → deliver, eight times. **Fix: each hour introduces exactly one new verb or twist**, using the existing objective vocabulary (no new engine code):

| Hour | New verb / twist | Objective types used |
|---|---|---|
| 23:00 Late shift | Read, find the right file, print one copy, put it on a desk | `print`, `deliver` |
| 00:00 Policy revision | A policy changes the *method* mid-task; room notices; versions | `print`, `deliver`, `file` + policies |
| 01:00 Mandatory meeting | Attend, distribute to the right seats, answer from memory, a suspicious attendee | `attend`, `answer` + meeting beats |
| 02:00 Performance review | **Reconcile records:** compare a sign-in sheet against the badge log and correct the form (documents as data); earlier mistakes return as correction tasks; Usher inspections increase | `verify`, `answer` (forms), `deliver` |
| 03:00 Extended overtime | Low-light Archive retrieval; neglected work (Crawlers); composure decisions | `retrieve`, `file` |
| 04:00 Final assignments | Combination under several active policies; Queue Jumpers disturb order; policies start addressing **0447** | all |
| 04:44 Stall | Time stops; tasks keep coming; the prologue lived | narrative beats |
| 04:47 Your seat | The decision | ending |

### 2.4 Overlaps (resolved)
- **WORK TUNNEL vs COMPOSURE.** Both modulate perception. Resolved by timescale: focus = *this moment* (what you are doing); composure = *tonight* (how worn you are). They multiply into one perception factor. One system each, no third.
- **Rule inversions vs policies.** Merged: environment changes are policy `set_env` directives.
- **Performance vs compliance.** Kept separate on purpose: players understand "did I do it right" vs "did I do it the allowed way".
- **Meeting attendees vs Queue Jumpers.** Kept distinct: attendees demand *participation*; jumpers attack *order and exactness*.

### 2.5 The missing core mechanic: documents are data
The concept's puzzles all depend on *paper*, but paper had no gameplay of its own. **Recommendation: every document is a readable, inspectable object with fields.**
- Version footer, date, classification stamp, distribution list, page count, signatures.
- Inspecting a stack (hold E) shows its top sheet crisply.
- "Latest version" can be checked on the paper itself (the footer), not only in the Files app.
- Forms (attendance records, reports) are documents whose fields you fill in, checked against facts.

This turns "fetch" into "verify". It is the cheapest source of variety in the whole design (docs are JSON). → **Decision A4.**

### 2.6 What makes it memorable (protect these in scope cuts)
1. The audit and Performance Review card: polite, exact, screenshot-worthy.
2. The forged notice, and realising notices have authority levels.
3. The Usher holding a door for you, then seating you with kindness.
4. The board that was a clock (0445 = 4:45).
5. The meeting where someone is wearing your ID.
6. The 4:44 stall: time stops, mail keeps coming.

### 2.7 Remove or simplify
- **Full inventory:** removed (contextual stack plus pockets).
- **Wandering NPC colleagues with schedules:** removed. People are **placed by room state** and change between visits, mostly while unobserved (Dread's "only when you are not looking" trick). → **Decision A5.**
- **Free dialogue trees:** removed. Conversations are short encounters on the meeting beat runner. → **Decision A6.**
- **Combat, weapons, gore:** removed (already planned).
- **A time loop as the core structure:** rejected. → **Decision A1.**

---

## 3. Remaining decisions that materially affect the architecture (defaults adopted)

| # | Decision | Default (adopted) | Why | Architecture consequence |
|---|---|---|---|---|
| **A1** | Structure: one night, or a roguelike loop of nights? | **One linear night (23:00 → 04:47)**, 60–90 min. *Evidence* of earlier cycles (HR records, ticket 0445, the double) carries the "never completes his employment cycle" theme. A second shift / New Game+ is a SHOULD, built from content variants. | Loops multiply content repetition and branching; the fiction does not need them mechanically. | Profile save separate from shift save (already planned). Content may key on `profile.shifts_completed`. No loop manager. |
| **A2** | How time moves | **A continuous clock** (12 real s per game minute) **plus discrete action costs** for long actions (print jobs, breaks, being seated) **plus a stall mode at 04:44**. | Continuous time gives pressure; action costs keep long actions from being tedious real-time waits; the stall is a story beat. | `Clock`: `advance(dt)`, `time_skip(min)`, `stall(at)`; the scheduler keeps working during a stall on an internal beat counter. |
| **A3** | What is available for reference vs must be remembered | **Written, official things are always available:** mail, company/department policies (register), the calendar, the work log. **Spoken and place-bound things are not auto-recorded:** PA announcements, meeting remarks, colleague asides, room notices. The phone can **photograph a notice** into Notes; the register has a **"Verify reference"** lookup for any ref number. | Keeps memory meaningful (the concept's pillar) without being unfair: the player always has a *tool* to keep what matters. | `PolicyDef.registered: bool` (derived from the channel); `Notes` in WorldState (captured notice ids plus time); a `photograph` action; a register lookup by ref. |
| **A4** | Documents as data | **Yes:** `DocDef` versions carry `fields` (footer, date, classification, distribution, pages, signatures). Inspect shows the top sheet. Forms are documents with editable fields. | §2.5. | `DocRegistry` holds fields per version; inspect UI; the `answer`/`verify` objectives read doc fields; the Forms app edits form instances in WorldState. |
| **A5** | Living colleagues | **Few, stationary, state-placed.** Presence per room comes from time windows or events (`room_state`); changes happen when unobserved. No schedules, no wandering crowds. Only the Usher walks (and later, rarely, a Queue Jumper). | Pathing and animating NPCs is the most expensive thing a solo developer can sign up for. | No NPC simulation. `Room.apply_state` spawns or hides sitters; the navmesh exists only for the Usher. |
| **A6** | Conversations | **Short encounters on the same beat runner as meetings** (`say`, `ask`, `choose`, outcomes). | One dialogue system, data-driven. | Rename `MeetingRunner` → **`EncounterRunner`**; a meeting is an encounter with a calendar entry and seats. |
| **A7** | What happens at Composure 0 | **A breakdown, not death:** a forced sit (the nearest seat), a foreshadowing glimpse (a panel from p13's set, Disturbing-safe), +20 min, composure reset to 30, `counter.breakdowns`. Breakdowns influence the ending conditions. | No game over; consequences instead. | A composure-threshold event in data; `teleport_player{nearest_seat}`. |
| **A8** | Where consequences propagate | **Ledgers feed three things only:** (1) correction tasks (performance), (2) Usher attention (compliance: patrol frequency, review strictness), (3) ending conditions (aggregates). | Bounded branching: consequences change texture and difficulty, not story paths. | Facts `ledger.compliance.open`, `ledger.performance.score`, counters; nothing else reads ledgers. |
| **A9** | NOW SERVING progression | `now_serving` is a narrative state value, advanced by `serve_next` at milestones (0445 → 0446 around 03:00, 0447 at 04:47). | §1.1. | Board, PA and ticket machine presenters read it. |
| **A10** | Claims ("Mark complete", replying "Done :)") | **Yes, lightweight.** Submitting or replying is a *claim*; the audit compares claims with facts ("Reported complete at 00:58; Archive Tray B was empty"). | A corporate-native way to lie or to be wrong. Cheap. | A `submit`/`reply` action → a claim entry; an audit template line. |
| **A11** | Azrael and Malice | Deferred (§1.2): text-only barks prototype in Phase 9; decide after the slice. | Your instruction. | The bark channel with speaker ids (already planned). |
| **A12** | The Usher's help | **Offered, correct, logged** (§1.3). | Your instruction. | An `accept_help` action; `counter.usher_assists`. |
| **A13** | Policies that target the player personally | **Yes**, by employee ID, late game. | 0447 becomes something the *company* knows. | The fact `player.employee_id` is available to conditions (no new system). |
| **A14** | Endings | **Decided at the 04:47 chair** by the player's choice there, *gated* by aggregates (breakdowns, fragments seen, compliance record, whether 0445's mystery was resolved). Three endings plus at most one secret. | A final decision the player owns; history decides which choices are offered. | An ordered `EndingDef` list with conditions; the chair encounter offers options filtered by conditions. |
| **A15** | Difficulty and assists | **Settings, not modes:** relaxed clock (0.5×), auto-link related policies in Assignments, larger text, Disturbing imagery off. No "easy policies". | Keeps one content set. | Read by UI and Clock only; never by engines' verdicts. |
| **A16** | Physical placement of paper | Only into **receptacles** (trays, tables, seats, shelves, the shredder), never onto arbitrary surfaces in the slice. | Determinism and simple validation. | `Receptacle` is the only drop target (`DocPile` exists only for scripted spawns). |

**Everything else** (writing, the exact assignments after 01:00, the anomaly roster beyond the slice, endings text) is content and does not affect the architecture.

## 4. Changes made to the plan because of this pass
- §0.1 D1–D4 replaced by §1 above.
- §3.6: `MeetingRunner` → `EncounterRunner` (A6).
- §2.8 WorldState gains `narrative.now_serving`, `notes`, `claims`, `forms`.
- §3.2 adds the `submit`/claims (A10) and doc fields (A4).
- §3.3 adds `registered` and the ref lookup (A3).
- §3.8 adds the breakdown (A7).
- §3.9 adds the Usher's help (A12).
- §5 slice: the meeting attendee wears **ID 0447**; the figure in the corridor drops a **ticket stub 0445** (not a badge); the board reads **NOW SERVING 0445** throughout the slice.

---

## 5. Rev 2: the desk-centred structure (approved 2026-12-24)

Your seven approved points plus three refinements. **Where this section and anything earlier differ, this section wins.**

### 5.1 Approved direction
1. **Start seated at the desk.** The comic plays panels p01–p05 and its last panel cuts to the **identical framing in 3D** (the office set and the gameplay desk share one layout; the employee's desk is the set's origin).
2. **The physical monitor is the workstation.** The workstation UI renders into a SubViewport that is the monitor's screen texture. *Focusing* on it (E while seated) shows that same image full-screen, crisp and outside the post grade, and forwards input to it. One UI instance; the monitor keeps showing things while you are away.
3. **The phone is a field kit:** the pinned assignment card, the calendar, the policy-reference lookup, notes and photographs, and notification **headers** (sender and subject). Full email, attachments, printing, replies and forms stay at the desk. *Replaces default D6.*
4. **The world registers completion.** Trays, seats, printers and the archive know what they hold, and a confirmation mail reports it. "Mark complete" survives only as an optional **claim** that the audit compares with the facts (A10).
5. **Every return to the desk may reveal something.** This is the *return beat*: content (mail, monitor state, desk props) that changed while you were away.
6. **No full-body protagonist.** First-person hands, reflections (the UsherMirror fake-reflection technique, showing his silhouette with the blank-ticket face), shadows and comic panels.
7. **Animation is restrained, natural and progressively exhausted.** See the animation bible in §5.6.

### 5.2 Refinement: the desk is the PRIMARY hub, not the only source
Assignments come from a **source**, and the source decides how the assignment is presented:

| Source | Example | How the player learns it | Assignment card? |
|---|---|---|---|
| **Desk mail** (most) | OPS-1215 | The inbox | Yes, automatically (verified sender) |
| **Meeting** | "Bring the 2019 file to me before you leave" | The organiser, mid-meeting | Yes, automatically (`meeting` authority) |
| **Colleague** | "Could you drop this at HR on your way?" | An encounter | Only if the player pins it (colleague authority; it can be refused) |
| **Printer / device** | A job prints itself: a work order with a reference number | The paper | Only after the reference is verified at the desk or with the phone lookup |
| **Environment / PA** | "Would the employee on floor 3 please clear the copy room tray" | Announcement or notice | Yes if registered (facilities); otherwise the player's photo or note |

The architecture already supports this: assignments are created by the `assign_task` **effect**, and any event, meeting outcome or encounter can apply it. The task definition gains one field, `source: mail | meeting | colleague | device | environment`, and the card shows it.

### 5.3 Refinement: three assignment shapes (no forced return)

| Shape | Starts | Ends | Desk needed? | Use |
|---|---|---|---|---|
| **Desk-to-field** (the default) | Mail at the desk | Registered by the world (tray, archive) | No; the confirmation arrives anyway | Most assignments |
| **Field-only** | A meeting, colleague, device or PA | Registered by the world | Never | Several per hour, so the loop does not become a commute |
| **Desk-verified** | Anywhere | A **desk action**: reply with a value found in the field, submit a form, file a record | Yes, deliberately | Sparingly (about 1 in 4), where verification *is* the job |

The task engine gains a `settle: world | desk` field. `desk` tasks settle only through a desk action (a `reply` or `submit` objective); `world` tasks settle on the world facts at `audit_at`, or as soon as every objective holds, if the content asks for that (`settle_early: true`).

### 5.4 Refinement: evidence reliability
- **Printed copies and photographs are reliable evidence.** They are immutable records (`items` with their content frozen at print or photograph time). What a paper or photo says never changes after it exists, so a player who keeps paper can always check the screen against it.
- **The desk's screen is NOT reliable late in the night** (§5.5).
- **One deliberate late-game exception, at most.** A single authored event may alter one piece of evidence. Its rules:
  - it is a scripted narrative beat (an event with `evidence_exception: true`), never random or composure-driven;
  - it happens after the 03:00 hour;
  - it never decides whether an assignment succeeded (the validator checks that no task objective reads the affected item after the event);
  - it leaves a tell (the paper is warm, the ink is wet, the timestamp is impossible);
  - the validator allows **at most one** such event in all content.

### 5.5 The desk becomes unreliable: rules that keep it fair
Late-night desk events (emails referencing the future, edited old messages, meetings you never accepted, an unfamiliar wallpaper, files you do not recognise, task history you do not remember, the monitor showing you from an impossible angle) are **real, deterministic changes to the world**, never composure hallucinations. Each one must:
1. be applied by an event or effect (so it is logged and saved);
2. carry a visible tell on the screen ("Edited 03:12", a sender with no address, "Accepted by: you · 04:47");
3. leave the paper trail and the work log untouched;
4. never retroactively fail an assignment the player completed correctly.

Mail therefore gains **revisions** (`revisions: [{at_event, subject?, body?}]`), shown with an "Edited" marker and an "earlier version" view. The calendar gains `accepted_by` (player or system). Both are additive.

### 5.6 Animation bible (summary; the full table is in the PLAN's Phase 7 notes)
- **Logic never waits for animation.** Routine animations last at most 0.35 s; emotional gestures at most 1.2 s, only while idle, with cooldowns; any input cancels a gesture.
- **The player:** procedural first-person poses on `FpRig` (the existing spring/curl system): sit/stand (camera ease 0.5 s), typing, mouse, hold stack, raise and read a sheet (with a crisp text overlay), page turn, place, press, push door, pull drawer, phone, cup. Exhaustion shows in bob, acceleration and seated posture across the night, plus a tremor layer at Low or Critical composure. **Mouse feel never changes.**
- **Colleagues and attendees:** the existing rig (sit, slump) plus one new short `type` clip. **Uncanniness through code:** holds, synchronised head turns, repeated loops, impossible head speed. No wandering crowds; people appear or vanish when unobserved; scripted walks are rare.
- **The Usher:** the only AnimationTree character. A new rig built from the Guard silhouette: walk (slow), stand, present hand, hold door, bow. Never hurried. Fallback: beam plus silhouette plus reflections.
- **Crawlers:** existing crawl/fall/land clips and the rattle-and-dust tell.
- **Environment:** tweens and shaders (printer feed, lamp, drawers, chairs moving when unobserved).

### 5.7 Opening (first 5–10 minutes): approved outline
1. Comic p01–p05 (about 70 s, skippable; p01's clock reads 23:00); a cut to the same framing in 3D.
2. **23:00, seated.** Look and interact within reach: mug, badge 0447, phone, the notepad's unclosed circle, the lamp, the card from home (f_010's object), the inbox showing the old URGENT thread. One prompt: "[E] Use computer".
3. **About 20 s later:** "Before you go :)" (Operations): print one copy of your signed timesheet and leave it in the manager's tray (Desk 3B) by 23:20. This teaches mail → Files → print queue → stand → printer release (job ref) → carry → deliver.
4. **The printer outputs an extra sheet:** an attendance record with your name ticked "PRESENT · 04:47". Harmless; it also teaches exactness (one copy of one document).
5. **The first return beat:** a phone buzz "DELIVERY RECEIVED 1/1"; at the desk an unread mail whose timestamp is earlier than you left. Then the hour's real assignment (room notices).

**Computer apps arrive progressively.** Only Mail and Files exist at 23:00; "IT has installed Policy Viewer" with the first policy; the Calendar with the first invite. The UI lesson stays one app at a time.

### 5.8 Plan changes made by rev 2 (smallest set; Phases 0–2 untouched)
**Code from Phases 0–2:** nothing is rebuilt. When Phase 5 lands, exactly two existing tests change their spawn checks (the walk and smoke suites expect the standing spawn marker), and the greybox's `YourDesk` block is replaced by the desk station while keeping `rcpt.desk_tray`.

**Additive to the schemas:**
- WorldState gains `player.seat`, `pins`, `notes`, `photos`, mail `revisions`, calendar `accepted_by`;
- TaskDef gains `source`, `settle`, `settle_early`;
- items gain frozen `content`;
- events gain `evidence_exception`.

**Roadmap:**
- Phase 3 adds `settle`/`source`;
- Phase 5 becomes **"Desk station"**;
- Phase 6 opens seated with the timesheet tutorial;
- Phase 7 adds the first-person office hands and the comic hand-off (moved from Phase 11);
- Phase 8 adds the colleague `type` clip and field-only assignment sources;
- Phase 11 keeps the remaining prologue work.

See `PLAN.md` (rev 2).
