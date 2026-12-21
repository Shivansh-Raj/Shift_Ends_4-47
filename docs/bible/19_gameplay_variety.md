# 19. Gameplay variety: moments that make you curious, tense or clever

**Status:** APPROVED and BUILT: all five (variety-1 .. variety-5, branch `story-variety`). Data in
`config/mechanics.json`; teach-then-twist gating in `src/run/mechanics.gd`. Deviations decided while building, and
what was not built (the optional LIGHTS OUT breaker, NOTICES, INSOMNIA): `docs/BLOCKERS.md` #10. Note: section 2.2's
lanes now call **two** digits (four could not be read in time); your lane reads **47** (0447 beneath).

**Goal:** more *kinds* of moment, not bigger numbers. Every mechanic below must:
1. have a clear tell, readable at 22 m/s (at least 1.5 s, which is at least 33 m);
2. be learnable in one run;
3. work in both gravity states (built in the chunk's own frame, like the gore-chaos events);
4. connect to the Gap, Rule Rewriting, the Usher or the companions;
5. be data-driven and plug into the chunk / Director / EventDirector systems.

**The failure test:** if a mechanic makes you stop thinking about the run (stop, puzzle, look around), it fails.

---

## 1. Ideas, ranked

Scores are 1–5 for **Fun**, **Originality**, **Fit** (with the story and our systems) and **Speed-safe** (works in first person at speed). **Scope**: S is about a day, M 2–3 days, L a week or more.

| # | Idea | Fun | Orig. | Fit | Speed-safe | Scope | Verdict |
|---|---|---|---|---|---|---|---|
| 1 | **THE BEAM PASS:** the Usher's search beam sweeps the hall. Moving in it = he notices you; standing still in it = you are "seated" and ignored. | 5 | 5 | 5 | 4 | M | **BUILD** |
| 2 | **NOW SERVING LANES:** a three-lane fork; the board calls a number; take that lane. Later the number is shown 200 m earlier and you must remember it. | 4 | 4 | 5 | 5 | M | **BUILD** |
| 3 | **TWO DOORS (the Run-Mode Shoulder Vote):** Azrael's quiet door or Malice's alarmed door; the next two chunks follow your choice. | 4 | 3 | 5 | 5 | M | **BUILD** |
| 4 | **STAMP THE FORM:** hit a form on a lectern to approve a small rule for the next two chunks (shutters open, queue dismissed, lights out...). Rule Rewriting's little cousin. | 4 | 4 | 5 | 4 | M | **BUILD** |
| 5 | **THE STAFF CORRIDOR:** Moth's chalk arrows mark a panel; break it to take a harder parallel service corridor the Usher can't follow, with the employee's desk and a secret fragment. | 4 | 3 | 5 | 4 | M | **BUILD** |
| 6 | **LIGHTS OUT ON PURPOSE:** hit a breaker. Dormant enemies stay dormant in the dark, but the Usher's beam gets brighter. | 4 | 3 | 4 | 4 | S | **BUILD if time** (it also exists as a form in #4) |
| 7 | **The photocopier:** hit it to print a decoy of you; the Usher follows the copy for 3 s. | 4 | 4 | 4 | 3 | M | Later: lovely, but it overlaps #1 and needs a second "you" model |
| 8 | **The vending machine:** smash it for a random snack buff, or a cursed "Final Notice" that wakes a Queue Jumper. | 3 | 2 | 3 | 4 | S | Cut: shallow slot machine; it adds a reason to stop |
| 9 | **Do Not Look:** a figure advances while it is in the centre of your view. | 3 | 3 | 4 | **2** | M | **Cut:** at speed in first person you must look forward. Looking away from the route is exactly "stop thinking about the run". Its good part (looking matters) lives on in the Dread watchers. |
| 10 | **Cubicle maze / rooms that rearrange behind you** | 3 | 3 | 3 | **2** | L | **Cut:** mazes at 16 m/s are guesswork. The rearranging idea survives as #2's lanes changing after a glyph. |
| 11 | **Stairwell descent / lift shaft chase:** vertical chunks | 4 | 3 | 4 | 3 | **L** | Later: a strong set-piece for a gate boss (doc 03's NEXT), but it needs new camera handling and new geometry |
| 12 | **"Repeat the procedure":** a figure performs a jump-slide-jump sequence and you must repeat it on ambiguous obstacles | 2 | 3 | 3 | 3 | M | Cut: Simon Says at speed; it overlaps the Echo / Understudies |

---

## 2. The five to build

### 2.1 THE BEAM PASS: "Please remain still while being served"

**Rule (one sentence):** the Usher's beam sweeps across the corridor from open doorways. Move through the lit patch and he *notices* you; stand still in it and he takes you for someone seated and passes on.

**Tell:**
- **Sound:** keys jingle and his hum grows from the side.
- **Light:** white-gold light spills from the doorway at least 2 s ahead, and the beam's **floor ellipse** is a hard-edged pale shape.
- **Motion:** the door swings open; dust turns in the beam.

**Choices (the interesting part):**
1. **Thread it:** run through the dark between two sweeps. Fast; it needs timing.
2. **Freeze:** stop inside the beam (below 1.5 m/s) while it passes. Safe, but costs momentum (about 1 s of Gap from the lost speed).
3. **Slide under:** a slide keeps you low. It is *not* stillness, so it does not count. This is learnable: the first time, Azrael says *"Sliding is moving."*

**Cost when caught moving:**
- Gap −0.8 s.
- The **reach** starts (the white glove comes in, as in doc 03), and you break it with a dash or slide as usual.
- The Usher stays kind: he has only *noticed* you. *"Ah. There you are."*

**Connections:**
- the Usher (his attention);
- the Gap;
- companions: Azrael *"Still. Now."*, Malice *"Run through it, coward."*;
- Rule Rewriting: a form or the glyph turns the beams off.

**Teach, then twist:**
- **Teach:** one slow beam in an empty hall, with a sign: `PLEASE REMAIN STILL WHILE BEING SERVED`.
- **Twists:**
  1. Two beams sweeping against each other.
  2. A beam over a pew maze, where freezing means stopping behind a pew.
  3. A beam over a wet floor, where you *cannot* stop. So: thread it, or stamp the form that turns it off.

**Both gravity states:** the beam comes from doorways in the walls, in the chunk's frame.

**Speed tiers:** the sweep period scales with the speed tier (Cruise 2.6 s, Flow 2.2 s, Overdrive 1.9 s), so the dark gap is always at least 0.55 s long at your speed.

**Data:** `config/mechanics.json`, under `beam: {period, width, doors[], dark_min_s}` per variant.

### 2.2 NOW SERVING LANES: "Please remember your number"

**Rule:** a three-lane fork. Each lane's turnstile shows a number. The board at the fork calls one. The called lane is a clear run with a wet-floor boost (Gap +0.4); the other two are a **queue**: turnstiles and benches (Gap −0.3). It is never deadly; a wrong lane just costs time.

**Tell:**
- The board above the fork is visible about 3 s ahead: the chime, a big number, and the board's own light.
- The lane numbers are huge, lit, and in different colours from each other.

**Choice:** read, then steer. One glance.

**Memory twist (learned by zone 2):**
- The board at the fork says `PLEASE REMEMBER YOUR NUMBER`.
- The number was shown about 200 m earlier, on a PA board in a breather chunk, with Azrael reading it aloud.
- That makes it a *memory puzzle in motion*: curiosity, not reflex.

**Story twist:** sometimes one lane shows **0447**, *your* number.
- It is the Usher's lane: a seat waits at its end.
- Taking it costs Gap −1.0 but unlocks a **secret fragment** (f_013 "THE SEAT WITH YOUR NAME").
- Malice: *"That's YOU, Boss. Don't."*
- A real risk/reward choice with story in it.

**Glyph twist:** after a rewrite (upside down), the board reads upside down. The digits are chosen to stay unambiguous (no 6, 9, 2 or 5 in fork numbers).

**Connections:** the Gap; the story number; the companions (Azrael reads numbers aloud; Malice lies about them once Insomnia II is on).

**Data:** fork numbers come from a seeded generator with banned digits; lane contents are authored sub-chunks.

### 2.3 TWO DOORS: the Shoulder Vote comes to Run Mode

**Rule:** two doors end a chunk.
- **Azrael's:** an ash-blue sign, `STAFF ONLY: QUIET PLEASE`.
- **Malice's:** a red sign, `FIRE EXIT: ALARM WILL SOUND`.

Running through one decides the next two chunks:

| | **Azrael's door** | **Malice's door** |
|---|---|---|
| Next 2 chunks | Heat 1 (breather-ish) | Heat +1, with one guaranteed event |
| Gap | +0.3 | — |
| Stubs in those chunks | ×1 | ×2 |
| Story | Affinity to Azrael | Affinity to Malice |

Affinity feeds the existing counters `affinity_azrael` / `affinity_malice` (doc 03) that the endings' dialogue already plans to read.

**Tell:**
- Both companions speak once, about 4 s before the doors (the vote). Lines are P3 so they get through, but **never inside the last 1.5 s** (the decision window).
- The doors' signs glow from 40 m.
- The two lanes are split by a divider for the last 20 m, so the choice is a steering choice, made early.

**Director integration:** this reuses the M3 glyph pause (`waiting_glyph`) as `waiting_fork`. Nothing is built past the doors until you choose, so the next chunks really are the ones you chose.

**Twists:**
- The signs **rewrite themselves** (gore-chaos Dread) while you are not looking. A last-moment re-read, fair because the change happens before the 1.5 s decision window.
- Late game: Malice's door is the *only* door (Azrael has gone quiet: a story beat).

### 2.4 STAMP THE FORM: paperwork as a verb

**Rule:**
- A lectern holds a form, glowing in the glyph's **white-gold**.
- **Hit it with the sword** and it is stamped APPROVED (a big red stamp mark and a THUNK). **Shoot it** and it is "signed", which does the same thing from range.
- The form's rule applies to the **next two chunks**, then lapses.
- Sometimes there are two lecterns, left and right: choose one.

**Forms (data, `config/forms.json`):**

| Form | Rule (next 2 chunks) | Written by |
|---|---|---|
| 12 PERMIT: SHUTTERS | shutters stay open | Azrael (neat) |
| 31 DISMISSAL: QUEUE | dormant Queue Jumpers stay dormant | Azrael |
| 9 POWER: LIGHTS OUT | the next beam pass is dark (no beam); hazards are lit only by their own warm tells | Malice (scrawl) |
| 40 FACILITIES: WET FLOORS | every floor is a boost lane; you cannot stop | Malice |
| 7-B (Dunmore's) | **Do not read.** Random from the above, revealed on stamping | Dunmore |

**Tell:** the lectern's glow and a soft paper rustle are visible about 2.5 s ahead. Each form has a **huge** single-word title (`SHUTTERS`, `QUEUE`, `LIGHTS`, `WET`): readable at a glance, no reading at speed.

**Why it is not just the glyph again:** the glyph flips the *world* (gravity, a big Gap reward). Forms are small, local, timed, and *combine* with the other mechanics:
- LIGHTS OUT turns off a beam pass;
- SHUTTERS opens a cascade;
- WET makes a beam pass unfreezeable.

This is the "teach, then twist" engine.

**Connections:** Rule Rewriting (implemented as `Rules` mods with a chunk-count expiry); the companions (handwriting = who suggested it); Dunmore's form as humour.

### 2.5 THE STAFF CORRIDOR: the optional skill route

**Rule:**
- Chalk arrows (Moth's, doc 03) on a wall lead to a breakable service panel. Hit it to drop into a narrow parallel corridor that runs for one chunk.
- Inside: wall-runs and tight vaults, no enemies. The Usher cannot follow: on exit, Gap +1.0.
- Mid-way: **the employee's desk** (doc 18), the unclosed circle on the notepad, and a **secret fragment** (one per zone).

**Failure:** a missed wall-run drops you through a grate back into the main corridor, with a small Gap cost. Never death.

**Tell:**
- **Sight:** chalk arrows from 40 m.
- **Sound:** Moth's half-step-flat hum.
- **Motion:** the panel rattles.

**Connections:** story (the desk, fragments); the Gap; Moth. It serves skilled players who want to *explore at speed*.

**Both gravity states:** the corridor is a sub-chunk in the chunk's frame.

### (6, if time) LIGHTS OUT on purpose

A breaker panel on the wall: hit it to kill this chunk's lights (the Power Failure event, on demand).
- Dormant enemies stay dormant.
- Hazards show only by their own warm tells.
- The Usher's beam is brighter and the Gap closes by 0.3 s.

This is the same rule as Form 9, as a world object.

---

## 3. Teach, then twist: when each one appears

| When | Teach (alone, simple) | Twist (combined) |
|---|---|---|
| Zone 1, after 800 m | Beam Pass: one slow beam | — |
| Zone 1, late | Number Lanes: board at the fork | Staff Corridor (secret) |
| Zone 2 | Two Doors; Stamp the Form | Lanes from **memory**; Beam + LIGHTS OUT form |
| Zone 3 | — | Doors whose signs rewrite; Beam over WET floors; Lanes upside down after a glyph |
| Zone 4+ | — | Fork → beam pass → form, in one 3-chunk set-piece ("THE APPOINTMENT"): a mini-boss moment with no boss, just three verbs |

The Director gets one new rule: **never introduce a mechanic for the first time inside a combo.** It reads a `Progress` flag per mechanic.

---

## 4. What changes in existing systems

**New chunks:**

| Chunk | Heat | Contents |
|---|---|---|
| `beam_hall` | 2 | |
| `beam_pews` | 3 | |
| `number_fork` | 2 | 3 lanes |
| `door_fork` | 1 | pauses the Director |
| `form_hall` | 1 | 1–2 lecterns |
| `staff_corridor` | — | a sub-chunk, attached to `quiet_hall` variant 1 and `vault_row` variant 2 |

**Existing chunks that change:**
- `quiet_hall`: a variant with the chalk-arrow panel.
- `vault_row`: variant 2, with a staff-corridor panel.
- `ambush_lane`: a variant with a lectern.
- `pew_maze`: a variant under a beam.

**Systems:**
- `run_level.gd`: Director pause generalised from `waiting_glyph` to `waiting_choice` (glyph, doors).
- `Rules`: timed, chunk-counted mods (for forms).
- `companions.gd`: Run-Mode vote lines for doors.
- `Progress`: first-seen flags and affinity.
- `EventDirector`: events can carry a form (e.g. a shutter cascade cancelled by Form 12).

**Validator:** `ChunkValidator` learns the new threat kinds (`beam`, `lane`, `door`, `lectern`, `panel`) and their route needs. `EventValidator`'s lane checks cover the beams.

**Tests:** for each mechanic, rules, tells and data loading; a **bot test that survives it in both gravity states and at all three speed tiers**; readability measurement of each new tell (beam ellipse, lane numbers, door signs, lectern glow).

**Performance:**
- Beams are one spot light each; at most 2 active, counted with the event lights (cap 6).
- Lecterns, doors and lanes are props batched like the Dread props.

---

## 5. Difficulty and replay: variety, not numbers

- **NOTICES** (local, seeded from the date; doc 05's Daily NOTICE). Dunmore pins one or two mutators to the Counter each day. Examples:
  - `NOTICE 4: The beam is brighter today` (beams are wider);
  - `NOTICE 12: All forms are in Malice's handwriting` (only chaotic forms);
  - `NOTICE 30: Numbers are called in reverse`;
  - `NOTICE 47: Your number will be called` (0447 lanes everywhere; more fragments, less Gap).
- **INSOMNIA levels** (after the SLEEP ending, doc 05). Each level adds a **twist rule**, not more health:

  | Level | Adds |
  |---|---|
  | I | Lane numbers are shown only once, earlier. |
  | II | Malice lies about one number per run (and admits it at the Seated screen). |
  | III | Two beams in every beam pass. |
  | IV | Forms rewrite themselves before you stamp them. |
  | V | The Usher walks *beside* you in breathers, silent, and the beam passes are his. |

- **Sentences** (doc 05): "Never freeze in a beam", "Always take Malice's door", "Stamp every form". Each is a run-long rule with a Stubs bonus.

All of this is local. No server.

---

## 6. Build plan (after your approval)

| Stage | Tag | Contents |
|---|---|---|
| variety-1 | `variety-1` | THE BEAM PASS (chunks, data, tells, Usher hook, tests, bot in both states and three tiers, readability) |
| variety-2 | `variety-2` | NOW SERVING LANES (including memory and the 0447 lane) |
| variety-3 | `variety-3` | STAMP THE FORM (Rules expiry, forms data, combos with Beam) |
| variety-4 | `variety-4` | TWO DOORS (Director `waiting_choice`, Run-Mode votes, affinity) |
| variety-5 | `variety-5` | THE STAFF CORRIDOR (sub-chunks, Moth, fragments) |
| optional | `variety-6` | LIGHTS OUT breaker |

Story stages (doc 18) come first: `story-1` to `story-3`.

**Honest risks:**
- The Beam Pass "freeze" rule asks a runner to *stop*. That is its point, and also its danger. I've made stopping always optional (thread it instead) and never required except under the WET combo, where the form is the answer.
- Two Doors changes the Director's pacing. The soak and Director-violation tests will tell us whether it breaks heat waves.
- Each new mechanic adds props: watch draw calls, which are already over target (BLOCKERS #1).
