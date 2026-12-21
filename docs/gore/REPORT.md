# gore-chaos: report

**Branch:** `gore-chaos`, from `nightly`, not merged into `main`.
**Tags:**
- `gore-1`: section 0, the soft-lock fix.
- `gore-3`: gore, events and Dread, with every suite green.
- `gore-4`: polish, measurements and this report.

There is no separate `gore-2`: the gore and event stages became green together.

## Measured on the Radeon Pro 5500M at 1080p, ink grade

The stress perf tool (`spike/perf_real.tscn`) keeps 12 Queue Jumpers alive and kills one every 0.45 s, cycling every death recipe. With `events=1` it also forces an event about every 7 s. That is far denser than real play.

| Run | Average | Slowest 1% | Frames > 17.5 ms | GPU (world / fog / post / vfx / ui) | Draw calls (max) | VRAM |
|---|---|---|---|---|---|---|
| Baseline, before this branch (40 s, Stylised) | 10.06 ms (99 fps) | 21.8 ms | 3.8% | 8.97 (4.34 / 0.83 / 1.06 / 1.80 / 0.93) | 461 | 355 MB |
| Baseline, Extreme (40 s) | 9.61 ms (104 fps) | 19.8 ms | 2.4% | 8.77 | 461 | 358 MB |
| `gore-chaos`, Stylised + events + every recipe (40 s) | 9.56 ms (105 fps) | 19.9 ms | 2.0% | 8.73 (4.63 / 0.72 / 1.03 / 1.51 / 0.81) | 617 | 352 MB |
| `gore-chaos`, Extreme + events + every recipe (40 s) | 10.04 ms (100 fps) | 21.5 ms | 3.0% | 8.87 | 621 | 358 MB |
| **30-minute soak**, Extreme + events | 13.26 ms (75 fps) | 31.3 ms | 15% | 10.56 | 757 | 354 MB |
| `nightly`, 4 min (for comparison) | 14.17 ms | 28.4 ms | 17% | 10.64 | 464 | — |
| `gore-chaos`, 4 min, same settings | 12.80 ms | 28.3 ms | 11% | 10.26 | 637 | — |

**What the 30-minute soak showed:**
- Memory is flat: 160 MB in minute 1, 176–182 MB from minute 4 to minute 31.
- 197 events ran; never more than 2 at once; 0 watchdog trips.
- Peaks, all inside their caps:
  - gibs 13 (cap 40)
  - stains 128 (cap 128)
  - corpses 4 (cap 4)
  - cut halves 3 (cap 3)
  - movers 10 (cap 10)
  - particles 340
  - crowd 10 (cap 10)
  - event lights 5 (cap 6)
- **The frame budget is not held over long runs.** This is not caused by this branch:
  - `nightly` slows down the same way, and slightly worse.
  - The slowdown appears with gore off and with events off as well.
  - See BLOCKERS #2.

**GPU hang stress:**

| Setting | Level rebuilds | Hangs |
|---|---|---|
| Extreme gore | 992 (2 × 496) | 0 |
| Usher spot shadow off | 1,483 | 0 (one 4.5 s frame) |
| Before this branch | about 840 per hang | 1 |

The new watchdog would catch a frame like that 4.5 s one and drop to the safe look.

**Readability** (`docs/gore/readability_ink_*.md`), measured on the final graded image:
- Every hazard's first-readable distance is unchanged from the art-spike baseline:
  - bench 30 m
  - shutters 30–40 m
  - pit 30 m
  - wet floor 25 m
  - Queue Jumper tell 12 m
  - Usher window 15 m
- The same holds in **massacre** mode: Extreme gore with about 40 stains on the floor and walls around each hazard. **No hazard fails because of the new effects.**

## Tests

All 18 suites pass (`tools/test.sh all`): the 14 that existed before, plus 4 new ones.

| Suite | Checks |
|---|---|
| stability | Bench-corner slides in both gravity states (the test fails with the old 15° setting); the stuck guard; no rescue on the stall seed; GPU watchdog logic; a rebase or a new run never triggers a rescue. |
| gore | Rest-space accuracy (< 3 cm); 19 recipes × 3 tiers; caps; no leaks; ordered stain fade; governor (Extreme degrades first); settings reach the shader; gameplay identical with gore Off; hurt feedback (the centre of the screen is clear after 0.3 s; gloves mark and reset). |
| events | Validator (every event × chunk × gravity state); the bot survives every event in both states plus three big versions; fair tells (≥ 1.5 s, all three channels); pacing; rewards; the dev key; companion lines on every event. |
| dread | The bot runs through it with Disturbing on and off; nothing collides; caps; gated details absent when off; signs change only while unseen; the coat moves one chair per chunk. |

## Run it

```
cd ~/Projects/Bad_Omen
git switch gore-chaos
.engine/Godot.app/Contents/MacOS/Godot --path .
```

The first launch shows the content notice.

| Key | Does |
|---|---|
| B | brutality: Off / Stylised / Extreme |
| F6 | force the next event |
| Shift+F6 | force the big version of the next event |
| F5 | grade |
| N | face |
| P | perf overlay |
| F11 | comfort roll |
| Esc | menu, including Brutality and Disturbing imagery |

## Tools

| Command | Does |
|---|---|
| `Godot --path . res://spike/gore_shots.tscn -- gore=2` | Every death recipe; frames go to `build/gore_shots` |
| `Godot --path . res://spike/event_shots.tscn` | Every event's tell and active frame; goes to `build/event_shots` |
| `Godot --path . res://spike/perf_real.tscn -- secs=1800 gore=2 events=1 governor=1 out=file` | The soak |
| `Godot --path . res://tests/readability.tscn -- out.md 1 massacre` | Readability with the corridor soaked in stains |
| `tools/gpu_regress.sh 2 600 gore=2` | GPU hang regression |
