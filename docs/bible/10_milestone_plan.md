# 10. Milestone Plan: Minimum Playable Run (MPR)

Status: **PLAN FOR APPROVAL. No gameplay code written for Run Mode.** Git is initialised (`main`, baseline commit `e18dbbd`); every milestone ends with a commit and a tag (`mpr-m1` ...).

Ordering principle: **riskiest unknown first**. The biggest unknown is not tech, it is *"is 12-22 m/s first-person readable at 270p, and does it feel overwhelming rather than merely busy?"* So Milestone 1 is a throwaway-quality greybox that answers exactly that, and nothing is built on top of it until you've played it.

Every milestone has the same four checks, always:
- **Automated:** `tools/test.sh all` green (existing 122 checks + new ones).
- **Web:** re-export, single-threaded, Compatibility; load + play smoke in the served build; report frame time and draw calls.
- **Chaos check (amendment 1):** I log, per stretch of the run, *threat events per 10 s*, *juice events per 10 s*, *time at < 12 m/s*, and *time with no threat on screen*. Any 10 s window below the floor is **flagged in the report and tuned** before I hand over. Floors: >= 4 threat events, >= 5 juice events, no more than 1.5 s with nothing threatening on screen, outside designated breathers (max 8 s, one per ~45 s).
- **Honest report:** what works / doesn't, how to run, what to hand-test.

Size key: S <= 1 day-equivalent of work, M ~ 2-3, L ~ 4+.

---

## M1 - Greybox Feel Test  [L]   (amendment 2 + 3)
**Proves:** the core fantasy works. A 12-22 m/s run with a Gap, a visible/audible Usher and a Seated ending is thrilling, readable and replayable at 270p. It also settles whether Run Mode needs a higher internal resolution or different visual grammar.

**Built (all placeholder art/audio):**
1. **Run Mode flag** (`Game.mode = RUN | GYM`); HP removed in RUN, Gap model in its place.
2. **Gap model** (seconds; max 12; start 9): events from doc 6 (hit -1.5, fall -2.5, shutter -1.0, chain +0.4, kill +0.3, near-miss +0.2, slow penalty).
3. **The Usher presentation**, the part that replaces a rear camera:
   - *shadow:* your shadow on the floor/walls lit by his beam, swinging with Gap;
   - *beam:* a warm cone sweeping surfaces behind you (light + decal), visible in reflections;
   - *audio:* keys/footsteps/cough layers, panned, rate and volume tied to Gap; the half-step-flat hum;
   - *edge glare:* post-shader warm vignette from the borders as Gap < 4 s;
   - *reflections:* a mirror/window/wet-floor prop that shows a tall silhouette (cheap planar-fake: a flipped billboard + beam, not real reflections);
   - *Reach:* a white glove entering the bottom of frame at Gap < 1.5 s; dash/slide breaks it.
4. **Seated scene:** house-lights fade, a chair under you, run stats, "again?" (< 4 s retry; one key).
5. **5-6 greybox chunks** (Waiting Room blockout): straight vault, slide-under shutter, wall-run corridor, gap, side-ambush lane, ceiling-drop lane. Simple fixed-order chaining with **mirror flip** so 6 chunks play like 12; **not** the full Director.
6. **Basic threats (placeholder):** Queue Jumper (reuse Rusher, ambush from side), Closing Shutter, Wet Floor boost lane, a pit with a catch-ledge. (Crawler/Whistle/Bell/Mattress are M2.)
7. **Run-Mode combat profile:** hit-stop capped; sword swing no longer roots the player; kill lunge adds speed (doc 1 R2).
8. **Speed harness (dev only):** a `Heat/Speed` debug panel that applies a **tailwind assist** to hold a target speed (12 / 16 / 20 / 22 m/s) so I can *test readability at a controlled speed* without needing a perfect player; plus a **readability capture tool** that screenshots each hazard class at 15 / 25 / 40 m and measures on-screen pixel size and luminance contrast against background.
9. **Minimal Usher chaos**: at Gap < 3 s, camera shake + the speed lines already in the shader.

**Exit test (automated):**
- Gap unit tests (every delta, clamps 0-12, slow penalty, reach-break cooldown).
- Usher phase tests (Shadowing -> Closing -> Reaching -> Seated at the right Gaps).
- Run-bot completes each chunk, both mirrored; no soft-locks; catch-ledge never traps.
- Readability capture produces the table (below) for all hazard classes at 12/16/22 m/s.
- Web build loads and runs a full run to Seated.

**What you should hand-test:**
- Run the same 6 chunks at **12, 16, 20, 22 m/s** (panel). Can you tell, *in time*, what to do about: shutter, ambusher, ceiling drop, gap, wet floor?
- With the sound **off**: is the Usher still felt? With the screen **off** (eyes closed): is he still heard?
- Do you feel the **Gap** without a number? Is "Reaching" scary or just annoying?
- Is the run **too quiet** anywhere (chaos check)? Where?
- Seated -> next run: does it make you hit "again"?

**Reported honestly afterwards (amendment 3):** a table of *pixel size and contrast at the reaction distance* per hazard, pass/fail against my thresholds (>= 10 px tall/wide for anything that needs a response, >= 3:1 luminance contrast vs background), the lead time actually available at each speed, and **fixes if it fails** (see "Readability toolbox" below).

**Existing-code changes (doc 7 numbering):** #1 HP -> Gap; #2 run profile; #5 kill plane/catch-ledge; #10 glare/shadow/reflection shader uniforms; #11 Usher spatial audio layers (code-generated).

---

## M2 - Combat in Motion + Chaos Layer  [L]
**Proves:** fighting while sprinting is satisfying and *spectacular*, not a speed bump. This is the amendment-1 milestone. Second riskiest because the existing combat was designed to stop and trade blows.

**Built:**
- **Full MPR threat roster:** Queue Jumper (side ambush, final tells), **Drop-Ceiling Crawler** (above), **Whistle-Blower** (Usher interaction), **Parry Bell**, **Bounce Mattress**, Shutters (tall/low), Wet Floor.
- **Aim/target assist for running:** wider cone, lane-forward bias, lead-the-target for the gun and powers; sword pass-through strikes.
- **Juice without stalls:** **enemy-local hit-stop** (freeze only the enemy and its VFX, not the player or the world), kill bursts, screen distortion on detonate, parry shockwave that clears the lane, speed-boost on kills, shaped camera kick, shell/impact particles; a **juice budget** so effects never hide telegraphs (cap flash alpha and shake while a telegraph is within 25 m).
- **Density tooling:** a `ThreatPlan` per chunk marks threat slots; chaos meter log (the check above).
- **Enemy pooling and per-zone prewarm** so spawning never hitches.

**Exit test (automated):** damage/stun/parry/ambush behaviours (reusing the enemy tests); **budget test**: 12 live enemies + effects keep the frame under budget in the headless profiler; Whistle -> Gap -1.5 s unless killed first; token system releases when chunks free enemies.
**Hand-test:** Do kills feel like **fuel**? Does a parry on a Queue Jumper feel **huge**? Is there a moment where you want to stop and fight (that's a fail: tune)? Does the screen ever become unreadable (juice too heavy)?
**Existing-code changes:** #2 (tuned), #6 pooling/prewarm, #7 token cleanup.

---

## M3 - The Rewrite at Speed: Gravity Dial + Glyph  [M]
**Proves:** rewriting reality mid-sprint is readable, safe and the best moment of the run (not a nausea risk).

**Built:** `DialSystem` (extends `Rules`), the **Rule Glyph** (white-gold, pulses in the next-state colour, ghost preview of the new state), strike by sword/gun/power, 0.4 s horizon-roll blend with a **safe frame**, per-dial sting + banner + chip (already prototyped in M6 UI), **chunks authored valid in both gravity states**, **comfort option** (reduced roll). Hazards on the opposite surface so flipping is a real choice.
**Exit test:** every glyph chunk is traversable by the run-bot in **both states**; a flip never places the player inside geometry; Gap +1.0 on rewrite; blend never exceeds the safe-frame rule.
**Hand-test:** Can you decide in one glance? Does flipping at 20 m/s make you queasy? Do you *want* to flip, or only when forced?
**Existing-code changes:** #3 zone-scoped rules/dials; confirm `Game.gravity_dir` blending with the camera rig.

---

## M4 - Director, Chunk Pipeline and Streaming  [L]
**Proves:** the 2-3 minute run (about 2,000-3,000 m) can be assembled from ~14 authored chunks without seams, repetition fatigue, memory growth or web hitches.

**Built:** chunk **data format** (doc 7), authoring helpers + **chunk validator** (sockets, both-state traversability, quiet windows, marker sanity), the **Director** (pacing waves, Heat curve, no-skill-triple, skill-nudge, **mirror/flip and enemy-variant modifiers**, seeding), **streaming** (5 chunks ahead, free behind), **origin rebase** during a breather, zone **Threshold** stub for later zones, ~14 chunks.
**Exit test:** *soak*: the run-bot plays 200 seeded runs of 3 min: zero soft-locks, no memory growth beyond a bound, no dropped chunk, Director obeys rules (distribution report). Web: 3 consecutive runs with no frame spike > 100 ms and stable memory.
**Hand-test:** play 5 runs: does it feel *authored* but not *memorised*? Do you notice repeats (and is that OK)?
**Existing-code changes:** #9 origin rebase (a root-translate instead of true floating origin; see risks), #12 web memory, #6 per-zone prewarm.

---

## M5 - The Voice of the Run: Dialogue + Procedural Music  [M]
**Proves:** companions add intensity and personality without ever covering a critical moment; placeholder procedural music reinforces the Gap.

**Built:** `LineDirector` (priorities 0-4, blackout windows from chunk `quiet_windows`, rate limit, staleness, two-speaker rule, clipped-interrupt "-"), memory counters/flags (`deaths_by`, `runs`, `best_distance`...), `lines.json` with **~60 lines across the 24 situations**; migrate existing `banter.json`; Shoulder Vote kept (PG-13). **Procedural music:** a small generator (pre-rendered `AudioStreamWAV` loops at load, like our SFX, to avoid web-audio underruns): muzak at 60 bpm that **detunes and adds a second melody** as Gap shrinks; ducking under high-priority lines.
**Exit test:** simulated event streams verify priority, blackout, staleness and callbacks (no line during a telegraph; a P4 line is never cut); music layers switch by Gap; web audio smoke test.
**Hand-test:** do lines ever step on a decision? Do repeats feel like memory? Is the music a help or noise at full chaos? Is it still funny at run 20?
**Existing-code changes:** #8 Companions upgrade, #11 music/ducking.

---

## M6 - Meta-Loop: Score, Stubs, Fragments, Save, Incident Report  [M]
**Proves:** *one more run* works: there's a reason to retry and something to show for each run.

**Built:** `RunScore/Style` (chains, near-miss detection, kills), **Stubs** (auto-credited), the **Seated screen** with fragment (images are placeholder cards, text real), **Incident Report card** (PNG to a local folder), `user://progress.json` (best, Stubs, fragments, flags), **the Counter** minimal static hub (view fragments; permits shop *shell* only), `Save` + load. Fragments 1-6.
**Exit test:** save/load round-trip, corruption fallback, fragment unlock order, Stubs maths, Incident Report renders from a fixed event log.
**Hand-test:** retry loop under 4 s? Do you want the next fragment? Is the Incident Report something you'd show someone?
**Existing-code changes:** none (new modules) except the Seated screen hooking into Run end.

---

## M7 - Onboarding and MPR Hardening  [M]
**Proves:** a stranger can learn the game in 90 s, and the MPR is stable on desktop and web.

**Built:** the **scripted 90 s tutorial run** (doc 6.5; fixed seed, guaranteed catch ~600 m), hint glyphs on repeated failure, first-run flag, settings (comfort, sensitivity, volume, render height 270/360), **performance pass** (draw calls, particles, shader prewarm), **web hardening** (loading screen, click-to-start, audio unlock), pause menu, `README` update, final chaos pass.
**Exit test:** full test suite + soak; tutorial completion by the bot; web smoke on a clean browser profile; frame budget report.
**Hand-test:** give it to someone with no briefing: do they reach the first Seated unprompted? Where did they stall?
**Ends with:** the MPR sign-off. Phase 2 (Hub/Permits/NEXT/Understudy) is a separate plan.

---

## Readability toolbox (applied if M1's table fails)
At the assumed FOV (~90 deg horizontal) and 270p, the focal length is ~240 px, so an object of width w at distance d spans ~240 * w / d px. A 1.5 m obstacle at the 26 m needed for a 1.2 s reaction at 22 m/s is ~14 px; a 0.6 m low hazard is ~6 px (**too small**). Fixes, in order of cost:
1. **Size and stripes:** every hazard has a minimum *visual* footprint (>= 1 m tall or a **floor stripe/glow footprint** that extends the shape along the floor toward the player).
2. **Colour grammar:** warm-lit threats against cool environments, white-gold glyphs, outlines already in the post shader; widen outline threshold for threat-tagged materials.
3. **Lane lights:** floor lights that *point at* the hazard lane.
4. **Longer lead at high speed:** telegraph by *time*, so chunk authoring places hazards by `speed * lead`.
5. **Render height 360p option** (the setting exists; test cost on web).
6. **Reduce FOV kick** past 18 m/s so the focal length doesn't collapse.

## Risks and recommended changes to the bible
| # | Risk / finding | Recommendation |
|---|---|---|
| 1 | **Speed range:** sprint is 12 m/s; anything above comes from slides, dashes, boosts. 12-22 needs deliberate sources. | **Change:** define three speed tiers by *Flow* (a decaying style-chain bonus, not a new meter UI): **Cruise 14** (Run-Mode base), **Flow 18**, **Overdrive 22**. Kills, wet floor, mattress and chains feed it. (This is the "lightweight momentum flourish" the original brief asked for, not a Chaos Meter.) |
| 2 | **Chaos vs readability** pull against each other. | **Change:** add the **juice budget** and the **threat-class-per-2-s** cap (max one *new* threat class per 2 s); chaos comes from *layering readable things*, not noise. |
| 3 | **Hit-stop conflicts with flow** (doc 1 R2) but amendment 1 wants heavy kill juice. | **Change:** replace global hit-stop in Run Mode with **enemy-local hit-stop** plus camera/FX punch. |
| 4 | **Run length:** 2-3 min at ~15 m/s is ~2,000-2,700 m, while 14 chunks cover only ~560 m. | **Change:** chunks get **mirror/flip + enemy-variant modifiers**; Director limits repeats within 4 chunks. Zone 1 targets ~2,400 m before Heat plateaus. |
| 5 | **Floating origin** is complex and risky for projectiles, respawns, tweens. | **Change:** **rebase by translating the whole run root** (player, chunks, enemies, projectiles) by a fixed offset at a breather boundary in one frame; avoid true floating origin. |
| 6 | **Gravity flip nausea.** | Comfort option from M3, 0.4 s blend, horizon roll, never during a hard landing. |
| 7 | **Web audio** with generated music in single-threaded WASM may glitch. | Pre-render music loops to `AudioStreamWAV` at load (same technique as SFX); verify at M5; fall back to fewer layers. |
| 8 | **Performance under chaos** (particles, lights, dense enemies in Compatibility). Earlier baseline ~9 ms at ~500 draw calls on this Mac. | Budgets: **<= 600 draw calls, <= 12 live enemies, <= 5 dynamic lights**; verified each milestone by the profiler (draw calls and frame *work*, not just wall time, because your background backtest job adds noise). |
| 9 | **I can't play it.** Feel is unverifiable by me. | Every milestone's hand-test list is *your* gate; I report only measurable facts plus screenshots, and say so. M1 is deliberately short for this reason. |
| 10 | **Placeholder art may mask or exaggerate readability.** | M1's readability table is measured on *grammar* (size, colour, contrast, motion), which survives the later art swap; re-verify when art lands. |

## Existing-code changes by milestone (doc 7.4)
| Doc 7 item | Milestone |
|---|---|
| #1 HP -> Gap (Run flag) | **M1** |
| #2 Run-Mode combat profile | **M1** (basic), **M2** (tuned) |
| #5 Kill plane relative to chunk, catch-ledges | **M1** |
| #10 Glare / shadow-beam / reflection shader | **M1** |
| #11 Usher spatial audio | **M1**; music/ducking **M5** |
| #6 Enemy pooling + prewarm | **M2**, stressed in **M4** |
| #7 Rusher token cleanup | **M2** |
| #3 Zone-scoped Rules / Dials | **M3** |
| #9 Origin rebase | **M4** |
| #12 Web memory/streaming | **M4**, smoke every milestone |
| #8 Companions priority/memory upgrade | **M5** |
| #4 Chunk-local layout swaps | **Deferred** to zone 2 (architecture hook only) |
