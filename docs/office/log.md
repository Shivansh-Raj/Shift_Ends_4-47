# The Shift: implementation log

One entry per roadmap phase (PLAN.md §4). Each states what was built, how it was verified, and what remains open.
Branch: `office-core` (from `home-screen` @ `c2cbd34`). Baseline before any change: the 21 existing suites all green.

---

## Phase 0: Foundation and decisions (2026-12-24) · DONE

**Decisions recorded:** `ADR-000-architecture.md`, `conventions.md`, `design_refinement.md` (your D1–D4 clarifications plus the creative-refinement pass and A1–A16 defaults). `PLAN.md` was updated to match (rev 1).

**Built:**
- `Content` autoload (`src/office/core/content_db.gd`): loads `content/**/*.json` (templates excluded) and validates syntax, `_doc`, id prefixes, the clock fields, and that **employee_id 0447 ≠ ticket_number 0445**.
- `Shift` autoload (`src/office/core/shift.gd`): a lifecycle stub (state, clock and pipeline arrive in Phase 2).
- `ShiftTime` (`src/office/core/shift_time.gd`): integer game seconds since 00:00 of the first day; times before the shift start are read as the next day.
- `content/narrative.json`, `content/clock.json` (shift 23:00, 12 s per game minute, stall 04:44, collapse 04:47), `content/_templates/` (v0 task, policy, mail and event).
- `InputRouter`: office actions `interact` E, `secondary` R, `phone` Tab, `put_away` G, `hurry` Shift, `count_up`/`count_down` wheel.
- Home screen: **THE SHIFT (dev)** entry, dev builds only. Default focus stays on ENDLESS RUN. `MainMenu.resolve()` is unchanged.
- `Main`: intent `shift` → `OfficeMain`; the runner path is not built, and `Game.run_mode` is never touched by the shift.
- `OfficeMain` (`src/office/office_main.gd`): PixelView showing the office level, plus a pause card (Resume / Home screen).

**Verified:**
- `tests/office_smoke_test` (50 checks): autoloads; content plus validator probes; time maths across midnight; input actions; the **banned-dependency scan** of `src/office` (self-checked so it really catches runner references); OfficeMain boot; menu entry dev-only; runner launch plans unchanged.
- Full regression on a snapshot: **21 runner suites plus office_smoke green, exit 0**.
- Real launch through `main.tscn` → home screen → THE SHIFT (`tools/menu_flow.tscn -- intent=shift`).

## Phase 1: Walk, look, interact (greybox) (2026-12-24) · DONE (pending your in-editor layout review)

**Built:**
- `OfficePlayer` + `OfficeCameraRig`: walk 3.2 m/s, hurry 4.6, carrying caps at 3.0; mouse look and floor settings salvaged from the runner's controller; LOCKED state for UIs; `speed_class_changed` (the future `move` action).
- Tuning in `config/office_movement.tres`.
- `Interactor`: one 2 m ray against world + interact layer 32, so walls and glass hide what is behind them. Tap vs hold-to-inspect (0.45 s, frame-counted); secondary; wheel.
- `Interactable` base (`@tool`, so it is visible in the editor) with the verb API `prompt / primary / secondary / hold / wheel`; minimum aim size 0.25 m.
- `Receptacle` (logical `serves_room`; identical stacks merge), `DocPile`, `Door` + `DoorHandle` (the leaf really blocks; it swings into `room_b`; locked doors say why).
- `Carry`: one stack; wheel 1..N; placing ALL needs a second press; the prompt always states count, version and job ref.
- `HandsPresenter`: placeholder paper in hand with its count readable.
- `RoomShell` (`@tool`: floor, ceiling, walls, `open|door|glass` openings from strings), `Room` (room volume → exact room tracking; stamps `room_id`; greybox lights), `OfficeWorld` (registry, current room, player owner), `GreyBlock`, `ServingBoard` (reads the ticket number from content), `OfficeHud` (dot, prompt, room name).
- **Greybox floor** `scenes/office/greybox/office_greybox.tscn`: the seven slice spaces of PLAN §5.1, generated from a listed layout (desk pod, Corridor A, kitchenette alcove, Conf 204 with glass and the external tray, Copy Room with Printers 01/02 and a corridor window, Archive Trays A–E, Conf 307).
- `spike/office_shots.tscn`: viewpoint screenshots (greybox review now; Phase 7 room sheets later).
- `tests/probe/office_door_probe.tscn`: where each open door leaf ends up.

**Verified:**
- `tests/office_walk_test` (59 checks):
  - pace and stopping, pitch clamp;
  - room changes exactly once per threshold (both ways);
  - doors: closed blocks, E opens, locked stays shut with its reason;
  - aim stopped by glass and walls, limited by reach;
  - paper: pick up; a different stack is refused; wheel clamps; exactly 4 placed; confirm-all; take back; **copies conserved**;
  - tap vs hold;
  - live HUD prompt;
  - registry integrity;
  - the farthest room is within **12.5 s** of the desk (budget 25 s).
- Bugs the tests or screenshots caught and fixed:
  - the door leaf's collision did not follow its hinge with `sync_to_physics` on;
  - the held paper was tilted away, so its text showed mirrored;
  - greybox signs were too small to read.

**Open (yours):** open `scenes/office/greybox/office_greybox.tscn` in the editor (`.engine/Godot.app/Contents/MacOS/Godot --path . -e`) and walk it via THE SHIFT (dev) on the home screen. Phase 1's DoD asks you to review the layout. Any move of a room is one line in the layout list.

**Notes for later phases:**
- Phase 3 moves stacks from `Carry`/`Receptacle` into `WorldState.items` (same API on the nodes).
- Phase 2 wires `room_changed` and `speed_class_changed` into `Shift.perform()`.
- `LevelBuilder` was deliberately not used: it depends on `PlayerController`'s layer constants, which retire in Phase 13.

## Phase 2: Shift core (state, clock, content, conditions, effects, pipeline) (2026-12-24) · DONE

**Built** (`src/office/core/`, all engines `RefCounted`, none holds a Node):
- `WorldState`: the single authoritative dictionary, schema documented in the file; typed helpers; seeded RNG whose state is saved as a string (exact).
- `Clock`: integer game seconds; 12 real s per game minute; pause and relaxed scale; fractions carry over.
  - **Stall at 04:44:** `t` freezes while `beat` keeps running (design_refinement 1.4).
- `Scheduler`: lives in state; order (on, at, id); `t` and `beat` entries.
- `Conditions`: one JSON language with `eval`, `describe` (the sentence verdicts and audits will quote) and `check_shape`.
- `Effects`: the vocabulary, FIFO, a cap of 256 per run with an error.
  - Types: `set_flag`, `inc`, `record`, `schedule`, `trigger`, `room_state`, `announce`, `serve_next`, `time_skip`, `deliver_mail` (stub).
- `EventEngine`: `at` / `after_beat` / `on_action` (args, once) / **edge-triggered** `when` (last values saved).
- `SaveIO`: atomic, versioned, `.bad` on corruption, int normalisation so saves are byte-stable.
- `Shift` (autoload), the fixed-order pipeline `perform()`:
  - normalise → policy verdict (Phase 4 stub: allow) → apply (`enter`, `move`) → events on the action → `when` events → signals;
  - `advance_game` stops at every scheduled moment (each event sees its own time); `advance_to`;
  - the `fact()` resolver (`<entity id>.<key>` rule, now in conventions);
  - save / load / restore; `note_player`;
  - a trace with a chained hash.
- `Content`: loads `content/events/` with a full event validator; `load_all(root)` for fixture trees.
- Dev tools (`src/office/dev/`): `ShiftInspector` (F1), `DevConsole` (`), `ActionScript` (the plain-text golden-test language; the console uses it too).
- Wiring: the greybox reports `exit`/`enter`/`move` actions; `OfficeMain` begins the shift, restores the body after a load, toggles the dev tools.
- Fixtures: `tests/fixtures/content_core` (14 events) and `tests/fixtures/content_broken` (7 broken files, one per error class). The real `content/` has no events yet; the slice content arrives in Phase 6.

**Verified:**
- `tests/office_core_test` (91 checks). Roadmap acceptance:
  - a JSON event at 00:20 sets a flag visible in the inspector at exactly 00:20;
  - a save at 00:19 reloads and fires it exactly once;
  - save → load → save is byte-identical;
  - the same action script twice gives the same trace hash;
  - the validator rejects each class of broken fixture.
- Live: inspector and console in the running game (`spike/office_shots.tscn`, shot 6).
- Bugs found and fixed:
  - the player was added to the tree at the world origin (on a room boundary) and reported a false exit/enter bounce at spawn;
  - my own first loop test assumed `when` cycles could loop. With edge triggers they settle by themselves; the real loop risk (a self-triggering event) is now the fixture, and the cap stops it.

**Notes:**
- `on_signal` triggers are reserved (they fire only through `trigger`/`schedule` today).
- The relaxed-clock *setting* (A15) arrives with the Phase 5 UI; the clock already supports the scale.
- The expected engine log line "Parse JSON failed" in `office_core` comes from the deliberately corrupt save test.
- Full regression on a snapshot: **21 runner suites + office_smoke (50) + office_walk (59) + office_core (91), all green, exit 0**.

**Next: Phase 3** (documents, printing, task engine): stacks move into `WorldState.items`; printers produce real jobs; OPS-1215 becomes completable and checkable in greybox.

## Design rev 2: desk-centred structure (2026-12-24) · APPROVED, plan updated, no code changed
Recorded in `design_refinement.md` §5; `PLAN.md` updated to rev 2:
- D6 resolved (monitor workstation, phone field kit);
- SEATED start (§3.1);
- task `source` / `settle` fields (§3.2);
- the monitor SubViewport UI and the phone (§3.4);
- Phase 5 rewritten as "Desk station";
- the opening added to Phase 6;
- first-person office hands, comic hand-off and reflections in Phase 7;
- the colleague `type` clip and colleague/meeting assignment sources in Phase 8;
- development-order rows 24–28b and 41.

Phases 0–2 code is unchanged. The only future edits to it are the two spawn checks and the greybox `YourDesk` block (Phase 5). The runner is untouched.

## Phase 3: Documents, printing and the task engine (2026-12-24) · DONE

**Built** (`src/office/work/`, engines `RefCounted`):
- `DocRegistry`: versions with frozen `fields`; availability (`available_at`, or `publish_version`); `"latest"` resolved when checked.
- `Items`: every stack in `WorldState.items` with ONE location (held / place / shredded).
  - **Frozen content** is written only at creation, and is exactly what is on the paper: fields plus the job-reference stamp. When and where it was printed lives in the job record and the work log, so identical prints stack together.
  - **Conservation:** total copies == created copies, always.
- `Printing`: the desk queue (`queue_print`), release at a printer with copies and **job reference**, timed jobs (20 + 4 × copies game s), output into the printer's take-only tray.
- `TaskEngine`:
  - objectives `print` / `deliver` / `file` / `submit` / `reply` / `attend` (stub until the Phase 5 calendar) / `custom`;
  - outcomes failed → complete → late → incorrect, with the rules in the file header;
  - `fail_when`, prerequisites, amendments on the instance with an old → new log, claims, result lines for the audit;
  - **rev 2 fields:** `source` (copied onto the instance), `settle: world | desk`, `settle_early`.
- Effects: `assign_task`, `amend_task` (a malformed patch is refused, never a crash), `cancel_task`, `publish_version`, `spawn_stack`, `queue_print`; `{{templates}}` in record and announce texts.
- Shift:
  - pipeline **step 1b, feasibility**: impossible actions are refused with a reason before any policy sees them;
  - verbs `take`, `place`, `queue_print`, `print`, `submit`; the factual work log;
  - `places` (scene facts registered by the nodes, never saved);
  - time now stops at every engine's next due moment (print completions, audits);
  - `apply_effects` re-checks tasks; content numbers normalised at load.
- Scene: `Carry` is a view over the state; `Receptacle` (contents from state, `accepts`), `DocPile` (take-only surface), **`Printer` + `PrinterPanel`** (E release, wheel copies, R job reference, hold E next document), the shredder, room labels, the HUD refusal line.
- `tools/office/greybox.py` (the layout generator, now versioned) regenerates the greybox with real printers and the shredder.
- Content: `content/docs/q4_report.json` (v2; v3 from 00:10), `content/tasks/ops_1215.json`.
- Dev: the inspector shows hands, queue, jobs and each task's objective checks; console `assign`, `queue`, **`demo ops1215`**.

**Verified:**
- `tests/office_task_test` (93 checks). PLAN §8.1:
  - correct / under / over / over-delivered / wrong destination / inside table counts / wrong version / missing item / late / fixed before the audit / nothing done;
  - version not yet available; shredding; amendment; save and load mid-task and mid-print; determinism; factual work log; scene cross-check; refusals (10 kinds, none changes state); the printer panel;
  - rev 2 semantics (world / settle_early / desk with submit and reply / world claims / fail_when / prerequisites / a shared document / `latest` resolved when checked);
  - validator negatives.
- **Invariants after every one of 155 actions:** copies conserved; no frozen content ever changed.
- **Acceptance:** OPS-1215 played in the greybox through the real controls (panel, wheel, R, hold, trays) after `demo ops1215`, read back through the inspector: COMPLETE.
- Bugs found and fixed:
  - time jumps settled audits and finished prints late (the clock now stops at every engine's due time);
  - directly applied effects did not re-check tasks;
  - JSON floats vs ints broke a save comparison (content is normalised at load);
  - my first design froze print time into the paper, which would have stopped identical prints from stacking.

**Notes:**
- The walk suite now runs inside a shift (paper is state).
- `submit` has no desk-seat check yet: the desk UI and the seated state arrive in Phase 5.

## Phase 4: The policy engine (2026-12-24) · DONE

**Your requirements, and where each lives:**
1. **Action-based vs state-based.** Violations go into `ledgers.compliance`, which is **permanent** (never cleared by fixing the work, or by a later revocation). Task mistakes stay state-based and correctable before the audit (Phase 3).
2. **Timing.** Every action is judged **once, at that instant**. Policy state at any time is computed from stored timestamps (issued / effective / expires / superseded / revoked). Nothing re-judges the past, so retroactivity is impossible by construction. The clock also stops at every policy transition.
3. **Hierarchy.** Precedence: authority rank → scope specificity (meeting > room > zone > department > global) → later effective time → `priority` → id. Equal precedence between contradicting rules is **rejected by the validator**. Every verdict lists `governing` rules and a full `trace` (applied / satisfied / permitted / outranked / no_match / pending / expired / superseded / revoked / unverified / locked, each with a `why` sentence).
4. **Provenance.** `WorldState.policies` holds issued_t, effective_t, expires_t, superseded_by/_t, revoked_by/_t; the definition holds the authority (issuing department), channel, ref and title. `Shift.lookup_ref()` (the Policy Register) returns all of it.
5. **Unverified instructions.** `note.*` with `verified: false` **never bind**; following one is listed in `followed_unverified`. They have no reference, so the register cannot find them: that is the verification. Notices show their physical facts (reference and stamp, or "handwritten, no reference, no stamp"), never the word "unverified".
6. **Feedback.** Every violation is stated on the HUD (`REF §rule · text`), including record-only ones. `notice` adds a compliance notice; `inspect` also requests an inspection (`usher_dispatches`, answered in Phase 10). A policy lock shows "ACCESS SUSPENDED · REF: text".
7. **Fairness.** Feasibility (step 1b) still runs first: an impossible action is refused before any policy sees it, so it can never be a violation.
8. **Content-driven.** `content/policies/*.json` and `content/enforcement.json`; no rule is coded in a node or a room.

**Built:**
- `src/office/rules/policy_engine.gd` (lifecycle, normalisation including the derived verb `deliver` for a placement into a receptacle that serves a room, evaluation, the register, validation including conflict detection).
- Shift pipeline steps 2 and 5; effects `issue_policy`, `revoke_policy`, `compliance_notice`, `dispatch_usher`; facts `pol.*.state` and provenance.
- `Notice` (words from content; read action; HUD reader); doors open through an `open` action (a lock keeps them shut); printers register their room.
- Inspector: policy states, recent violations, the last verdict's trace. Console: `verify REF`, `policies`, `issue`, `revoke`.
- Content: POL-0098 (standing), POL-0117 (supersedes it), FAC-022 (Copy Room, standing), TMP-0051 (temporary), `note.204_inside` (unverified), `enforcement.json`.
- Greybox: the Room 204 sign, the handwritten note under it, the FAC-022 notice in the Copy Room.

**Departures from the plan sketch (§3.3), on purpose:**
- `access` is not a separate effect: a `prohibit` with `enforce: "lock"` covers it.
- `params` folded into `via` (`receptacle_tag`, `printer`, `speed_class`).
- Policies in force before the shift use `"standing": true`, because "18:00" would read as the next day on the shift timeline.
- A rule's room scope matches when any room the action involves is in scope (where you are, and where you are going).

**Verified:**
- `tests/office_policy_test` (79 checks):
  - overlaps: same authority with a more specific scope; higher authority; compatible rules; equal precedence rejected;
  - a change during an active assignment (POL-0098 → POL-0117; deliveries judged by the rule in force at that moment);
  - revoked, expired, room-specific (FAC-022 inside and outside its room);
  - unverified notes (an empty vs an occupied room; never binding; not in the register);
  - before effective (pending, then active; nothing retroactive);
  - permanence; the lock; feasibility first; `set_env` applied and reverted; provenance; feedback (HUD, notices, dispatch); determinism; save/load across all policy states;
  - validator negatives; notices and the reader.
- **Acceptance:** in the greybox after POL-0117, 4 copies into the external tray record nothing; walking into occupied 204 records one severity-2 violation citing POL-0117 §a at 00:34; the HUD and the inspector show the verdict and its trace.
- Caught and fixed:
  - one vacuous check of mine (it accepted either outcome), replaced by a real one;
  - notice text was unreadable on the speckled texture and overflowed its paper.

**Notes:** the compliance notices become real mails in Phase 5; inspections are answered by the Usher in Phase 10; meeting-scoped policies get their meeting in Phase 8.

---

## Phase 5: Desk station, with first-person hands and the opening hand-off (2026-12-24) · DONE

**Scope changes, at your request ("Phase 5 Onward"):**
- the first-person office hands and the comic hand-off moved here from Phase 7;
- animation is built together with each system, not afterwards.

**Built: systems**
- **Seated start.**
  - `Seat`; the `SEATED` state in `OfficePlayer` (look clamped to ±110° yaw and -60°/+40° pitch; Space stands).
  - Sitting and standing are actions (`player.seat`). The shift starts in `seat.desk_0447`, and the sit is recorded.
  - `OfficeWorld.start_seated` (false in the walk and core suites, so their spawn checks are unchanged).
- **Desk station.**
  - `DeskStation` is built in code from `office.glb` kit pieces, at the comic's `OfficeSet._employee_desk` offsets.
  - Its objects: monitor, keyboard, mouse, lamp, mug, badge 0447, notepad, drawer (the access card), desk tray (`rcpt.desk_tray`, id kept), chair.
  - Desk objects use `DeskProp`; `Terminal` sits you down if needed, then focuses.
- **Workstation.**
  - A SubViewport UI that *is* the monitor's screen texture. Focus mode draws the same texture large and forwards input to it with `push_input`; a software cursor is drawn in the UI.
  - Apps, installed as they are needed (an app arrives with its first item):
    - Mail and Files from the start;
    - Assignments with the first task mail;
    - Policy Viewer with the first policy mail;
    - Calendar with the first invite;
    - Work log.
  - Reference lookup in the Policy Viewer.
  - `settle: desk` tasks are reported from Assignments (reply fields).
- **`MailService`** (`src/office/comms/mail_service.gd`):
  - delivery by time, by condition or by event;
  - `pre_read` mail (the URGENT thread at 22:51);
  - stamps that differ from the arrival time;
  - revisions that keep the earlier text ("Show earlier version");
  - computed badges: AMENDED / SUPERSEDED / REVOKED / EDITED;
  - generated mail (compliance notices now arrive as mail).
- **`Calendar`:** invites, reminders (-10 and -3 minutes), `accepted_by`, attendance at start + grace (ATTENDED or MISSED with `on_missed`), and the `attend` objective.
- **Phone field kit** (`OfficePhone`, held in the left hand). Tabs:
  - PINNED: requirements word for word, with the deadline;
  - CALENDAR;
  - CHECK: photograph a notice, then check it against the register (ACTIVE / SUPERSEDED by X / REVOKED by X / not in the register / "no reference");
  - INBOX: headers only;
  - LOG.
- **Return beat:** `counter.desk_returns` is incremented on sitting back down after an absence. `mail.return_note` arrives then, stamped earlier than you left.
- **The opening, seated:**
  - the timesheet tutorial: "Before you go :)" at 23:01, about 12 s after control;
  - TS-2300 as `settle_early`, finished at the manager's tray at Desk 3B, with an automatic confirmation mail;
  - the extra "PRESENT · 04:47" page, which prints *under* the timesheet.
- **The comic hand-off:**
  - `config/prologue_shift.json` (p01–p05, then the `p05_desk` panel; generated by `tools/office/opening.py`);
  - `Prologue.play(..., handoff)` with `PanelSequence.handoff_on_replay`;
  - the last panel's camera is the seated eye in the desk's frame. The original prologue is untouched.

**Built: animations** (real interpolation, not state flips):

| What | Motion | Duration |
|---|---|---|
| Sit / stand | the body eases between `stand_position` and `sit_position`; the chair rolls out and back in | 0.5 s |
| Camera | seated lean; exhaustion slump; head bob scaled by fatigue (0 at 23:00, about 0.35 at 01:00, 1 at 04:44) | continuous |
| Hands (`OfficeHands` on `FpRig`, spring targets) | stances: lowered / carry / inspect / phone / desk / work | spring |
| Hands: reaches | press 0.24, push 0.32, grab 0.30, place 0.30 (×1 + 0.15·fatigue) | 0.24–0.37 s |
| Hands: typing | key taps follow the pressed key's column; mouse clicks; the physical mouse moves with the cursor | 0.11 s per tap |
| Hands: gestures | rub eyes 1.15 s, forehead 1.1 s; only when idle; cancelled by any input | ≤ 1.2 s |
| Drink | cup to the mouth, head tips back, cup put back. The drink registers at the press | 1.45 s (non-blocking routine action, not an emotional gesture) |
| Monitor | wakes with a lock-screen fade; sleeps after 90 s; screen glow light; notification toast slides in with a chime | 0.15–0.35 s |
| Drawer | slides out and back; its contents move with it | 0.3 s |
| Lamp | eases off and on | short |
| Printer | sheets emerge paced by job progress; the display counts "PRINTING n/N"; hum and body tremble; real paper appears only when the job is done | job length |
| Phone | raise and lower; buzzes on new mail while standing | 0.25 s |
| Paper | raised to read; the hold-E reader overlay | spring |

The mouse sensitivity never changes; this is tested. Every action registers at the key press, and no animation blocks input.

**State-only, not animated:** reading, pinning and accepting (UI changes); taking the access card (the hand reaches, the card disappears); mail badges.

**Verified:**
- `tests/office_desk_test` (105 checks):
  - seated start; stand and sit timing; focus and input forwarding; mail delivery, toast, unread, progressive apps, badges and revisions;
  - an authoritative-render test (Policy Viewer text equals the content, with its state and chain);
  - Assignments word for word; calendar reminders, MISSED and ATTENDED; the phone (raise, PINNED, INBOX, photograph, check);
  - drawer, lamp and mug; the tutorial, its extra page and the return beat; printer animation pacing;
  - the timing rules; exhaustion; save/load at the desk; the opening's match-cut camera;
  - **the PLAN acceptance path:** read OPS-1215, POL-0117 and the invite at the desk, pin, stand up, play OPS-1215 in the field with the phone (COMPLETE, no violation). A printed copy keeps its content after the mail is edited; the phone's check reports POL-0098 SUPERSEDED by POL-0117.
- The other office suites are unchanged and green (smoke, walk, core, task, policy).
- `tools/test.sh all`: 27 suites, 0 failures. The m6 and office_core suites print an expected JSON parse error from their deliberate corrupt-save tests.
- Real launches via `tools/menu_flow.tscn`:
  - `intent=endless`: the runner plays;
  - `intent=shift`: the opening comic plays.
- Screenshots (`spike/office_desk_shots`, `spike/office_opening_shots`): seated hands; the focus view with both hands on keyboard and mouse; typing; drinking; the eye-rub; the printer counting sheets; carrying; reading; the crisp phone; every app; the open drawer; the hand-off.

**Departures from the plan sketch, on purpose:**
- **No Forms app:** desk replies live in Assignments.
- **No separate `office_comms_test`:** its cases are in `office_desk_test`.
- **No `EncounterRunner` stub:** the Calendar handles attendance directly. The runner arrives with meetings in Phase 8.
- **No scenes for the desk station and phone:** both are built in code; no `desk_station.tscn`.
- **`HandsPresenter` replaced by `OfficeHands`.**
- **Announcements:** only the existing HUD `announce` effect; the PA voice and subtitle wait for `AudioDirector` in Phase 7.
- **"Relaxed clock":** the engine parameter exists (`clock.relaxed_scale`), but there is no settings toggle yet (Phase 12).
- **Crisp text:** checked at 1280×720 only.
- **Paper text in hand:** readable through the hold-E reader only.

**Open:**
- colleague, NPC and Usher animation (Phases 8 and 10);
- the employee's reflection (Phase 7);
- tremor at Low/Critical composure (the parameter exists; it is driven in Phase 9).

---

## Phase 6: GATE, the greybox paper slice (2026-12-24) · BUILD READY, AWAITING YOUR PLAYTEST

Phase 5 was committed as `8aac4eb`.

**Built (content plus the audit):**
- **The 204 meeting:** `ev.conf_204_meeting` makes `room.conf_204` occupied from 00:20 to 01:20. Before 00:34, POL-0098 means hand delivery inside 204; from 00:34, POL-0117 means its external tray (the method changes mid-assignment). New `Occupancy` node: six grey seated stand-ins visible through 204's glass while the room is occupied (replaced by colleagues in Phase 8).
- **TMP-0051:** a Facilities mail at 00:40 issues the rule (no hurrying in Corridor A; expires by itself at 00:55) and puts a PA line on the HUD.
  - The HUD now shows every `announce` effect as a PA subtitle; until now nothing listened for them.
- **The 01:15 audit mail** (`ev.audit_0115` → effect `audit_mail` → `MailService.audit_text`), generated from the ledgers in plain words:
  - WORK: the performance ledger;
  - COMPLIANCE: what you did, where, and the rule with its text;
  - a findings count.
  - It is a `when` event, so it comes after the 01:15 task audit of the same minute.
  - Compliance entries now record the action's `target` (receptacle, printer or room) for these words.
- **`--from=HH:MM`:** starts the shift at that time, seated, without the opening (gate part 2: `-- --from=00:12`).
- **HUD refusals:** never shown as a raw code (`not_seated` leaked during a dev restart); standing up when the state already says standing just stands.
- **Playtest kit:** `docs/office/playtest_gate.md` (launch, controls, what is not told, observer checklist, the criteria); `docs/office/gate_report.md` (template, status AWAITING PLAYTEST).

**Verified:**
- `tests/office_paper_slice_test` (27 checks). Golden audits, exact text, through the real OfficeMain:
  - perfect;
  - late;
  - wrong count;
  - wrong printer (FAC-022);
  - entered 204 (POL-0117 §a, an inspection requested);
  - followed the forged note (§a and §b; the note's words are not in the audit);
  - missed the meeting;
  - hurried on the wet floor (TMP-0051), with nothing recorded outside 00:40–00:55;
  - determinism.
- Gate content: the 204 state and stand-ins; the TMP mail, rule, PA line and expiry; no audit before 01:15.
- Screenshots (`spike/office_gate_shots`): 204 occupied through the glass; the PA line; the audit mail on the monitor.
- Real launch with `-- --from=00:12` via the menu: seated at 00:12, no comic.

**Not done, deliberately:** the gate itself. It needs you to play (PLAN: at least 3 plays, ideally 1–2 cold players). Phase 7 waits for a **GO** in `gate_report.md`.

**Known for the playtest:**
- the 204 sign always says MEETING IN PROGRESS, even before 00:20;
- the stand-ins have no collision;
- part 1 has no content between the return beat and 00:12 (quit there).

---

## Gate playtest fixes and visual pass (2026-12-24) · the Phase 6 gate is still AWAITING YOUR PLAYTEST

### A. Generated-mail script error (commit `f8fd8f5`)

**Root cause:** `MailService.mark_read()` read `effects_on_open` from the authored content (`defs[id]`). Generated mail (compliance notices, the 01:15 audit) lives in `WorldState.mail_gen` and has no content entry. Opening one raised a script error part-way through the `read_mail` action.

**Fix:** a lookup with a fallback; generated mail has no open effects. Authored mail is unchanged.

**Tests:**
- generated mail is opened through the real inbox button (the playtest path);
- no script error (the new `tests/support/error_counter.gd` `Logger`); read state and time; the text on screen;
- authored mail still reads.

Both suites fail on the old code and pass on the fixed code.

### B. Visual pass: greybox props replaced by modelled, textured assets

This is not Phase 7: no lighting, audio or room-shell work, and the layout is the same.

**Pipeline:** the existing scripted Blender toolchain.
- `tools/art/make_office_textures.py`: a 4×4 PBR atlas `office_props` (2048 px; albedo / normal / ORM). Muted palette: walnut, aged beige laminate, office-grey powder coat, charcoal plastic, brushed steel, olive and charcoal fabric, rubber, institutional green enamel, restrained red, cardboard, paper, screen glass, LED, door veneer, label card.
- `tools/art/build_office_props.py` → `assets/models/office_props.glb` (38 pieces, soft-edged geometry).
- `OfficeProps` loads them with the same character shader as everything else.
- `office.glb` (the comic's kit) is untouched, so the prologue keeps its look.
- `meshlib.tube` gained an optional `phase` (default unchanged) to keep UV seams off face centres.

**Replaced:**

| Before | After |
|---|---|
| Employee desk (kit pieces) | `WorkDesk`: laminate top with edge band, panel end, pedestal with drawers, pulls, label holders, modesty panel, grommet |
| | the **animated drawer** is a hollow `DeskDrawer`, flush with the pedestal; the access card lies on its floor |
| | `Monitor24`, `Keyboard104` (same footprint), `Mouse` and `MousePad` |
| | `DeskLamp2` (the warm spot light sits in its shade), `Mug2` |
| | `TentCard`, `IDBadge`, `AccessCard` |
| | new dressing: `DeskPhone`, `PenCup`, `Stapler`, `Folders` |
| Employee chair (kit) | `TaskChair`: olive, his alone; five-star base with casters, gas lift, height lever, arms. It still rolls on sit and stand |
| Colleague desks (blocks) | `ColleagueDesk` ×4, `ManagerDesk` (Desk 3B, centre clear for its tray), each with a `TaskChairChar` |
| Trays (boxes) | `LetterTray` (desk), `LetterTrayChar` (Desk 3B), red `DeliveryTray` on a green `DeliveryStand` (Room 204), steel `ArchiveTray` A–E with label cards |
| | chosen by tag; ids and tags unchanged |
| Paper (one stretched slab) | one modelled stapled report per copy (`ReportStack`, 4.2 mm), slightly askew, resting on the tray floor; deep trays portrait, shallow landscape |
| Printers (boxes) | `Copier`: paper deck with three drawers (handles, level windows), engine body, vents, recessed output bin, exit slot, scanner lid and feeder, console with screen, keypad and status lights |
| | the display text is on the console screen |
| | the animated reports come out of the exit slot and land exactly where the bin draws that copy, so the hand-over does not jump |
| Shredder (block) | `Shredder` |
| Archive (block) | `ArchiveCounter`, 3× `ArchiveShelving` (document boxes, binders, labels), 2× `FilingCabinet` |
| Conference rooms (blocks) | `ConfTable32` / `ConfTable40`, `MeetingChair` ×13, `Projector`, `ProjScreen` (307) |
| Doors (boxes) | `DoorLeaf` (veneer, steel kick plates, lever on the free edge, hinges) and `DoorFrame` (green, round each opening) |
| Kitchenette vending (block) | the existing kit `Vending` + `VendingGlass` (reused) |
| Corridor signs | `SignPlate` backings behind the room plates |
| Desk pod | 2× `FilingCabinet` |

**Gameplay preserved:**
- every collision box, aim box, id and tag is unchanged; greybox blocks keep their size when they show a model;
- the door handle's aim box still spans the leaf;
- the only positional changes:
  - the Room 204 table receptacle moved 2.5 cm down, so paper rests on the table top;
  - the printer's output bin, panel and display moved onto the model;
- new chairs have small collision boxes placed clear of every route, tray and door used by the slice;
- task, policy, event, content and movement code are untouched.

**Verified:**
- `tools/test.sh all`: 28 suites. One full run had a timing blip in the runner's m2 suite (chunk build 61.7 ms under load; 9.7 ms on rerun, and no runner code changed).
- The runner launches and plays.
- Screenshots of the seven requested views, before and after, plus close-ups: `docs/office/art/before_after.jpg`, `docs/office/art/closeups.jpg` (`spike/office_art_shots`).
- **Performance** (`spike/office_perf`, Radeon Pro 5500M, all viewports):

| Measure | Before (`f8fd8f5`) | After |
|---|---|---|
| GPU time per frame | 9.3–10.7 ms | 10.5–11.7 ms |
| Draw calls | 40–131 | 38–137 |
| Triangles | 1k–10k | 18k–68k |
| CPU | ~0.4 ms | ~0.4 ms |

60 fps (vsync) held in both, except one view that sampled below 60 fps in both builds.

**Still placeholder, or not done:**
- the meeting stand-ins (grey capsules: the colleagues are Phase 8);
- room shells, ceilings and lights (Phase 7 lighting pass);
- the Notepad and the bin are reused kit pieces;
- the notices are paper planes (already textured);
- the NOW SERVING board;
- no door vision panels, no wall-mounted noticeboards;
- the comic's prologue desk is the older kit desk, so the match cut lands on a more detailed desk (same footprint and positions).

---

## Task completion feedback (2026-12-24) · gate iteration 2 (from the first playtest: "I couldn't tell whether the task was completed")

The gate build you played is tagged `gate6-build1`.

**Status model:** `src/office/work/task_status.gd`, derived only from the task engine's state and never stored.
- WAITING
- NOT STARTED
- IN PROGRESS
- REQUIREMENTS MET
  - world task: "awaiting final audit at HH:MM";
  - desk task: "report it at your desk"; the physical work is done, the submission is not;
- SUBMITTED
- COMPLETED / COMPLETED LATE / INCORRECT / FAILED (the settled outcome, final)
- CANCELLED

`settle_early` tasks go straight from IN PROGRESS to COMPLETED. Nothing ever says COMPLETED before the task engine has settled it.

**Feedback:** `Shift.task_feedback`, computed by comparing task state after every action and clock step.

- **What is said:**
  - received: "CONFERENCE ROOM 204 — DELIVERY RECEIVED: 4/4", "ARCHIVE · TRAY B — DOCUMENT RECEIVED: 1/1", "PRINTED UNDER OPS-1215: 5/5";
  - wrong quantity: "… 5/4 — 1 TOO MANY";
  - wrong version: "… N COPIES NOT COUNTED: WRONG VERSION OR JOB REFERENCE";
  - taken back: "… NOW 0/4";
  - wrong place: "ARCHIVE · TRAY C — NOT PART OF OPS-1215. IT COUNTS: …";
  - status changes:
    - REQUIREMENTS MET / NO LONGER MET;
    - COMPLETED;
    - COMPLETED LATE (done …, deadline …);
    - INCORRECT, naming the unmet lines;
    - FAILED, with the reason.
- **Where it appears:** short lines at the lower left of the HUD (6 s, at most three), each with a quiet sound by tone: paper settling, a ding, a chime, a flat tone for problems.
- **Silent after a start or a load.**

**Cards:** `TaskStatus.card` gives the same words on the phone (PINNED, status first) and at the desk (Assignments). It shows:
- each requirement as have/want, with wrong copies;
- the deadline (met or missed, with the time it was done, or minutes left);
- policy violations;
- STATUS and what happens next.

**Supporting changes:**
- **Violations linked to assignments:** each compliance entry records the active tasks its action concerned (the document handled, or the destination entered or delivered to), at the time.
- **Review mail:** tasks with `"review": true` (OPS-1215) get a generated "PERFORMANCE REVIEW — OPS-1215" when they settle: requested, recorded, deadline, policy, outcome. Policy findings never change the work outcome.
- **Printer:** the display keeps "JOB COMPLETE 5/5 · OPS-1215 · READY" after a job.

**Deliberate change:** the desk's Assignments app used to show no progress, by design. It now shows the status card, as your brief requires. The desk test was updated to match.

**Tests:** `tests/office_feedback_test` (31 checks) covers the brief's 12 cases through the real game, and checks every line said against the authoritative status at that moment. The golden audits in `office_paper_slice` are unchanged and pass.

**Phase 6 acceptance scenarios:** unchanged. The gate content and audit text are the same; the new feedback is the gate fix being tested in the next play.

---

## Meeting attendees: modelled, textured, animated (2026-12-24)

The clay capsules in Room 204 are replaced by six seated office workers: original people, with no lore implied.

**Pipeline:** the project's scripted toolchain, extended.
- `tools/art/attendee_cast.py`: the cast, shared by mesh and paint so the paint lands on the features.
  - Faces are `facelib` parameters: skull, jaw, nose, sockets, brow, cheeks, mouth width and smile, eye spacing.
  - Each attendee also has a skin tone, iris, under-eye shadow, stubble, lines, hair, clothing layers and a seated pose.
- `tools/art/make_attendee_textures.py`: one 1024 face texture each (skin with pores and uneven tone, lips, brows, under-eye, stubble, fine lines, painted hairline, an eye strip with iris and catchlight). Plus the 2048 `attendee_body` atlas:
  - shirts, blazer, cardigan, knit sweater, tweed jacket, trousers, skirt and shoes, with weave, knit and fold shading;
  - three skin tones;
  - tie, lanyard and ID card.
- `tools/art/build_attendees.py` → `assets/models/attendees.glb`:
  - one armature per attendee, with the same bone names (root, hips, spine, chest, neck, head, eye.L/R, lid.L/R, clavicle/upper arm/forearm/hand ×2, thigh/shin/foot ×2);
  - built seated (hips on a 0.50 m seat, forearms on a 0.74 m table);
  - layered clothing (an open jacket over a shirt front), tie, lanyard and card, hands from the shared `handlib`, separate eyeballs and upper lids, ears, a hair shell per style.
  - About 11k triangles per attendee.

| Attendee | Badge | Look | Behaviour |
|---|---|---|---|
| Manager | VARGA · 0118 | white shirt, tie | upright; rare blinks; eyes on you exactly |
| Tired | OKONJO · 0392 | blue shirt, rolled sleeves, loosened tie | stubble, bruised eyes; slumped; heavy slow blinks |
| Smiling | PELL · 0251 | cardigan, skirt | a fixed wide smile; almost never blinks |
| Silent | no badge | navy blazer | head lowered, hands folded; now and then the head comes up and turns to you, the body does not |
| Familiar | 0446 (name worn away) | grey sweater | looks at you as if you have met |
| Unidentified | badge turned face-down | brown jacket | eyes set too wide, no eyebrows, too-smooth skin; never blinks; perfectly still while you look at it, slowly turns to you while you don't |

**Animation:** `src/office/people/attendee.gd`, procedural, on the shared rig.
- breathing;
- slow posture shifts;
- slump and lowered head;
- gaze: neck 40% and head 60%, clamped, speed per attendee;
- eyes aimed at the target (exactly, or a little behind);
- blinks on the lids;
- note-taking (right forearm);
- the arms stay on the table when the chest moves.
- It skips all work while the room is empty.

**The meeting:** `src/office/world/occupancy.gd`.
- Attendees are seated at the 204 chairs facing the table; the head of the table faces along it. The others attend to the manager.
- **Group moments:**
  - you walk in: a beat later every head turns to you at once, fast, holds, then goes back;
  - a rare simultaneous freeze;
  - a shared blink;
  - the unidentified attendee's observed stillness.
- **Looking:** `AttendeeInfo` (id `npc.att_<who>`) shows the badge and one observation; nothing is recorded.

**Badge numbers are placeholders for you to confirm.** "0446" sits next to 0445 (the ticket) and 0447 (the employee) on purpose, but it carries no lore yet.

**Tests:** `tests/office_meeting_test` (17 checks).
- They cover presence with the meeting, six distinct people and seated heights.
- Hands rest on the table top (0.767–0.79 m against 0.74 m).
- They also check facing, blinks, breathing, the coordinated turn (every head toward you), freeze and resume, and what looking shows.
- `office_walk` now accepts the `npc.` prefix, which `conventions.md` already lists.

**Performance:** GPU 9.5–11.8 ms across all views with the meeting on; the meeting view is 11.4 ms. CPU is under 0.7 ms.

**Screenshots:** `docs/office/art/meeting.jpg`, captured in the real build: six at the table, five face close-ups, the normal meeting, the coordinated turn, the view through the glass, walking in.

**Honest limits:**
- **Faces:** stylised realism under the game's ink-and-halftone pass. Features are outlined, so faces read more illustrated than photographic. Further sculpting and paint can push them; that is a matter of taste for you to judge in play.
- **Mouths:** no lip movement or speech animation yet.
- **Hands:** fixed resting poses (flat, holding a pen, folded); no finger animation.
- **Interaction:** no document hand-out to individual attendees yet; meeting gameplay is Phase 8.

---

## Expansion E1: two floors and the lifts (2026-12-24) · branch `office-floors`, NOT merged (the gate build stays on `office-core`)

Design, audit, layout, specification, roadmap and scope: `docs/office/expansion_floors.md`. Disagreements with the brief, explained there:
- Conference Room 307 stays on Floor 1 for now (the gate uses it);
- two lifts, passenger and service, so the transport policy is a method choice.

**Built:**
- **Floors in data:**
  - `Room.floor_no`, registered in places;
  - facts `room.<id>.floor` and `player.floor`;
  - both floors in one scene, Floor 2 4 m up;
  - only the floor you are on is drawn: it switches by height, mid-ride, before the doors open.
- **The lifts:** `src/office/world/elevator.gd`, `lift_control.gd`. Lift A (passenger) and the service lift, each with:
  - a shaft;
  - a car that really travels and carries you;
  - car and landing doors that never close on you;
  - call buttons that light, landing and car indicators (▲/▼, floor);
  - an occupancy display, a button panel (wheel to choose a floor), a cabin light that dips on departure;
  - sounds: motor, ding, clicks.
  - **State:** `WorldState.lifts`, saved; restored with a rider inside.
  - **Verbs:** `call_lift` and `ride`, policy-judged.
- **Policies** (content):

| Ref | Rule | Enforcement |
|---|---|---|
| FAC-031 | Floor 2 needs the access card from your desk drawer | lock, with the reason |
| SEC-014 | confidential paper travels only in the service lift | notice; recorded against the assignment |
| ELV-002 | no passenger lift for staff after 03:00 | lock |

  - PolicyEngine: verbs `ride`/`call_lift`, `via` key `lift_tag`, ride normalisation (the lift's tags, the destination lobby in the action's rooms, the classification of what you carry).
- **Floor 2** (warmer light, aged wallpaper, darker carpet: the same building, more formal):
  - `room.lobby_2`;
  - `room.corridor_b`;
  - `room.hr` (desks, cabinets, intake counter and tray);
  - `room.mgmt`;
  - `room.boardroom` (table and eight chairs);
  - `room.records` (shelving, cabinets, counter);
  - floor signs, a directory in each lobby, room plates, a direction sign, FAC-031 and SEC-014 notices.
- **Floor 1:** a lift lobby (`room.lobby_1`) off Corridor A.
- **Cross-floor assignment HR-0120** (mail at 01:20):
  - print the attendance query form;
  - deliver it to HR on Floor 2;
  - fetch the confidential personnel summary from Records;
  - file it in your desk tray.
  - It gets the status card, work lines and review like any assignment.
- **Anomalies** (`content/lifts.json`, rare, once each, deterministic):
  - the indicator briefly shows an unlisted 3;
  - the service lift's occupancy display reads 2.
- **Support changes:**
  - `world.gdshader` gains `tint` and `floor_y` (defaults unchanged for every existing surface, the runner included);
  - `Room.light_color`.

**Tests:**
- `tests/office_floors_test` (39 checks, real physics):
  - call, doors and entering;
  - FAC-031 refusal, then the ride;
  - the car carrying you, arrival, indicators;
  - papers and tasks unchanged by the ride;
  - exiting onto Floor 2;
  - a policy issued upstairs;
  - the HR delivery;
  - save/load on Floor 2;
  - SEC-014 passenger versus service, linked to HR-0120;
  - the return down;
  - HR-0120 completed at its audit;
  - ELV-002;
  - the doorway safety;
  - the anomalies.
- **Updated for the bigger map:** `office_walk` (14 rooms; the wall probe moved off the new lobby opening) and `office_policy` (8 policies).
- **Full run:** 30 of 31 suites green; the runner's m2 timing check failed once under load and passes on rerun.
- **Screenshots:** `docs/office/art/floors.jpg`.

**Performance:** GPU 10.9–12.9 ms per view, after hiding the floor you are not on (before that the Corridor A view drew Floor 2 overhead: 167k → 95k triangles). The machine was busy during these runs; frame rates are noisy.

**Not built ([proposed] in the design doc):**
- the phone directory tab;
- stairwell and FAC-099;
- ELV-004 (management passenger);
- Records gameplay and 0447 history;
- the Boardroom meeting;
- the Phase 7 environment pass;
- more anomalies;
- `content/lifts.json` is not yet validated by ContentDB.

---

## T0: lift and floors integrated into the gate build (2026-12-25)

After the Phase 6 GO (`3cf0e21`, tagged `gate6-pass`), `office-floors` (E1: two floors, the lifts, Floor 2 administration, HR-0120) was merged into `office-core`. It was integrated deliberately, not merged blindly:
- the merge was tried with `--no-commit` first;
- the only conflict (`shift.gd`) was two independent sections, the gate fixes' "wait at the desk" and the lift functions, and both were kept;
- the greybox scene was regenerated from the merged `greybox.py` rather than taken from an automatic merge of generated output.

**Verified:** `tools/test.sh all` passes 31 suites, 0 failures, including `office_floors` (39 checks); the runner launches and plays.

**Interactions checked by those suites:**
- SEC-014 compliance mail is now a record ("no action needed");
- HR-0120 gets the carry hint, deadline warnings and the unreferenced-print line like any assignment;
- the POL-0098 notice and the coat coexist with the new lobby.

---

## T1: task model and Notification Center (2026-12-25)

**Objective types** (`task_engine.gd`):
- `state` {when, label}: a world fact holds;
- `inspect` {target, label}: you checked that object, through the new `inspect` action;
- `send` {doc, version, to}: sent through Files. **The last version sent counts**: a wrong send can be put right, since nobody can unsend an email.

**New actions** (`shift.gd`):
- `inspect`;
- `send_file`;
- `switch` (room lights, a projector: `room.<id>.<key>`);
- `decline_invite`.

**New facts:**
- `place.<id>.copies` (paper at a receptacle);
- `mtg.<id>.response`.

**Departments** (`narrative.json` "departments") are named destinations: Legal, HR, Facilities.

**States** (`task_status.gd`):
- **NEW:** an assignment's mail is unread and nothing has been done; opening the mail opens it.
- **REQUIRES CORRECTION:** see the correction loop below.

**The correction loop:** desk reports are validated against the world when submitted.
- A failing report is **rejected with the exact failing lines** and stays open: fix it and submit again before the audit.
- Never corrected means INCORRECT at the audit.
- `"correctable": false` opts out.

**Calendar:**
- decline: a declined meeting is never "missed";
- `track: false` meetings are scheduling-only, with no attendance check.

**Notification Center:** `Shift.notify` keeps every routine notice in `WorldState.notifications` (saved, last 80).
- **Categories:** assignment, progress, accepted, correction, deadline, policy, record, warning, outcome.
- **Where they appear:**
  - every work line;
  - a new assignment;
  - a rejection;
  - a policy coming into force, superseded, revoked or expired;
  - a compliance record.
- **Presentation:**
  - the HUD shows work lines as before, plus a top-right **card** for new assignments and policy updates;
  - the desk has a **Notifications** app, with history colour-coded by category;
  - the phone's **LOG** tab is now the Notification Center.
- **Horror never uses this channel.**

**Desk report form:** one row per answer; choices use option pickers; the button reads "Submit report". Files gets **Details** (a version's fields) and **Send to …** (where an assignment needs it); paper-only documents are hidden.

**Tests:** `tests/office_t1_test` (22 checks):
- the three new objective types;
- the correction loop (reject, correct, accept; INCORRECT if never corrected);
- notifications by category, the HUD card, the phone LOG, the desk app;
- save/load of rejections, inspections, sends and notifications;
- policy and record notices;
- decline;
- deadline warnings as their own category.

**Behaviour changes, updated in existing tests:**
- a wrong desk report now enters correction instead of being settled INCORRECT at once (`office_task`);
- a just-assigned mail task starts as NEW (`office_feedback`).

## 2026-12-25 — T2: the approved first batch (five assignments)

None of the five contains a supernatural event; LEG-2345's v4 is credited to "Workstation 0447" and nothing more. They are scheduled outside 00:12–01:15, so the Phase 6 golden audits are unchanged.

| Ref | Time | What the player does | How it is checked |
|---|---|---|---|
| ATT-2330 Verify attendance | 23:30 (part 1) | walk to five workstations, check each (screen shows LOGGED IN · name or nothing), report Present/Absent at the desk | 5 inspect + 5 answers vs the room; desk report with correction loop; audit 00:05 |
| LEG-2345 Spot the current version | 23:45 (part 1) | Files → Details: v4 is newest but NOT APPROVED; send v3 to Legal | last version sent counts; a wrong send says "needs v3" |
| CAL-0130 Calendar conflict | 01:30 | three 3:00 AM invites, one already "accepted by you · 02:58"; accept the review, decline the others | meeting responses; scheduling-only (never "missed") |
| FAC-0200 Prepare Conference 307 | 02:00 | print 7 agendas (FAC-0200), lay ONE at each of the 7 places, switch the projector on | per-place copy counts; projector state |
| SEC-0230 Security walk | 02:30 | switch off lights in Copy Room, Archive, Kitchenette, 204; check the fire panel; report | room light states + inspect; what is still wrong is returned by name |

**World pieces:** `Switch` (wall switches, LED; lights default on, other keys default off), `Inspectable` (workstations, fire panel), `StateLamp` (projector light on the screen); `Room` hides its lights when `room.<id>.lights` is false (visibly dark). Seven agenda places in 307. Calendar shows your response with Accept/Decline.

**Tests:** `tests/office_t2_test` (28 checks): each assignment done right, a wrong attempt and its feedback, the correction loops (ATT, SEC), failure at audit, save/load mid-correction. `office_task` scene cross-check accepts inspect targets and departments; `office_feedback` FIX 7 starts at 00:11 (the next mail after 00:00 changed). Screenshots: `spike/office_t2_shots`.

**Fixed during T2:** the projector switch defaulted to "on" like the lights, so the first press turned it off.

## 2026-12-25 — H1: horror infrastructure (no gate)

**Built:** `HorrorDirector` (engine, `src/office/horror/`): ambient beats from `content/beats/*.json` (hum_drop, corridor_dim, pod_flicker) chosen deterministically (seeded, saved) and only when the player is not busy (workstation, reading, phone, meeting, a sequence) with a minimum gap and an hourly cap (`content/horror.json`: first after 23:40, 900 s gap, 2/hour; ≈9 per night). Beats may not change tasks (validator rejects assign/deliver/policy/time effects). New effects `light_fx`, `hum`, `sequence`. `SequenceRunner` plays a scripted sequence (fade, teleport, line, sound) with a lock counter and a hard 30 s cap, so control is always released (abort, shift end, freed node). `AudioDirector` computes the room hum bed (dB) and silences it when the hum is "missing". Switch off with `--nohorror`.

**Tests:** `tests/office_h1_test` (content, determinism, rarity, busy gating, save/restore equivalence, expiry, light-fx shape, audio bed, sequence always releases control).

**Honest note:** audio and light flicker are verified by numbers only; nobody has heard or seen them yet.

## 2026-12-25 — H2: Clocking Out (GATE: needs a human playtest)

**Built:** `content/exit.json` is an ordered checklist, each item with a stated `why` and three escalating tones (polite 1–2 attempts, procedural 3–5, concerned 6+; variants rotate): finish open work, leave company paper, lodge a request at the Security desk, wait ~10 min for the supervisor's reply (mail + approval), clock out at the Time Clock, and finally exit processing (staffed from 04:47). The last one is deliberately unreachable (the clock stalls at 04:44): at the revolving door all earlier items pass and the door TURNS you back to Reception with a calm announcement. `exit.cleared` is only a placeholder for H9. New Reception room (15 rooms) with Revolving Door, Time Clock, Security desk. New work after clocking out brings the reason back.

**Tests:** `tests/office_h2_test` (checklist, tones, save/load, scene objects, HUD reason, turn-back sequence).

**The gate asks you to judge (by playing):** does it read as procedure, not padding? Do the reasons escalate believably? Are the ambient beats rare and fair? Try the door at any time.

**Regression:** all suites green except `stability` once in the full run (bot soft-lock on a runner stall seed, passes alone; runner code untouched, load-dependent flake).

## 2026-12-25 — R1: the Replay, lightweight (stages 1–3)

Never stated: your own night, repeated by something, a little later. Built on the H1 director (no chase, never while busy, never in a meeting, one sighting per 20 minutes via the `replay` group gap).

**Memory (engine, `src/office/horror/replay_engine.gd`, saved in `WorldState.replay`):** sparse breadcrumbs of where you walked (one per 1.5 m: time, position, heading, room; capped), your print jobs, your lift rides, and a log of every sighting (stage, seen or not, what of yours it replayed). Facts for beats: `replay.echo_points`, `replay.prints` (old enough), `replay.rides`, `replay.away_s`, `replay.active`, `replay.seen_<stage>`.

**The figure:** a seventh character on the attendee rig, `self`: your grey jacket and lanyard (badge 0447), an unremarkable tired face kept down, never watching you. A standing mode (legs straightened, arms hanging) for the distant stage; seated for the desk.

| Stage | Beat (window) | What you see | Exit |
|---|---|---|---|
| distant | `beat.replay_distant` (00:30–01:45) | standing on a point of YOUR route from 15–120 min ago (about 12 m away), facing the way you walked; placed only where you were not looking | seen for 1.8 s or approached within 6 m: steps on along your route (never toward you), gone when out of sight; unseen, lapses |
| desk | `beat.replay_desk` (01:00–02:30, after 3 min away) | seated at your desk, head down, typing, seen from across the floor | seen: the pod lights flicker and the chair is empty |
| printer | `beat.replay_printer` (01:45–03:30, once) | your own last job again: display `JOB COMPLETE 5/5 · OPS-1215 · USER 0447`, panel log "released 1:50 AM · user 0447"; the printer runs empty for a few seconds | LOGGED, never printed: counts for no assignment |
| lift | `beat.replay_lift` (01:45–03:30, once) | step into the lift: the button for the other floor is already lit (and chosen) | goes out when you step out or ride |

**Tests:** `tests/office_r1_test` (30 checks): breadcrumbs and echo age, distant placement on your route and out of view, seen → leaves without approaching, unseen → lapses, desk sighting and flicker exit, printer imitation counts for nothing, lift button, the 20-minute rule, busy gating, save/load. Screenshots: `spike/office_r1_shots`.

**The gate question (for the combined playtest):** do you recognise your own route?

## 2026-12-25 — T3: second batch (printer repair, phone message, sign-off round, handover) and the lift overload

None of these contains a supernatural event except the lift overload (a selected lift encounter); the handover's "incoming employee: 0447" is the only odd detail, and it is accepted either way.

| Ref | Time | What the player does | How it is checked |
|---|---|---|---|
| PRN-0305 Printer 01 out of order | 03:05 | read the code (E-23) on the display, look it up in the printer manual (binder, Copy Room shelf), open cover A, pull out the jammed sheet, close cover A, RESET, print a test page | printer state (READY) + test page printed; the printer REFUSES steps out of order, with the reason |
| MSG-0320 Take a message | 03:20 | the desk phone rings: answer (the caller's words in the reader) or miss it (voicemail in Mail); pass it on by memo at the desk | memo form: the right person and the right message; correctable |
| SGN-0335 Sign-off round | 03:35 | take the overtime form from your tray, Floor 2: HR's duty stamp, then Management's; leave it in Desk 3B's tray | initials as flags (order enforced by the stamp), filed at the tray |
| HND-0345 Shift handover | 03:45 (or at once when you lodge a departure request) | the form is pre-filled from the records when issued; check it against the night and correct it | completed / open / compliance records checked against the night at submit; correctable; filing it is an exit requirement (`req.handover`) |

**New pieces:** `CallService` (content/calls; rings, answer_call, voicemail, a call note in Mail), `DeskPhone` (rings, line lamp, the reader shows the transcript), printer faults in `Printing` (`printer_fault` effect, `service` and `print_test` verbs, `printer.<id>.*` facts), `PrinterCover` (cover A, the jammed sheet), the manual as a `Notice` with a short `face_text`, `StampPad` (`stamp` verb, stamps on the paper's content, shown when you read it), `shift.completed|open|records` facts, desk forms with `prefill` (snapshot at assignment) and `any` answers, and resubmissions that keep your last answers.

**Lift encounter (overload):** a boarding anomaly (content/lifts.json, `phase: board`, once a shift, from 02:00): the display counts 2, 3, 4, OVERLOAD, a buzzer and "Please, someone step out." The doors stay open and the car will not move (no ride is attempted, so state never disagrees with the car); step out and it is an ordinary lift. The other approved lift encounter (the button already lit) is R1's lift imitation.

**Tests:** `tests/office_t3_test` (50 checks). `office_h2` updated for the seventh requirement (the request hands you the handover). `office_desk`: the desk-stance check waits for two rendered frames (it failed on a clean R1 checkout too: a slow first frame can pass all six physics steps before any rendered one). Screenshots: `spike/office_t3_shots`.

## 2026-12-25 — R2: the Replay, stages 4–5 (presence and replacement)

Records only; nothing chases, nothing is a hidden requirement, and none of it touches the work.

| Stage | Beat (window) | What you find | Seen when |
|---|---|---|---|
| closer | `beat.replay_close` (02:30–04:40) | the distant sighting again, but closer behind you: the echo is 8 minutes old after 02:30 and 3 after 03:30 (15 before) | as R1 |
| presence | `beat.replay_paper` (02:30–03:40, once, while you are away from your desk) | a copy of a paper you printed earlier in your desk tray, with a routing slip "From 0447 · 2:35 AM · For your file." Real paper (conserved) that counts for nothing: never a document an open assignment needs | you read it |
| replacement | `beat.replay_signin` (03:30–04:40, once, while you are not in Reception) | the sign-in book on the Security desk has you twice: 10:58 PM 0447 EMPLOYEE, then 0447 VISITOR, host: Operations. The time clock's face reads 0447 · VISITOR. Clocking out still works | you read the book |

**New pieces:** `SignInBook` (Security desk, reads from state), `ReplayEngine.min_age`, the paper candidate rule, routing slips on paper (shown when you read it), facts `replay.paper_ok` and `replay.replaced`.

**Tests:** `tests/office_r2_test` (17 checks). Screenshots: `spike/office_r2_shots`.

## 2026-12-25 — H3: The Paperwork (no gate; started during the combined playtest)

Documents carry words. Read closely, the night's routine paperwork is your own offboarding; nothing in it is ever needed to finish an assignment.

**Pages:** a document version may have `text` (pages `{n, title, body}`), validated (numbered in order, within the page count), frozen on the paper at print like the fields, read page by page when you hold E on paper you carry (A/D, arrows or the wheel turn pages; the cover first), and shown on screen in Files → Details.

**The arc (re-authored documents):**

| Document | What a reader finds |
|---|---|
| Timesheet (TS-2300) | IN 10:58 PM, OUT —; your signature |
| Attendance record (the unasked page) | PRESENT · 04:47, no departure recorded |
| Q4 report | v2 page 9: "No changes this quarter." v3 page 9: desk 0447, VACATED, effective tonight 04:47; page 15: "Do not circulate page 9 to the employee concerned." |
| Attendance query (HR-0120) | why were you on the premises at 04:47 on 14 November, after your shift was closed? |
| Personnel summary | start date 14 November; "Reads everything."; file CLOSED tonight 04:47, acknowledged with your signature |
| Quarter review agenda (FAC-0200) | item 4: Desk 0447, reallocation to the incoming employee |
| Hollis contract | v4 (the unapproved one, by Workstation 0447) adds Clause 11: desk 0447 transfers to the incoming party at 04:47 |
| Overtime form (SGN-0335) | hours 10:58 PM – 04:47 AM, reason: handover; already signed with your signature |

**Your signature:** drawn once with the mouse (a signature pad on the workstation) when you send your timesheet to print; kept in `WorldState.signature` (normalised strokes, capped), saved; the timesheet, the overtime form and your personnel summary carry it (a stand-in scrawl if you never drew one). The drawing is not copied into the action log.

**The Handover Notes:** in your desk drawer (E reads them; they stay): three pages "for whoever has this desk next", genuinely useful about tonight (Printer 01's steps in the printer's own order, the signed contract, the service lift, the phone, policies, the request and the handover) and a few lines that are not ("If you see someone at your desk, do not go straight back to it.", "Don't read the second line in the sign-in book.", "Nothing happens at 4:47. That is the point."), signed "— 0447, 14 November" in your own hand.

**Tests:** `tests/office_h3_test` (32 checks): pages validate and freeze, the reader turns pages, Files shows them, the arc's facts, the canon (0447 never 0445), the signature drawn once (pad, verb, save/load, stand-in), presigned papers, the notes (drawer-only, last page signed), and no task objective depends on reading. Screenshots: `spike/office_h3_shots`.

**The question for a playtest (H3 has no gate):** do players who read notice the arc, and do players who skip still finish?

## 2026-12-25 — Combined playtest findings F1–F10 (docs/office/playtest_combined.md)

Fixed: F9 (never trapped in a lift: refused rides open the doors and say why; door-open button; a shut car with you inside opens), F8 (HR intake counter clear of the door; every door walked through by a test), F7 (service lift 0.17 m west, no shaft inside 204 or HR), F3 (no dead E prompt on the phone), F4 (shredded copies leave the print count: an overprint is corrected by shredding the extras; the card says so), F1 (the invite mail offers Accept / Decline and states the attendance rule), F2 (the phone calendar shows your response). Addressed: F6 (not reproduced; the printer panel always shows the queue count), F5 (Conference 307 has six attendees for the 1:00 AM sync and the 3:00 AM review, placed only while you cannot see the seats; the 1:00 sync overlaps the 204 meeting, so the same faces are in both rooms: flagged for a decision), F10 (the double in the lift: a rare boarding anomaly, edge of view only).

**Tests:** `tests/office_fixes_test` (28 checks). `office_floors` positions follow the moved service lift. `office_meeting`'s blink check now waits real time (it counted frames, so it failed when the machine was idle).

## 2026-12-25 — H4: microsleeps and desk changes (GATE: fair, not irritating)

Condition 4 (rare, fair, non-disruptive) built into every rule.

**Microsleep** (`beat.microsleep` → `seq.microsleep`): only at your own desk, after 20 s with no input (the presentation measures it; `player.idle_s`); from 01:00, at most once every 50 game minutes. The director's busy rule still applies, with one explicit exception: idle at the workstation (a beat's `allow_busy`), so never while reading, on the phone, in a sequence or a meeting. It is a sequence (the body held, control always back): the eyes close over 0.9 s, black, open. In the dark (the sequence's effects step, so only then) one desk change happens, and 90 s are lost if nothing (deadline, audit, meeting, the stall) is due within ten minutes; otherwise no time is lost. An ambient beat may never take time (validator).

**Desk diff** (`beat.desk_diff`): away from the pod for five minutes or more (from 00:30, at most once every 45 game minutes), one change is made; the desk draws it only once it is out of your sight.

**The changes** (`DeskChanges.POOL`, each once a night, chosen with the shift RNG, saved in `WorldState.desk_edits`, redrawn on load): the mug moved, the lamp off, a line on your notepad ("don't fall asleep here"), the card face down, your badge face down, the screen on another app. None touches the work (no item, task, policy or mail).

**Tests:** `tests/office_h4_test` (25 checks). Screenshots: `spike/office_h4_shots` (the desk before and after).

**The gate asks (manual playtest):** is the uncertainty fun or irritating? Tune the rate (cooldowns, the 20 s idle) from the answer.

## 2026-12-25 — H5: encounters, chosen for quality (GATE: Lights Out prototype)

| Encounter | When | What happens | Leaves behind |
|---|---|---|---|
| Hold Music (`call.hold_0117`) | 01:17, once (after the Phase 6 hour, so the golden audits stay as they are) | the desk phone rings, quietly (no notification, no call note: a horror beat never uses the work channel). "Facilities. Please hold." Hold music (synthesised) for ~9 s, "Connecting you now.", then the line opens onto your room: a lamp humming, breathing close to the mouthpiece, "Turn the lamp off." | your desk lamp clicks off (desk change `lamp_off`, via `call`). Missed: a voicemail of hold music and breathing |
| The Coat Pile (`CoatPile`, Kitchenette corner chair) | from 01:30, once, the moment a coffee you make clicks (`CoffeeMachine`, `make_coffee`) | a heap of coats you have passed all night sits up: a colleague asleep under them, eyes open: "Is it five already?" (a person's line, not the PA). They lie back down | leave the room and come back: the chair is empty, your coat is on it (and no longer on your chair) |
| The Printer Strip (`beat.printer_strip` arms it from 01:50) | once: your next print job that finishes while you are in that room | a warm continuous sheet comes out with your copies: frames of your own walk (your breadcrumbs, with times), the last "from inside the output slot, looking out. A face, very close, bent over the paper. Reading this." Reaching that page: a scan light sweeps down your view and the printers say SCANNING | a sheet that counts for nothing (no job reference; conserved) |
| The Lift That Won't Leave | the T3 overload, upgraded | stay 10 s after OVERLOAD: the doors finally close, the cabin light drops, breathing, OCCUPANCY 7; the panel works (ride anywhere); over when you arrive. Step out: the doors close in your face, OCCUPANCY 6, the landing shows it going up | nothing (no state) |
| **Lights Out (prototype only)** | only with `-- --lightsout`: at 03:00 or later, on Floor 2 | "Energy-saving mode is now in effect." Every Floor 2 room dark; your room lights while you move and clicks off 4 s after you stop; something else is on the floor, seen only as a lit room with nobody in it. Its rule: it goes to the most recent light (not to you), at 1 m/s. Caught moving in its light: lights snap off, a jolt, black | you wake at your desk 15 minutes later; what you carried is in your desk tray (not lost); a performance note. Ends when you leave Floor 2 or after 12 game minutes |

**Tests:** `tests/office_h5_test` (34 checks), and the T3 step-out check updated. Screenshots: `spike/office_h5_shots` (the Coat Pile asleep and awake).

**The gate (Lights Out):** does its rule read without a tutorial, and does it stay office horror rather than stealth or a chase? It joins the night only if you say so.

## 2026-12-25 — H7: The Statement (GATE: memorable, not cheap)

The signature sequence, once a night. **STM-0340** (HR, 03:40; or at once with a departure request): "Describe your shift in your own words." A clock-out requirement (`req.statement`, "Statement required").

**The form** (workstation, first in Assignments while open): a text field for your words; above it a grey suggestion, and Tab accepts it. The suggestions are your night, accurately, from the records (`Statement.lines`): when you came in, your first print (copies, document, job reference), places you walked, the fire panel, the phone, how often you tried to leave; then "I am writing this at my desk." and "I can hear the building."

**The sequence** (`StatementScene`; after 3 accepted suggestions, 160 characters, or 75 s of typing): the building's hum drops out; keys move under your resting hands; the text goes on by itself, "He stops typing." "He looks at the desk pod." (the view turns toward the monitors that face you, 0.6 s, your look ignored) "He stands up." (the body stands, the chair rolls, 0.8 s); the pod's monitors wake one by one with your statement on them (a cold glow), and one chair rolls at the far end of the pod; "He sits down." Control is yours: sit, or not.

**After:** the statement is filed in your name (`file_statement`; your words kept once in `WorldState.statement`), the assignment completes, the clock-out requirement is met, and suggestions never come back. The monitors keep your words for the rest of the night.

**Rules (tested):** the body is held for at most 1.5 s in all (1.4 s in practice), every hold has a timer that releases it, it happens once (flag `stm.done`), save/load safe. `office_h2` updated for the eighth requirement.

**Tests:** `tests/office_h7_test` (24 checks). Screenshots: `spike/office_h7_shots`.

**For the gate:** memorable or cheap? Known limit: from your desk only one pod monitor faces you, so the payoff reads through the glows more than the words; the greybox layout may need a monitor turned toward you.

## 2026-12-25 — H9: the ending (The Revolving Door) and the full night (GATE: a full night)

**The door, for good:** from 04:30 (the clock stalls at 04:44), with every requirement you can meet met (the last, exit processing from 04:47, never can be), the revolving door no longer gives you a reason. It turns, night air comes in (`seq.ending_turn`), and you face the lobby again: a fresh card in the clock (IN · 23:00), the PA kindly ("Good evening. Your shift begins in a moment."), every room dark but Reception, Corridor A and the desk pod, your coat back on your chair. Before 04:30 the same door still turns you back with the reason. The director stops (nothing more happens over the ending).

**The last choice (not a dialogue):**
- **sit** at your desk: "Please remain seated.", a slow fade, the card: the screen wakes with TS-2300, 11:00 PM, "It is someone's first night."
- **keep pushing the door** (three more times): the lobby's lights go out one by one toward you; the clock prints your card, PRESENT · 04:47, into your hands; black; the card.

**What the reading player gets:** the reader notes every document you turn past the cover of (`WorldState.reads`; the Handover Notes too). The card names what you read (Q4 page 9: desk 0447 VACATED; the personnel file CLOSED; PRESENT · 04:47; "Nothing happens at 4:47"), and with two or more, "Timesheets on file for desk 0447: 31. All identical." One: "the rest of the file is somewhere you did not look." None: "Whether it was the job, or the night, or something you did not read, nobody tells you." The card's one button returns to the home screen.

**Integration:** `exit.cleared` is now the real ending's start (the H2 placeholder is gone); sequence lines can be narration (`"plain": true`), not the PA.

**Tests:** `tests/office_h9_test` (24 checks): an untouched full night runs from 23:00 to the 04:44 stall with no error, ~10 beats and no lock left; golden path A (sit) and B (door) from Reception; the card's text with and without reading; the reader's note of what you read. `office_h2` updated for the ending. Screenshots: `spike/office_h9_shots`.

**The final gate (manual):** a full night, start to finish. Does the ending land? Do readers and skippers both get an ending that makes sense?

## 2026-12-25 — H8: meetings, played (the 1:00 AM quick sync)

(Asked for as "H10": the plan has no H10, so this is the one phase left, H8.)

**EncounterRunner** (`src/office/meeting/encounter_runner.gd`; PLAN 3.6): a meeting's `play` block, beats run on game time: `say`, `wait` (secs or until the start), `ask` (checked against your night: `right_fact`), `choose`, `moment` (a group moment in the room), `outcome`. State saved in `WorldState.meetings_play`; saving is refused while one runs (D13). The `answer` action replies.

**The 1:00 AM sync** (`content/meetings/sync_0100.json`): it plays only if you SIT in the free chair (`seat.307_you`, the seventh) from 00:50 to 01:12. Never sit and it is attendance only, as before, so the golden hour's audits are untouched (tested). Seated: it waits for 1:00; Varga opens ("Good. Everyone's here."), a word on Printer 01; the question, "The revised Q4 for Room 204: how many copies have you delivered?" (Four / Five / None yet / I'm not sure, checked against the copies at Room 204: right, wrong or unanswered, each a line in the audit); "Thank you, 0447." from 0446, and every head turns to you; "Any other business?": Nothing from me (closed) · Who is that, at the end of the table? (flagged: "Noted.", minuted: no such attendee) · I need to get back to my desk (excused); walk out once seated (left_early, severity 1). Four outcomes plus three answers to the question, all in the audit.

**Dialogue box** (HUD): the speaker and the line; while a question is open, numbered answers, keys 1–4.

**Fixed on the way:** `get_meta(key, null)` still logs an error in Godot 4 when the key is missing (a meeting chair has no desk); guarded with `has_meta`.

**Tests:** `tests/office_h8_test` (19 checks). Screenshot: `spike/office_h8_shots`.

**For a playtest:** is it gameplay rather than a cutscene? Note: the attendees appear only while you are not looking at their seats (F5), so at first you may be speaking into an empty room until you glance away.

**Playtest note (2026-12-25, "I can't see none" in Conference 307):** seated in the free chair, every attendee seat is in view, so "appear only while you are not looking" never let them appear. Now, if you keep watching the empty seats for 2.5 s while they are due, the room's lights dip for half a second and they are there when the lights come back (never placed in full view). Test added to `office_fixes`. (307 has people only during its meetings: 1:00–1:15 and 3:00–3:30.)

**Playtest request (2026-12-25): "when the player is not looking at the tables or the seats, make the members appear."** The "not looking" test was a 55° cone around your view (wider than the screen), so with seats all round the table you nearly had to face the wall. Now it is the screen itself: the members appear the moment none of their seats (head or chest height) is on screen. The light dip is kept only as a backup after 8 s of staring at the empty seats.

## 2026-12-26 — Tuning pass, applied (all seven)

On the user's go, the seven proposals of `tuning_report.md` are in (its section 5 has the table and the before/after counts): the departure approval always lands before 04:44 (the ending could become unreachable); ambient hum/light beats are filler; the Printer Strip arms at a fixed 01:50; the distant Replay at most twice; the sign-off round moved to 03:10 (SGN-0310, due 03:55) with a hint in the handover mail to lodge the departure request early; the cold mug points at the Kitchenette; Hold Music at 02:15. New suite `office_tuning` (20 checks).

## 2026-12-26 — Playtest: the Coat Pile sleeper; meeting lines from empty chairs

**"The sleeping watchman doesn't look natural at all: remove him or do something about him."** The sleeper (an attendee folded under ellipsoid "coats" that sat up) is gone; no body is ever shown. The corner chair now has real coats hanging on it (two over the back, one over the armrest: the coat piece only reads as a coat when it hangs). When the brew clicks, the chair creaks and swivels slowly round toward you, coats and all, a voice from under the coats says "Is it five already?", and it turns back to the wall. Leave and come back: the coats are gone and your coat is on the chair (as before). `office_h5` updated (no figure under the coats; the chair turns and returns).

**"Even when there is no one on the chair in the meeting room, the dialogue still appears."** The 1:00 sync started its lines at 1:00 whether or not its people had appeared (they appear only while none of their seats is on screen, or in a light dip after 8 s of staring). Now a played meeting holds until its people are in the room (`Occupancy` reports `Shift.present[room]`; `EncounterRunner.tick` waits, and each line then gets its full time). `office_h8`: at 1:00 with the seats in view nobody speaks; look away, they are there, and only then the meeting begins.

**Playtest (2026-12-26, later): "In 307 the meeting started and nothing happened; and they appeared while I was looking."** Seated, the meeting played (checked in the real game); standing, it never starts, and nothing said so. Now, standing in the room once it has started with its people there, Varga says once: "0447. There's a chair for you. Sit down; we're starting." (records nothing; the golden audits stay as they are). The 8-second light dip is gone (that was them appearing in view). Instead, after 3 s of you watching the empty seats, a chair creaks and paper moves behind you (positional), every 6 s; you turn, and they are seated when you turn back. "Seen" now also counts the corridor, through the doorway (line of sight within 20 m), so they no longer pop in where you can see them from outside. `office_fixes` and `office_h8` updated; `spike/meeting_repro` replays it in the real game.

## 2026-12-26 — Finalise; the runner aligned with THE SHIFT

On the user's request ("make the endless runner align with the office game... finalise the game, remove the DEV word"). Their answers: same people & world; Azrael/Malice re-cast as office voices; THE SHIFT first on the home screen.

- **Home** (`6a13c7d`): THE SHIFT is the first, focused item in every build (was dev-only, "THE SHIFT (dev)"); no "greybox" in the office caption; the per-frame GPU-profile print (left on from the art spike) is off.
- **Voices** (`584a1d9`): Azrael → **OPERATIONS** (curt memo voice), Malice → **FACILITIES** (the building's voice; calls you 0447). Ids unchanged; `Companions.display_name` everywhere a name is read; ~40 lines re-toned. No dev wording on player screens (runner start, the Counter).
- **People and walls** (`b3680c0`): `CastHead` puts the office cast's faces on the runner's people (re-baked into the runner rig's rest space, so clips, wounds, cuts and crumple all still work): Queue Jumpers Varga / Okonjo / the silent one / 0446, the Whistle-Blower Pell, the Crawler the unidentified one. The corridor dressing adds the office's room signs and filing cabinets. Already shared: the first-person arms; the Usher (unseen and polite in both).
- Tests: `runner_align` (13 checks); full regression 47 suites, 0 failed. Not done (not chosen): removing dev tools, merging to main, exporting a build.
