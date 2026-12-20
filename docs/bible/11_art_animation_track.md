# 11. Animation, Characters and Brutality Track (design + pipeline plan)

Status: PROPOSAL, awaiting approval. No gameplay code written for this track. The MPR milestone plan (doc 10) is unchanged.
Facts below marked **[checked]** were verified on this machine / the installed Godot 4.8; **[estimate]** means unmeasured judgement.

---

## 1. Assessment: what is wrong with the look, and what is at risk

**What you are seeing**
1. **270p internal resolution** (480x270, upscaled 4x with posterise + Bayer dither + outlines). A face is ~6 px wide at 10 m. No amount of modelling or animation survives that: you cannot read a smile, a tilted head, or a hand opening. The Usher's silhouette works; his *politeness* cannot.
2. **Primitive-built characters.** Enemies are capsules + a sphere; the viewmodel is boxes; there are no skeletons. So there is no animation to judge, only state flashes (emission colours).
3. **Compatibility renderer** (a WebGL2 constraint). Fixed ~5 pooled lights, no real shadows, no volumetrics, no SSAO/SSR/GI, CPU particles. This is why everything is flat, unshaded and "toy-like". Terror is mostly light and shadow; we currently have neither.
4. **Procedural box chunks** (`ChunkBuilder`): good for logic and validation, but no kit, no trim, no props, so the Waiting Room has no *place* feel.
5. Procedural audio is fine for dread (hum, keys), but footsteps and impacts have no weight yet.

**Which of your goals are at risk, honestly**
| Goal | Risk with the current direction | Why |
|---|---|---|
| "Genuinely terrifying" | HIGH | Dread needs readable faces/gestures, light and shadow, and stillness. 270p + unshaded removes all three. |
| "Extremely brutal" | MEDIUM | Brutality is mostly motion + particles + sound; achievable, but chunky pixels turn gore into confetti. |
| "Real characters, advanced animation" | HIGH | Needs skeletons, a rig standard and an animator (or a lot of procedural work). Currently zero. |
| "Readable at speed" | MEDIUM | Readability is already marginal (see `docs/readability_m1b.md`: hue passes, luminance fails). Richer visuals can make it worse unless the readability rules below are enforced. |
| Solo-dev feasibility | HIGH | Characters are the most expensive thing in games. Needs a ruthless scope (see cut list). |

**Should "high-detail pixel art" change?** Yes. The *post-process* look can stay as a style; the **270p resolution should not**. Details in section 2.

---

## 2. Art direction: options and recommendation (3A)

### Option 1: Hand-drawn high-detail pixel-art sprites (Doom/Dusk/Blood-style billboards)
- **Looks:** the best "authored" retro-horror feel; faces and gore can be genuinely nasty and expressive.
- **Animates:** frame-by-frame, 8 directions (or 5 mirrored) per state. A Queue Jumper with idle/run/telegraph/lunge/recover/hit/die x 5 angles x ~8 frames = ~280 frames, hand-drawn. First-person hands/weapons are also frame-by-frame.
- **Brutality/terror:** very high ceiling in stills; but sprite-facing-camera at 14-22 m/s with enemies *ambushing from the side and above* is exactly where 8-direction billboards break (Crawler drops from above, enemies passing close at speed).
- **Cost:** very high and entirely hand art. I cannot draw it. Realistically a commissioned pixel artist for months.
- **Solo-dev reality:** only if you (or a hire) are a strong pixel animator. Not something I can produce.
- **Performance:** excellent.
- **Risk:** HIGH on production, medium on technical. Reject unless you have an artist.

### Option 2: 3D skeletal characters, stylised-realistic low/mid-poly, rendered **at higher resolution** through a *style* post-process
- **Looks:** lit, shadowed, with real silhouettes and faces; the "pixel/dither/ink" identity becomes a **grade** (posterise, dither as film grain, ink outlines, paper texture) applied at 720p-1080p, not a resolution cap.
- **Animates:** skeletal clips (mocap-quality *not* required) + procedural layers (IK, springs, ragdoll). One rig serves hundreds of frames; blending between telegraph/strike/hit/die is free.
- **Brutality/terror:** high. Weighted hit reactions, ragdoll, pre-cut gib parts, GPU particles, decals, volumetric beam, real shadows.
- **Cost:** medium-high but **mostly buildable by me in code and Blender scripts**: procedural meshes, rigs, procedural animation layers, shaders, VFX. The irreducible human parts: character design taste, key hand-authored animations, final feel judgement.
- **Performance:** fine on desktop (budgets in 5).
- **Risk:** MEDIUM. The "organic character" risk is that scripted/procedural characters look amateur. Mitigation: stylisation that suits the world (paper, wire, matches, clerks as unsettlingly-simple figures), which also lowers modelling difficulty.

### Option 3: Non-pixel stylised look (e.g. cut-paper / ink-wash / Return-of-the-Obra-Dinn-style monochrome)
- Same 3D pipeline as Option 2 with a different post-process. **It is not a different production pipeline**, only a different grade. Strong fit for the Sleeping World (paper, ink, wire, matches); very forgiving for low-detail models.
- Risk: low on production; the artistic risk is identity drift from what you approved.

### Recommendation
**Option 2's pipeline, with a look decided in the spike between "pixel-grade" and "ink/paper-grade" (Option 3).** i.e. **build 3D skeletal characters, render natively at 1080p (internal 720p-1080p, user-selectable), and keep dither/outlines/posterise as an adjustable style layer.** That keeps your identity, unlocks faces and light, and is *reversible*: the characters are the same assets either way, only the post shader differs.
- **Drop 270p.** Keep a "retro" toggle (540p) for those who like chunky.
- Reject Option 1 unless you have a pixel artist: its cost is all hand art and its weaknesses (ambush from above/side at speed) are this game's core.

---

## 3. Desktop-only: what it unlocks and what it costs

You said the browser is no longer required. Concrete consequences:

**Unlocked (all **[checked]** present in the installed 4.8):** Forward+ (Vulkan; on macOS via MoltenVK/Metal) or Mobile renderer; many shadowed lights; `FogVolume` + volumetric fog (the Usher's beam as a visible light shaft); SSAO/SSIL/SSR; SDFGI / `VoxelGI` / `LightmapGI`; `GPUParticles3D` (thousands of particles) and particle collision; `Decal` (blood/ink splats, burn marks); glow/bloom, DoF, motion blur, TAA/FSR2; threads (so streaming and pipeline compilation stop hitching), 4K textures, `SkeletonModifier3D` family (**IK: TwoBoneIK3D, CCDIK3D, FABRIK3D, JacobianIK3D; SpringBoneSimulator3D for cloth/hair; LookAtModifier3D/AimModifier3D; PhysicalBoneSimulator3D for ragdoll; RetargetModifier3D**) and Jolt physics (ragdolls and gibs behave far better than the old engine).

**Costs / honest caveats**
- **This machine has two GPUs: Intel UHD 630 and an AMD Radeon Pro 5500M (4 GB) [checked].** Forward+ on macOS goes through MoltenVK: it works, but is the least-optimised Godot path. 4 GB VRAM is a real ceiling (textures, shadow maps, volumetric buffers). I would **budget for this machine, not a 4090**, and verify Godot is using the discrete GPU.
- **Vulkan pipeline compile hitches replace the Compatibility shader hitches.** Godot has ubershaders + pipeline pre-compilation; we still need a prewarm pass (we already have the pattern from M1a).
- **Everything that was tuned for Compatibility changes** (see 8). Test suites run headless and are mostly renderer-independent.
- **Time cost:** moving to Forward+ is ~3-5 days including re-tuning lights, fog, post shader and Fx pools. Not free.
- **GI vs streaming:** baked lightmaps do not fit runtime-built mirrored chunks (mirroring flips lightmap UVs). Options: (a) **no baked GI**: one shadowed directional + hand-placed fake fill + SSAO + volumetric fog (cheapest, robust); (b) SDFGI (dynamic, ~2-4 ms **[estimate]**, light-leaks in thin corridors); (c) author chunk *scenes* with lightmaps and drop runtime mirroring (loses 2x chunk variety). **Recommend (a) first, (b) only if the spike shows the corridor is dead without it.**

**Performance targets**: 1080p, 60 fps on the Radeon Pro 5500M, 16.6 ms frame. See budget table in 5.

---

## 4. Animation pipeline (3B)

### 4.1 Character and rig standards
- **Format:** glTF 2.0 (`.glb`), authored in Blender, imported by Godot. **Blender is not installed here [checked]**; it is free (GPL; output assets are yours). You would install it; I can drive it headless with Python scripts.
- **Units/scale:** 1 unit = 1 m. Player eye 1.62 m. Enemy heights: Queue Jumper 1.8 m, Crawler 0.6 m (wingspan 1.4 m), Whistle-Blower 1.3 m, Usher 2.3 m (taller than a person on purpose).
- **Triangle budgets (on screen, per instance):** hero enemy 6-10k tris, standard enemy 3-6k, Usher 12k, first-person arms+weapon 8-12k each (they fill the screen). Max ~12 live enemies = ~60k tris. Trivial for desktop.
- **Textures:** 1 material per character, 1-2k albedo + normal + packed ORM. Hand-painted/stylised, no photoscan (unreliable at our style).
- **Skeleton standard:** humanoid-ish enemies share a 40-bone humanoid skeleton (so one animation set + retargeting via `RetargetModifier3D` works across Queue Jumper, Whistle-Blower, Understudy). Crawler gets a 5-leg-chain spider rig (5 fingers = 5 legs, IK per leg). Usher gets the humanoid rig + extra bones for coat tails, lamp-head neck, glove.
- **Hitboxes stay capsule + weak-spot `Area3D`** attached with `BoneAttachment3D` to head/torso. The mesh never drives gameplay collision. (Keeps all current combat code and tests valid.)

### 4.2 State machines and blending
- One `AnimationTree` per character: root `StateMachine` (Idle/Locomote/Telegraph/Strike/Recover/Hit/Stagger/Frozen/Death) with a `BlendSpace1D` for locomotion by speed and `Add2`/`OneShot` nodes for additive hit flinches.
- **The gameplay state machine owns time; the animation follows it** (never the reverse). The Rusher's `St.TELEGRAPH` calls `anim.travel("Telegraph")` and sets the playback speed so the clip's *commit frame* lands exactly on the gameplay commit time. This is the key rule for readability (4.5).
- Three additive layers over everything: **hit flinch** (directional, 0.15-0.3 s), **breath/idle noise** (always on, tiny), **look-at** (head/eyes toward player via `LookAtModifier3D`, with a deliberately *late* lag; see terror).

### 4.3 Procedural and physical animation
| Layer | Technique | Used for |
|---|---|---|
| IK | `TwoBoneIK3D` (arms, legs), `FABRIK3D`/`CCDIK3D` (tails, Crawler fingers) | feet planted on slopes/ledges, hand on weapon, Crawler legs gripping ceiling then landing |
| Secondary motion | `SpringBoneSimulator3D` | Usher coat tails + programme, clerk lanyards, Whistle cord, Azrael paper flaps, Malice flame stem |
| Ragdoll | `PhysicalBoneSimulator3D` + Jolt, **blend-in** from the animated pose at the impact, limited to 4 live ragdolls, frozen after 2.5 s and faded out | deaths, launcher hits, Detonate |
| Physics hit reactions | keep current `take_hit` impulse; add **partial ragdoll** (spine/arms only) for 0.25 s on heavy hits, then recover to animation | weighty hits without full ragdoll cost |
| Procedural ambush | Crawler: tile-rattle (noise on a bone chain) -> leg-spread anticipation -> drop with limb *lag* -> **landing squash via procedural spring on spine + IK foot plant** | every Crawler, never the same twice |
| Procedural landings | player-side: camera dip + viewmodel recoil spring scaled by fall speed (we already have a camera kick) | all landings |
| Gait wrongness | randomised phase offsets between left/right limbs, timing hitches (1-2 frame holds), speed-up/slow-down not tied to ground speed | uncanny movement (see 6) |

### 4.4 First-person viewmodel (the most visible animation)
Standards:
- **Separate arms rig + weapon rigs**, rendered with its own FOV (viewmodel ~65 deg vs world 95-100) and a depth-prepass/"no-clip-through-walls" trick so it never pokes into geometry. Hands are a gloved stylised hand set, **never bare skin** (also solves the anatomy-risk).
- **Weapons:** *APPEAL* (letter-opener sword): ~1 hand, long thin blade, paper-cut glints; *FINAL NOTICE* (revolver): chunky, ejects ink-stained casings (paper shells), hammer thumb.
- **Animation set (target ~30 clips, 24-30 fps authored, 60 fps played):**
  - APPEAL: idle, run-bob (3 speed bands), light x3 (left/right/overhead), launcher (hold), heavy overhead, **run-through slash** (new for Run Mode), parry (brace), parry-success flourish, riposte, finisher x2 (stab-through / drag-slice), draw, holster.
  - FINAL NOTICE: idle, run-bob, fire (3 variations), weak-spot fire (extra kick), dry/cooldown twirl, reload-flourish (cosmetic), draw.
  - Movement: slide (low arm, sword trailing), dash (arms back, blur), wall-run (hand brushes wall, paper sparks), jump/double-jump (arms lift), land (heavy/light), mantle/vault, fall.
  - Powers: Freeze (palm out, frost creeping up the glove), Ignite (snap), Detonate (clench).
  - Damage: flinch left/right/center, glove-recoil.
  - **Usher's reach:** a *different* hand: the white glove from the bottom/side of frame (already exists as a 2D drawing; becomes a 3D arm with the same rig style as the Usher), with a procedural finger-flex and a slight tremble. A break (dash/slide) plays a **knock-back clip with the player's hand shoving it away**, not just the glove sliding down.
- **Procedural layers on top:** sway (look-lag spring), bob (speed-scaled), strafe-roll, landing kick, sprint-tuck (weapon lowered at Overdrive), wind-in-fabric on sleeves. All as damped springs in one `ViewmodelDriver` so clips stay simple.
- Parry/kill feel: **freeze-frame only the viewmodel** (1-2 frames hold on the contact frame) + enemy-local hit-stop on the target. The player never stalls.

### 4.5 Animation telegraph rules (readability law)
Rule: **animation never shortens a telegraph; trigger *distance* scales with speed, not time.**
1. Every attack has **Notice -> Commit -> Strike -> Recover**. Notice is the readable tell: a silhouette change + a colour/emission change (warm) + an audio cue, **together**.
2. **Minimum Notice time by tier** (from first tell to point of no return), tuned from the readability table (hue reads late; luminance never does):
   - Cruise (14 m/s): **0.8 s** (= 11 m of approach)
   - Flow (18 m/s): **0.7 s** (12.6 m)
   - Overdrive (22 m/s): **0.6 s** (13 m)
   i.e. telegraphs start at roughly the **same distance (~11-13 m)** at every tier, so the *time* shrinks slightly but the *place* is constant, which is what players learn.
3. **Commit** is a visible hold: the anticipation pose is held for **>= 4 frames (at 30 fps authored)** with the strongest silhouette of the whole clip. No move may go anticipation -> strike without the hold.
4. Strike travels along a readable arc and is **faster than the tell** (3-5x), recover is **>= 0.35 s** so a missed attack opens a counter window.
5. Anything off-axis (side/above ambush) gets a **second channel** beyond animation: a ground shadow (Crawler), a lit "!" bib (Queue Jumper), a ring (bell). Animation alone is never the only tell for ambushes.
6. Juice budget (already built): flashes/shake capped when a telegraph is within 25 m.

### 4.6 Companion animation
- **Azrael (folded paper + wire, female):** ~25-bone paper-fold rig. Animation by **blend-shapes between fold states** (open / half-fold / crane) + spring flaps. Reactions: perches on the left shoulder, flutters on kills, folds tight on near-miss, unfolds with a snap on a clean chain, crumples slightly when the Gap is low. Rendered in the viewmodel layer so it never clips.
- **Malice (struck match, male):** stick body with a bendy spine, a bead head, a **flame as a shader + GPU particles** (the character's face is the flame). Reactions: flares on kills, gutters when hit, smokes when the Gap is low, cups the flame at a shutter slam, **a tiny lamp-glow on your viewmodel** (cheap but gorgeous; also lights the player's hands).
- Both: idle fidgets driven by a tiny state machine fed by run events (kill, near-miss, hit, chain, seated). Banter lines sync a 6-pose "talk" cycle.

### 4.7 Asset sourcing: what is code, what needs a human, what is free
| Need | Can I do it? | Notes |
|---|---|---|
| Procedural meshes (clerk bodies, paper folds, matches, kit pieces) via Blender Python or in-engine | **Yes** | Blender must be installed by you. Output glb. Quality: "stylised low-poly", not sculpted faces. |
| Rigging via script, weight transfer, IK setup | **Yes (mostly)** | Auto-weights then my correction scripts; you check deformation. |
| Procedural animation layers, springs, ragdoll, IK, VFX, shaders | **Yes** | Core strength. |
| Hero key animations (Queue Jumper tell/lunge, Usher glide/gesture) | **Partly** | I can author clips by scripting poses/curves, but **good timing/appeal needs a human animator's eye**. Plan on commissioning ~12-20 hero clips or you animating them. |
| Concept/silhouette design of characters | **No (can't judge taste)** | **You supply** references/sketches; I can build 3-5 greybox silhouettes to react to. |
| Hand-painted textures, faces | **Limited** | I can generate procedural/stylised textures and decals in code. A texture artist raises quality a lot. |
| Mocap-style locomotion (clerk run cycle) | Free sources | **Mixamo** (free, Adobe account; royalty-free use in games, but not for redistributing raw packs; humanoid only; the account is online but downloaded files are local). Or **Quaternius** (CC0), **Kenney** (CC0). |
| Free textures/HDRIs | Free | **Poly Haven, ambientCG** (CC0). |
| Free tools | Free | **Blender (GPL; your output is yours), Krita (GPL), Godot (MIT), Material Maker (MIT), Audacity (GPL)**. |
| Sound (weight of impacts, voices) | Partly | Procedural stays for hums/keys; **impact and voice need recorded/designed assets** (CC0: freesound CC0 subset, Sonniss GDC bundles have free licences. Check each). |
| Voice acting (banter) | **No** | Text only / synth voice until you decide. |

**What I need YOU to provide or commission (the explicit list):**
1. **Install Blender** (free) so I can run my scripts; and confirm Godot uses the discrete GPU on your machine.
2. **Character direction:** 1 page of references per character (mood, silhouette, material). Even 3 reference images each is enough.
3. **A decision on animator:** you, a commission (hero clips, ~12-20 for the spike+MPR), or "I script them and you accept 'workmanlike'".
4. **Optional commissions (the biggest quality lift per dollar):** (a) one hero character modeller/rigger (Queue Jumper + Usher), (b) first-person hands/weapon modeller, (c) sound designer for impacts/voice, (d) texture painter. Rough market guess **[estimate, unverified]**: a stylised hero character model+rig ~$800-2.5k each; a hero animation clip ~$50-150 each; a viewmodel arms+weapons set ~$1-3k.
5. A **brutality ceiling** decision (see questions).

---

## 5. Performance budget (desktop, 1080p/60, Radeon Pro 5500M target)  **[estimate until measured in the spike]**
| Slice | Budget (GPU ms) | Notes |
|---|---|---|
| World geometry + shadows | 5.0 | 1 cascaded sun (2 cascades, 2k) + 1 shadowed spot (the Usher beam) |
| Characters (<=12 live, 1 skinned draw each) | 2.0 | GPU skinning; LOD to 50% tris beyond 25 m |
| Volumetric fog (low-res froxels 96x54x64) | 1.5 | beam shaft + corridor haze; the first thing to cut |
| SSAO + glow + grade/post | 2.0 | SSAO half-res |
| VFX (GPU particles, decals) | 2.5 | hard caps below |
| UI + viewmodel | 1.0 | |
| Slack | 2.6 | |
| **Total** | **16.6** | |

**Hard caps (so brutality can never kill the frame rate):** live particles <= 4,000; live decals <= 96 (pooled ring buffer, oldest faded first); live ragdolls <= 4; live gibs <= 40 (pooled, rigid bodies sleep after 1.2 s then fade); shadowed lights <= 2; **all effects pooled and prewarmed** (we already do this). A **Quality tier** switch (Low/Med/High) halves particles/decals, drops volumetrics, removes SSAO.
A **frame-time governor** drops the gore tier one step if the 120-frame average exceeds 15 ms and restores it when comfortable.

---

## 6. Terror design (3C): motion and presence, not just appearance

General principles (all characters): **wrongness lives in timing**. Smooth things that should be jerky, still things that should breathe, things that look at you a beat too late or too early. Terror also needs **contrast with readable action**: stillness and quiet are used *between* chaos, never during a telegraph.

### The Usher (polite, uncanny, never a roaring monster)
- **Stillness:** when he appears (windows, reflections, the edge of the beam) he is **perfectly still**: no idle breathing. Everything else in frame has noise; he has none. The eye finds him because nothing moves.
- **Locomotion:** a **too-smooth glide**: no head bob, no foot lift visible in reflections; the shadow/beam moves like it's on a rail, **2-3% faster than natural gait** so he "just keeps up". Footsteps stay audible (keys + soft steps) *out of sync* with the visual glide by ~80 ms. The mismatch is the wrongness.
- **Polite gestures that are wrong:** a slight bow that goes **a few degrees too deep**; a hand offering the programme that **holds a beat too long**; head tilt that arrives *before* you move. Gestures are all **slow, complete, deliberate**, never aggressive.
- **The beam:** a warm cone, volumetric, with dust motes that **drift against the wind**. It sweeps at human-scan speed and **stops on you for exactly 0.5 s** now and then, then moves on, like he's checking a ticket.
- **The glove:** enters from the bottom with **no sound for the first 0.3 s**, then the soft squeak of fabric; fingers open *slowly* while the player's world is fast, so the glove feels like time moving at a different rate. When broken it recoils *apologetically* (a tiny shake of the wrist).
- **The programme hand-over / Seated:** he **arrives from the side, never from behind**, takes your elbow, guides you to the chair, the programme is placed in your lap, the house lights fade, and he *bows and leaves*. Terror here is **courtesy at the point of no return**, never violence. Keep the lamp-head's light **warm and kind**; the dread is that he is never rude.
- Guardrail: he never attacks, shouts, or changes shape.

### Queue Jumper
- **Gait:** an **over-eager shuffle**: knees bend wrong, torso leans a few degrees too far, a **stutter-step** (a 2-frame hold) every 3rd-5th step. Looks like a person *performing* "in a hurry".
- **Wrong timing:** it **stands unnaturally straight** while dormant, **then moves one frame too early** (no ease-in): a snap into motion. Telegraph: the numbered bib flashes red, the head **turns 180 deg in one smooth motion** to face you, the mouth hangs open with **no sound** until the lunge, the lunge has a **wet vocal crack** at commit.
- **Presence:** a queue of them standing absolutely still, each *slightly closer* every time you look back (they don't; it's the camera).

### Drop-Ceiling Crawler
- **Gait/tells:** the tile **rattles with a hand-shaped bulge** pressing from above; **fingers curl out of the gap** one at a time (counting). In flight the legs **splay wide then clench**; on landing it **recoils into a crouch** then skitters with **legs out of phase**, never a rhythm you can predict. A pale, wet skin tone, nails clicking on the floor (audio: *tick-tick-tick* irregular).

### Whistle-Blower
- **Comedy that curdles:** a small apologetic clerk on a chair. The inhale is **too long and too deep** (chest swells grotesquely for 0.6 s), eyes **fixed on you, wide and wet**, then the blast and a flinch of apology. **Presence:** a "sorry" mutter before the inhale; terror from the *relationship*: you **hear the Usher speed up** the instant it blows.

### Others from the bible
Understudy: copies your last move 0.5 s late (a delayed mirror reads as a ghost). Blank: no face, **no shadow**. Hush/Librarian: all sound drops to a **dead silence** (including the Usher's keys): the loudest horror in the game. Footnotes: tiny text-creatures crawling the Usher's beam.

### The world
- **Breathing:** corridor lights **dim and brighten in a slow 7-10 s breath**, synced to the Usher's hum. Ceiling tiles **bow** in and out (vertex shader displacement, tiny).
- **The `( )` eyelids:** wall decals that are **closed** until you pass, then you catch them **just finishing opening** in the corner of your vision; or reflections show them open.
- **The empty chair:** always *one* chair in every waiting row is occupied-looking (a coat) when you pass; in the next chunk the chair is empty, and the coat is at the other end. It *tracks the Gap*: the closer he is, the more the chairs are turned toward you.
- **Rule edits:** the world visibly **rewrites**: the text on signs changes mid-view (letters swap with a glitch), gravity flip is a smooth horizon roll with white-gold glyph light, the Gag Order rule **mutes** things.
- **Windows and reflections** already show the Usher; add **Windows showing the corridor *ahead* but with extra people in it.**

### Camera, sound and light techniques
- **FOV:** 92 at Cruise -> 105 at Overdrive (FOV + motion blur sell speed); a **brief 4-6 deg FOV *narrow*** when the Usher's beam locks on (a "tunnel" reaction).
- **Shake:** low-frequency, rotational (roll > pitch > yaw), amplitude tied to Gap < 3; **no shake during telegraphs** (juice budget).
- **Glare:** the existing edge glare, plus **lens bloom** on the beam source and a subtle **chromatic fringe** that grows as the Gap closes.
- **Audio:** a layered dread bed: the half-step-flat hum (exists), **sub-bass pulse** at the Usher's pace, **dropouts** (0.2-0.4 s of near-silence 1 s before a major threat: "the held breath"), **spatialised** keys (exists), **reverb that changes with chunk size**. **Silence is a weapon**: never fill the Hush's dropout.
- **Light:** cool, sick-green corridor (readability: threats are warm: orange/yellow), the Usher's beam is the **only warm wide light**, so warmth = him; threats get **warm rim-light** so they pop against the cool environment (white-gold stays rule glyphs only).

---

## 7. Brutality design (3D)

### Principles
- **Brutality is weight + consequence + sound**, delivered fast. Nothing may take control from the player. Everything must read in **<0.3 s** or be cut.
- **Identity:** the Sleeping World's violence is **paper, ink, stuffing, brass and glass**, not red wet gore by default. Characters are "made" of the world's materials: clerks of papier-mache and cloth, Crawlers of pale wax fingers. Violence is **tearing, splitting, shredding, shattering**, vividly, and wrong-feeling.

### Hit reactions and impact frames
- **Directional flinch** (additive, 4 directions) on every hit, scaled by weapon; **launcher** = full pop with partial ragdoll; **heavy** = big stagger + ragdoll spine.
- **Enemy-local hit-stop (done in M2):** 50-90 ms on the struck enemy only; *plus* a **1-2 frame "impact frame"** on the enemy mesh (high-contrast white/black silhouette flash via shader) so the hit reads even at speed.
- **Squash/stretch on contact** (a 3-frame procedural spring on the torso), **camera micro-kick** (shaped, 0.6-1.0 deg, 60-90 ms) and **viewmodel freeze** on the contact frame.
- **Weak-spot hits** get a distinct sound + extra-big impact frame (reward = readable).

### Dismemberment / destruction (stylised, performant)
- **No runtime mesh slicing** (expensive and brittle). Instead: **pre-cut characters** (head, torso, 2 arms, 2 legs as separate meshes parented under the skeleton). On a lethal hit, the killing blow decides which parts detach: pooled `RigidBody3D` gibs replace those meshes for 1.2 s, then fade.
- **What comes out:** paper scraps (GPU quads, curl via vertex shader), ink spray (decal + particles), stuffing/straw, brass springs/cogs, glass shards for the lamp-heads. Pooled and capped (see 5).
- **Ink/paper decals** stamped on walls/floors with the **strong stylisation** (large, graphic, 1-colour) which also reads at speed and respects "readability first": splatters use a **non-warm, desaturated** ink (never mimic threat warmth).
- Optional "classic" red: **a setting** (below).

### Finishers and kills while running (they are fuel)
- **Pass-through kills:** a killing sword hit plays a **0.3 s viewmodel finisher** (slash-through) while the **player keeps full control and +2.5 m/s boost** (already coded as fuel); the enemy plays its **own death** at its own pace (no player lock, no camera takeover).
- **Finisher variants** chosen by context (approach angle, airborne, sliding): *slide-through slash* (low), *drop-slice* (airborne above a Crawler), *shoulder-through* (wall-run exit).
- **Kill reward:** +Gap (already), speed burst, a **chain counter flash** (UI, small), and **a bell-like audio chime** layered so chains build a melody.

### Freeze -> Detonate (signature spectacle)
1. **Freeze:** a **shader frost crawl** from the hit point over 0.25 s, enemy goes rigid (anim time scale -> 0 with a 3-frame decelerating hold), **audio low-pass on that enemy**, rime particles.
2. **Detonate:** on the ignite, the frozen enemy **shatters into pre-fractured shards** (24-32 pooled shard meshes with ice material) + a **shockwave ring** (exists as `Fx.shockwave`) + **local radial time-dilation** (enemies within radius slow for 0.15 s) + **one-frame white-out capped by the juice budget** + a **FOV punch** (+6 deg, 0.2 s) + **chain detonation** across frozen neighbours with a **0.05 s cascade delay** so you *see* the chain travel. The camera/world are never slowed.

### Damage to the player (first person)
- **No HP bar**, so the Gap carries the stakes. A hit = **directional red-ink swipe** across the screen edge toward the hit source (readable, brief), **glove/hand recoil**, a **0.2 s desaturate + low-pass**, a **muffled heartbeat thump**, and the **Usher's footsteps get *one* louder step** (the cost of being hit is audible). The existing `-Gap` UI stays dev-only.
- Falls and slams: camera **crunch** (a 2-frame FOV squeeze) + dust + viewmodel stumble.

### Gore/brutality intensity setting
`Brutality: Off (shapes/confetti only) / Stylised (default: ink, paper, stuffing) / Extreme (adds red ichor, heavier gibs, longer decals)`. It changes **particle colour, gib count, and decal lifetime only**: gameplay and balance identical. Under the governor (5), Extreme degrades first.

---

## 8. The visual spike (3E)

**Goal:** prove the look and the pipeline in motion before committing. Small, measurable, ~2 weeks of mixed work.

**Contents**
1. **One fully realised enemy: the Queue Jumper** (modelled, rigged, textured, ~8k tris) with: dormant idle, shuffle-run (gait wrongness), telegraph (head-snap + bib flash), lunge, recover, hit flinch x4, launcher pop, death (pre-cut gibs + paper/ink), freeze->shatter, and the same enemy driven by the existing `Rusher` gameplay (animation follows state, per 4.2).
2. **First-person hands with both weapons:** gloved arms, APPEAL and FINAL NOTICE with ~14 clips (idle, run, 3 swings, parry, finisher, fire, slide, land, dash, glove-reach).
3. **One lit Waiting Room stretch (~48 m, the `vault_row` chunk dressed):** kit pieces (ceiling tiles with bowing displacement, wall panels, chairs, signs), one directional + the shadowed Usher spot, **volumetric beam**, fog, SSAO, decals, the `( )` eyelid decal, the breathing lights.
4. **Grade A/B:** same scene with the **pixel/dither grade at 540p** and the **ink/paper grade at 1080p**, switchable with one key, so you choose.
5. A **perf overlay** (frame ms by slice) so the budgets in 5 are measured on your machine.

**Success looks like (what you judge):**
- At 14-22 m/s, can you **read the Queue Jumper's tell** (the head-snap + bib) from >=12 m, and does it still look **frightening** up close?
- Does a sword hit feel like it has **weight** without stalling you? Does the kill feel like **fuel**?
- Does the corridor look **frightening *and* still readable** (threats warm, environment cool)?
- Does the **Usher's glove/beam** read as uncanny and polite?
- Which grade do you want: pixel or ink?
- **Numbers:** >=60 fps at 1080p on the Radeon Pro 5500M with 12 live enemies; no hitch >30 ms; draw calls <400.

**Fail conditions (honest):** if the characters look amateur without an artist, we choose a stylisation (more abstract, paper-cutout) or commission the hero set. If perf misses, we cut volumetrics/SSAO first.

---

## 9. Integration with the milestone plan

**Convention to adopt now (no plan change, no art needed):** every enemy keeps a `visual` child node and exposes `play_state(name: String, speed := 1.0)` plus `commit_time()`; the gameplay classes (Rusher, Crawler, Whistle-Blower) already own their state machines. That lets the spike drop a skeletal model into the existing behaviour without touching combat code. The M2 entities are currently written that way in spirit (behaviour separate from a primitive body); I'd formalise it as I finish M2.

**Can run in parallel now (no renderer change, no conflicts with M2/M3):**
- Reference gathering and character direction (you).
- Blender-side asset work (character modelling/rigging, hands/weapons), as it only produces `.glb` files.
- Greybox silhouettes of the 6 characters (me, in Blender script, for you to react to).
- A **renderer feasibility test** in an **isolated branch/project copy**: the Forward+ version of one corridor + beam + the perf overlay (answers the GI/volumetric/MoltenVK questions without touching the milestone branch).

**Must wait (touches shared systems; would collide with M2-M4):**
- Switching `project.godot` to Forward+ and dropping 270p: affects **every** screenshot/test baseline, `PixelView`, the post shader, `Fx` (CPU->GPU particles), run-level environment, **and the readability numbers (they'd need regenerating)**. Do this once, deliberately.
- Replacing primitive characters/viewmodel with skeletal ones (`training_dummy.gd`, `rusher.gd`, `viewmodel.gd`, companions UI).
- Kit-based chunks (`ChunkBuilder` primitive boxes -> kit prefabs) and anything lighting-related to chunk streaming (**M4 is where this bites**).

**Existing code that would change**
| Code | Change | Size |
|---|---|---|
| `project.godot`, `PixelView`, `post_pixel.gdshader` | Renderer -> Forward+; resolution scale option; the grade becomes a switchable style layer | M |
| `fx.gd` | CPU bursts -> `GPUParticles3D`; pooled decals; gib pool; same API so callers unchanged | M |
| `training_dummy.gd` / `rusher.gd` / new enemies | body = skeletal scene via `visual` node; hit-flash via shader param; capsule + weak-spot stay | M |
| `viewmodel.gd` | rebuilt as skeletal arms + `ViewmodelDriver` springs; same public API (`play_melee/play_shot/play_parry/muzzle_position`) | L |
| `usher_fx.gd` | beam becomes volumetric (FogVolume + spot), real shadow; mirror props keep | S-M |
| `chunk_builder.gd` | primitive `box()` calls -> kit scenes; **keep route/threat logic** | L |
| Tests | mostly unchanged (headless); screenshot/readability tools re-baselined | S |
| `build_web.sh` / web | **removed** (no longer required); frees the Compatibility constraints | S |

**Performance cost summary:** Forward+ + shadows + volumetrics + SSAO + skinned characters cost roughly **8-12 ms GPU more than today [estimate]**, within the 16.6 ms budget on this machine *if* the caps in 5 hold. The honest unknown is MoltenVK + 4 GB VRAM; the feasibility test answers it in a day.

**Recommended order**
1. **Finish M2 and M3 as planned** (they're behaviour-bound; the telegraph/hit-stop systems from M2 are exactly the foundation this track needs).
2. In parallel now: your references + **Blender install** + my silhouette greyboxes + **isolated renderer feasibility test** (no milestone impact).
3. **Visual spike** (section 8) **between M3 and M4**, because M4 (Director/chunk streaming) is the point at which chunk art/lighting gets baked into code.
4. Decision gate after the spike: choose grade (pixel vs ink), renderer, and animator plan. **Only then** convert the MPR to the new look (M4 onward builds kit chunks).
5. M5-M7 proceed on the new look; M7 hardening includes the quality tiers and governor.

---

## 10. Risks, cut list, open questions

### Risks
| Risk | Level | Mitigation |
|---|---|---|
| Characters look amateur without an artist | HIGH | stylise toward paper/wire/clerk abstraction; commission hero set; spike first |
| MoltenVK/4 GB VRAM can't hold the budget | MED | feasibility test; quality tiers; cut volumetrics first |
| Readability drops as visuals get richer | HIGH | warm-threat/cool-world rule; re-run `tests/readability.tscn` after every look change; telegraph rules in 4.5 |
| Scope explosion (30 viewmodel clips + 6 characters + kit) | HIGH | cut list below; spike = 1 enemy |
| Gait "wrongness" reads as bugs/jank | MED | wrongness is *authored* (consistent) not random; playtest label |
| Brutality overwhelms telegraphs | MED | juice budget, the cap on flash/shake, intensity setting |
| Tests/CI break on renderer change | LOW-MED | tests are headless; re-baseline visuals only |

### Cut list (in order of cutting)
1. Extreme gore tier; 2. dismemberment (keep gib-less death + paper/ink burst); 3. volumetric fog (keep beam via spot + billboards); 4. companion 3D rigs (keep 2D portraits + a flame/flap shader); 5. finisher variants (keep 1); 6. per-enemy hit-direction flinches (keep 2); 7. SSAO/SSIL; 8. pixel-grade option (keep one grade).
**Never cut:** the telegraph rules, enemy-local hit-stop, the Usher's stillness/beam/glove, the Seated scene.

### Open questions for you
1. **Grade:** do you lean pixel/dither, ink/paper, or "show me both in the spike"?
2. **Animator:** you, a hire, or scripted-and-workmanlike?
3. **Budget for commissions** (any), and **Blender**: OK to install?
4. **Brutality ceiling:** is "paper/ink/stuffing + optional red" the right identity, or do you want visceral human-like gore by default (I'd advise against, for readability and tone)?
5. **Resolution:** 1080p native, or keep a 540p "retro" mode as the default?
6. **Faces:** are the clerks/enemies allowed *faces* (expressive, uncanny) or masked/blank (cheaper, scarier-by-absence)?
7. **Voice:** text-only banter, synth voice, or recorded VO later?
8. **Platform:** macOS only, or should I keep Windows/Linux export paths healthy (affects Vulkan/Metal testing)?
9. **Is it acceptable to pause web builds permanently** (I'd remove `build_web.sh` and the web test steps)?
