# Phase 6 gate report

**Status: PASSED — GO (2026-12-25).** Your verdict after four plays and gate iteration 4 (`254039c`).

How to run each play and what to record: `playtest_gate.md`.

**Build:** `office-core` @ `36ab440` (gate content `f876300` + generated-mail fix `f8fd8f5` + visual pass `36ab440`).

**Automated coverage before the playtest:** `tests/office_paper_slice_test` (golden audits, exact text):
- perfect;
- late;
- wrong count;
- wrong printer;
- entered 204;
- followed the forged note;
- missed the meeting;
- hurried on the wet floor;
- also the 204 meeting, TMP-0051 and the audit timing.

## Plays

| # | Tester (self / cold) | Part | Time to finish | Audit findings | Confusions ("where is X?") | Aha moments | Notes |
|---|---|---|---|---|---|---|---|
| 1 | self | 2 (build1 `3c4e0f5`) | ~6 min, stopped | not reached | crashed opening a compliance notice (fixed `f8fd8f5`); "nothing else to do" in part 1 after the tutorial | — | the first play; logs only |
| 2 | self | 2 (build `6d23704`, feedback + attendees) | stopped ~01:07 | not reached | sheets in hand, "nothing happened"; no warning of failure; "what is OPS-1215?" | — | printed under "No reference" (the panel's default; R was never explained) |
| 3 | self | 2 (same build) | ~12 min | not recorded here | Printed under OPS-1215 0/5 although delivered 4/4 + 1/1 (again no reference); a POL-0098 violation the player did not know about; the 01:00 invite asks for MTG-0100 materials that cannot be produced; the "coat on the chair" mail read as a task | — | the status card made the problem visible (good), but too late |
| 3 | | | | | | | |
| 4 | | | | | | | |
| 4 | self | 2 (iteration 3, `cd0b1ca`) | ~18 min | not recorded here | entered occupied 204 at 01:05 (POL-0117 §a); read the compliance notice as a task he could not complete | — | no errors in the log; cause of entering 204 not yet known (the forged note?) |
| 5 | | | | | | | |

## Against the gate criteria

| Criterion | Met? | Evidence |
|---|---|---|
| A cold player finishes the hour in 10–15 min | | |
| Every audit line understood without help | | |
| At least one "aha" moment | | |
| Nobody says "I didn't know where to find X" | | |
| Worth adding horror to (your judgement) | | |

## Changes made between plays

- after play 1: the generated-mail crash fixed (`f8fd8f5`); props modelled (`36ab440`)
- after play 1 feedback: task status, work lines, phone/desk cards, review mail (`94616e9`); meeting attendees (`6d23704`)

## Fix list from plays 2-3 (APPLIED in `481c115`, gate iteration 3: replay to verify)

1. **Printer job reference:** pre-select the reference of the active assignment the queued document belongs to; the prompt says "Job reference: OPS-1215 · [R] change"; the mail says to choose it at the printer.
2. **Silent mistakes:** a work line when an assignment's document is printed without (or under another) reference: "5 COPIES PRINTED WITHOUT JOB REFERENCE — NOT COUNTED FOR OPS-1215".
3. **Nothing tells you what is next:** deadline warnings (10 and 2 minutes before); a hint while holding an assignment's paper ("OPS-1215 · 5 in hand · deliver 4 to Conference Room 204").
4. **POL-0098 unknown at the moment it mattered:** a notice at the 204 delivery point stating the rule in force; violation lines made harder to miss (they flash at the top only).
5. **The return-beat mail** ("you left your coat on the chair") read as a task: send it only after the 23:00 timesheet, and put a real coat on the chair.
6. **The 01:00 invite** asks for three MTG-0100 copies nothing can produce or check: remove the line until meetings have gameplay (Phase 8).
7. **Part 1** has no content between the tutorial and 00:12 (from play 1).

## Findings from play 4 (APPLIED in `254039c`, gate iteration 4: replay to verify all nine fixes)

8. **Compliance notices read like assignments:** they sit in the same inbox and say nothing about whether action is needed. Mark them "Record only · no action needed", or separate them from work mail.
9. **"An inspection has been requested"** promises a consequence that does not exist in this build (the Usher is Phase 10). Remove the line until inspections exist.

## Decision

**GO / NO-GO:** **GO** (2026-12-25). Implementation of the approved direction may begin (`horror_direction.md`, T0/T1/T2 first; stop at every manual gate).

If NO-GO, what changes before replaying (task variety, interface friction, time pressure):
