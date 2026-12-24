# BAD OMEN: approved horror direction ("Clocking Out")

**Status:** approved by you on 2026-12-25 as the creative direction and implementation baseline.

**Implementation is conditional on passing the Phase 6 human playtest gate** (`gate_report.md`). Nothing below is built before that.

Do not restart concept brainstorming unless implementation evidence reveals a fundamental problem.

## The direction

A workplace horror game about trying to leave work. The company is quietly processing your departure, and you are the one doing the paperwork.

| Role | Element |
|---|---|
| **Spine** | **Clocking Out:** the player can try to go home at any time; the building always finds a reasonable reason to send them back |
| **Core identity** | **The Paperwork** (routine assignments that, if read, are your own offboarding) |
| | **The Replay** (your own recorded night, walking ahead of you hours later) |
| | **The Statement** (the signature sequence) |
| | **The Revolving Door** (the ending: you clock out, and the door turns you back into the lobby, where a fresh card reads IN · 23:00) |
| **Texture** | Microsleeps (rare); a small set of encounters chosen for quality, not quantity |

## Your conditions (binding)

1. **Clocking Out must not become a fetch-quest checklist.** Every requirement is a believable office procedure and adds to the horror.
   - No requirement exists only to send the player somewhere.
   - Each is playtested for "procedure, not padding".
2. **Lights Out is prototyped first.** It must not turn BAD OMEN into a stealth or chase game.
   - Build a throwaway prototype; commit to the full version only after a playtest says it reads as office horror.
3. **The Replay starts lightweight:** edge-of-vision sightings of your recorded route.
   - The psychological effect comes before technical fidelity.
4. **Microsleeps are rare, fair and non-disruptive:**
   - never during input, a procedure, a sequence or a meeting;
   - never block a task.
5. **Gameplay quality over feature quantity.** Encounters in the plan are candidates, not obligations.

## The plan

Each phase ends with automated regression tests and a playable checkpoint. A phase marked **gate** stops for a manual human playtest, whose results are reported before continuing.

| Phase | Content | Gate |
|---|---|---|
| **Gate 0** | the Phase 6 human playtest passes (the prerequisite) | **gate** |
| **H1** | horror infrastructure: beats as validated content, a HorrorDirector (pacing, deterministic, saved), a SequenceRunner (always restores control), an AudioDirector (beds, the missing hum), room light states | — |
| **H2** | Clocking Out and the Exit Checklist: lobby, time clock, security desk, revolving door; requirements as content conditions; escalating, believable reasons | **gate** (procedure, not padding) |
| **H3** | The Paperwork: readable document pages, the night's assignments re-authored, signing once, the Handover Notes | — |
| **H4** | Microsleeps (rare) and desk changes | **gate** (fair, not irritating) |
| **H5** | encounters, chosen by quality: the Coat Pile, the Printer Strip, Hold Music, the Lift That Won't Leave (needs `office-floors` merged); **Lights Out as a prototype only** | **gate** (for Lights Out) |
| **H6** | The Replay, lightweight | **gate** (do players recognise their own route?) |
| **H7** | The Statement | **gate** (memorable, not cheap) |
| **H8** | meetings with agendas (PLAN Phase 8) | — |
| **H9** | the ending (the Revolving Door, both outcomes) and full-night integration | **gate** (a full night) |

**Discarded:** Crawlers and Queue Jumpers as creatures; gravity and rule inversion; the lift drop; the signature that keeps writing; a chased or investigated Replacement; composure as a punishing meter. The Usher becomes a rare, courteous procedural presence.

**Where the full reasoning lives:** the research, the evaluation of every concept and the full specification were given in the session of 2026-12-24/25 and are summarised here. `log.md` records progress against this plan.
