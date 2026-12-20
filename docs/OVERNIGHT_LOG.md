# Overnight log

Newest at the bottom. Times are local.

## Working rules I chose
- Art work stays on `art-spike`. Milestones M3-M7 go on `mpr-dev` (started from `mpr-m2-wip`), so gameplay does not depend on unapproved art.
- `nightly` merges both so there is one build to play. `main` is untouched.

## Needs my judgement
(provisional choices; each one stays switchable)

## Timeline
- 21 Dec 00:41 Tools installed in `.engine`: Blender 4.5.18 LTS (checksum and notarisation verified), Python venv (numpy, pillow). Script: `tools/setup_art_tools.sh`.
- 21 Dec 01:42 GPU driver hang found by stress test and fixed: soft positional shadow filter off. 398 rebuilds, 8 min, no hang. (`tools/stress.sh`)
- 21 Dec 02:08 **Art spike checkpoints 2 and 3 complete** (doc 14). The Queue Jumper, hands, Usher arm, dressed run, grades, gore, governor and overlay all work in the real run. 9/9 suites green. Readability re-measured.
- 21 Dec 02:18 **M3 (gravity Dial) done** on `mpr-dev`: DialSystem, RuleGlyph, glyph chunk, flippable chunks, Director pause, comfort roll. All 10 suites green; M3 exit tests pass (doc 15). Tag `mpr-m3`.
- 21 Dec 03:11 **M4 done**: 14 chunks, validator, Director (heat waves, no triples, nudge, variants, seeds), 5-ahead streaming, origin rebase, threshold stub. 200-run soak: 0 dropped, 0 rule breaches, flat memory, **3 soft-locks (upside down, unresolved; see BLOCKERS)**.
- 21 Dec 03:11 **M5 done**: LineDirector (priorities, blackouts, staleness, clipped interrupts, memory callbacks), 63 lines, procedural muzak that detunes as the Gap closes, ducking.
- 21 Dec 03:11 **M6 done**: score and chains, Stubs, fragments 1-6 in order, Seated screen, Incident Report PNG, the Counter (Permit shell), atomic versioned save. 13/13 suites green. Tags `mpr-m4`, `mpr-m5`, `mpr-m6` (same commit). Report: doc 16.
- 21 Dec 03:35 **M7 done**: scripted first run with a catch at about 600 m (bot: 603 m, 43 s), hints after two failures, Esc menu (volume, comfort roll, restart, replay tutorial, quit), hard test timeouts, fully seeded runs. 14/14 suites green; final 60-run soak: 0 dropped, flat memory, 1 known stall. Tag `mpr-m7`. Report: doc 17.
