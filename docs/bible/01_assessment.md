# 1. Assessment, Risks, Proposed Fixes

## Verdict
The concept is strong and fits what we already built: momentum movement, a fast sword/gun/power kit, Rule Rewriting and two companions are all things a runner needs and most runners lack. The risk is not "can it be fun" but "can first-person at ~270p stay readable at 20+ m/s". Everything below follows from that.

## The seven biggest risks, and the fix for each

**R1. Readability at speed (the real killer).**
At 20 m/s the player needs ~2 s of warning to react, so obstacles must be recognisable at 40 m. At our low internal resolution and fog, a 40 m object is a handful of pixels.
*Fix:* a strict **visual grammar** that survives low resolution: every threat has a dominant colour + a silhouette + a motion/audio tell (see doc 4). Hazards you jump are **low and wide**, hazards you slide are **high and wide**, hazards you dodge sideways are **tall and thin**, enemies are **always warm-lit** against cool environments. Fog is tuned per zone to hide the *far* decoration, never the obstacle. Rule glyphs are the only thing that is pure white-gold.

**R2. Combat while running without slowing down.**
Our current combat locks you into swings and uses hit-stop; that kills flow in a runner.
*Fix:* (a) in Run Mode, hit-stop is capped at ~30 ms and never applies to the player's movement; (b) sword swings **do not root the player**; they are a pass-through strike with a forward lunge that *adds* speed on hit (a kill is a speed boost, so fighting is also movement); (c) the gun and powers get a wider **aim-assist cone** (the power system already has one) and prefer targets in the lane ahead; (d) enemies are placed so engaging them is on the path, not a detour.

**R3. First person means you cannot see the Pursuer.**
In Vector the chaser is on screen. Here it is behind you.
*Fix:* make the Pursuer a **sensory** threat: (1) your own **shadow** on the floor/wall is lit by its beam and swings as it gets closer; (2) a directional **audio** layer (keys, footsteps, a polite cough) that pans and gets louder; (3) a **screen-edge** treatment (warm projector glare creeping in from the borders); (4) companions call it out; (5) mirrors, windows and wet floors show it in **reflections** (diegetic look-back, costs nothing in gameplay). No rear-view camera, no look-back button. [CORE]

**R4. Death model: HP + a Pursuer is two life bars.**
*Fix (important design change):* **remove HP in Run Mode.** The **Gap** (seconds between you and the Pursuer) *is* your health. Every hit, fall or stumble costs Gap; clean play and kills earn it back. One bar, one fear, readable through the shadow/beam/audio above. You are caught when the Gap hits zero. [CORE] See doc 6.

**R5. Rule Rewriting at speed must be one input, not a menu.**
*Fix:* each zone has one **Dial** (a visible property with 2-3 states). You flip it by **striking a Rule Glyph** (sword, bullet or power) placed in the course. The glyph **pulses in the colour of the next state** and the new state is previewed as a faint ghost on the geometry ahead, so the player decides in one glance. A bad rewrite is possible but never unfair: the course geometry is authored to be traversable in *both* states, with different routes and rewards. [CORE]

**R6. Endless + story.**
Endless games leak story. *Fix:* a **finite story inside an endless frame**. Story is delivered in *memory fragments* (one per milestone, ~40 total) and a five-zone descent that **ends** at the Null (about 25-40 runs for an average player). After the ending, **Insomnia Mode** keeps the endless run with remixed rules. See doc 5.

**R7. Scope.**
Five zones, five bosses, twelve enemies, hub, meta-progression is a lot. *Fix:* the Minimum Playable Run is **one zone, one Pursuer, three enemies**. The architecture (chunks, dials, dialogue data) is built so that adding a zone is *content, not code*. See doc 8.

## Challenges to the brief

1. **"Constant forward momentum"** - I'd keep **full steering and full jump/slide/wall-run control**, not an auto-run. "Movement is freedom" is the first pillar and the current movement is the best thing we have. Forward motion is enforced by the **Pursuer**, not by locking the controls. Courses are wide corridors/streets with 2-3 routes, not single lanes.
2. **Procedural vs authored**: pure random chunks make unfair seams. Use **authored chunks with typed sockets** and a director that chains them by rules (doc 6). Not noise.
3. **Grapple points**: grapple was explicitly out of scope earlier and adds a new input + physics. Replace with **Bounce Mattresses** and **Parry Bells** (parry-reflect objects) which use verbs we already have. [grapple = CUT]
4. **Coins**: I've replaced the coin trail with **Stubs** that are *awarded by style* (chains, near-misses, kills) and credited automatically. No pickups to vacuum, which also removes a source of visual noise at speed.
5. **Five zones from day one**: no. Ship zone 1 fully. Zones 2-5 are content packs.
6. **The earlier vertical slice** (two arenas + the Auditor) is superseded by this direction. I propose to **reuse its pieces**: the Auditor becomes the Archive gate boss; Rusher, Echo, powers, companions and rules carry over (doc 7).

## What I'd keep exactly as is
Movement state machine, dash i-frames, parry window, freeze/ignite/detonate, the Echo, Rules autoload, banter JSON, the pixel post-process, the pooling/prewarm approach for web performance.
