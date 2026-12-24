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
