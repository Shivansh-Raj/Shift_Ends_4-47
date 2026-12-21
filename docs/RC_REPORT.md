# Release candidate report

Branch `release-candidate` (tag `rc-1`), built from `story-variety`. It contains gore and chaos, the prologue, the story
echoes, and all five mechanics (Beam Pass, Now Serving Lanes, Stamp the Form, Two Doors, Staff Corridor). `story-variety`
was fast-forwarded to the same commit. `main` and `nightly` are untouched (`nightly` is still `63860f4`).

Measured = a test or tool produced it. Judged = I looked at screenshots. I have not played it with mouse and keyboard.
Machine: MacBook Pro 16" 2019, Radeon Pro 5500M, macOS, 1920x1080, vsync off for timing runs.

## 1. Lane readability: the truth
The 12-15 m "failures" were a **measuring artefact**, but not the one I guessed. `READ_OVERLAY` draws what the tool sampled:
the chunk under test was built straight after the start chunk, so beyond ~12 m the camera looked through that chunk's huge
`NOW SERVING 0000` sign. A neutral hall now goes first; thresholds are unchanged (3:1, 10 px; a 35 m sample was added,
because 1.5 s at 22 m/s is 33 m). With the artefact gone the lanes still read only from 15-20 m, so the **design** was
fixed: two huge digits (four were too small at 270p), no digit 1 (its stroke is too thin), a black signage gantry behind both
rows, and your lane reads **47** with 0447 beneath. The beam's marker got a taller marker on a deeper black rail.

| First readable, strict rule (luminance 3:1, 10 px) | Reported before | After the tool fix | After the redesign |
|---|---|---|---|
| Lane board | 12 m | 20 m | **40 m** (1.82 s at 22 m/s) |
| Lane number (worst digits 77, 37, 47, 73) | 10 m | 15 m | **35 m** (1.59 s at 22 m/s) |
| Beam marker | 30 m, hue rule only | 30 m | **35 m, strict** (1.59 s at 22 m/s) |

Does the beam's audio cover the gap? **No, and it never could.** The keys and hum start at 45 m (2.05 s), but they say
"a beam is coming", not where the light is. The location comes only from the marker, which now meets the 1.5 s target
by sight. The form title (20 m, 0.91 s) is still under 1.5 s.
Other rows moved with the tool fix (bench 12 to 35 m, wet floor never to 25 m, pit 15 to 30 m): the old numbers had been
pessimistic. Tables: `docs/variety/readability_final.md`.

## 2. Darkness and quality pass
Panels 6, 10, 16 and fragments f_001, f_004 were relit the same way as 1, 5 and 13 (mean brightness 0.067 to 0.133,
0.092 to 0.138, 0.096 to 0.160; f_001 0.093 to 0.167, f_004 0.106 to 0.230). Panel 16 was a staging bug: the camera dived
through the employee's back. Panel 13 has a real head and a slump through spine, chest and neck, with the forearms placed
on the desk. Panel 5 (Disturbing off) now shows condensation drawn over the ink pass: ragged mist, run-off trails and
beads. (Through the ink pass the same beads turned into black splatter, so they are drawn on top.) No panel is darker than
before in either Disturbing state. Sheets: `docs/story/dark_fix/pass2_disturbing_on.jpg` and `_off.jpg`.

## 3. The release-candidate checks found real bugs
All of these shipped on `story-variety` (some earlier) and **no test caught them**:
- **Script error every physics tick** in the Understudies and Stampede events once a runner was freed (since gore-chaos),
  and in event placement after you killed a chunk's enemies. `tools/test.sh` now fails any suite that raises a script
  error. My earlier summaries only looked for FAIL lines, so I missed 500-2000 errors per run for days.
- **Seated screen:** the fragment words were printed over "YOUR SEAT, PLEASE" and the panels never faded in.
  **Counter:** two-panel fragments ran off the right edge, and with 14 fragments the text, permits and "back" hint fell off
  the bottom. Both are laid out for the real 1280x720 canvas now.
- **Hitches of 100-240 ms at every glyph:** the Director built the 3-5 chunks it owed in one frame. Now one per frame
  (no frame in `rewrite_hall` reaches 100 ms; worst 83 ms).
- The Crawler threw an engine error each frame it moved (241 in one soak).
- **F6 forced events for any player** and was also the Gap readout. Events are now F4, dev builds only.
- On the Counter, **P** opened the prologue *and* toggled the perf overlay. Form 0 is now **0**.

Two of my own mistakes along the way, so you can discount them: the two-beam planner I added to the test bot cost ~10 000
evaluations a tick and produced 250 ms frames in a soak (the harness, not the game; fixed and re-measured); and I
re-ran the 30-minute soak after every game-code change so the numbers below match the final code.

## 4. Fairness proof (new)
"A dark lane always exists" only looked at one beam at a time. A new test searches for **one path through all of a hall's
beams** from every entry phase (64), at 14, 18 and 22 m/s, steering no more than 25 degrees (a player can do 45). A path
exists in every case.

## 5. Full suite
All 20 suites pass under the strict runner, with **zero script errors** (`tools/test.sh all`).

## 6. 30-minute soak (final code)
Real `Main` (full look, HUD, audio), 1080p, vsync off, Extreme gore, events on, every mechanic unlocked, the run bot
fighting, stamping, choosing doors and (every third run) taking the staff corridor. Runs restarted every 6 minutes (5
runs). Raw: `docs/rc/soak_30min.txt`.

| | |
|---|---|
| Frames | 159,315, **89 fps, average 11.30 ms**, median 9.87 ms |
| Slow tail | p99 **23.6 ms**, p99.9 42.7 ms, 5.5% of frames over 17.5 ms |
| **Hitches over 30 ms** | **394 (0.25%)**: 308 of 30-50 ms, 80 of 50-100 ms, **1 of 101.8 ms**, 5 within 3 s of a restart (worst 217 ms) |
| Where the hitches are | 303 of the 394 are at glyphs (`rewrite_hall`, 30-83 ms: about three small frames instead of one big one); the rest are spread (door forks, form halls, a few events) |
| Memory | RAM 181 to 198 MB (flat), VRAM 391 to 400 MB, nodes max 1,888 |
| Gore peaks | gibs 20, decals 29, corpses 4, halves 3, particles 329 |
| Events | 62 run, 62 survived; crowd max 10, event lights max 2, 1 active at a time |
| Draw calls | max 309 in this run (BLOCKERS #1 measured 570-620 in the denser stress tool; the target is 400) |
| Mechanics met | 15 lane forks (the called lane taken every time), 45 beam passes (0 noticed), 16 lecterns (12 stamped), 10 door forks, 12 staff corridors |
| Failures | 0 stalls, 0 seated, **1 stuck-guard rescue** (turnstiles, touching two solids), 2 falls, 0 watchdog trips, 0 script errors |

Honest limits: the bot threads every beam and takes the right lane every time, so the "caught" and "wrong lane" paths
are not exercised here (the unit tests do). The soak's gore is lighter than the stress tool's (29 decals against 128).
The screen was probably locked while it ran (lock-screen wallpaper was active); I kept the machine awake, and the timing
looks normal, but I cannot rule out a small effect. Frame time drifts up a little within a run (10.1 ms in minute 1; 11 to 13.6 ms in later minutes, worst near minute 22) and
comes back after restarts, so the old creep (BLOCKERS #2) is still there. This run's creep is milder than the 30-minute
run in gore-chaos (13.3 ms average), but the runs are not like-for-like.

## 7. First launch from a clean save
`spike/first_launch` with a throwaway `HOME` (your save untouched), real `Main`, windowed 1080p. Log:
`docs/rc/first_launch.txt`; frames: `docs/rc/1_notice.jpg` onward. **Passes 12/12 checks, no script errors.**

| Step | Measured |
|---|---|
| Loading screen to the content notice | 2.0 s |
| Notice clicked to prologue on screen (level built and prewarmed) | 10.7 s |
| The prologue, real time | 163 s: 8.8 ms average, p99 17.8, 16 frames over 30 ms (worst 112) |
| Tutorial, to its scripted catch | 44 s, 603 m: 11.4 ms average, 0 rescues, 0 falls |
| First real run, 90 s | 1,257 m, 12.9 ms average, p99 19.2, 14 frames over 30 ms (worst 173), 0 rescues, no Director violations |
| Prologue and notice again on the second launch? | No (flags saved) |

Caveat: macOS keeps its own system-wide shader cache outside `HOME`, so a machine that has never run Godot may load
slower than 13 s. The loading screen itself says "up to about a minute".

## Open items (also `docs/BLOCKERS.md`)
- Long-session slowdown and the glyph hitches (30-83 ms) need a CPU profile.
- The rare GPU hang is contained, not proven fixed.
- The prologue is 3D through an ink filter; an illustrator can replace any panel.
- The stuck guard fired once in turnstiles (touching two solids) and once earlier in `wet_shutters` and `shutter_row`
  (touching nothing). It rescues for free, but the cause is not found.
- Draw calls (309 here) and the form title's 0.91 s lead are the two numbers I would watch.
