# 2. World Bible: The Sleeping World

## 2.1 The big picture
The Sleeping World is what a mind builds around a **decision it cannot make**. It sits between dreaming, dying and remembering, and it is shaped like the place where people wait for news: **a hospital waiting room that never ends**. Every zone is a different *kind of waiting*: waiting your turn, waiting for someone to come home, waiting for the lullaby to end, waiting for a record to be found, waiting for nothing.

**Its logic:** the world runs on **Rules**, like a bureaucracy. Doors open in order, music sets the speed of things, a sign that says NO EXIT is an exit that does not work. Everything has a number. The world is not evil; it is **procedural and terrified of exceptions**.

**History (what the world believes):** The Dreamer, a person asleep in a real chair in a real room, stopped waking up. The world formed to keep them comfortable: dim lights, soft music, a queue so long it never reaches the front. Its immune system is **the Usher**, who *seats* anything that wanders: seated things go quiet. For a long time, nothing wandered.

**The Anomaly** is a ticket that was never called, a number the Now-Serving board cannot display. It wakes *inside* the queue with a wristband that reads a number the world has no record of. The world cannot classify it, so it does what bureaucracies do: it **escalates**. Chunks reshuffle, rules misfire, and the Usher is dispatched. (The real reason is in doc 5.)

**Why it fears the Anomaly:** every time the Anomaly crosses a Rule Glyph, the world is *edited*. Editing is the one thing the world was built to prevent, because an edit might wake the Dreamer.

## 2.2 Visual language (applies to all zones)
- **Cool, desaturated environments; warm-lit threats** (readability, doc 1 R1). Rule Glyphs are white-gold.
- Recurring symbols: **numbers on everything**, the **ticket stub notch** (a small semicircle cut), **an eye shape made of two parentheses `( )`** (the Dreamer's eyelid), **the empty chair**.
- Pixel-art direction: 270p internal, sharp-bilinear, Bayer dither. Each zone has a **3-colour key palette** + the shared white-gold and warm-threat colours.

## 2.3 The five zones
Each: identity, signature hazard, signature enemy, **Dial** (the rewritable rule), music, tone, gate boss. [CORE = zone 1; zones 2-5 = LATER content packs.]

### Zone 1 - THE WAITING ROOM [CORE]
- **Look:** endless corridor of bolted chairs, flickering fluorescent panels, laminated signs, a vending machine that hums a tune. Palette: sick-green, beige, ash-blue. Carpet with a pattern that slowly becomes a *map*.
- **Dial: GRAVITY** (FLOOR / CEILING). The corridor is symmetric: chairs and shutters on both surfaces. Striking the glyph flips the corridor. Hazards sit mostly on one surface, so flipping dodges them, but the ceiling has its own set. (The existing gravity system supports this.)
- **Signature hazard:** **Closing Shutters** (slam down on a rhythm; slide under or vault).
- **Signature enemy:** **Queue Jumper** (fast melee, cuts the line from the side).
- **Music:** muzak at 60 bpm that detunes and gains a second, wrong melody as the Gap shrinks.
- **Tone:** deadpan comedy, faint unease. The "tutorial zone" that is secretly the story's seed.
- **Gate boss: NEXT** - a ticket-dispenser the size of a bus that runs down the corridor *behind you* calling numbers; **tests movement** (a long scripted chase that uses every verb). Beating it needs no kill: reach the exit door.

### Zone 2 - THE FORGOTTEN CITY [LATER]
- **Look:** a night city of narrow streets whose street signs are wrong. Palette: indigo, brick, sodium orange. Windows full of watching shapes.
- **Dial: LAYOUT** (DAY MAP / NIGHT MAP). Streets **rearrange**: striking the glyph swaps the two authored layouts of the same chunk (a gap becomes a rooftop bridge; a wall becomes a street). Hazards become platforms, and vice versa.
- **Signature hazard:** **Walking Streets** (road slabs that slide sideways like conveyor belts).
- **Signature enemy:** **Curtain Twitcher** (window ambusher, throws crockery).
- **Music:** a lone trumpet over rain, pitched down when the layout is "Night".
- **Tone:** melancholy, nostalgic. Humour from the **Man in 14B** narrating from windows.
- **Gate boss: THE CARTOGRAPHER** - redraws the map under your feet; **tests powers** (freeze the ink, burn the margin).

### Zone 3 - THE LULLABY DISTRICT [LATER]
- **Look:** a toy-box town of music-box mechanisms, cog roofs, giant cradles. Palette: pastel pink, brass, deep teal. Everything pulses on the beat.
- **Dial: TEMPO** (SLOW / WALTZ / FAST). Physics follows the music: platforms appear on the beat, gravity sways with a waltz, hazards step in time. The glyph changes the song.
- **Signature hazard:** **Music-Box Combs** (spinning pin-cylinders you must pass through gaps of, in rhythm).
- **Signature enemy:** **Metronome Man** (steps and strikes on the beat).
- **Music:** the soundtrack is the level. Diegetic, interactive.
- **Tone:** sweet turning sinister (a lullaby sung wrong).
- **Gate boss: THE CONDUCTOR** - **tests parry**: every attack is on a beat and parry-able; parrying *on* the beat does extra.

### Zone 4 - THE INVERSE ARCHIVE [LATER]
- **Look:** infinite library, upside-down stacks, reading lamps, card catalogues the size of buildings. Palette: oxblood, parchment, ink-black.
- **Dial: REDACTION** (strike out ONE of three printed words: e.g. **SPIKES / WALLS / GUARDS**). Whatever you redact *ceases to exist* for that chunk (the printed sentence on a giant sign shows black bars). It is the purest form of Rule Rewriting: you are editing the sentence the world is made of.
- **Signature hazard:** **Falling Shelves** (domino collapse, telegraphed by dust).
- **Signature enemy:** **Footnotes** (clingers that attach to you and slow you until shaken off).
- **Music:** a hushed choir; silence is a mechanic (Librarian Hush).
- **Tone:** cold, clever, a little smug.
- **Gate boss: THE AUDITOR** (from the vertical slice) - **tests rule rewriting**: it states rules aloud and you must redact the right one in the right order.

### Zone 5 - THE NULL [LATER, FINALE]
- **Look:** the world with the paint removed: white void, wireframe floor, objects as labelled boxes. The one zone **with no decoration**. Palette: white, black, one flickering warm colour.
- **Dial: ALL** - every dial from every previous zone, unstable, flipping every few seconds. Rewriting is no longer a choice but a *balance*: you choose which flip to **hold**.
- **Signature hazard:** **Dead Air** (zones where the Dial reads "NULL": movement verbs briefly fail; you must chain others).
- **Signature enemy:** **The Blank** (a copy of the Anomaly; mirrors your last *movement* the way the Echo counters your last attack).
- **Music:** nearly none, then a single held note that resolves at the exit.
- **Tone:** quiet, intimate, sad. The funniest zone is the last one's *first* 10 seconds, then the humour stops on purpose.
- **Gate: THE LAST CUSTOMER / THE EXIT DOOR** - no boss fight: the Usher stops chasing and **walks beside you**. See doc 5.

## 2.4 Zone transitions (dramatic, not loading cuts)
All transitions happen **at speed, in a single continuous corridor**, using a **Threshold chunk** type authored for each pair. The loading is hidden because the next zone's chunks are streamed during the threshold's *straight, simple* stretch.

| From -> To | Transition |
|---|---|
| Waiting Room -> Forgotten City | The corridor's end is a **fire door that opens onto a street at night**; the carpet becomes wet cobbles under your feet; the muzak is overlapped by rain. A **Rule Glyph** the player must strike to open the door is the first "choose your rewrite". |
| Forgotten City -> Lullaby | You vault a rooftop into a **giant open music box**; the lid is the sky. The street sounds become a mechanical *tick*. |
| Lullaby -> Archive | A lullaby note is held until it **cracks**; you fall through the cracked floor into the Archive's *ceiling*, so the first thing you do is a gravity-flip landing. |
| Archive -> Null | The Auditor's final rule is **redacted by you** (the big sign blacks out). Everything on screen is struck through; the geometry loses texture, then colour. |
| Null -> Exit | Silence. The corridor straightens. A door. (doc 5) |

**Pursuer on transitions:** the Usher takes a different route in each (the fire door is held open for you; he follows through the window), so the chase never pauses.

## 2.5 Environmental storytelling
Rewards attention, costs only props and text. Each zone has ~8 "reads" (readable sign, prop or recurring figure).
- **Ticket numbers**: your wristband number is **never shown to you**, but the Now-Serving board in zone 1 cycles through numbers and *skips yours* every time. By zone 5 it shows it.
- **The Empty Chair**: one chair in each zone has a **blanket and a pair of slippers**. The Dreamer's.
- **`( )` eyelids** carved/printed in each zone; they *blink* shut when the Usher is near.
- **Man in 14B**: a window recurs in every zone (a man in a bathrobe reads the news of the Dreamer's life as weather: "Light regrets, clearing by evening").
- **Signage jokes** (tone): "PLEASE TAKE A NUMBER. PLEASE TAKE ANOTHER." / "STAFF WELCOME. STAFF, YOU ARE LATE." / "THE EXIT IS TEMPORARILY MOVED. FOREVER."
- **Chalk arrows** left by *Moth* (NPC, doc 3) point to secret routes.
- **PB ghosts** are diegetic: the faint figures of *previous attempts*. (The twist in doc 5 explains them.)

## 2.6 Rule Rewriting while sprinting
**What the player sees/does (one loop, ~1.5 seconds):**
1. **Telegraph (40 m out):** a **Rule Glyph** floats at a fixed height in the lane, pulsing in the **colour of the next state**. A faint **ghost layer** of the new state is shown on geometry ahead.
2. **Decision:** strike it with the sword, shoot it, or hit it with a power. Any of the three, whichever your hand is already doing.
3. **Execution (the tell):** a hard **audio sting unique to the zone Dial**, a half-second screen wipe in the glyph colour, camera pulse, the world visibly *edits* (e.g. gravity flips with a rolling horizon over ~0.4 s).
4. **Aftermath:** the **Rule chip** at the top-centre shows the current Dial state; a small countdown ring shows how long it lasts (a chunk or two) before the zone reverts or the next glyph appears.

**Readability rules:** only one glyph on screen at a time; glyphs are never placed within 1 s of a hazard that is *also* a threat in the other state; the rewrite never changes the player's *immediate* footing (a 0.4 s blend plus a "safe frame" of invulnerable floor), so it never kills you outright.

**Existing code support:** `Rules` autoload already stores modifiers; Dials extend it (doc 7).
