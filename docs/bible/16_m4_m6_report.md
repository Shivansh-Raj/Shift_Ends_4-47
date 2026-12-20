# 16. M4, M5, M6 report

Branch `mpr-dev`. Tags `mpr-m4`, `mpr-m5` and `mpr-m6` all point at the same commit, because the three were finished in one working tree overnight.
Placeholder look; the art spike merges in on `nightly`.

## M4: Director, chunk pipeline, streaming
**Built:**
- **14 Waiting Room chunks**, 4 of them new:
  - `pew_maze`: weave between half-width benches
  - `coat_rail`: slide under
  - `turnstiles`: heat 3
  - `quiet_hall`: breather
- The glyph chunk and the `records_threshold` **zone threshold stub**.
- Chunk **metadata**: heat 0-3, main skill, number of variants.
- **`ChunkValidator`**: entry and exit sockets, a route for every threat, lights, a quiet window, lane bounds, walls at both ends.
  - It **found two real authoring gaps**. Both were rules the validator did not yet know (a held slide; the mattress crossing), so I taught it.
- **Director**:
  - seeded runs
  - **heat waves**: [1,1,2,2] then [1,2,2,3] then [1,2,3,3], each followed by a breather
  - no skill dealt three times running, and never the same chunk twice in a row
  - repetition fatigue over the last 6 chunks
  - **skill nudge**: a failed slide or vault is dealt again soon, at low heat
  - **enemy variants** after the first wave
  - mirror and upside-down modifiers
- **Streaming** 5 chunks ahead.
- **Origin rebase**: a root translate at 600 m, done only in a low-heat chunk, on the ground, with no awake enemy within 60 m.

**Tests (`m4_test`, all pass):**
- validator on 42 chunk/mirror/variant builds
- 300-chunk distribution: no skill triple, no repeat, 49 breathers, every chunk dealt
- same seed gives the same run; different seeds give different runs; waves heat up
- rebase leaves you on a floor inside a chunk and does not count as distance
- 5 chunks always built ahead; a new run undoes the shift
- the bot traverses the 5 new chunks in both mirrors

**Soak (exit test): 200 seeded runs x 3 min** (`tools/soak.sh 200 180 2`, about 25 min):
| Measure | Result |
|---|---|
| Dropped chunks | **0** |
| Director rule breaches | **0** |
| Memory | **flat**. Nodes: slope +0.27 and -0.12 per run (noise). Objects flat. Static memory 77.7 MB at the start and the end. |
| Soft-locks | **3 / 200** (all upside down), plus 1 / 60 in a later flip-heavy soak, always in an upside-down `vault_row` at the same spot. **Not reproduced** (see BLOCKERS). |
| Distance | median 2,445 m; threshold reached in 107 / 200 |

- The original memory check compared two single snapshots and failed on noise (24%). It now compares quarter averages: +0.3% and -0.6%.
- Web was not tested (web builds are deprioritised).

## M5: dialogue and procedural music
**Built:**
- **`LineDirector`**:
  - priorities 0-4
  - **blackouts**: no reaction starts within 1.2 s of a threat ahead, while something is telegraphing near you, in a parry window, or with an armed glyph ahead
  - rate limit 3.5 s, two speakers per exchange, reply within 1.8 s
  - **staleness** 2.5 s
  - **clipped interrupts** ("One fewer-")
  - `once`, `cooldown_runs` and memory **callbacks** (need 3+ unrelated lines since)
- **`config/lines.json`**: 63 lines over 28 situations (the 24 from doc 3, plus danger callouts, glyph warning, breathers). All run lines are 8 words or fewer.
- **Memory** in `Progress` (`user://progress.json`): runs, deaths by hazard, kills by type, rewrites, sword-unused streak, personal-best flags.
- **`RunMusic`**: pre-rendered 16 s loops, 60 bpm muzak (I-vi-IV-V, walking bass, brushes).
  - A second layer has the melody **35 cents flat** with wow, plus a counter-melody a half-step out of key.
  - The second layer takes over as the Gap closes. Both duck 8 dB under danger callouts.
- **Tests (`m5_test`, all pass)**: priority and interrupt, critical never cut, reply and two-speaker rule, blackouts (forced, a shutter ahead, the glyph window), staleness, rate, the shutter-history callback after 3 deaths, once-only, memory save/load, music layers following the Gap, ducking, loops.
  - **Live 60 s bot run: 17 lines, and none started inside a blackout.**
- **Listen**: `build/music/gap_closing_48s.wav` (rebuild with `res://tests/music_export.tscn`). 16 s loops, about -26 dBFS, no clipping, seamless loop point.

## M6: meta-loop
**Built:**
- **`RunScore`**: chains (style actions less than 2.5 s apart), kills, near-misses, parries, rewrites, the top 3 **highlights**.
- **Stubs**, credited automatically: floor(m/100) + kills + 2x near-misses + 2x parries + 3x rewrites + best chain + 5 for a personal best.
- **Fragments 1-6** (`config/fragments.json`), unlocked **strictly in story order**.
- **Seated screen**: +Stubs, total, best chain, PB, and the fragment text.
- **Incident Report** PNG on **I** (`user://incident_reports/`; sample `docs/meta/incident_report_sample.png`).
- **The Counter** on **C**: Mr. Dunmore's line, a fragment viewer, and a Permit shop shell (6 Permits with prices, "Phase 2").
- **Save**: one versioned file, written atomically. A corrupt or unknown-version file falls back to fresh and is kept as `.bad`.
- **Tests (`m6_test`, all pass)**: Stubs maths, save/load round trip, atomic write, corrupt and unknown-version fallback, fragment order (a met condition further on waits its turn), the Incident Report from a fixed log, being seated credits a real run, retry under 400 ms, the Counter listing.
- **Bug found by looking**: the first render drew every line on top of each other (a lambda copying a number). Fixed; the PNG is checked by eye in `docs/meta/`.

## Hand-test (needs you)
- **M4**: play 5 runs. Authored, not memorised? Do you notice repeats? Do the breathers feel like rest or like dead air?
- **M5**: do lines ever step on a decision? Is the music a help or noise at full chaos (`build/music/gap_closing_48s.wav` first)? Still funny at run 20?
- **M6**: is the retry under 4 s? Do you want the next fragment? Would you show someone the Incident Report?
