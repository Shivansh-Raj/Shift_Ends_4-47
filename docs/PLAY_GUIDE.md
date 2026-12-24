# BAD OMEN: play guide (release candidate)

## Run it
Branch `release-candidate`. From the project folder:

```
.engine/Godot.app/Contents/MacOS/Godot --path .                  # with dev keys
.engine/Godot.app/Contents/MacOS/Godot --path . -- --nodev       # as a player would see it
```

There is no packaged app yet; it runs from source. **For a true first launch** without touching your own save:
`mkdir /tmp/bo && HOME=/tmp/bo .engine/Godot.app/Contents/MacOS/Godot --path . -- --nodev`

## The home screen
The game now opens on a home screen (after the one-time content notice). Up/Down + Enter, or click.

| Item | What it does |
|---|---|
| ENDLESS RUN | a normal endless run. On a fresh save your first run is still the guided one |
| STORY | THE NIGHT SHIFT: plays the comic prologue (every time you pick it), then hands you into a run. There is no separate campaign: the story is the prologue plus the Memory Fragments you earn by playing runs |
| TRAINING | starts the guided first run again (jump, slide, fight, the glove) |
| MEMORY FRAGMENTS | opens the Counter: the fragments you have found, and Form 0 |
| MOVEMENT GYM | the old sandbox, no Usher |
| SETTINGS | volume, mouse, brutality, disturbing imagery, comfort roll, shadows (saved) |
| QUIT | not shown in the browser build |

Esc during play shows the pause menu, which now has a **Main menu** button. F9 (Run / Gym switch) skips the home screen once. `--nomenu` skips it always (the capture and test tools do this).

## Keys
| Play | |
|---|---|
| WASD / arrows, mouse | move, look |
| Space (again in air) | jump, double jump |
| C or Ctrl · F or Alt · Shift | slide · dash · walk |
| Left mouse · right mouse · V | sword · revolver · parry |
| Q · E | freeze · ignite (on a frozen enemy: detonate) |
| R · Esc | run again · menu (settings; **Replay the prologue**) |

| Seated screen / Counter | |
|---|---|
| Space | again |
| C | the Counter (Up/Down reads fragments; **0** = Form 0, the prologue again) |
| I | save the incident report picture |

| Always available | |
|---|---|
| F5 · B · N · P | grade · Brutality Off/Stylised/Extreme · Queue Jumper face · perf overlay |

| Dev keys (not with `--nodev`) | |
|---|---|
| F4 · Shift+F4 | force the next event · its big version |
| F10 | force one chunk type (cycles; `beam_hall`, `number_fork`, `form_hall`, `door_fork`, `staff_corridor`...) |
| F6 · F7 | show the Gap number · pin the Gap (so the Usher cannot seat you) |
| F8 | tailwind assist: Off / 12 / 16 / 20 / 22 m/s |
| F11 | comfort roll (also in the Esc menu) |
| F1 · F2 · F9 | debug · tuning panel · Movement Gym |

**The prologue** plays on a first launch. Afterwards: Esc → *Replay the prologue*, or Counter → **0**.
In it: **Space** shows the lettering, then the next panel. **Esc twice** skips.

## Hand-test checklist
Tick each. The right column is what a problem looks like.

| Try | A problem looks like |
|---|---|
| A true first launch (command above) | A long black screen with no progress bar; a notice you cannot close; a prologue that stalls or will not skip |
| Watch the prologue once, all the way | A panel you cannot read in the time it stays; lettering over the subject; the employee's face showing; panel 13 not reading as *someone asleep* |
| Replay it with Disturbing imagery Off | Panel 5 reading as a broken texture rather than fogged glass |
| The tutorial, without dying on purpose | A hint that never comes; a jump or slide that "should have worked"; the catch feeling unfair |
| Die, read the Seated screen, open the Counter | Text over text; a fragment picture missing; anything cut off at an edge (try your real window size) |
| **F10 → `number_fork`**, at F8 = 16 and 22 | You pick the wrong lane because you could not read in time, not because you chose badly |
| Keep playing forks past 1600 m | The "remember your number" board with no number having been shown; 47 (yours) not feeling special |
| **F10 → `beam_hall`**, at three speeds | You cannot tell where the light will be; being noticed while you believed you were in the dark; stopping feeling like a trap |
| Take both doors | Malice's side not worth it (or too obviously worth it) |
| Stamp a form, then watch the next two rooms | Nothing visibly changing; not knowing what you just did |
| Break the chalk-arrow panel (staff corridor) | Not noticing it at all; snagging on the trench |
| F4 through every event | An event that hurts before you could react; one that reads as decoration |
| Glyph-flip, then meet forks, beams and forms | Unreadable or upside-down information; snagging on geometry |
| Play 20+ minutes in one sitting | It getting choppier over time; hitches when a new kind of room first appears |

## Known issues (plain language)
- **Long sessions get slower and hitch.** See the soak numbers in `docs/RC_REPORT.md`. This predates the story work and needs a proper profile.
- **A rare graphics-driver hang** (about 1 in 840 level rebuilds) is contained by a watchdog, not proven fixed.
- The prologue is rendered 3D through an ink filter, **not drawn**. Panel 3 has no hands. An illustrator's pictures can replace any panel without code changes.
- Forms' titles are readable from about 20 m (under a second at top speed). The beam marker and lane numbers meet the 1.5 s target.
- The automated readability measure still fails the Queue Jumper's glowing bib. It predates this work; judge it by eye.
- The falling-shutter event only happens the right way up.
- Caption lettering uses a system typewriter font, so it looks different on other computers.
- The Counter's "Permits" are a placeholder: nothing to buy yet.
- One font's licence (Aileron, used inside some textures) is still unverified.
