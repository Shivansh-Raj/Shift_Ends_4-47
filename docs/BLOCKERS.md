# Blockers and questions (most important first)

Updated for `gore-chaos`. Items marked RESOLVED stay here so the history is in one place.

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
