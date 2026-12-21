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

8. **story-variety: the prologue's art is 3D rendered through a comic pass, not drawn.** As agreed (doc 18, the hybrid).
   - Panels 1, 5 and 13 were too dark: **FIXED** (before/after in `docs/story/dark_fix/`).
   - Still weak, judged: 13 (the slump is a rough bone pose; the head reads as a dome more than a head), 5 (the coin of
     the script is tiny at this framing; with Disturbing OFF the fogged head can read as a plain pale head),
     3 (no hands: doc 18 lists it for an illustrator). Panels 6, 10 and 16 and fragments f_001 and f_004 are also very
     dark; they were not part of the fix.
   - An illustrator can replace any panel without code: `"layers": [{"png": "res://...", "depth": 0..1}]` in
     `config/prologue.json`.

9. **Readability of the new tells, as MEASURED by the existing table** (`docs/variety/readability_variety3.md`,
   480x270 measurement, hue-aware column):
   - Beam pass: the service-board marker 30 m (1.36 s at 22 m/s: short of doc 19's 1.5 s at Overdrive; the audio tell
     starts at 45 m = 2.05 s); the floor patch 12 m; the doorway, seen edge-on, never.
   - Form lectern title: 20 m (0.91 s at 22 m/s).
   - Lanes (text metric, a new mode for thin lettering): the board 12 m, a lane's number 10 m. Both PASS at 25 m but
     fail at 12-15 m; I believe the ring catches the ceiling lights there, but that is my judgement, not verified. On the
     screenshots the numbers read clearly from the chunk entry (~45 m). Azrael also reads the number aloud from 50 m.
   - **Your eyes in play would settle these.** Dev: F10 cycles forced chunk types (the new ids are in the list).

10. **Deviations from doc 19, decided while building:**
    - The beam sweeps ACROSS the corridor (a patch moving wall to wall), not along it: a band moving along the run axis
      cannot be threaded at all. Standing still in it stops the Gap draining (otherwise "freeze" was a trap: the
      pursuer drains ~2 s of Gap per second of standing still).
    - The beam got a **service board** hung above the band, with a lit marker tracking the patch: a floor shape alone
      measured readable only from 12 m.
    - Pews in the beam variant stand before and after the band, not in it (the bot steered into them; a player would too).
    - The Staff Corridor is its own chunk (heat 1, a quiet main hall) rather than a variant of quiet_hall / vault_row;
      its inner vault was removed (3 m before the trench, no fair line through both).
    - Lanes: the called lane is clear rather than a wet-floor boost (wet floors do not work upside down).
    - Malice's door sign is his HUD pink-red rather than fire-exit red (red is the threat colour).
    - Not built: the optional variety-6 LIGHTS OUT breaker (its rule exists as Form 9), NOTICES and INSOMNIA levels
      (doc 19 section 5, optional). The Director's "never first inside a combo" rule is in (Mechanics.allowed).

11. **The frame budget (item 2) still does not hold over minutes, with or without the new mechanics.** Measured 120 s,
    gore Stylised, the stress tool: with every mechanic chunk forced in, avg 13.5 ms / p99 28.3 ms / 570 draws; the
    same without them, avg 16.2 ms / p99 45.6 ms / 707 draws. The mechanic chunks are sparser than the combat chunks, so
    they cost less, not more. The prologue: avg 9.3 ms, p99 29.6 ms (page turns build the next page's panel viewports).

12. **Fonts:** the captions ask the OS for a typewriter face (American Typewriter on this Mac) and fall back to Godot's
    default font elsewhere. No font file is shipped. To fix the look everywhere: add an OFL typewriter font (your pick).
