# Overnight log

Newest at the bottom. Times are local.

## Working rules I chose
- Art work stays on `art-spike`. Milestones M3-M7 go on `mpr-dev` (started from `mpr-m2-wip`), so gameplay does not depend on unapproved art.
- `nightly` merges both so there is one build to play. `main` is untouched.

## Needs my judgement
Provisional choices. Each one stays switchable.

| # | Choice I made | Alternatives | How to switch |
|---|---|---|---|
| 1 | Queue Jumper face: **papier-mache mask** (the most unsettling in the screenshots) | doll, clerk | **N** in game |
| 2 | Grade: **ink/paper** at 1080p | pixel/dither at 540p, plain | **F5** |
| 3 | Brutality: **Stylised** | Off, Extreme | **B** |
| 4 | Damage numbers **hidden** with the new art (they read as arcade, not dread) | on | `Game.damage_numbers` |
| 5 | The red "!" over a telegraphing Queue Jumper is **kept** next to the lit bib (a second channel) | bib only | code |
| 6 | With the new art, the Queue Jumper tells from **11-13 m for 0.8 / 0.7 / 0.6 s** (doc 11 rule), instead of 0.44 s from about 6.5 m | the M2 timing | code (`QueueJumper.telegraph_time`) |
| 7 | Sword held **upright on the right**, so it never crosses the screen centre | the earlier diagonal | `HandsView.BASE_R` |
| 8 | Glyph chunk has a **low ceiling (3.2 m) throughout**, so a flip is a 1.4 m lift; the glyph **arms only inside its chunk** | a 7 m flip | design |
| 9 | **No auto-revert** for gravity: every glyph toggles; you choose by striking or not | the plan's countdown ring | design |
| 10 | Tutorial catch at **600 m** as specified. That is **43 s** at Cruise, not 90 s | catch at about 1,200 m | `Tutorial.CATCH_AT` |
| 11 | Heat waves [1,1,2,2], [1,2,2,3], [1,2,3,3], each followed by a breather | | `RunLevel.target_heat` |
| 12 | Music: 60 bpm muzak; the "wrong" layer is 35 cents flat plus a half-step counter-melody | | `RunMusic` |

## Timeline
- 21 Dec 00:41 Tools installed in `.engine`: Blender 4.5.18 LTS (checksum and notarisation verified), Python venv (numpy, pillow). Script: `tools/setup_art_tools.sh`.
- 21 Dec 01:42 GPU driver hang found by stress test and fixed: soft positional shadow filter off. 398 rebuilds, 8 min, no hang. (`tools/stress.sh`)
- 21 Dec 02:08 **Art spike checkpoints 2 and 3 complete** (doc 14). The Queue Jumper, hands, Usher arm, dressed run, grades, gore, governor and overlay all work in the real run. 9/9 suites green. Readability re-measured.
- 21 Dec 02:18 **M3 (gravity Dial) done** on `mpr-dev`: DialSystem, RuleGlyph, glyph chunk, flippable chunks, Director pause, comfort roll. All 10 suites green; M3 exit tests pass (doc 15). Tag `mpr-m3`.
- 21 Dec 03:11 **M4 done**: 14 chunks, validator, Director (heat waves, no triples, nudge, variants, seeds), 5-ahead streaming, origin rebase, threshold stub. 200-run soak: 0 dropped, 0 rule breaches, flat memory, **3 soft-locks (upside down, unresolved; see BLOCKERS)**.
- 21 Dec 03:11 **M5 done**: LineDirector (priorities, blackouts, staleness, clipped interrupts, memory callbacks), 63 lines, procedural muzak that detunes as the Gap closes, ducking.
- 21 Dec 03:11 **M6 done**: score and chains, Stubs, fragments 1-6 in order, Seated screen, Incident Report PNG, the Counter (Permit shell), atomic versioned save. 13/13 suites green. Tags `mpr-m4`, `mpr-m5`, `mpr-m6` (same commit). Report: doc 16.
- 21 Dec 03:35 **M7 done**: scripted first run with a catch at about 600 m (bot: 603 m, 43 s), hints after two failures, Esc menu (volume, comfort roll, restart, replay tutorial, quit), hard test timeouts, fully seeded runs. 14/14 suites green; final 60-run soak: 0 dropped, flat memory, 1 known stall. Tag `mpr-m7`. Report: doc 17.
- 21 Dec 05:09 **nightly** = art-spike + M3-M7 merged and made consistent (lamps follow the origin rebase; the tutorial slows the modelled Queue Jumper's tell). 14/14 suites green. Real run at 1080p ink: 99 fps, GPU 9.6 ms, 464 draws max. Stress: **1 GPU hang in about 840 rebuilds** (BLOCKERS #0).

## gore-chaos (branch from nightly; not merged into main)
- `gore-1` = 56e99b9: BLOCKERS #3 fixed at the root (Godot's 15° wall stop at bench corners); stuck guard; stability suite.
- `gore-3` = 8ce1e5c: the gore system (19 death recipes, 7 of them finishers), wounds, cut halves, gore audio, hurt feedback; EventDirector with 11 events plus validator; Dread; content notice and settings; GPU watchdog. 18 suites green.
- `gore-4`: batched props, readability (including massacre mode), 30-minute soak, GPU stress with Extreme gore, report. 18 suites green.
- Found and fixed along the way:
  - the stuck guard fired after every origin rebase and every new run;
  - `tools/run_timeout.sh` left an orphaned `sleep` holding the output pipe, so every suite idled to its timeout.
- **Needs my judgement:**
  - the new Crawler body (a human on all fours with an upside-down doll face) replaces the "hand-spider" description;
  - running into walls 3–15° off head-on now slides instead of stopping;
  - the Whistle-Blower is a seated adult clerk (deliberately not small).

## story-variety (after the design docs were approved: "go with the hybrid and all five mechanics")
- story-1/2: the comic player, comic pass, lettering, office set (Blender), 16 panels, sounds, entry points; the key
  bug of the day was a TextureRect sized before its expand mode, which showed every panel as a 1:1 crop.
- story-3: fragments as panels, f_007-f_012, run echoes (4:44/4:47, 0447, email signs, poster, desk, matchbook).
- variety-1..5: Beam Pass, Now Serving Lanes, Stamp the Form, Two Doors, Staff Corridor. Each with validator, rule tests,
  a bot run right way up and upside down, screenshots, and (where they apply) readability rows.
- Found and fixed on the way: an events test that counted a clipped line as a started one; a flaky Dread sign test;
  the ink grade eating thin lettering at range (heavy lettering now); the prologue rendering the hidden run behind it.
- Report: docs/story_variety/REPORT.md. Open items: docs/BLOCKERS.md #8-#12.
