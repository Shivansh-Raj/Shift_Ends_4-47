# Combined playtest: T2, H1–H2, R1, T3, R2 (one session)

You asked to test everything at once. This brief replaces the separate gates for T2, H2, R1 and R2. Each section lists the question that gate would have asked.

**Build:** branch `office-core` (see `git log`: T2 `dba77e6`, H1+H2 `e929267`, R1 `71f0063`, T3 `4621e5c`, R2 after it).
**Timing:** one game minute lasts 12 real seconds. `-- --from=HH:MM` starts seated at that time (no comic). `-- --nohorror` turns every ambient and Replay beat off (for comparing).

## How to launch

```sh
# The whole night from 23:00 (opening comic first)
.engine/Godot.app/Contents/MacOS/Godot --path .
# Jump to a part of the night
.engine/Godot.app/Contents/MacOS/Godot --path . -- --from=01:28
#   Home screen -> THE SHIFT (dev)
```

## The night, in order

| Time | What arrives | Kind |
|---|---|---|
| 23:00 | TS-2300 timesheet (tutorial) | work |
| 23:30 | ATT-2330 verify attendance (walk to 5 workstations, report at the desk) | work (T2) |
| 23:45 | LEG-2345 spot the current version (Files → Details, send v3 to Legal) | work (T2) |
| 00:12–01:15 | OPS-1215 and the Phase 6 hour (unchanged) | work |
| 01:20 | HR-0120 (Floor 2, lift, access card) | work |
| 01:30 | CAL-0130 calendar conflict (accept 1, decline 2) | work (T2) |
| 02:00 | FAC-0200 prepare Conference 307 (7 agendas, one per place, projector) | work (T2) |
| 02:30 | SEC-0230 security walk (4 rooms dark, fire panel, report) | work (T2) |
| 03:05 | PRN-0305 Printer 01 out of order (code, manual, steps in order, test page) | work (T3) |
| 03:20 | MSG-0320 the desk phone rings (answer, or voicemail in Mail; pass it on) | work (T3) |
| 03:35 | SGN-0335 overtime sign-off (HR then Management stamps, Floor 2; Desk 3B's tray) | work (T3) |
| 03:45 | HND-0345 shift handover (pre-filled: correct it) | work (T3) |
| any time | try to leave: Time Clock and revolving door in Reception (Security desk to lodge a request) | Clocking Out (H2) |
| from 23:40 | rare ambient beats (a dim, a flicker, the hum missing) | horror (H1) |
| 00:30–04:40 | the Replay: a figure on your own route, at your desk, your job in the printer log, the lift button lit, a paper "from 0447", the sign-in book | horror (R1, R2) |
| from 02:00 | the lift may count people who are not there (once, rare) | horror (T3) |

## The questions

1. **Work (T2, T3):** do the assignments feel varied and clear? Is it always obvious what to do and when it is done? When something is sent back for correction, does it say exactly what to fix, and is fixing it quick?
2. **Notifications:** are routine notices (the top-right card, the Notifications app, the phone's LOG) clearly separate from anything strange? Did anything horror-related ever look like a notice, or the reverse?
3. **Clocking Out (H2):** try to leave several times. Does each reason read as real procedure, not padding? Do the reasons escalate believably? (A departure request now also hands you the handover report.)
4. **Ambient beats (H1):** rare and fair? Did any arrive while you were busy (they should never)?
5. **The Replay (R1, R2):** did you recognise your own route? Your desk? Your print job? Did it stay psychological (never a chase, never close with its face showing)? Did the late-night records (the paper, the sign-in book) land?
6. **The lift:** did the overload read as unsettling rather than broken? Could you always get out?
7. **Anything that broke, blocked a task, or felt unfair.**

## Known limits

- Greybox. Audio is synthesised; the Replay has no footsteps.
- The ending (the Revolving Door's final outcome) is not built yet (H9). At 04:44 the clock stalls and the door turns you back, as in H2.
- Nobody has seen the light flicker, heard the missing hum, or watched the Replay in real play yet. They are checked by tests and still screenshots only.
