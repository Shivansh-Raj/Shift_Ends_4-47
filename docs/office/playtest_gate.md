# Phase 6 gate playtest: the greybox "paper slice"

**Question:** is the work loop (read, interpret, execute exactly, adapt to a policy, read the audit) engaging *without* horror?

There is no art, horror or narrative pass yet. Grey blocks stand in for people and furniture, and the PA voice is a subtitle.

**Build:** branch `office-core`, commit `36ab440` (gate content from `f876300`, plus the generated-mail fix `f8fd8f5` and the visual pass `36ab440`).

## How to launch

From the repository root:

```sh
# Part 1: the opening (comic, then seated at 23:00) and the timesheet tutorial
.engine/Godot.app/Contents/MacOS/Godot --path .
#   Home screen -> THE SHIFT (dev)

# Part 2: the 12:15 hour on its own (starts seated at 00:12, no comic)
.engine/Godot.app/Contents/MacOS/Godot --path . -- --from=00:12
#   Home screen -> THE SHIFT (dev)
```

**Timing:** one game minute lasts 12 real seconds.
- Part 2 runs from 00:12 to the 01:15 audit, about 13 real minutes.
- Part 1 is done once you are back at your desk after the timesheet. Quit there with Esc → Home screen; nothing else happens before 00:12.

## Controls (the only help a cold player gets)

| Key | Does |
|---|---|
| Mouse | look |
| W A S D | walk |
| Shift (hold) | hurry |
| E | use / pick up / put down / press |
| E (hold) | read the paper in your hand |
| Mouse wheel | how many copies to put down |
| R | secondary action (shown in the prompt) |
| Tab (hold) | phone; while it is up, E photographs a notice, and E again checks it |
| G | put away |
| Space | stand up from the desk |
| Esc, or right-click at the monitor | look away from the screen; Esc otherwise pauses |

**For a cold test, do not use the dev keys:** F1 (inspector) and ` (console).

## What the player is *not* told (the things the test is meant to find out)

- that OPS-1215 needs Printer 02 (the FAC-022 notice in the Copy Room says so);
- that the 00:34 policy changes how to deliver to Room 204 (the external tray, not inside);
- that the handwritten note under the 204 sign is not a real instruction (no reference; the phone check finds nothing);
- that Corridor A has a no-hurry rule from 00:40 to 00:55;
- that there is a mandatory meeting at 01:00 in Conference 307 (the invite arrives at 00:45);
- what the 01:15 audit will say.

## Observer checklist (fill one per play)

- Tester (self / cold), date, which part:
- Time to finish (part 2: first mail → audit read):
- Audit text (copy it from the Mail app):
- Every point where they stopped and did not know what to do next, with the game time:
- Every time they said "where is X?" or "how do I…?":
- Did they read FAC-022 before printing? Did they print on Printer 02?
- Did they notice POL-0117 changed the delivery method? When? How did they react?
- Did they check the handwritten note with the phone? Did they follow it?
- Did they make the 01:00 meeting?
- Did they understand every audit line without help? Note any line they asked about.
- "Aha" moments, with what caused them:
- Frustration moments, and whether they came from the rules (fine) or from the interface (to fix):
- Mouse, keyboard and readability problems (monitor text, phone, notices, paper):
- After playing, ask: "Would you play the next hour?" and "What was the most boring part?"

## The gate (PLAN Phase 6, §7)

**Pass** needs all of these:
1. a cold player finishes the hour in 10–15 minutes;
2. they understand every audit line without help;
3. at least one "aha" moment (the policy changed the method, or the printer notice);
4. nobody says "I didn't know where to find X";
5. **you** judge it worth adding horror to.

Record the results in `docs/office/gate_report.md`. Phase 7 starts only after you record an explicit **GO** there.
