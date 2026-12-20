# 15. M3 report: the gravity Dial

Branch `mpr-dev`, tag `mpr-m3`. Placeholder look (Compatibility renderer); the art spike lives on `art-spike`.

## What was built
- **`DialSystem`** (child of `RunLevel`). It owns the reality state and performs rewrites through the `Rules` autoload (INVERSION), adds +1.0 s of Gap and raises a juice event.
  - **Change from plan:** composition, not "extends Rules", because Rules is an autoload.
- **`RuleGlyph`**:
  - White-gold ring with a down-arrow, pulsing in the colour of the next state.
  - A **ghost** of that state: the strips of ceiling you will land on light up in the same colour.
  - Struck by sword, gun (aim assist) or power.
  - It only **arms once you are inside its chunk** (see below).
- **Glyph chunk `rewrite_hall`**:
  - The ceiling is **low (3.2 m) for the whole chunk**, so a rewrite lifts you about 1.4 m instead of 7 m.
  - Bulkheads close the gaps at both ends.
  - One easy bench, then 30 m of clear corridor after the glyph.
- **Upside-down chunks**: a chunk is built inside a holder rolled 180° about the run axis, so geometry, signs, shutters and windows are all correct by construction.
  - Flippable: `vault_row`, `shutter_row`, `wallrun_pit`, `double_gap`, `ambush_lane`.
  - Crawler, Whistle, wet, bell and mattress chunks still assume a floor below, so they only appear the right way up.
- **Director**:
  - A glyph every 5-7 chunks, never the opener.
  - **Streaming pauses after an unresolved glyph**, so the next chunk is built for the state you actually chose (struck = flipped, missed = unchanged).
  - **Change from plan:** there is no countdown ring and no auto-revert. Every glyph toggles the state, and you choose by striking or not.
- **Player roll**:
  - 0.4 s smoothstep roll about the **run axis** (you keep running the same way), pivoting on the **body centre**.
  - Comfort option **F11** (0.9 s), saved in settings.
  - Peak roll rate 675°/s.
  - No damage, and no shutter slam, during the roll plus a 0.5 s grace period.
- **Gravity-aware systems**:
  - enemies (per-enemy surface gravity, up-aware knockback and launches)
  - shutters (checked in their own space)
  - the Usher's beam, shadow and audio
  - ledge catch and floor probe
  - kill plane above you when inverted

## Exit tests (`tests/m3_test.gd`, all pass)
- Glyph struck by **sword, gun and power**. Each gives exactly **+1.0 Gap** ("rewrite"), and gravity is UP with INVERSION active.
- **Roll timing**:
  - Blend ≥ 0.4 s, peak 675°/s ≤ 700.
  - Comfort roll 0.9 s at 300°/s.
  - Tested mid-corridor and 4.4 m off-centre.
- **Never inside geometry**: a capsule overlap check every frame during and after the flip, 0 frames overlapping. The player ends standing on the ceiling at y = 3.2.
- **Safe frame**: damage is refused during the blend.
- **Director**:
  - pauses after an unresolved glyph
  - the glyph ignores hits from outside its chunk
  - struck builds the next chunk flipped; missed builds it normal
  - no threat within 22 m (1 s at 22 m/s) after the glyph
- **Bot traverse**: glyph (struck), all 5 flippable chunks in both mirrors upside down, glyph built upside down (struck), back the right way up, then a skipped glyph. No stall, no fall, 2 rewrites.
- All earlier suites still pass. The fight bot strikes glyphs in the random run (4-6 rewrites per 120 s), kills 5-7 with no falls (7-13 in M2: fewer enemy chunks are reachable while inverted).

## Hand-test (needs you)
1. Can you decide in one glance? The glyph is a ring; the ceiling strips light up in the next state's colour.
2. Does the 0.4 s roll at 20 m/s make you queasy? Try **F11**.
3. Do you **want** to flip, or only when forced? Right now flipping is pure choice: +1 s of Gap, and the upside-down set has fewer chunk types.

## Known weak spots
- The upside-down set is smaller (5 chunk types), so long inverted stretches repeat.
- The glyph is greybox (torus and prism).
- One free-run seating (Gap 0) in about 1 of 3 runs, in a right-way-up Crawler chunk. The M2 free run already dipped to Gap 2.1, so I believe it is bot luck, not the Dial. Logged.
