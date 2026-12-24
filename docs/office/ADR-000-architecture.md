# ADR-000: Architecture of "The Shift" (the office game replacing the runner)

**Status:** accepted 2026-12-24. **Full plan:** `PLAN.md`. **Design overrides:** `design_refinement.md`.

## Context
BAD OMEN's endless runner is being replaced by a first-person corporate horror / task-puzzle game. The runner is coupled to combat, gore, the Gap and `RunLevel` (see the PLAN §1.2 coupling map). Its presentation, audio, comic pipeline, office kit and test harness are reusable.

## Decisions
1. **Coexistence.** The new game lives in `src/office/`, `scenes/office/` and `content/`. It is reached from the home screen (intent `shift`). The runner stays untouched and playable until the vertical slice is approved. **No existing system is retired before its replacement is verified** (PLAN Phase 13).
2. **One authoritative state.** `WorldState` holds all mutable game state; save = serialise it. Engines are logic over it; nodes display it.
3. **One action pipeline.** Everything that matters is an `Action` submitted with `Shift.perform()`. Fixed order: normalise → policy verdict → apply → ledgers → tasks → triggered events → signals.
4. **One effect vocabulary,** applied FIFO with a depth guard.
5. **Content is JSON** in `content/`, loaded into typed definitions by `Content` and checked by a validator in the tests. Tuning stays in `.tres`.
6. **Two new autoloads only:** `Content` (read-only definitions) and `Shift` (state, clock, pipeline, engines, signals, save). Engines are `RefCounted` classes owned by `Shift`.
7. **Presentation never decides.** Composure and focus change what is seen and heard, never official text, policy state or task data.
8. **Determinism.** Integer game seconds, seeded RNG in state, sorted iteration. The same inputs give the same verdict and trace.
9. **Authoring:** room scenes are `.tscn` files with `@tool` code-generated shells (`RoomShell`). Interactables carry stable `object_id`s that the validator cross-checks against content.
10. **Not an inventory:** one carried stack of paper plus pockets.

## Consequences
- Every phase ends with the old and new test suites green, new state round-tripping through save/load, and content validating.
- New code must not reference `Rules`, `RunLevel`, `PlayerCombat`, `TrainingDummy`, `Pursuer`, or the runner flags on `Game` (`run_mode`, `gravity_dir`, `assist_speed`, `brutality`). `tests/office_smoke_test.gd` enforces this with a source scan.
- New behaviour shapes for the policy engine or the effect vocabulary require an ADR.
