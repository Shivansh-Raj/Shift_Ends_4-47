# Conventions for The Shift (`src/office/`, `scenes/office/`, `content/`)

These follow the existing codebase's style, plus the rules the new architecture needs.

## GDScript
- Static typing everywhere (`var x: int`, `-> void`). One `class_name` per file, except for tiny private helpers.
- `##` doc comments at the top of every file say **what** the file is and **why** it exists, the same way existing files do (e.g. `src/run/beam_pass.gd`).
- No logic in `_process` that could live in an event; per-frame code only for presentation and input.
- Engines (`src/office/core`, `rules`, `work`, `comms`, `mind`) are `RefCounted`. They never hold a `Node` and never call presentation.
- Nodes never cache game state across frames. They react to `Shift` signals and call `refresh()`.
- Rules about specific rooms or objects never appear in node scripts (`if room == "conf_204"`). They belong in content.

## Banned in new code (enforced by `tests/office_smoke_test.gd`)
`Rules.` · `RunLevel` · `PlayerCombat` · `TrainingDummy` · `Pursuer` · `Game.run_mode` · `Game.gravity_dir` · `Game.assist_speed` · `Game.brutality`.

## Ids
Lowercase, with a type prefix: `doc.` `task.` `pol.` `note.` `room.` `obj.` `rcpt.` `seat.` `mail.` `mtg.` `enc.` `anom.` `ev.` `npc.` `ch.` `end.`.
Player-facing reference codes (`POL-0117`, `OPS-1215`) are separate fields, never ids.

## Fact paths (conditions)
`time` · `beat` · `stalled` · `flag.<name>` · `counter.<name>` · `fired.<event id>` · `player.<key>` · `narrative.<key>` ·
`<entity id>.<key>`, where an entity id is `<prefix>.<name>` (`room.conf_204.occupied`, `mail.ops_1215.read`).
`$name` variables hold FULL ids: write `"$room.occupied"`, not `"room.$room.occupied"`.

## Time
- Integer **game seconds since 00:00 of the shift's first day** (23:00 = 82800, 01:00 next day = 90000).
- In content: `"HH:MM"` (times before the shift start hour are read as the next day) or `"+HH:MM"` (relative). `ShiftTime` converts.

## Content (JSON)
- One concept per file under `content/<kind>/`; every file has a `_doc`.
- Copy from `content/_templates/`.
- Every reference must resolve; the validator runs at dev boot and in the `office_smoke` (real content) and `office_core` (fixtures, including deliberately broken ones) suites.

## Tests
- Same harness as today: `tests/<suite>_test.tscn` + `.gd`, `check(name, ok, detail)`, exit code = failures, no `SCRIPT ERROR` allowed.
- New suites are prefixed `office_` and added to the list in `tools/test.sh`.
- Engines get headless unit tests. Scenes get `InputRouter.sim` tests.

## Physics layers
1 world · 2 wall-run (runner) · 4 player · 8 enemy (runner) · 16 weak spot (runner) · **32 interact (office)**.

## Input actions (office)
`interact` E · `secondary` R · `phone` Tab · `put_away` G · `hurry` Shift (shared with `sprint`) · `count_up`/`count_down` mouse wheel · movement and look as before.
Hold-to-inspect = holding `interact` (no separate action).
