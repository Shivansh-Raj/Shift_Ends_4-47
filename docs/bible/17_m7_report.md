# 17. M7 report: onboarding and hardening (MPR complete)

Branch `mpr-dev`, tag `mpr-m7`.

## Built
- **The first run** (`Tutorial`, doc 6.5).
  - **Sequence:** wake, then low seats (jump), tall shutter (slide), wall-run, gap, the first Queue Jumper, the first Rule Glyph, the Usher's beam, and the catch.
  - **Fixed and seeded.** The companions teach with priority-4 lines; there are no pop-ups.
  - **Hints:** a gold floor hint ("C  SLIDE") appears at the next instance of a skill only after you **fail that skill twice**.
  - **The Usher** stays hidden and silent until about 470 m. Then the Gap closes so that **he catches you near 600 m**, whatever you do.
  - **The catch** gives Fragment 1, then *"That's not death. Again?"*, and sets the first-run flag. The next run is a real one.
  - **First Queue Jumper:** slowed (about a 1.5 s tell).
  - Replay it from the Esc menu.
- **Esc menu** (the existing click-to-resume overlay): sensitivity, hit-stop, shake, pixel grid, **volume**, **comfort roll**, shadows, **Restart run / Replay the tutorial / Quit**.
- **Hardening:**
  - `tools/run_timeout.sh`: a hard kill. Godot ignores the alarm signal, so a script error used to hang the suite forever.
  - Fully seeded runs (the global random generator too).
  - The soak memory check now uses a trend, not a snapshot.

## Exit tests
- **Full suite:** 14 suites, all pass (`tools/test.sh all`, about 10 minutes).
- **Tutorial completion by the bot** (`m7_test`): caught at **603 m**, Fragment 1, flag set, 6+ teaching lines, the slowed Queue Jumper, the Usher only late, "Again?", the hint after two failures, and a real run afterwards.
  - **Note:** the bot takes **43 s**, not the 90 s in the design table. At Cruise (14 m/s), 600 m is about 43 s. A first-timer will be slower, but if 90 s is the target, the catch should come later (about 1,200 m), or the first stretch should run slower.
- **Soak** on the final code: 60 runs x 3 min: 0 dropped chunks, 0 Director breaches, memory flat (-5.6% / -7.8%). **1 soft-lock**, the same upside-down vault_row spot as in M4 (BLOCKERS #3).
- **Frame budget** (`perf_run`, 16 m/s through the real streamed run, this branch's Compatibility renderer):

| Internal height | avg | p95 | p99 | draw calls |
|---|---|---|---|---|
| 270p | 2.83 ms | 6.8 ms | 9.9 ms | avg 101 / max 147 |
| 540p | 2.97 ms | 6.7 ms | 9.8 ms | avg 101 / max 148 |

  - It still has the **first-use shader hitches** (329 ms and 564 ms), known since M1a. The cure, the staged loading screen, lives on `art-spike` / `nightly`.
- **Web smoke test: not done.** Web builds were deprioritised by your art brief, and the question of dropping web for good is still open (BLOCKERS).

## Hand-test (needs you)
- Give it to someone with no briefing. Do they reach the first catch without prompting? Where did they stall? (The tutorial plays on the very first launch; to see it again, use Esc, then "Replay the tutorial".)

## MPR sign-off status
- **Done:** M0-M7 exit tests.
- **Not done:** web, the 90 s tutorial pacing, and the rare upside-down stall.
- **Needs your judgement:** the hand-tests in docs 15-17.
