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
| 03:10 | SGN-0310 overtime sign-off (moved from 03:35 in the tuning pass; due 3:55) (HR then Management stamps, Floor 2; Desk 3B's tray) | work (T3) |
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

## Added since this brief was written: H3 and H4

- **H3, The Paperwork (no gate):** hold E on paper you carry to read it page by page (A/D turns pages); Files → Details shows the same pages. When you send your timesheet to print you draw your signature once. Open your desk drawer for the Handover Notes. Question: if you read, do you notice the story; if you skip, can you still finish?
- **H4, microsleeps and desk changes (gate):** sit at your desk and touch nothing for 20 seconds (after 01:00): your eyes may close for a moment, and something on the desk changes (sometimes a minute or two is gone, never when anything is due soon). Leave your desk for five minutes or more: something may be different when you come back. Question: is the uncertainty fun or irritating, and is it rare enough?

## Added: H5 encounters

- **Hold Music:** at 2:15 the desk phone rings (moved from 1:17 in the tuning pass); answer it and wait on hold (`-- --from=02:13`).
- **The Coat Pile:** after 1:30, make a coffee in the Kitchenette (the machine on the vending unit) with your back to the corner chair.
- **The Printer Strip:** after 1:50, print anything and stay in the Copy Room until it finishes; read the extra sheet to its last page.
- **The lift:** the overload (rare, after 2:00) now has two endings: stay in the car, or step out.
- **Lights Out (prototype, gate):** launch with `.engine/Godot.app/Contents/MacOS/Godot --path . -- --from=03:00 --lightsout`, take your access card, ride to Floor 2. Questions: can you work out its rule without being told? Does it stay office horror, not stealth or a chase?

## Added: H7 The Statement (gate)

- At 3:40 (`-- --from=03:35`), HR asks for your exit statement (Assignments, at your desk). Type it; Tab accepts the grey suggestions. Keep going. Question: memorable, or cheap?

## Added: H9 the ending (the final gate: a full night)

- Meet everything you can (finish your work, put paper down, lodge a request at Security, file the handover and the exit statement, wait for the approval, clock out), then try the revolving door after 4:30 (`-- --from=04:15` is the quick way in). Then: walk to your desk and sit, or keep pushing the door. Read things during the night and the ending says more.

## Added: H8 the 1:00 AM meeting, played

- Before 1:00 go to Conference 307 and sit in the free chair (`-- --from=00:48`). Answer with keys 1–4. Try the different endings (close it, ask who is at the end of the table, excuse yourself, or just walk out). Question: is it gameplay, not a cutscene?

## Known limits

- Greybox. Audio is synthesised; the Replay has no footsteps.
- Nobody has seen the light flicker, heard the missing hum, or watched the Replay in real play yet. They are checked by tests and still screenshots only.

## Findings

### F1: How to answer a meeting invite is not discoverable (usability gap) · FIXED

- **Seen (2026-12-25, player at 1:43 AM):** opened the "MANDATORY QUICK SYNC" mail and looked for a way to accept it, then looked in the phone's CALENDAR tab. Neither has Accept or Decline. The 1:00 AM meeting was recorded as MISSED.
- **Cause:** the buttons exist only in the workstation's Calendar app (`workstation.gd`, `_calendar_view`). The invite mail offers only "Pin to phone" and does not mention the Calendar.
- **Design status:** a read-only phone is intended (PLAN.md D6: replies and forms stay at the desk), so the missing phone buttons are not a bug. The missing pointer to the Calendar app is not addressed anywhere.
- **Also unclear:** accepting has no effect on attendance. Only being in the room at start + 2 minutes counts, and nothing tells the player that.
- **Options:** Accept / Decline (or "Open in Calendar") on the invite mail; a line on the phone such as "Respond at your desk".
- **Fixed: the invite mail shows the meeting, your response, Accept / Decline (the Calendar's own actions) and Open Calendar, and says that attendance is checked in the room two minutes after the start; accepting does not mark you present.**

### F2: The phone's calendar does not show your response (gap) · FIXED

- Each entry shows only its state (SCHEDULED, MISSED...), never accepted / declined / not answered (`office_phone.gd`, `compose`). During CAL-0130 the three 3:00 AM meetings look the same, including the one already accepted in your name.
- **Fixed: each phone calendar entry shows ACCEPTED (and by whom, e.g. "you · 02:58"), DECLINED or NOT ANSWERED, with a line: respond at your desk; attendance is checked in the room.**

### F3: The phone shows an E prompt that does nothing (bug) · FIXED

- With the phone up and no notice in view, the HUD always says "[E] Check the selected reference" (`office_hud.gd`, `_process`), on every tab. `OfficePhone.primary` acts only on the CHECK tab, and only with a photo taken; elsewhere E does nothing.
- **Expected:** show the prompt only when E would do something.
- **Fixed: with the phone up, E is offered only on a notice or on the CHECK tab with a photo; otherwise only "[R] Next tab".**

### F4: Printing too many copies cannot be corrected (design gap) · FIXED

- **Seen (2026-12-25, FAC-0200):** "Printed under FAC-0200: 9/7 (2 too many)". The player asked how to undo it.
- **Cause:** the print objective is `exact` (`fac_0200.json`) and counts every finished print job under the job reference (`printing.gd`, `printed_under`). Shredding the extra copies does not lower the count.
- **Effect:** the task can only settle as incorrect (a severity 1 performance record), even if all seven places and the projector are right. The game does not say that nothing can be done.
- **Options:** count the copies that still exist (shredded ones leave the count); let the player void a job reference and print again; or state on the card that the overprint is permanent. Check other `exact` print objectives for the same problem.
- **Fixed: shredded copies leave the count (copies that no longer exist), so an overprint is corrected by shredding the extras; the card says "(2 too many — shred the extras)". Applies to every print objective.**

### F5: Scheduled meetings have nobody in the room (gap, idea from the player) · ADDRESSED

- **Player's point (2026-12-25):** if a meeting is scheduled, someone must be in the room when it begins. The creepy characters could walk in, or appear when the meeting starts.
- **Now:** only Room 204 is populated (`Occupancy`, six seated attendees, shown by `content/events/conf_204_meeting.json`). Room 307 has no `Occupancy`, so the 1:00 AM sync and the 3:00 AM review happen in an empty room.
- **Design status:** PLAN.md Phase 8 makes the 1:00 AM sync playable; it is not built. It does not name the 3:00 AM review.
- **Suggestion (not approved):** they appear, unseen, rather than walk in.
  - The room is empty until the start time. They are only placed while the player cannot see the seats; a player already inside finds them after looking away (or after a light dip).
  - Seen through the door or from outside, they are already seated, as if they had been there a while.
  - Reuse `Occupancy` and a content event per meeting; attendees are built seated, so walking in would need new animation and pathing.
  - 3:00 AM review: six attendees, seven places laid (FAC-0200). Leave one chair empty, for the player.
  - No head-turn or other group moment at the moment they appear; keep those rare.
- **Decide later:** whether they also attend if the player failed to set the room up, and when they leave.
- **Built as suggested: Conference 307 has six attendees for the 1:00 AM sync and the 3:00 AM review (one of the seven chairs left for you). They are placed only while you cannot see the seats; from outside they are already seated; no group moment when they appear. Decide: the 1:00 AM sync overlaps the 204 meeting (00:20–01:20, fixed by the golden audits), so the same six people are in both rooms at 1:00–1:15. Kept as an uncanny detail; say if you want a different cast or timing.**

### F6: Printer queue count does not update while holding E (bug, reported) · ADDRESSED

- **Seen (2026-12-25):** with many documents lined up, the player kept holding E; all the papers printed, but the queue count did not update. To be fixed.
- **From reading the code:** on the printer panel a tap releases one queue entry and a hold only selects the next document (`printer_panel.gd`, `interactor.gd`). This does not explain the report.
- **To do:** reproduce it, and note which count was wrong (the "N waiting" prompt, the desk's "Print queue" line, or the copies number).
- **Not reproduced. The printer panel now always shows "Queue: N waiting" (also while printing), and it drops with each release. If you see it again, note which number was wrong.**

### F7: The lift shaft reaches into Conference Room 204 (bug) · FIXED

- **Seen (2026-12-25):** the lift is visible inside Room 204. To be fixed.
- **Likely cause (from the coordinates, not checked in play):** the service lift is at x 9.3 and its shaft walls reach about x 10.13 (`elevator.gd`, `_build_shaft`), while Room 204 starts at x 10 (`greybox.py`). The shaft runs both floors, so check Human Resources above it too.
- **Fixed: the service lift (and its lobby doorway, both floors) moved 0.17 m west; no shaft wall reaches Room 204 or HR (tested).**

### F8: The HR intake counter blocks the Human Resources door (bug, blocks work) · FIXED

- **Seen (2026-12-25):** on Floor 2 the player cannot get into the HR room. To be fixed first.
- **Cause (from the coordinates):** `IntakeCounter` (`greybox.py`, HR room) spans about x 10.5–12.3, 0.4 m inside the door. The doorway spans x 11.45–12.55, which leaves about 0.25 m, too narrow for the player.
- **Effect:** anything that needs the HR room (HR duty stamp, HR intake tray) cannot be done on foot.
- **Fix idea:** move the counter, its `HRIntake` tray with it, clear of the doorway; add a walk test through every door.
- **Fixed: the HR intake counter and tray moved to the west wall, clear of the door. A new test walks the player's capsule through every door.**

### F9: The player can be trapped in Lift A after 3:00 AM (bug, soft lock) · FIXED

- **Seen (2026-12-25, after 3:00 AM):** the player is stuck inside the lift and cannot get out.
- **Cause (from the code, not reproduced):** ELV-002 locks riding the passenger lift from 03:00 (`elv_002.json`). The doors still close by themselves after 6 seconds (`elevator.gd`), the panel inside only asks to ride, which is refused, and there is no "open doors" action. The call button is outside.
- **Effect:** the session cannot continue.
- **Fix idea:** always let the panel open the doors, and say inside the car why the ride is refused (or do not let the doors close on a passenger who cannot ride).
- **Fixed: a refused ride opens the doors and the panel says why ("Refused: ELV-002 ..."); the panel always offers [R] Open the doors; a shut, still car with you inside opens by itself after 3 s.**

### F10: Your double in the lift (idea from the player, a suggestion, not a requirement) · ADDRESSED

- **Liked:** the overload ("it was already overloaded, that was really terrifying").
- **Idea:** you step into an empty lift; once inside, your counterpart appears behind you, then disappears.
- **Notes if taken up:** show it in a reflection or at the edge of view as you turn, gone when you look straight; once a shift, like the other lift anomalies; change nothing in the game's state; keep it apart from the overload so the two do not land in one ride.
- **Built: a rare boarding anomaly (once a shift, never on the same boarding as the overload): your double stands behind you in the car, visible only at the edge of view; look straight at it and it is gone.**
