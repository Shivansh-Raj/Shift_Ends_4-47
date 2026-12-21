# story-variety: report

Branch `story-variety` (from `gore-chaos`). Not merged into `main`.
Tags, in order: `story-1`, `story-2` (one commit), `story-3`, `variety-1` … `variety-5`.
**All 20 test suites green** at every tag (`tools/test.sh all`).

Throughout, **measured** means a test, a tool or a timer produced the number. **Judged** means I looked at screenshots
and formed a view; I have not played it with a mouse and keyboard.

---

## 1. What works (measured)

### The prologue, THE NIGHT SHIFT (doc 18, the hybrid)
- **16 panels, 4 pages, 150 s.** Lettering includes captions, balloons in each speaker's style (Azrael's ruled paper,
  Malice's flame, the guard's small balloon) and sound effects. There are 19 synthesised sounds and loops.
- **Story beats, checked by tests:**
  - Malice first speaks in panel 11 and Azrael in panel 12.
  - Malice is cut off mid-word at 4:47.
  - The guard speaks only after the collapse.
  - No gore or self-harm words appear in any lettering.
- **Settings:**
  - Disturbing OFF removes the long arm (panel 8) and replaces the eyelids with a plain cut (panel 9). It also turns the
    reflection's face into a grey blur (panel 5).
  - Comfort dims panel 14's sweep.
- **Where it plays:**
  - On first launch, after loading. The run waits paused behind it, and the last panel zooms through its border into
    the run.
  - From the Esc menu ("Replay the prologue").
  - From the Counter: **P** opens "Form 0".
- **Controls:** SPACE shows the panel's lettering, then moves on. ESC twice skips.
- **The real first-launch flow passes 9/9 checks** with the actual Main and a throwaway save (`spike/prologue_flow`).

### Fragments and echoes (story-3)
- **Fragments as panels.** Every fragment has 1–2 comic panels on the Seated screen and at the Counter. Doc 18's new
  fragments are in: f_007 to f_012.
- **Two secret fragments** that unlock outside the story order: f_013 THE SEAT WITH YOUR NAME and f_014 THE DESK
  BEHIND THE WALL.
- **Echoes in the run:**
  - Clocks are stuck at 4:44 and turn to **4:47** when you are seated.
  - Your number is always **0447**.
  - The email subjects ("RE: RE: URGENT", "RE: you") join the self-rewriting signs.
  - The OVERTIME poster is a little more wrong each time you see it.
  - A lit desk appears **once per 1000 m zone**, in a breather. This is tested with Disturbing on and off.
  - Malice's "Remember the matchbook?" plays once, and only after the prologue.

### The five mechanics (doc 19)
Every mechanic is data-driven from `config/mechanics.json` and uses teach-then-twist gating. Each one is never first
inside a combo, and the same mechanic appears at most once in any five chunks. Every chunk passes the validator in both
mirrors and works upside down. Every mechanic is **run by the bot, right way up and upside down, with no soft-lock and no
rescue**.

| Mechanic | Rule (tested) | Bot result |
|---|---|---|
| **Beam Pass** | Moving in the beam: Gap −0.8, and a glove reach you break with a dash or slide, never for a reward. Still in it: the Gap does not drain. Sliding counts as moving. At every moment of the sweep a lane stays dark for 0.55 s, at every speed tier. | Threads every beam at Cruise, Flow and Overdrive, and upside down: **0 noticed** |
| **Now Serving Lanes** | Called lane: Gap +0.4. Queue: −0.3. Your 0447 lane: −1.0 and the secret f_013. Memory twist: a breather shows your number and the next fork calls it. Digits are only 0 1 3 4 7 8, so they read the same upside down. | Takes the called lane every time, at Cruise, Overdrive and upside down |
| **Stamp the Form** | SHUTTERS, QUEUE, LIGHTS, WET and 7-B each act on **exactly the next two chunks**, then lapse. LIGHTS turns off the next beam (the combo). Works by sword or shot. | Stamps a form in every hall it passes, both ways up |
| **Two Doors** | Nothing is built past the doors until you choose. Azrael's door: Gap +0.3 and two heat-1 chunks. Malice's: heat +1, a guaranteed event and +8 Stubs. Both feed the affinity counters. The vote comes 3.2 s early; the rewrite swap happens 2.15 s before the window. | Takes either door, both ways up |
| **Staff Corridor** | The panel blocks the way in until broken. The desk unlocks f_014. Falling into the trench costs −0.4, with a ramp out and never a death. The exit pays +1.0, once. | Runs it every time on the staff policy; on the default policy, ignores it and runs fine |

---

## 2. Numbers

**Performance.** 1080p on this Mac (Radeon Pro 5500M), 120 s, Stylised gore, the stress perf tool (12 enemies alive,
one killed every 0.45 s), vsync off.

| Run | Average frame | p99 | Frames over 17.5 ms | GPU | Draw calls (max) | VRAM |
|---|---|---|---|---|---|---|
| Every mechanic chunk forced in (`variety=1`) | 13.53 ms (74 fps) | 28.3 ms | 1476 of 8869 | 11.43 ms (world 5.54, fog 0.97, post 1.38, vfx 1.94, ui 1.57) | 570 | 377 MB |
| The same without them | 16.15 ms (62 fps) | 45.6 ms | 2017 of 7429 | 12.18 ms (world 6.17, fog 1.06, post 1.45, vfx 1.96, ui 1.51) | 707 | 394 MB |
| The prologue (`spike/prologue_flow`, played at ×12) | 9.34 ms | 29.6 ms | — | — | — | — |

- The mechanic chunks are sparser than the combat chunks, so they cost less, not more.
- The long-run frame creep (BLOCKERS #2) predates this branch and is unchanged: the per-minute frame time rises in both
  runs.
- **Lights added:** one spot per beam (at most 2 on screen, because mechanics are spaced 5 chunks apart), one small omni
  per lectern and one at the desk. Event lights stayed at most 2 in the measured run.
- **Peak counts** (gibs 7, decals 128, particles 248) are the gore system's, unchanged.

**Readability.** Measured with the existing table (`docs/variety/readability_variety3.md`, hue-aware column, lead time at
22 m/s; the doc 19 target is 1.5 s):

| Tell | First readable at | Lead time at 22 m/s |
|---|---|---|
| Beam service-board marker | 30 m | 1.36 s |
| Form lectern title | 20 m | 0.91 s |
| Lanes board / lane number (text metric) | 12 m / 10 m | — |
| Beam floor patch | 12 m | — |

- The beam's audio tell starts at 45 m (2.05 s at 22 m/s).
- The lanes' numbers pass at 25 m but fail at 12–15 m. See BLOCKERS #9.
- **These short visual distances are this report's main open question.**

---

## 3. What's weak (judged, from screenshots)
- **Three prologue panels need work:**
  - Panel 1 is very dark.
  - Panel 5's reflection is busy.
  - Panel 13's head-down pose is a rough bone edit.
- **Panel 3 has no hands**, only the employee's sleeve. It is on doc 18's illustrator list.
- **Some lettering sits small in the frame.** The comic look holds, but a few panels' speech balloons are small against
  the art.
- **The 3D-through-shader stiffness doc 18 warned about** is visible wherever a figure is the subject.
- **Tells at the edge of the measuring method:** the beam's and the lanes' visual tells are at or just under the
  method's limits. The lanes' screenshots read better than their numbers.

## 4. What's risky
- **The Beam Pass asks a runner to stop.** It is optional: every beam can be threaded, and the bot always threads it.
  Whether stopping *feels* good is untested by a human.
- **Two Doors changes the Director's pacing for two chunks.** The Director tests pass, but this has not been soaked for
  30 minutes. I did not re-run the gore-chaos soak.
- **Caption fonts come from the OS.** Captions use American Typewriter on this Mac and the default font elsewhere
  (BLOCKERS #12).

---

## 5. Screenshots
- **The prologue's four pages:** `docs/story/prologue_page1-4.jpg`.
- **Disturbing OFF:** `docs/story/disturbing_off_p05_p08_p09.jpg`.
- **Fragments:** `docs/story/fragments_1-6.jpg`, `fragments_7-12.jpg`, `fragments_secret.jpg`.
- **Mechanics in the corridor, both gravity states:** `docs/variety/beam_pass.jpg`, `number_lanes.jpg`,
  `form_hall.jpg`, `two_doors.jpg`, `staff_corridor.jpg`.

## 6. How to run
**The prologue:**
- Launch the game. It plays once: your save has never seen it.
- Afterwards: **Esc → Replay the prologue**, or **C** on the Seated screen, then **P**.
- In the prologue: **SPACE** shows the lettering, then the next panel; **Esc twice** skips.

**The mechanics in play:** they appear from about 800–1400 m into a run, teaching version first. To force one (dev build):
- **F10** cycles the forced chunk type: `beam_hall`, `beam_pews`, `number_fork`, `form_hall`, `door_fork`,
  `staff_corridor`.
- **F7** pins the Gap.
- **F6** forces an event.

**In play:**
- **Beam:** run where the marker isn't, or stand still under it.
- **Forms:** shoot or slash the lectern.
- **Doors:** steer into a lane before the divider.
- **Staff Corridor:** shoot the panel the chalk arrows point at, and veer in.

**Tests and tools:**
- Tests: `tools/test.sh story`, `tools/test.sh variety`, `tools/test.sh all`.
- Screenshots: `spike/story_shots.tscn` (add `frags=1` for the fragments) and `spike/variety_shots.tscn`.
- First-launch check: `spike/prologue_flow.tscn`.
- Performance: `spike/perf_real.tscn -- variety=1`.

## 7. Top 3 things to look at
1. **Watch the prologue once, as a player would on first launch.** Is the hybrid look good enough? Which panels should go
   to an illustrator? I'd start with 1, 3, 5 and 13. The script and the story beats are as you approved them.
2. **Play each mechanic with F10, at speed.** The three things to judge:
   - whether the beam's marker and the lane numbers read in time (the numbers say "just");
   - whether stopping in the beam feels like a choice or a trap;
   - whether Two Doors' Malice side is worth taking.
3. **Decide the open items:**
   - the deviations from doc 19 (BLOCKERS #10);
   - a typewriter font for the captions;
   - the long-run frame budget, which needs a CPU profile (unchanged from gore-chaos).
