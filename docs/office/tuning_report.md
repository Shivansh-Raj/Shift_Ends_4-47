# Tuning pass: the full night (analysis only, nothing changed)

**Date:** 2026-12-26 · **Build:** `office-core` at `fc7163a` · **Tools:** `spike/tuning_night.gd` (content timeline + an untouched night through the engine, 3 seeds), `spike/tuning_played.gd` (a played night approximated: alternating 10 min at the desk idle / 10 min walking Floor 1, a print at 00:16, a lift ride at 01:25; 6 seeds).

## 1. The night's shape

| Arrives | Ref | Deadline / audit | Window |
|---|---|---|---|
| 23:01 | TS-2300 | 23:20 / 23:30 | 19 min |
| 23:30 | ATT-2330 | 23:55 / 00:05 | 25 |
| 23:45 | LEG-2345 | 00:10 / 00:10 | 25 |
| 00:15 | OPS-1215 | 01:00 / 01:15 | 45 |
| 01:20 | HR-0120 | 01:50 / 02:00 | 30 |
| 01:30 | CAL-0130 | 01:50 / 01:50 | 20 |
| 02:00 | FAC-0200 | 02:50 / 02:50 | 50 |
| 02:30 | SEC-0230 | 02:55 / 03:00 | 25 |
| 03:05 | PRN-0305 | 03:40 / 03:40 | 35 |
| 03:20 | MSG-0320 (call) | 03:50 / 04:00 | 30 |
| 03:35 | SGN-0335 | 04:20 / 04:20 | 45 |
| 03:40 | STM-0340 | 04:40 / 04:40 | 60 |
| 03:45 | HND-0345 | 04:40 / 04:40 | 55 |

Concurrent assignments per 10 minutes: 0–2 all night, then **3 from 03:40 to 04:10**, on top of the whole leaving procedure (request at Security, ten minutes' wait for approval, handover, statement, clocking out) before the ending window (04:30–04:44 stall). No dead stretch of 20 minutes or more; short waits at 23:20, 00:10, 01:50 (each about ten minutes; "Wait for the next mail" covers them). Meetings: 1:00 sync (playable), 3:00 review (occupied; scheduling-only invites).

## 2. Beats (the director)

- **The cap shapes everything:** 2 per game hour with a 15-minute gap gives about **11 beats a night**, in every run (untouched and played).
- **Spacing is good:** gaps of 20–40 game minutes; no two high-intensity beats closer than 20 minutes; every hour keeps a quiet stretch (the plan's targets hold).
- **Ambient beats take half the slots:** over 6 played nights the hum drop and corridor dim took 33 of 66 slots. The authored ones are starved:

| Beat | Fired in 6 played nights |
|---|---|
| hum_drop | 18 |
| corridor_dim | 15 |
| replay_distant | 13 (up to 3 in one night: repetitive) |
| microsleep | 8 (1–2 a night: about right) |
| printer_strip (arming) | 4 (armed between 01:50 and 03:40) |
| replay_signin | 3 |
| replay_paper | 2 |
| replay_lift | 2 |
| pod_flicker | 1 |
| replay_printer | **0** |
| replay_desk, desk_diff | 0 here, but a limit of the model (it never records you at your desk, which those need); in real play they can fire |

- Beats within five minutes of a deadline: four in a typical night (dims and hum drops). Harmless (atmosphere; never over input), noted only.

## 3. Findings and proposals, ranked

| # | Finding | Severity | Proposal |
|---|---|---|---|
| 1 | **The ending can become unreachable.** The supervisor's approval comes ten minutes after your request, but the clock stalls at 04:44: request after about 04:34 and it never arrives (tested: 04:30 approved, 04:38 never). | **Bug (blocks the ending)** | The reply always arrives before the stall: schedule it at the earlier of +10 min and 04:43; if the request is made at or after the stall, the reply comes at once ("The supervisor has already signed it."). |
| 2 | **Ambient beats crowd out the authored ones** (half the slots); the printer imitation never fires; the Replay's later stages are rare. | High (the designed moments are what the gates ask about) | Mark the three ambient beats as *filler*: the director picks them only when no authored beat is eligible. Expected: every night gets 3–4 Replay stages, the printer imitation and the strip. |
| 3 | **The Printer Strip's arming competes for a slot**, so it can arm too late to meet a print. | Medium | Arm it with a timed event at 01:50 (it is still once, and still needs your print in that room), not a director beat. |
| 4 | **The distant sighting repeats** (up to 3 a night). | Medium | Cooldown 25 → 40 minutes (at most 2 a night); the late "closer" variant stays separate. |
| 5 | **The last hour is a crunch:** three assignments plus the leaving procedure in 03:40–04:30. | Medium (it is meant to narrow, but it may overwhelm) | Move SGN-0335 to 03:10 (deadline 03:55), so the two-floor round is done before the handover and statement arrive. Optionally a one-line hint in the handover mail: "Lodge your departure request early: approval takes ten minutes." |
| 6 | **The Coat Pile depends on making a coffee**, and nothing invites it. | Low | Your desk mug's line becomes "Your coffee. Cold by now. (There is fresh in the Kitchenette.)" |
| 7 | **Hold Music (01:17)** rings just after the audit (01:15) and before HR-0120 (01:20): you are likely reading or on your way upstairs, so it often goes to voicemail. | Low (the voicemail is its own small beat) | Leave it, or move it to 02:15 (a calmer stretch inside FAC-0200). |

## 4. What this pass cannot judge

How it feels: the rate of microsleeps and sightings in real play, whether the crunch is exciting or unfair, whether the moments land. Those are your gate questions (`playtest_combined.md`). Re-run both scripts after any change: they print the same tables.

## 5. Applied (2026-12-26, all seven, on the user's go)

| # | Change | Where |
|---|---|---|
| 1 | The supervisor's reply is scheduled at min(request + 10 min, 04:43), or at once if the clocks have already stopped. | `Shift` `request_departure` |
| 2 | `hum_drop`, `corridor_dim`, `pod_flicker` are `"filler": true`; the director picks filler only when no authored beat is eligible. | `content/beats`, `HorrorDirector._pick` |
| 3 | The Printer Strip is armed by a timed event at 01:50 (`ev.strip_arm`), no longer a beat; it still only happens before 04:00. | `content/events/strip_arm.json`, `Shift._printer_strip` |
| 4 | `replay_distant` cooldown 1500 → 2400 (at most twice in its 00:30–01:45 window). | `content/beats/replay_distant.json` |
| 5 | The overtime sign-off round arrives at 03:10, due 03:55, and is now SGN-0310 (the ref follows its time; the internal id stays `task.sgn_0335`). The handover mail adds: "If you mean to leave on time, lodge your departure request with Security early: approval takes ten minutes." | `content/tasks|mail/sgn_0335.json`, `content/mail/hnd_0345.json` |
| 6 | The cold mug: "Your coffee. Cold by now. (There is fresh in the Kitchenette.)" | `DeskStation` |
| 7 | Hold Music rings at 02:15 (id unchanged, `call.hold_0117`). | `content/calls/hold_0117.json` |

**Re-run of `spike/tuning_played` (6 nights), before → after:**

| Beat | Before | After |
|---|---|---|
| replay_distant | 13 | 7 (never more than 2 a night) |
| replay_printer | 0 | 2 |
| replay_close | 0 | 3 |
| replay_lift | 2 | 3 |
| replay_signin | 3 | 4 |
| replay_paper | 2 | 1 |
| microsleep | 8 | 12 (exactly 2 a night; the 50-minute cooldown is the cap) |
| filler (hum / lights) | 33 | 32 |

The Replay now shows all six of its stages across the nights instead of mostly the distant one. The filler share barely moved: the remaining filler slots are the ones where nothing authored *can* fire (before 00:30, and the gaps that conditions, cooldowns and groups leave), which is what filler is for. Microsleeps rose to two a night; if that feels too frequent in play, raise `beat.microsleep` cooldown (3000 → 4200 gives at most one-plus). Departure approval: requested at 04:30 and 04:38, both approved before the stall.

Tests: `tests/office_tuning_test` (20 checks); `office_h5` and `office_t3` updated for the new times.
