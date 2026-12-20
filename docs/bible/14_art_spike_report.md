# 14. Art spike report (checkpoints 2 and 3)

Branch `art-spike`, 21 Dec 2026. Not merged anywhere. Everything is measured on the MacBook Pro's Radeon Pro 5500M at 1920x1080 unless stated.
**"Looks good" in this document is my reading of screenshots. Feel, fear and timing need your eyes.**

## What was built
| Item | State |
|---|---|
| Forward+ on this branch, 1080p native, 540p retro mode | done |
| Grades switchable by **F5**: pixel/dither 540p, ink/paper 1080p, plain 1080p | done (default ink) |
| Staged shader loading screen | done (see Performance) |
| **Queue Jumper**: modelled, rigged (36 bones), textured, 3 faces | done (default: papier-mache mask; **N** cycles) |
| QJ clips: dormant, run (with stutter), telegraph (head snap, jaw drop, bib flash), lunge, recover, 4 flinches, launcher pop, stun, death, freeze-then-shatter | done (12 clips) |
| QJ driven by the Rusher state machine, clips stretched to gameplay timing | done |
| First-person gloved hands, APPEAL and FINAL NOTICE | done |
| Hand clips: idle, run, sprint-tuck, slide, dash, wall-run (2), air, fall, 3 swings, launcher, parry, parry-success, 3 finishers, fire (2), twirl, freeze, ignite, shove, flinch, land | done (key poses + springs) |
| Usher's white glove as a 3D arm (over the right shoulder), with apologetic withdraw | done |
| Dressed Waiting Room: painted kit, chairs, coat, clock, radiators, notices, lights, NOW SERVING board | done, and **applied to every chunk**, not just one stretch |
| Breathing lights (8.5 s), bowing ceiling tiles, ( ) eyelids that open as you pass, dust motes | done |
| Shadowed Usher beam with volumetric light and fog; the beam stops on you for exactly 0.5 s now and then | done |
| Brutality Stylised / Extreme (**B**, plus Off), pooled caps, frame-time governor | done |
| Perf overlay (**P**): GPU time by slice against the budget, draw calls, VRAM | done |
| Usher still in the window glass while his steps are heard | done (the window figure no longer drifts) |
| Queue Jumper frame-early snap from stillness to full run | done (no blend on wake) |

## Performance (the real run: corridor streaming, 12 Queue Jumpers alive, one killed every 0.45 s)
| Grade / gore | fps (vsync off) | GPU ms | frames over 17.5 ms | worst | draw calls (max) | VRAM |
|---|---|---|---|---|---|---|
| ink 1080p, stylised | 122 | 7.8 (world 4.0, fog 0.7, post 1.0, vfx 1.3, grade+UI 0.8) | 7 / 4883 | 33 ms | 468 | 357 MB |
| ink 1080p, extreme, **vsync on** | 60 | 12.0* | 82 / 2397 | 43 ms | 459 | 359 MB |
| pixel 540p, stylised | 146 | 5.1 | 2 / 2923 | 49 ms (first frame) | 505 | 278 MB |
| plain 1080p, stylised | 120 | 7.9 | 10 / 2398 | 41 ms | 487 | 357 MB |

\* With vsync the GPU clocks down, so its ms rise while the frame rate stays at 60.

- **Doc 11 success criteria.** 60 fps at 1080p with 12 enemies: **yes**. No hitch over 30 ms: **almost**; a few 31-43 ms frames, mostly in the first second. Draw calls under 400: **no**, about 450-500 at worst; fine for this GPU, but it is the budget I set.
- **Loading.** The first launch ever takes about **60 s** behind the loading screen (about 23 s of shader compiles; the longest single frame is 4.6 s). Every later launch takes about 3 s. In play there is no freeze, cold or warm.

## The GPU hang (found and fixed)
- **Symptom.** Rebuilding the level with the new look made the GPU driver time out ("Vulkan device lost") within seconds.
- **How it was found.** `tools/stress.sh` rebuilds the run and kills enemies in a loop; it hung in 2-8 rebuilds on almost every run.
- **Bisecting.** It was neither fog, SSAO nor any single piece of content. It stopped when **soft positional shadows** were set to "hard", or when the shadowed spot light stood still.
- **Fix.** `soft_shadow_filter_quality=0` and SSAO very low, both in `project.godot` with a warning comment.
- **After the fix.** 398 rebuilds in two 4-minute soaks plus 50 more later: no hang.
- **Safety net.** If a session ends without closing cleanly, the next launch starts without fog and shadows and says so on screen.
- **Unknown.** Why the soft filter hangs this driver. Other machines must be tested.

## Readability (the gate)
Re-measured on the final graded picture, scaled to the M1b 480x270 units: `docs/spike/readability_grade1.md` (ink) and `readability_grade0.md` (pixel).

| Hazard | M1b (hue-aware) | Ink | Pixel |
|---|---|---|---|
| Bench / chair row | 30 m | 30 m | 30 m (15 m before) |
| High shutter | 40 m | 30 m | 30 m |
| Low shutter | 30 m | 30 m | 30 m |
| Pit | 30 m | 30 m | 25 m |
| Wet floor | 25 m | 25 m | 25 m |
| **Queue Jumper tell** | not measured | **12 m** | **12 m** |
| Usher window | never | 15 m | 20 m |

- Strict luminance contrast still fails for most items, as in M1b.
- The chair rows first **failed**: they looked like something you could slide under. Fixed with solid fronts and a warm glow.
- The high shutter is 10 m worse than M1b.
- The tell row is compared with the room, not with its own red glow (stated in the file).
- A dormant Queue Jumper is never readable by design: it is an ambusher.

## Gameplay changes (with the new art only)
- The Queue Jumper now starts its tell at a constant **11-13 m** and holds it **0.8 / 0.7 / 0.6 s** at Cruise / Flow / Overdrive (doc 11, 4.5).
- Before, it was 0.44 s at about 6.5 m. That is easier to read and probably easier to beat. **Hand-test it.**
- Arcade damage numbers are hidden.
- The red "!" over the head is kept as the second channel.

## What looks weak or amateur (honest)
- **Clips are key poses, not animation.** There is no overlap between body parts except the head lag and hit spring. The run cadence is fixed, so feet slide at 16 m/s.
- **Flinches last 0.22 s** (the gameplay value), barely visible at speed.
- **The hands' swings are three-key arcs**, the parry pose is stiff, and the finishers are small flicks.
- **Gibs are rigid pieces in their rest pose** (a straight arm). No ragdoll; the corpse plays a canned fold.
- **Faces don't animate** beyond the jaw: no blinking, no eye tracking (the clerk's eyes are fixed in a wrong direction on purpose).
- **The Usher has no 3D body.** His reflection is still the 2D silhouette shader. Only his arm and beam are new.
- **Not done from doc 11**:
  - an FOV narrowing when the beam locks on
  - chromatic fringe
  - extra people in windows
  - the empty-chair coat tracking the Gap
  - partial ragdoll
  - audio: no new sounds; impacts are still synthesised
- **Leftovers from the greybox:**
  - Corridor signs are still floating 3D text, now drawn in ink.
  - Wall-run walls are still the violet/cyan stripes.
  - The orange shutter housings are unchanged.

## Keys and run steps
```
git switch art-spike
.engine/Godot.app/Contents/MacOS/Godot --path .          # the game (first launch: about 1 minute on the loading screen)
```
- **F5** grade
- **B** brutality
- **N** Queue Jumper face
- **P** perf overlay
- **F9** Run Mode / Gym
- **F7** pins the Gap (dev)

Tools:
- Gallery: `--path . res://spike/gallery.tscn`. **F** face, **Left/Right** clip, **drag** to orbit.
- Corridor check: `res://spike/feasibility.tscn`
- Stress test: `tools/stress.sh <name> <secs>`
- Real-run perf: `res://spike/perf_real.tscn`
- Screenshots: `res://spike/shots.tscn -- out=<dir> grade=<0|1|2> gore=<0|1|2>`

## Hand-test list
1. From about 12 m, at 14-22 m/s, does the red tell read? Is 0.8 s too generous?
2. Up close, is it frightening? Which face: mask (default), doll, or clerk?
3. Do hits have weight without stalling you? Is the contact freeze on the hands felt or missed?
4. Ink or pixel? Is the hatching too busy while moving?
5. Stylised or Extreme? Is the Extreme red too much against the readability rule (threats are warm, gore is not)?
6. Does the glove over your shoulder read as polite, or as an attack?
7. The sword now stands upright on the right. Does it block too much of the view?
