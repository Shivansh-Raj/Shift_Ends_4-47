# Blockers and questions (most important first)

Updated for `story-variety` (items 8-12 are new; 0-7 carried over from `gore-chaos`). Items marked RESOLVED stay here so the
history is in one place.

0. **Rare GPU driver hang (MoltenVK): CONTAINED, not proven fixed.**
   - **Before:** 1 in about 840 level rebuilds under `tools/stress.sh`.
   - **Tonight:**
     - With the Usher's shadowed spot off: 1,483 rebuilds, 0 hangs. This is weak evidence. At the old rate, 0 hangs in 1,483 would happen about 17% of the time anyway.
     - One run had a single **4.5 s frame**, which looks like a near-hang the driver recovered from.
   - **Containment, now in the game:**
     1. **Watchdog** (`src/core/gpu_guard.gd`): any frame over 1.5 s outside loading switches the session to the safe look (no fog or shadows; gore one step down) and says so on screen.
     2. **Restart window:** while a restart rebuilds the level, the Usher's shadowed spot is off for 1 s. That light was the strongest suspect from the bisect.
     3. **Next-launch fallback** (unchanged): if a session dies without closing, the next one starts in the safe look.
   - **Tests:**
     - The watchdog logic is tested headless (stability suite).
     - The real hang can only be reproduced with the GPU: `tools/gpu_regress.sh 2 600`. Results with Extreme gore are in the report.
   - **Needs:** a run on a second Mac, and your call on shipping risk.

1. **Draw calls are over budget: 570–620 at peak, against the 400 target.**
   - It was already 461 before this branch.
   - Added by `gore-chaos`:
     - Dread figures: up to 2 bodies of about 10 parts each.
     - Cut halves: up to 3.
     - Event crowds: up to 10 bodies, with shadows off.
     - Dread props: now batched to one draw per chunk.
   - GPU time did not move (about 8.8 ms against 16.6 ms), so on this Mac it costs nothing visible yet.
   - **Fix if needed:** merge each body's parts into one skinned mesh in `build_jumper.py` (about 10× fewer draws per body). That is about half a day of work.

2. **Over long runs the frame budget is not held.** This problem predates `gore-chaos`.
   - **Measured** with the stress perf tool, which keeps 12 Queue Jumpers alive around you and kills one every 0.45 s: much denser than real play.
     | Run | Average frame | Slowest 1% | Frames over 17.5 ms |
     |---|---|---|---|
     | `gore-chaos`, 40 s | about 10 ms | about 20 ms | 2–3% |
     | `gore-chaos`, 4 min | 12.8 ms | 28 ms | 11% |
     | `nightly` (before this branch), same 4 min | 14.2 ms | 28 ms | 17% |
     | `gore-chaos`, 30 min, Extreme gore + events | 13.3 ms | 31 ms | 15% |
   - Memory stays flat (about 180 MB).
   - The slowdown appears after the first minute, **with gore off and with events off as well**. The gore governor engages but cannot fix it, because gore is not the cause.
   - Suspects, not yet profiled: the Director's hotter waves (more enemies per chunk), enemy AI cost with 12 enemies alive, the CPU side of kills.
   - **Next step:** a CPU profile over a 4-minute run. Not done tonight: I time-boxed it after three measurements.

3. **Upside-down `vault_row` soft-lock: RESOLVED.**
   - Root cause: Godot's grounded `wall_min_slide_angle` (15°) stopped the player dead against a bench corner at about 15° off head-on. Lowered to 3°.
   - A regression test fails at 15° and passes at 3°, in both gravity states.
   - The stuck guard rescues anything else: forward progress of less than 1 m in 1.5 s lifts you to the nearest clear spot ahead, for free. Every rescue now logs what you were touching.

4. **Shutter cascade appears only right way up.**
   - No flippable chunk has the room: shutters need 10 m of clear run after any obstacle, because a vault keeps you airborne for about 9 m.
   - Fair, but it means one event never happens upside down. Accept, or I add a flippable chunk with a long open stretch.

5. **Screenshots** are dev-tool frames from a fixed camera, not composed shots.
   - Most events read only in motion. They need your eyes in play: **F6** forces the next event.

6. **The repository grew by about 126 MB.** A work-in-progress commit (`bcbb21c`) included full-size screenshots.
   - They have been taken out of the tree, and shots now go to the ignored `build/` folder.
   - I did **not** rewrite history, per your rule. To reclaim the space would mean rewriting this branch's history; only with your OK.

7. **Still open from before:** the Aileron font licence (believed CC0, unverified); whether to drop web builds for good; the first launch takes about 60 s behind the loading screen.

8. **The prologue's art is 3D rendered through a comic pass, not drawn.** As agreed (doc 18, the hybrid).
   - The very dark panels (1, 5, 6, 10, 13, 16; fragments f_001, f_004) are **FIXED**; sheets in `docs/story/dark_fix/`.
   - Still weak, judged: 3 has no hands (doc 18 lists it for an illustrator); the figures are stiff in close view.
   - An illustrator can replace any panel without code: `"layers": [{"png": "res://...", "depth": 0..1}]`.

9. **Readability of the new tells (measured, `docs/variety/readability_final.md`).**
   - Lanes and beam marker: **FIXED**, strict rule from 10 m to at least 35 m (1.59 s at 22 m/s). The earlier 12-15 m
     "failures" were the tool looking through the start chunk's sign; the lanes also needed a redesign (two digits, no 1,
     black gantry).
   - Form lectern title: 20 m (0.91 s). Passes the tool's 0.8 s bar, short of doc 19's 1.5 s. Not changed in this pass.
   - The Queue Jumper's lit bib never passes the automated measure (older than this work).

10. **Deviations from doc 19, decided while building:** the beam sweeps ACROSS the corridor (along it cannot be
    threaded); standing still in it holds the Gap; a service board with a lit marker was added; lanes call TWO digits
    (not four) from 0 3 4 7 8, and your lane reads 47 with 0447 beneath; the Staff Corridor is its own chunk; Malice's
    door is pink-red. Not built: the LIGHTS OUT breaker, NOTICES, INSOMNIA levels.

11. **The frame budget does not hold over minutes (item 2, older than this work).** 30-minute release-candidate soak
    numbers are in `docs/RC_REPORT.md`. Needs a CPU profile.

12. **Fonts:** captions ask the OS for a typewriter face; no font file is shipped. Add an OFL typewriter font if you
    want them to look the same everywhere.

13. **Found and fixed in the release-candidate pass** (all had shipped on `story-variety` or earlier):
    script errors every tick from freed runners (Understudies, Stampede: since gore-chaos) and from event placement
    after kills; the Seated screen's fragment text printed over the headline with invisible panels; the Counter's text
    off-screen; the event key F6 also being the Gap key and working for players. `tools/test.sh` now fails on any
    script error.
