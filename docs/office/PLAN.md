# BAD OMEN: The Shift
## Technical audit, architecture and implementation plan for replacing the endless runner

**Status:** APPROVED direction (rev 2, 2026-12-24: the desk-centred structure, `design_refinement.md` §5). Your decisions on D1–D4 and the creative-refinement pass are in `docs/office/design_refinement.md`, which **overrides this document wherever they differ**. Remaining D-items use their defaults.
**Basis:** read-only inspection of the repository at `home-screen` @ `c2cbd34` (47 commits, 2026-12-20 .. 2026-12-24), plus the two briefs: the technical review brief and the master game concept.
**Conventions in this document:**
- **EXISTING** = verified in the code or data, with the file path.
- **PROPOSED** = new design; nothing like it exists yet.
- **UNKNOWN** = could not be verified by reading; the line says what would verify it.
- **DECISION NEEDED** = a design or narrative choice that belongs to you. A default is always given so work is not blocked.

---

## 0. Summary

**What we have.** A polished, heavily tested first-person *parkour chase*: about 28,000 lines of GDScript across `src/`, `tests/`, `spike/` and `tools/`. Almost everything is **built in code**: every `.tscn` is an empty root plus a script. The runner core (`RunLevel`, chunk streaming, the Gap/Pursuer, combat, gore, events) is tightly coupled and cannot be bent into an office game.

Around it sits a lot of reusable work that is *not* runner-specific:
- the input layer, with a simulation mode for headless tests;
- the render and post stack, shader prewarm and GPU safety;
- the comic/prologue pipeline, with an existing **3D night-office kit** (desk, monitor, keyboard, printer/copier, office chair, partition, lift, vending machine, clock, night guard);
- procedural office sounds (printer, HVAC, fluorescent tube, typing, chime, keys, steps);
- the Usher's presentation (beam, spatial keys and hum, reflections);
- the BeamPass "stay still while being served" logic;
- the rigged Waiting Room body and its seated, slumped and crawling clips;
- Dread's gaze-detection tricks;
- a condition-gated dialogue director;
- an atomic, versioned save pattern.

**What we change.** The runner and all combat are replaced by a small, contained office where the player walks, reads, prints, carries paper, attends meetings and decides how to respond to anomalies.

**The architectural spine** has four parts:
1. **One authoritative world state.** Every system reads it and nobody keeps a private copy.
2. **One action pipeline.** Every player or entity action passes through it, and the **policy engine** judges it deterministically, with an explanation attached.
3. **Data-driven content.** Tasks, policies, mail, meetings, anomalies and events are JSON files, checked by a validator in the test suite.
4. **Presentation reads state and never writes rules.** This is how Composure can distort the world without ever corrupting authoritative instructions.

**How we build it.** Bottom-up, with a hard gate early on. By about the sixth phase the 12:15 assignment must be playable in **greybox, with no horror at all**. If the work puzzle (reading, printing, delivering, adapting to a policy) is not interesting on its own, no amount of atmosphere will save it. That is the single most important thing the plan protects.

**Effort, honestly.** Coding throughput is not the bottleneck: the git history shows this repository was built in about five days of agent-driven work. The real constraints are:
- **design iteration**: puzzles, policies and meetings need human playtesting, and the RC report notes the runner was never played with mouse and keyboard;
- **content authoring**: words, assignments, meetings and fragments;
- **art and audio** for characters that must act, not fight.

Plan for a vertical slice measured in **weeks**, dominated by playtest loops. A 60–90 minute game is measured in **months**, dominated by content. See §9.

---

## 0.1 Decisions needed before or during Phase 0 (defaults given)

These came up during the audit. Each one changes data or code, so the defaults are designed to keep both options open.

| # | Question | Why it matters (what the code says) | Default if you don't decide |
|---|---|---|---|
| D1 | **RESOLVED.** Keep them distinct: **employee ID 0447** (identity) and **ticket 0445** (the NOW SERVING queue). See `design_refinement.md` §1.1. | | |
| D2 | **RESOLVED.** Azrael and Malice stay under consideration: a text-only bark prototype in Phase 9; decide after the slice. See §1.2. | | |
| D3 | **RESOLVED.** Courteous, seemingly helpful, absolute enforcer. See §1.3. | | |
| D4 | **RESOLVED.** The 23:00 → 04:44 (stall) → 04:47 gameplay *is* the prologue's night; the comic is split around it. See §1.4. | | |
| D5 | **Is the hospital/coma reading (doc 18) still the hidden truth?** | It decides what fragments and endings mean. | Yes, as the buried truth beneath the shift (WAKE / SLEEP / REWRITE stay as ending archetypes). |
| D6 | **RESOLVED (rev 2).** The physical monitor is the workstation (all email, files, printing, forms). The phone is a **field kit**: pinned assignment, calendar, policy-reference lookup, notes and photos, notification headers only. See `design_refinement.md` §5.1. | | |
| D7 | **WORK TUNNEL: an explicit mode or implicit?** | Input map, UI, tutorialisation. | **Implicit.** Focus is derived from what you are doing (§3.7). No toggle key. |
| D8 | **Does game time run while reading mail?** | Pressure vs frustration. | Yes, at 1×. Tune after the greybox gate. A "relaxed clock" accessibility option scales all time to 0.5×. |
| D9 | **Time scale.** | Slice length. | 1 game minute = 12 real seconds (the 12:15 → 1:15 hour ≈ 12 minutes). Kept in data. |
| D10 | **"Print exactly five copies" vs the 1:00 meeting needing three more.** | Exactness must be unambiguous. | Print jobs carry a **job reference** chosen at the printer (the assignment's reference, e.g. `OPS-1215`). "Exactly five" applies per reference. The meeting has its own reference. This is diegetic, fair and deterministic. |
| D11 | **Target platforms.** The web export preset exists (`export_presets.cfg`, `tools/build_web.sh` "Compatibility/WebGL2"), but the project now uses Forward+. | Lighting budget, shaders, UI scaling. | **Desktop first** (macOS and Windows). Keep the web build working only while it is cheap. UNKNOWN: whether the current web build still runs (not executed in this audit). |
| D12 | **Gravity inversion.** | The controller would have to stay gravity-agnostic. | Defer. The new controller keeps an `up` vector (cheap insurance). An inverted Archive becomes a possible post-slice set piece. |
| D13 | **Save model.** | Load edge cases during meetings and encounters. | **Checkpoint saves only:** at the desk, at the chair, at the start of each hour, after audits. Never during a meeting or inspection; loading returns to the last checkpoint. |
| D14 | **Recorded audio and VO.** Everything is synthesised today (`SfxSynth`, `StorySfx`). | Distant conversations and meeting voices are weak when synthesised. | Placeholder murmurs (filtered noise and formant blips) plus text subtitles in the slice. Decide on recorded walla/VO after the slice. |

---

# Deliverable 1: Current project audit

## 1.1 Project configuration (EXISTING)

| Item | Finding | Source |
|---|---|---|
| Engine | Godot **4.8 stable**, bundled in `.engine/Godot.app` (git-ignored); `config/features = ("4.4", "Forward Plus")`. | `project.godot`, `README.md`, `docs/ASSET_LICENCES.md` |
| Renderer | **Forward+** (`renderer/rendering_method="forward_plus"`). **Hardware constraint:** soft positional shadows and SSAO above "very low" **hang the Radeon Pro 5500M driver** (comment in `project.godot`, doc 14). MSAA off. | `project.godot` |
| README accuracy | The README still says "Compatibility / WebGL2" and "M2 ready for review". **It is stale.** | `README.md` |
| Physics | 120 ticks/s, max 8 steps/frame. Tests run headless at `--fixed-fps 120`. | `project.godot`, `tools/test.sh` |
| Display | 1280×720 base, `canvas_items` stretch, `expand`. 3D renders into a low-res SubViewport upscaled through a post shader. | `project.godot`, `src/render/pixel_view.gd` |
| Main scene | `scenes/main.tscn` → `src/main.gd`. Sequence: content notice → home screen → shader prewarm → `PixelView` loads the level → HUD, companions, RunUi → optional prologue. | `src/main.gd` |
| Autoloads | `Game` (settings, gravity direction and a pile of runner flags), `InputRouter` (input map defined in code, press buffering, **sim mode for tests**), `Juice` (shake, flash, hit-stop, pooled one-shot audio), `Rules` (runner modifiers from `config/rules.json`). | `project.godot`, `src/core/*.gd`, `src/rules/rules.gd` |
| Input map | Defined **in code** (`InputRouter.BINDINGS`), not in project settings: WASD, Space, Shift, C/Ctrl, F/Alt, V, 1/2, Q, E, F1–F11, B, N, P, R, G, T, Y, LMB, RMB. **E, Q, F, G, R and Tab** are the keys most relevant to an office game, and most are already taken by runner or debug actions. | `src/core/input_router.gd` |
| Plugins/addons | **None** (no `addons/` folder). | repo tree |
| Content data | JSON in `config/`: `prologue.json`, `fragments.json`, `lines.json`, `banter.json`, `mechanics.json`, `rules.json`. Tuning in `.tres` (`movement.tres`, `combat.tres`, `enemies.tres`). | `config/` |
| Assets | All generated by project scripts (`tools/art/*.py` via Blender 4.5 and numpy/Pillow): `queue_jumper.glb` (rig, 3 heads, ~20 clips), `fp_arms.glb` (player and Usher arms plus weapons), `props.glb` (Waiting Room kit), `office.glb` (office kit), 45 PNG textures. **No third-party assets. No audio files**: all sound is synthesised at runtime. | `docs/ASSET_LICENCES.md`, `assets/` |
| Licence open item | The font rendered into textures (Aileron) is "to verify before shipping". | `docs/ASSET_LICENCES.md` |
| Tests | Custom headless harness: one `tests/<suite>_test.tscn` per suite, a `check(name, ok)` pattern, `InputRouter.sim` drives input. `tools/test.sh all` runs 23 suites; any `SCRIPT ERROR` fails a suite; hard timeouts. | `tools/test.sh`, `tests/*.gd` |
| Tooling | Screenshot, perf, soak and stress harnesses in `spike/` and `tools/`; staged shader prewarm (`BootLoader`); GPU watchdog and safe mode (`GpuGuard`, `SpikeLook`). | `spike/`, `src/core/boot_loader.gd`, `src/core/gpu_guard.gd` |
| Branches | `main`, `nightly`, `art-spike`, `gore-chaos`, `story-variety`, `release-candidate`, `home-screen` (current), `mpr-dev`, `mpr-m2-wip`, `videos`. Uncommitted: some `.import` sidecars and `videos/`. | `git branch -a`, `git status` |

## 1.2 Scene and code structure (EXISTING)

- **Scenes are shells.** `scenes/main.tscn`, `scenes/levels/run_level.tscn` and `scenes/levels/test_arena.tscn` each contain one node with a script. Geometry, props, lights, UI and enemies are all instanced in code (`LevelBuilder`, `ChunkBuilder`, `OfficeSet`, `SpikeLook`, `Dread`).
  - *Implication:* the project has no editor-authored levels at all. A hand-crafted office is a **change in authoring convention**. See §2.4.
- **`RunLevel` (908 lines) is the hub of the runner.** It owns: chunk streaming, origin rebasing, the Director, `Pursuer` (the Gap), `UsherFx`, `DialSystem`, `LineDirector`, `RunMusic`, `RunScore`, `Tutorial`, `EventDirector`, forms, doors, the seated scene and telemetry. Twenty-one files reference `RunLevel` directly.
- **Combat runs through everything.** `PlayerController._ready()` creates `PlayerCombat`. All enemies extend `TrainingDummy` (HP, hits, freeze, ignite). `JumperBody.host` is typed `TrainingDummy`.
- **Gore is reachable from the core autoload.** `Game.set_brutality()` calls `ArtLib.set_gore_tier(Gore.tier())`.

### Coupling map that matters for retirement (verified with grep)

| Class | Referenced by (outside its own folder) | Consequence |
|---|---|---|
| `Gore` | `Game` (autoload), `Fx`, `SpikeLook`, `HurtFx`, `QueueJumper`, `Crawler`, `WhistleBlower`, `RunLevel`, 6 events, 4 spike tools | Deleting gore breaks the **`Game` autoload**. Decouple first. |
| `JumperBody` | `Dread`, `HurtFx`, `Gore`, `QueueJumper`, `WhistleBlower`, `Crawler`, `CrowdRunner`, **`OfficeSet` (the prologue)** | The **prologue depends on JumperBody**, and JumperBody depends on `TrainingDummy` and `Gore`. Decouple JumperBody before retiring combat, or the prologue breaks. |
| `Progress` | `MainMenu`, `CounterView`, `Meta`, `Prologue`, `PanelSequence`, many run files | The prologue and menu use it (only for flags). Keep the class, or move those flags to the new profile save. |
| `Rules` | `Main`, `PlayerController`, combat, enemies, `DialSystem`, `ChunkLib`, `Companions` | Runner-only. New code must not use it. |
| `RunLevel` | 21 runtime files, 11 spike/tools files | Retire as a unit. |

## 1.3 Existing-system inventory

Legend: **KEEP**, **REFACTOR**, **REBUILD** (keep the idea, replace the implementation), **RETIRE**, **NEW**. Complexity = migration complexity.

### A. Core, platform and presentation

| System | Files | Current status | Class. | Reason | Depends on | Complexity |
|---|---|---|---|---|---|---|
| Input layer | `src/core/input_router.gd` | Works. Bindings in code, buffering, **sim mode** used by every test. | **REFACTOR** | Add office actions (interact, inspect, phone, count up/down, put away, hurry). Split bindings into runner/office sets so office mode doesn't install runner debug keys. | — | Low |
| Settings / global flags | `src/core/game.gd` | Works. Mixes settings (sensitivity, volume, grade, shadows, content) with runner state (`run_mode`, `gravity_dir`, `assist_speed`, `brutality`). | **REFACTOR** | Keep it as the settings home. New systems must not read its runner flags. Remove the `Gore`/`ArtLib` calls at retirement. | Gore, ArtLib | Low |
| Juice (feedback hub) | `src/core/juice.gd` | Works: shake, flash, pulse, hit-stop, pooled one-shots. | **KEEP** | Shake/flash/pulse are useful (quietly) for encounters. Hit-stop is unused. | — | Low |
| Pixel view and post grade | `src/render/pixel_view.gd`, `shaders/post_pixel.gdshader` | Works. Uniforms: `aberration`, `distortion`, `vignette`, `tint`, `flash`, `glare`, `ink_mode`, `posterize`, `dither`, `outline`. | **KEEP** | These uniforms are the **Composure / WORK TUNNEL presentation hooks** (vignette = tunnel; aberration and distortion = low composure). `level_path` already loads any 3D scene. | — | Low |
| World and character shaders | `shaders/world.gdshader`, `shaders/character.gdshader` | Works. The character shader includes wounds, cuts, crumple and hollow interior (gore). | **KEEP** world, **REFACTOR** character | Strip the gore branches from the character shader later. | — | Low |
| Shader prewarm | `src/core/boot_loader.gd` | Works. Fixes a measured first-launch freeze of about 19 s on macOS. | **KEEP / REFACTOR** | Still needed under Forward+. Update the list of material families to the office set. | — | Low |
| GPU guard / safe mode | `src/core/gpu_guard.gd`, part of `src/art/spike_look.gd` | Works. Watchdog plus safe mode. | **REFACTOR** | Move the watchdog out of `SpikeLook` (runner presentation) into a standalone node. | SpikeLook | Low |
| Placeholder art / greybox | `src/core/placeholder_art.gd`, `src/levels/level_builder.gd` | Works. Procedural materials; box/sign helpers. The wall-run visual grammar is runner-only. | **KEEP** (greybox) | Fine for Phase 1 greyboxing. | — | Low |
| Procedural SFX | `src/core/sfx_synth.gd`, `src/audio/story_sfx.gd` | Works. `StorySfx` already has `pr_printer_loop`, `pr_hvac_loop`, `pr_tube_loop` (fluorescent), `pr_type`, `pr_chime`, `pr_ding`, `pr_keys`, `pr_steps`, `pr_paper`, `pr_vend`, `pr_lift`, `pr_coin`, `pr_compressor`. | **KEEP** | These are office ambience. Extend with mail alert, door, tray, card reader and so on. | — | Low |
| Run music (muzak) | `src/audio/run_music.gd` | Works. A "muzak" layer plus a detuned "wrong" layer blended by the Gap. | **REFACTOR** | Drive the "wrong" blend from Composure instead of the Gap: elevator/lobby muzak that goes flat. | `RunLevel`, `LineDirector` refs | Low |
| Story music | `src/audio/story_music.gd` | Works. The Usher's two-note hum, heartbeat, wrong bell. | **KEEP** | Prologue and chair scenes. | — | Low |
| Tuning panel (F2) | `src/ui/tuning_panel.gd` | Works on any Resource list. | **KEEP** | Point it at the new config resources. | — | Low |
| HUD | `src/ui/hud.gd` | Speed, dash charges, crosshair, debug and click-to-play overlays; references `RunLevel`. | **REBUILD** | The office HUD is different: crosshair dot, interaction prompt, notification toasts, optional clock. Keep only the click-to-play overlay logic. | `RunLevel` | Low |
| Home screen | `src/ui/main_menu.gd` | Works. Intents `endless`, `story`, `training`, `gym`; Memory Fragments; Settings; Quit. | **REFACTOR** | Add `shift` (New shift / Continue). Retire runner intents at retirement. | `Progress` | Low |
| Content notice | `src/ui/content_notice.gd` | Brutality (Off / Stylised / Extreme) and Disturbing imagery. | **REFACTOR** | Keep "Disturbing imagery". Retire Brutality (no gore in the new tone). | `Game` | Low |
| Main entry | `src/main.gd` | Runner-centric: builds companions, RunUi, tuning against `player.combat`; global debug keys (G gravity, T spawn, F3 rules, F9 mode). | **REFACTOR** | Branch on intent: `shift` → `OfficeMain`, which owns its own debug keys. | `RunLevel`, `Companions`, `Rules` | Low–Med |

### B. Player, camera, hands

| System | Files | Current status | Class. | Reason | Depends on | Complexity |
|---|---|---|---|---|---|---|
| Player controller | `src/player/player_controller.gd` (869 lines), `movement_config.gd`, `config/movement.tres` | A complete **parkour** state machine (GROUND/AIR/SLIDE/DASH/WALLRUN), auto-sprint at 12 m/s, coyote time, a gravity-direction-agnostic `up`, HP/damage, Run-Mode `fell`. `_ready()` **creates `PlayerCombat`**, reads `Rules.mod`, `Game.run_mode`, `Pursuer`. | **REBUILD** (salvage parts) | Four of its five states are irrelevant, it hard-wires combat and Rules, and its feel is tuned for 12–32 m/s. An office walker needs about 250 lines. **Salvage verbatim:** mouse look with the per-frame clamp (`_process`), the capsule/floor settings (`floor_snap_length`, `wall_min_slide_angle` fix from BLOCKERS #3), the `up`-relative maths, `teleport()`. | `PlayerCombat`, `Rules`, `Game`, `Pursuer` | Med |
| Camera rig | `src/player/camera_rig.gd` | Bob, landing dip, roll, FOV kick, noise shake via `Juice`, `sit_drop` (the eye sinking into a chair), stagger. Reads `player.cfg` and `PlayerController.State`. | **REFACTOR** | Keep bob, shake, `sit_drop` and the FOV smoothing (FOV narrowing = WORK TUNNEL). Remove the parkour reads. About 60% survives. | `PlayerController` | Low |
| Interaction system | — | **Does not exist.** No interact action, no prompt, no interactable base. The only rays are movement probes, revolver hitscan and run rescue. | **NEW** | Core of the new game. | — | Med |
| Inventory / carrying | — | **Does not exist.** | **NEW** | Contextual carrying (§3.1). | — | Med |
| Doors | — | **Do not exist** as openable objects. `DoorFork` is a lane split, not a door. | **NEW** | — | — | Low–Med |
| First-person arms | `src/art/fp_rig.gd`, `src/art/hands_view.gd`, `assets/models/fp_arms.glb`, `tools/art/build_arms.py` | `FpRig` = one rigged arm with springy finger curls (generic, reusable). `HandsView` = weapon poses (APPEAL sword, FINAL NOTICE revolver) with stances for run/slide/dash. The GLB includes the weapons and the **Usher's glove arm**. | `FpRig` **KEEP**; `HandsView` **REBUILD** as `HandsPresenter` | New poses: hold a paper stack, hold the phone, press a button, swipe a card, hold a cup, reach. Rebuild the GLB without weapons via `build_arms.py`. | `ArtLib` | Med |
| Placeholder viewmodel | `src/combat/viewmodel.gd` | Boxes for hands and weapons. | **RETIRE** | — | — | — |

### C. Runner mechanics

| System | Files | Current status | Class. | Reason | Depends on | Complexity |
|---|---|---|---|---|---|---|
| Endless runner core | `src/run/run_level.gd`, `chunk_builder.gd`, `chunk_lib.gd` (14 chunks), `chunk_validator.gd`, `threat_plan.gd`, `mechanics.gd`, `run_telemetry.gd`, `tutorial.gd`, `run_ui.gd`, `config/mechanics.json` | Complete, tested, soaked (30 min). | **RETIRE** | Replaced entirely, as the brief specifies. **Keep the principles**, written into the new specs: data-driven content plus a validator, "teach, then twist", the fairness rule "every threat tells on ≥ 2 channels before it can hurt you", headless soak and bot testing. | — | Med (decoupling, §1.2) |
| The Gap / pursuit | `src/run/pursuer.gd` | The Usher's "brain" is an abstract distance in seconds; it *is* your health. | **RETIRE** | No chase in the new game. | — | — |
| Sword, revolver, powers | `src/combat/*` (player_combat, revolver, powers, aim_assist, damage_info, combat_config), `config/combat.tres` | Complete. | **RETIRE** | The concept forbids weapons as the main solution. Nothing in the slice needs them. | — | Low |
| Enemy base and combat AI | `src/enemies/*` (training_dummy, rusher, echo, dummy_shooter, projectile, enemy_config), `config/enemies.tres` | Complete. | **RETIRE** | New entities get a non-combat base (§3.9). | — | Low |
| Shutters, wet floor, bounce mattress, parry bell, reach glove | `src/run/shutter.gd`, `wet_floor.gd`, `bounce_mattress.gd`, `parry_bell.gd`, `reach_glove.gd`, `src/art/reach_arm.gd` | Runner hazards. | **RETIRE** (glove: **REFACTOR**) | The Usher's white glove reaching into frame is a good *inspection* tell. Reuse `ReachArm` / the `FpRig "U"` glove for the "ticket, please" beat. | `Pursuer` | Low |
| Run events | `src/run/event_director.gd`, `event_validator.gd`, `events/*` (11 events: flood, stampede, power failure, walls closing, PA number…) | Spectacle events tied to run chunks. | **RETIRE** code; **REBUILD** two ideas | `ev_pa_number` (the PA calls your number) → the announcement system. `ev_power_failure` → a room-lights event. The fairness rules carry over to anomalies. | `RunLevel` | Low |
| Gravity Dial and Rule Glyph | `src/run/dial_system.gd`, `src/run/rule_glyph.gd`, `Game.gravity_dir`, the `INVERSION` rule | Works; the player is fully gravity-agnostic. | **RETIRE now**; idea **REBUILD later** | The concept wants glyphs integrated into the policy/environment system. Defer (D12): a "Facilities orientation notice" set piece post-slice. Keep the `up` vector in the new controller. | `Rules`, `PlayerController` | Low now / Med later |
| Rules autoload | `src/rules/rules.gd`, `config/rules.json` | Multiplier modifiers (gravity scale, damage…). | **RETIRE** | Replaced by the policy engine, whose environment directives play the same "one source of modifiers" role. | — | Low |
| BeamPass ("Please remain still while being served") | `src/run/beam_pass.gd`, `config/mechanics.json → beam` | A sweeping beam patch. **Moving inside it = noticed; still = "seated", passed over.** Telegraphed by keys and hum. Tuned and readable. | **REFACTOR** | This *is* the concept's Usher inspection ("freeze, wait for inspection to end"). Port the sweep/`in_patch`/still-speed logic from chunk-local 2D to a room-space cone. | `RunLevel` | Med |
| NOW SERVING LANES | `src/run/number_lanes.gd` | "Please remember your number" memory test. | **RETIRE** code; idea → ticket-counter puzzle (post-slice) | — | — | — |
| STAMP THE FORM | `src/run/form_lectern.gd` | Paperwork that enacts a rule for two chunks. | **RETIRE** code; idea → permits and stamping in the policy system (post-slice) | — | — | — |
| TWO DOORS | `src/run/door_fork.gd` | A companion vote; signs that **swap once while you can still re-read them**. | **RETIRE**; reuse the "sign changes while you can re-read it" anomaly pattern | — | — | — |
| STAFF CORRIDOR | `src/run/staff_corridor.gd` | A hidden service corridor with the employee's desk (secret fragment f_014). | **RETIRE** code; idea → "the room on the old floor plan" side activity | — | — | — |

### D. Entities

| System | Files | Current status | Class. | Reason | Depends on | Complexity |
|---|---|---|---|---|---|---|
| **The Usher**: presence | `src/run/usher_fx.gd` | Sweeping warm SpotLight beam, your shadow thrown ahead, **spatial 3D** steps, keys, half-step-flat hum and cough that drift left and right; `seated_mode` (the beam becomes a single warm spot on the chair). | **REFACTOR** | His whole sound and light identity is reusable. It is currently driven by the Gap and the player's running direction; drive it from the new Usher state machine instead. | `Pursuer`, `PlayerController` | Med |
| The Usher: reflections | `src/run/usher_mirror.gd` | Cheap planar fake reflections (tall silhouette with a lamp head) in glass and wet floors; two shared materials. | **KEEP** | Perfect for office glass partitions and conference-room walls. | — | Low |
| The Usher: body | — / `office.glb` "Guard" | **No walking Usher model.** The Usher is never seen whole in the runner (beam, shadow, glove, reflection). `office.glb` holds a static "Guard" silhouette (tall, stooped, long coat, peaked cap, torch) used in the prologue (`OfficeSet._guard`). UNKNOWN whether it is rigged; `OfficeSet` only places it. | **NEW** (derive from the Guard) | Office encounters need him visible at mid-distance. Keep him slow and rigid: an inexpensive walk plus a few poses fits a stooped figure. | `tools/art/build_office.py` | **High** (art) |
| Queue Jumper | `src/run/queue_jumper.gd` (extends `Rusher`), `src/art/jumper_body.gd`, `assets/models/queue_jumper.glb` | A combat ambusher (telegraph, lunge, parry). The **body** is good: rig, 3 faces (mask, doll, clerk), clips including sit, slump, crawl, fall, inhale. | AI **RETIRE**; body **REFACTOR** | New behaviour = disrupting order (queues, seats, numbering, printer jobs). JumperBody must be decoupled from `TrainingDummy`/`Gore` (it is also used by the prologue). | `Rusher`, `TrainingDummy`, `Gore` | Med |
| Crawler | `src/run/crawler.gd` | Ceiling drop: tile **rattles and sheds dust 0.8 s**, a landing shadow grows, it drops, skitters, bites. | AI **REBUILD**; tell **REFACTOR** | New behaviour = neglected work (§3.9). The rattle/dust/shadow tell is reusable. | `TrainingDummy` | Med |
| Whistle-Blower | `src/run/whistle_blower.gd` | Inhales, then blows: the Usher's pace jumps. | **RETIRE** (idea is NICE TO HAVE) | Could return as a colleague who *reports* you (calls the Usher on witnessed violations). | — | — |
| "Wrong people", watchers, self-rewriting signs | `src/art/dread.gd` (478 lines) | **Looks only.** Seated figures; **watchers** whose heads follow you and snap away when you look straight at them (`fwd.dot(dir) > 0.93`); **signs that rewrite themselves only while you are not looking** (`dot < 0.2`); the coat that moves one chair; windows with one more person each time; the PA calling your number. All gated by `Game.disturbing`. | **REFACTOR** | A ready-made **anomaly catalogue** and the seed of WORK TUNNEL's gaze logic (it needs a line-of-sight ray added). Coupled to chunk dressing (`ChunkBuilder`); extract the behaviours into anomaly presenters. | `ChunkBuilder`, `JumperBody` | Med |
| Eyelids `( )`, breathing lamps, motes | `src/art/spike_look.gd` | Run presentation and switches. | **REFACTOR** (pieces) | The `( )` eyelid motif and the breathing lamps become Composure presentation. | `RunLevel` | Low |
| Gore, deaths, hurt FX | `src/art/gore.gd` (837), `deaths.gd`, `hurt_fx.gd`, `src/audio/gore_sfx.gd`, splat textures | Complete. | **RETIRE** | "Avoid graphic gore" (concept, constraint 15). | `Game` refs | Low–Med (decoupling) |

### E. Narrative, progression, meta

| System | Files | Current status | Class. | Reason | Depends on | Complexity |
|---|---|---|---|---|---|---|
| **Manga prologue player** | `src/story/panel_sequence.gd`, `panel_view.gd`, `balloon.gd`, `prologue.gd`, `story_audio.gd`, `shaders/comic.gdshader`, `config/prologue.json` (4 pages, 16 panels) | Complete, tested, skippable, replayable, with variants for Disturbing off and Comfort. Pauses the tree; hands off with a zoom. | **KEEP** (player); **REFACTOR** (hand-off and the last panels, D4) | Exactly what the concept preserves. The hand-off target changes from the run to the desk. | `Progress`, `OfficeSet` | Low |
| **Office set** | `src/story/office_set.gd` (904), `assets/models/office.glb`, `tools/art/build_office.py` | A 3D open-plan night office: desk rows, the employee's desk with **monitor text** (`screen_text`), keyboard, lamp, notepad, mug, office chair, partitions, **copier/printer**, vending machine, lifts with a **NOW SERVING** floor display, clocks with settable hands, troffers, the guard with torch, colleague sitters (JumperBody). | **REFACTOR** | (1) Keep it as the comic set. (2) **Extract its kit loader** (`_put(piece…)`, `grey()` materials) into a shared `OfficeKit` used by the gameplay rooms. The office art direction already exists. | `JumperBody`, `ArtLib` | Med |
| Memory fragments | `config/fragments.json` (f_001–f_014), `src/story/fragment_strip.gd`, `src/meta/meta.gd` | 14 fragments, each with 1–2 comic panels rendered from the office set. Unlock rules are **runner stats** (`distance`, `kills_total`, `runs`), strictly in order; one secret fragment by flag. Captions voiced by Azrael and Malice. | **REFACTOR** | Keep the format and renderer. Replace the unlock rules with narrative conditions (chair sittings, discoveries). Rewrite captions to match D2. | `Progress`, `Meta` | Low–Med |
| The Chair (seated) | `RunLevel._build_chair()` (placeholder boxes), `_on_seated()`, `UsherFx.seated_mode`, `CameraRig.sit_drop`, house-light fade | The chair is a **greybox placeholder**. The *staging* (warm spot, house lights fade, the eye sinks) is good. | **REBUILD** | It becomes a real interactable seat (the `OfficeChair` piece exists in `office.glb`), with the staging reused. | `RunLevel` | Low–Med |
| Save / profile | `src/meta/progress.gd` | `user://progress.json`, **versioned, atomic (tmp + rename), corrupt file kept as `.bad`**, counters and flags. Tests redirect the path. | **REFACTOR** | Reuse the I/O pattern for (a) the profile (persists across shifts) and (b) the shift save. New schema. | — | Low |
| Stubs, score, incident report, Counter shop | `src/meta/run_score.gd`, `meta.gd`, `incident_report.gd`, `counter_view.gd` | Run economy and a share card; Counter = Dunmore's desk with a fragment viewer and a Permits shop shell. | Score/Stubs **RETIRE**; IncidentReport **REBUILD** as the end-of-shift Performance Review card; CounterView **REFACTOR** into the Memory Fragments viewer | — | — | Low |
| Run dialogue director | `src/companions/line_director.gd`, `config/lines.json` | Data-driven lines with `when` conditions (event, counters, flags), priority 0–4, **blackout windows**, rate limit, staleness drop, `once`, `cooldown_runs`, `callback`. Watches run state. | **REFACTOR** | The same machinery voices the employee's thoughts ("Not now. I need to finish this."), meeting barks, PA announcements and later Azrael and Malice. Replace the run-state watcher with Shift events; keep the arbitration. | `RunLevel`, `Progress` | Med |
| Companions UI and Shoulder Vote | `src/companions/companions.gd`, `config/banter.json` | Shoulder figures, banter, 1/2 votes, rule chip. | **RETIRE** (pending D2) | — | — | — |
| Movement Gym / test arena | `src/levels/test_arena.gd`, `scenes/levels/test_arena.tscn` | Sandbox used by the combat tests. | **RETIRE** (with the combat suites) | — | — | — |
| Design bible | `docs/bible/00–19` | Runner-era. Docs 03 (characters), 05 (story) and 18 (backstory) hold the canon. | **KEEP** as history; the new docs supersede them | — | — | — |

### F. Systems the new game needs that do not exist (NEW)

Interaction, carrying, doors and access control, game clock and scheduler, world state, action pipeline, task engine, policy engine, document registry and versions, printer jobs, receptacles and trays, mail, calendar, policy register, assignment tracker, phone, notifications, dialogue and choice UI, meeting runner, awareness (WORK TUNNEL), composure, anomaly director, the Usher inspector AI, an entity base, room registry, room trigger volumes, announcement (PA) system, audit and performance review, chapter/hour structure, shift save, endings, dev inspector and console, content validator.

## 1.4 Audit conclusions

1. **Preserve:** input, render and post, prewarm, the comic pipeline, the office kit, procedural audio, the Usher's presentation, the BeamPass inspection logic, JumperBody, Dread's gaze tricks, LineDirector arbitration, the save I/O pattern, the test harness and its discipline.
2. **Rebuild small:** the player controller (salvage parts), the HUD, hands, the chair, the fragment unlocks.
3. **Retire:** runner core, combat, enemies' AI, gore, Rules, Gap, chunk content, score/Stubs, the Gym.
4. **The new game's heart has no precedent in the code:** state, actions, tasks, policies, mail and meetings. That is where the risk and the effort are, so they are built first and tested headless.
5. **Retirement order is constrained** by `Game → Gore` and `OfficeSet → JumperBody → TrainingDummy/Gore`. The runner stays untouched and playable until the vertical slice is approved (Phase 13).

---

# Deliverable 2: Proposed technical architecture (PROPOSED)

## 2.1 Principles

1. **One authoritative state (`WorldState`).** Clock, tasks, policies, mail, items, rooms, composure, ledgers, flags: all of it lives in one serialisable object. Engines are logic *over* that state, and scene nodes *display* it. Nobody keeps a second copy, so systems cannot disagree and save/load is "serialise one object".
2. **One action pipeline.** Anything that matters is an `Action` (`enter`, `print`, `place`, `pick_up`, `sit`, `answer`, `acknowledge`, `report`, `move`…), submitted with `Shift.perform(action)`. The pipeline runs the policy check, applies the action, records ledgers, re-evaluates tasks, fires triggered events and emits signals, in a fixed order. No compliance check lives anywhere else.
3. **One effect vocabulary.** Task outcomes, policy violations, scheduled events, meeting outcomes and anomaly responses all produce **effects** (`deliver_mail`, `issue_policy`, `composure`, `dispatch_usher`, `set_flag`, …) applied by one `Effects` module, in order, and logged.
4. **Content is data.** Tasks, policies, mail, meetings, anomalies, events, documents and chapters are JSON under `content/`, loaded into typed definition classes, and **validated in CI** against each other *and against the room scenes*.
5. **Presentation never decides.** Composure, focus and anomalies change what you *see and hear*. They never change what an official message, the policy register or the task ledger *says*.
6. **Determinism.** Game time is integer game-seconds advanced on physics ticks. Randomness comes only from an RNG stored in `WorldState` (seeded per shift). Iteration order is sorted by id wherever order matters. The same state plus the same action gives the same verdict and the same trace.
7. **Small for a solo developer.** **Two** new autoloads. Engines are plain `RefCounted` classes owned by `Shift`. No plugins, no ECS, no generic event bus beyond Shift's own signals.

## 2.2 Runtime overview

```
                    ┌──────────────────────────── Shift (autoload) ─────────────────────────────┐
 OfficePlayer ─┐    │  perform(action) ──► ActionPipeline                                        │
 Interactables ├──► │      1 normalise ──► 2 PolicyEngine.evaluate ──► Verdict(+trace)           │
 Entities      │    │      3 apply to WorldState (items, rooms, player)                          │
 Meeting beats ┘    │      4 Ledgers (compliance / performance)                                  │
                    │      5 TaskEngine.reevaluate(dirty)                                        │
                    │      6 EventEngine.on_action ──► Effects queue (FIFO, depth-guarded)       │
                    │      7 emit signals                                                        │
                    │  Clock ─tick─► Scheduler ─► Effects        Composure / Awareness rules     │
                    │  WorldState  (the only mutable game state; save = serialise this)          │
                    └───────┬───────────────────────────────────────────────▲────────────────────┘
       signals + read API   │                                               │ read-only defs
                            ▼                                               │
  Presentation: Rooms, Doors, Printer, Trays, Notices, HUD, Workstation,  Content (autoload)
  Phone, Usher/Attendee bodies, AnomalyPresenters, DistortionDirector,    JSON → typed Defs,
  Audio beds, Barks (LineDirector)                                        validated at boot (dev) and in tests
```

**Dependency direction (enforced by review and a grep test):**
`Presentation → Shift (read API, perform) → Engines → WorldState`, and `Engines → Content`. Engines never reference nodes. Presentation never writes WorldState except through `perform()` or a dedicated presentation-only call (e.g. `Shift.awareness.report_seen(id)`, which is itself an action).

## 2.3 Autoloads

| Autoload | Status | Role |
|---|---|---|
| `Game` | EXISTING, REFACTOR | Settings only (sensitivity, volume, grade, shadows, Disturbing imagery, relaxed clock, assists). New code reads settings from it and nothing else. |
| `InputRouter` | EXISTING, REFACTOR | Input actions (with office bindings), buffering, sim mode for tests. |
| `Juice` | EXISTING, KEEP | Shake, flash, pulse, one-shot audio. |
| `Rules` | EXISTING, RETIRE in Phase 13 | Runner only. New code must not touch it. |
| **`Content`** | PROPOSED | Loads `content/**/*.json` into typed definitions (`TaskDef`, `PolicyDef`, `MailDef`, `MeetingDef`, `EventDef`, `AnomalyDef`, `DocDef`, `ChapterDef`, `EndingDef`). Read-only. Runs the validator in dev builds and fails loudly. |
| **`Shift`** | PROPOSED | Owns `WorldState`, the clock, the action pipeline, and the engines (`PolicyEngine`, `TaskEngine`, `MailService`, `Calendar`, `Scheduler`, `EventEngine`, `Effects`, `ComposureModel`, `AwarenessModel`, `Ledgers`, `SaveIO`). Exposes signals and a read API. Kept thin (aim < 300 lines); logic lives in the engine classes. |

**Not autoloads** (deliberately): the room registry (`OfficeWorld` node inside the office scene), the meeting runner (a node spawned for the duration of a meeting), the anomaly director (a node in the office scene), audio beds and the distortion director (presentation nodes).

## 2.4 Scene structure and authoring convention

**Decision:** move from "everything built in code" to **authored room scenes with code-generated shells**.
- *Why:* tasks and policies refer to exact objects ("Archive Tray B", "Printer 02", "external tray, right side of 204"). Those must have stable ids and positions you can see and nudge in the editor. Fully code-built rooms (the runner's way) make that slow to iterate.
- *Why not fully hand-modelled:* a solo developer working through a coding agent needs text-authorable scenes.
- **The compromise:** a `@tool` `RoomShell` node generates floor, walls, ceiling, door openings and glass from a few exported numbers. That works in the editor and at runtime, it is agent-writable, and props are instanced scenes placed in the room `.tscn` (simple text the agent can write and you can drag around).

```
scenes/main.tscn                       (EXISTING entry; Main branches on intent)
└─ OfficeMain (src/office/office_main.gd)            ← PROPOSED; replaces PixelView+RunLevel for intent "shift"
   ├─ PixelView (EXISTING) ── SubViewport
   │   └─ Office (scenes/office/office.tscn, OfficeWorld)   ← all rooms of the floor, loaded at once (no streaming)
   │       ├─ Rooms/
   │       │   ├─ DeskPod      (scenes/office/rooms/desk_pod.tscn, Room)
   │       │   ├─ CorridorA    (…/corridor_a.tscn)
   │       │   ├─ CopyRoom     (…/copy_room.tscn)
   │       │   ├─ Archive      (…/archive.tscn)
   │       │   ├─ Conf204      (…/conf_204.tscn)
   │       │   ├─ Conf307      (…/conf_307.tscn)
   │       │   └─ Kitchenette  (…/kitchenette.tscn)
   │       │       each Room: RoomShell(@tool) · RoomVolume(Area3D) · Props/ (instanced) · Interactables/ ·
   │       │                  Notices/ · Seats/ · AnomalySlots/ (Marker3D) · Lights/ · AudioZone(Area3D reverb)
   │       ├─ Doors/          (Door scenes between rooms; each knows room_a / room_b)
   │       ├─ NavRegion       (NavigationRegion3D for entities)
   │       ├─ Entities/       (Usher, attendees, jumpers: spawned by Shift effects)
   │       ├─ AnomalyDirector
   │       └─ OfficePlayer (scenes/office/office_player.tscn)
   │            └─ Head ─ OfficeCameraRig ─ Camera3D ─ HandsPresenter (FpRig arms) ; Interactor (RayCast3D)
   ├─ OfficeHud (CanvasLayer)  ─ crosshair · prompt · toasts · subtitles · (optional) clock
   ├─ Workstation (CanvasLayer, hidden) ─ Mail · Calendar · Policies · Assignments · Files/Print · Forms
   ├─ Phone (CanvasLayer, hidden)        ─ read-only Mail · Assignments · Policies · Calendar · Notes
   ├─ DialogueBox (CanvasLayer)          ─ subtitles + choices (meetings, Usher)
   ├─ AudioDirector (Node)               ─ ambience beds, muzak (RunMusic refactor), bus effects
   ├─ DistortionDirector (Node)          ─ composure/focus → PixelView uniforms, audio filters
   ├─ Barks (LineDirector refactor)
   └─ Dev: ShiftInspector (F1), DevConsole (`) — dev builds only
```

The **Waiting Room corridor** (the dream space) is a separate scene (`scenes/office/rooms/waiting_room.tscn`) reached through specific doors or the chair. It reuses `props.glb` and the `Dread` presentation pieces.

## 2.5 Proposed folder layout

```
content/                                 # PROPOSED: all authored game data (JSON)
  narrative.json                          # employee_number, names, departments, authorities, ranks
  docs/*.json                             # documents and versions
  tasks/*.json  policies/*.json  mail/*.json  meetings/*.json
  events/*.json  anomalies/*.json  chapters/*.json  endings/*.json  enforcement.json
  composure.json  awareness.json  clock.json
src/office/
  office_main.gd
  core/     shift.gd · content_db.gd · world_state.gd · clock.gd · scheduler.gd · conditions.gd
            effects.gd · action.gd · verdict.gd · ledgers.gd · save_io.gd · ids.gd
  rules/    policy_engine.gd · policy_def.gd
  work/     task_engine.gd · task_def.gd · doc_registry.gd · stack.gd
  comms/    mail_service.gd · mail_def.gd · calendar.gd · announcements.gd
  mind/     composure_model.gd · awareness_model.gd · anomaly_director.gd · anomaly_def.gd
  meeting/  meeting_runner.gd · meeting_def.gd · beats.gd
  player/   office_player.gd · office_camera_rig.gd · interactor.gd · carry.gd · hands_presenter.gd
  world/    office_world.gd · room.gd · room_shell.gd · room_volume.gd · interactable.gd
            door.gd · printer.gd · receptacle.gd · notice.gd · seat.gd · terminal.gd · vending.gd · doc_pile.gd
  entities/ entity.gd · perception.gd · usher.gd · attendee.gd · jumper.gd · crawler_office.gd
  ui/       office_hud.gd · workstation/*.gd · phone.gd · dialogue_box.gd · review_card.gd · toasts.gd
  present/  distortion_director.gd · audio_director.gd · office_kit.gd (extracted from OfficeSet)
  dev/      shift_inspector.gd · dev_console.gd
scenes/office/  office_main.tscn · office.tscn · office_player.tscn · rooms/*.tscn · props/*.tscn · entities/*.tscn
tests/          office_*_test.gd/.tscn (+ golden/ traces)  — same harness as today
```

## 2.6 Data approach: JSON with typed loaders (recommended) vs custom Resources

| | JSON + typed `Def` classes + validator | Custom `Resource` (`.tres`) |
|---|---|---|
| Authoring by a coding agent | Excellent: plain text, easy diffs, easy templates | Workable but verbose (sub-resource ids, nested arrays) |
| Authoring by you in the editor | Text editor only | Inspector UI, typed fields |
| Precedent in this repo | **Yes**: `prologue.json`, `fragments.json`, `lines.json`, `mechanics.json`, each with `_doc` and a tested schema | Only tuning (`movement.tres`, `combat.tres`) |
| Cross-referencing (task → policy → room object) | Ids as strings; validator checks them | Resource refs (rename-safe, but harder to validate across scenes) |
| Conditions and effects (tree-shaped data) | Natural | Awkward |

**Recommendation:** JSON for content; `.tres` for tuning (walk speed, composure curves if you want sliders). Every JSON file has `_doc`. `Content` turns dictionaries into typed objects once at load, so engines never index raw dictionaries. A **validator** (`tools/test.sh content`) checks:
- schema (required fields, types, enums);
- id uniqueness and prefixes;
- dangling references (tasks → docs, receptacles; policies → rooms, tags; mail → tasks and policies; meetings → seats and attendees);
- every referenced `object_id`/`room_id` exists in the room scenes (loads them headless);
- policy conflicts (§3.3);
- each dangerous anomaly has a `taught_by` entry;
- time ordering (an event can't amend a task before it is assigned).

## 2.7 Ids and time

- **Ids:** lowercase strings with a type prefix: `doc.q4_report`, `task.ops_1215`, `pol.0117`, `room.conf_204`, `obj.printer_02`, `rcpt.tray_204_ext`, `mail.ops_1215`, `mtg.sync_0100`, `anom.figure_glass`, `ev.policy_0034`, `npc.ops_manager`, `seat.conf307_3`. Player-facing reference codes (`POL-0117`, `OPS-1215`) are fields, not ids.
- **Time:** `WorldState.t` = integer **game seconds since 00:00 of the shift's first day**. 23:00 = 82,800; 01:00 the next morning = 90,000. This is monotonic, needs no date maths, and formats trivially. Content writes times as `"00:34"` (after midnight, resolved by the shift's start hour) or `"+00:10"` (relative). `content/clock.json`: `real_seconds_per_game_minute: 12`, `shift_start: "23:00"`.

## 2.8 WorldState (the only mutable game state)

```
WorldState
  version, shift_id, seed, rng_state, t
  player:      { room, pos, yaw, pitch, seat|null, held: StackRef|null, pockets: [item ids], speed_class }
  items:       { "<stack_id>": { doc, version, copies, job_ref, classification, location: {kind, id} } }
               # location kinds: printer_output, held, receptacle, surface, shredded, archive_slot
  print_jobs:  [ { id, doc, version, copies, printer, job_ref, status, t_sent, t_done } ]
  mail:        { "<mail_id>": { received_t, read, pinned, flags } }
  tasks:       { "<task_id>": { status, assigned_t, deadline_t, amendments: [...], objective_progress: {...}, outcome } }
  policies:    { "<pol_id>": { issued_t, effective_t, expires_t|null, state: active|superseded|revoked|expired|pending,
                               superseded_by|null, revoked_by|null } }
  instructions:{ "<note_id>": { seen_t|null } }            # unverified instructions the player has encountered
  calendar:    { "<mtg_id>": { invited_t, state: scheduled|in_progress|attended|missed|left_early, outcome } }
  rooms:       { "<room_id>": { occupied, lights, locked_by: [pol ids], anomaly_slots: {...}, flags } }
  meeting:     null | { id, beat_index, seat_assignments, answers, started_t }     # never saved mid-meeting (D13)
  anomalies:   { "<anom_instance>": { def, state, room, spawned_t, acknowledged_t, reported_t } }
  entities:    { usher: { state, route_index, target_room, dispatch_reason } }
  composure:   { value, stage, modifiers: [ {id, rate, until_t} ] }
  awareness:   { focus }                                    # derived but cached for UI/debug
  ledgers:     { compliance: [entry], performance: [entry], work_log: [entry] }
  flags:       { "<flag>": value },  counters: { "<key>": int }
  scheduler:   [ { t, event_id } ]                          # pending timed events (sorted)
  fired:       { "<event_id>": count }
  narrative:   { chapter, fragments_seen_this_shift: [...], choices: {...} }
Profile (separate file; persists across shifts): endings_seen, fragments_unlocked, settings_flags, shifts_completed
```

**Facts API** (what conditions read): `Shift.fact("room.conf_204.occupied")`, `fact("task.ops_1215.status")`, `fact("pol.0117.state")`, `fact("player.held.doc")`, `fact("composure.stage")`, `fact("count.items", {doc, location})`, `fact("time")`. One resolver, used by conditions everywhere: tasks, policies, events, meetings, anomalies, mail, barks. **Rule (as built in Phase 2):** an entity fact is `<entity id>.<key>`, where the id is `<prefix>.<name>` (`room.conf_204.occupied`, `mail.ops_1215.read`). Variables hold full ids, so `"$room.occupied"`, never `"room.$room..."`.

## 2.9 Conditions and effects (shared mini-language)

**Condition** (JSON; evaluated by `Conditions.eval(cond, ctx)`):
```json
{"all": [
  {"fact": "$target.occupied", "eq": true},
  {"any": [{"fact": "doc.$doc.classification", "eq": "confidential"},
           {"fact": "time", "gte": "00:30"}]},
  {"not": {"flag": "met_usher"}}
]}
```
Operators: `eq ne gt gte lt lte in has exists`; combinators `all any not`; `$`-variables bound from the action or the context. **No scripting language and no expressions in strings**: that keeps it deterministic, testable and explainable (every node can print itself as a sentence for the trace).

**Effect** (applied by `Effects.apply(list, ctx)`; each effect type is a small function):
`deliver_mail{mail}` · `issue_policy{policy}` · `revoke_policy{policy, by}` · `assign_task{task}` · `amend_task{task, patch}` · `cancel_task{task}` · `invite{meeting}` · `set_flag{flag, value}` · `inc{counter, n}` · `composure{delta | modifier}` · `record{ledger, severity, text}` · `dispatch_usher{reason, room}` · `spawn_anomaly{def, room?}` · `resolve_anomaly{inst, how}` · `room_state{room, key, value}` · `announce{text, voice?}` · `start_meeting{id}` · `time_skip{minutes}` · `teleport_player{seat|marker}` · `unlock_fragment{id}` · `play_sequence{panels}` · `bark{line_id}` · `schedule{event, at}`.

Effects queue FIFO, with a recursion guard (an effect may trigger events that enqueue more; depth limit 8, which the validator also checks statically). Every applied effect is appended to a debug trace (ring buffer) shown in the ShiftInspector.

## 2.10 Communication rules

| From → To | Mechanism | Example |
|---|---|---|
| Node → game logic | `Shift.perform(Action)` (returns `Verdict`) | Tray: `place` 4 copies → verdict |
| Game logic → nodes | **Signals** on `Shift` | `item_moved(stack_id)`, `room_changed(room_id)`, `mail_received(id)`, `policy_changed(id)`, `task_updated(id)`, `verdict(action, verdict)`, `composure_stage(stage)`, `anomaly_state(inst)`, `clock_minute(t)`, `meeting_beat(...)` |
| Node → node (same room) | Direct references (exported NodePaths) | Door ↔ its two RoomVolumes |
| Node lookup by id | `OfficeWorld.node(id)` registry | Effects `teleport_player{seat}` → OfficeWorld finds the seat node |
| Content → logic | `Content.task(id)` etc. | — |
| Logic → presentation intensity | Read API polled per frame (cheap) | `DistortionDirector` reads `Shift.composure_stage()` and `Shift.focus()` |

**Banned:** engines holding Node references; nodes caching state across frames instead of reacting to signals; any `if room == "conf_204"`-style rule in a node script (that belongs in content).

---

# Deliverable 3: System specifications (PROPOSED)

Each spec lists **Purpose · Data · Runtime · Interfaces · Reuse · Out of scope**. Line counts are rough targets, given to keep things small.

## 3.1 Player and interaction

**Purpose.** Walk the office, look, interact with objects, carry paper, sit.

**`OfficePlayer`** (`CharacterBody3D`, ~250 lines).
- **States:** `WALK`, `SEATED`, `UI` (workstation or dialogue; the body is frozen), `INSPECT` (examining an object close-up), `CUTSCENE`.
- **SEATED (rev 2):** the game **starts seated** at `seat.desk_0447`. Look is clamped to about ±110° yaw; desk objects within reach are interactable; E on the monitor focuses the workstation; **Space stands up** (the existing `jump` action). Sit/stand is a 0.5 s camera ease; the body never waits for it.
- **Movement:**
  - walk 3.2 m/s; "hurry" 4.6 m/s on Shift (it is *audible*, and policies can prohibit it);
  - acceleration and friction taken from the old ground tick;
  - no jump in the slice (doors and stairs only; add later only if a puzzle needs it);
  - crouch is SHOULD (hiding).
- **Salvaged from `PlayerController`:** mouse look and the per-frame clamp, capsule and floor settings, the `wall_min_slide_angle` fix, the `up` vector, `teleport()`.
- **Emits actions:** `enter`/`exit` (from RoomVolumes, not per frame), and `move{speed_class}` only when the speed class or room changes.
- **Holding paper or the phone** caps speed at 3.0 m/s (it is felt, not punishing).

**`OfficeCameraRig`** (refactor of `CameraRig`): bob, `Juice` shake, `sit_drop`, FOV smoothing. FOV narrows by up to 8° with WORK TUNNEL focus. No speed FOV kick.

**`Interactor`** (on the camera).
- One `RayCast3D` of 2.0 m on a new physics layer **32 "interact"**, plus a 0.25 m sphere fallback for small objects (trays, buttons).
- Resolves the best `Interactable` each frame.
- The prompt text comes from `interactable.prompt(ctx)` and is shown in `OfficeHud`.

**`Interactable`** (base script on an `Area3D` or `StaticBody3D` child).
```
@export var object_id: StringName        # must exist in content cross-check
@export var tags: PackedStringArray      # e.g. ["receptacle","external_tray"]
@export var room_id: StringName          # filled by Room on register
func prompt(ctx) -> Dictionary           # {"primary":"Place 4 copies","secondary":"Read label","hold":"Inspect"} or {} if none
func primary(ctx) / secondary(ctx) / hold(ctx)   # build an Action and call Shift.perform, or open a UI
func refresh()                           # re-read WorldState after Shift signals
```
**Verbs:** `primary` = E or LMB · `secondary` = R · `hold` = hold E (inspect) · mouse wheel = adjust count while aiming at a receptacle with a stack · Esc or RMB = cancel or put away · Tab = phone.

**Subclasses (slice set):** `Door`, `Printer`, `Receptacle` (tray, table, archive slot, shredder), `Notice` (readable; opens a crisp 2D reader), `Seat` (desk chair, meeting seats, break bench, *the* chair), `Terminal` (workstation), `Vending` (coffee or water), `DocPile` (a stack lying on a surface), `Badge`/`PocketItem` (access card, employee ID).

**Carrying: contextual, not an inventory** (recommended).
- **Hands:** at most **one stack** of documents (`doc`, `version`, `copies`, `job_ref`). Picking up a second *identical* stack merges them; picking up a different one asks to swap.
- **Placing:**
  - aim at a receptacle; the wheel sets N (1..copies); E places N;
  - the prompt always shows the full truth: "Place **4** of 5 · Q4 Report **v3** · OPS-1215";
  - a confirmation is only required when placing **all** copies (that prevents accidental total drops).
- **Pockets:** a short list of keyed items (employee ID, access card, keys, coffee cup). They are visible on the phone and have no grid.
- *Why not a full inventory:* the puzzles are about exact counts, versions and destinations of **paper**. One visible stack keeps the truth in your hands (literally on screen via `HandsPresenter`) and avoids a menu game. Re-evaluate only if later assignments need more than three simultaneous item kinds.

**`HandsPresenter`** (rebuild of `HandsView` on `FpRig`).
- **Poses:** idle, hold_stack (the sheet count is drawn on the top sheet's corner, so the count is always readable), hold_phone, press, swipe_card, hold_cup, reach_place.
- `FpRig`'s springy finger curls carry over.
- The Usher's glove (`FpRig.make("U")`) is reused for the inspection beat.

**Object interaction states.** Each interactable reads its state from `WorldState` (a printer's job queue, a door's lock, a tray's contents) and animates locally. Local animation state is never saved; it is re-derived on load.

**Out of scope for the slice:** physics-driven object pickup, a throwing system, free placement of items on arbitrary surfaces.

## 3.2 Task engine

**Purpose.** Represent assignments as data. Validate them against what actually happened, deterministically, and re-validate after load.

**Core idea: performance ≠ compliance.**
- The **TaskEngine** answers *"was the work done correctly?"*: counts, versions, destinations, deadlines. That is the performance ledger.
- The **PolicyEngine** answers *"was it done in a permitted way?"*: method, access, behaviour. That is the compliance ledger.
- The audit email reports both, exactly as the concept's "DELIVERY 4/4 · COMPLIANCE: UNDER REVIEW".

**Objective types** (a fixed, small vocabulary; each is a pure function over `WorldState`):

| Type | Checks | Example |
|---|---|---|
| `print` | print jobs for `job_ref`: doc, version, total copies (`exact`/`min`), optional printer | 5 copies of q4 v3 under OPS-1215 |
| `deliver` | stacks in receptacles **serving** a destination room: doc, version, copies, exactness | 4 copies at `room.conf_204` |
| `file` | a stack in a specific receptacle or slot | 1 copy in `rcpt.archive_tray_b` |
| `retrieve` | an item moved from A to B | fetch the archived 2019 file to the desk |
| `attend` | meeting state is `attended` | 01:00 sync |
| `answer` | a form field or meeting answer equals a fact | "copies delivered to 204" = 4 |
| `verify` | the player performed an `inspect` on a target (records knowledge) | check the badge on seat 3 |
| `report` | a submitted form with the right fields | facilities report: location + type |
| `custom` | a named check in `TaskChecks.gd` (escape hatch; validator warns) | archive sorting order |

**Why destinations are logical, not physical.** `deliver` counts copies in any receptacle that **serves** the destination room (the table inside 204 *and* the external tray both serve `room.conf_204`). *Whether* using the table was allowed is the policy engine's business. This is exactly how a later policy changes the *method* without invalidating the *task*.

**Example task definition** (`content/tasks/ops_1215.json`):
```json
{
  "_doc": "Vertical slice main assignment (concept §16).",
  "id": "task.ops_1215",
  "ref": "OPS-1215",
  "title": "Revised Q4 report for Conference Room 204",
  "sender": "npc.ops_dept", "department": "operations",
  "assigned_by": "mail.ops_1215",
  "deadline": "01:00",
  "prerequisites": [],
  "objectives": [
    {"id": "print",   "type": "print",   "doc": "doc.q4_report", "version": "latest", "copies": 5, "exact": true, "job_ref": "OPS-1215"},
    {"id": "deliver", "type": "deliver", "doc": "doc.q4_report", "version": "latest", "copies": 4, "exact": true, "dest": "room.conf_204"},
    {"id": "archive", "type": "file",    "doc": "doc.q4_report", "version": "latest", "copies": 1, "exact": true, "target": "rcpt.archive_tray_b"}
  ],
  "optional": [
    {"id": "early", "type": "custom", "check": "completed_before", "args": {"time": "00:50"}}
  ],
  "fail_when": {"any": [{"fact": "items.shredded", "doc": "doc.q4_report", "gte": 5}]},
  "outcomes": {
    "complete":   [{"type": "record", "ledger": "performance", "severity": 0, "text": "OPS-1215 completed."},
                   {"type": "composure", "delta": 4}],
    "late":       [{"type": "record", "ledger": "performance", "severity": 1, "text": "OPS-1215 delivered after deadline."},
                   {"type": "deliver_mail", "mail": "mail.ops_1215_late"}],
    "incorrect":  [{"type": "record", "ledger": "performance", "severity": 1, "text": "OPS-1215: {{objective_failures}}"},
                   {"type": "assign_task", "task": "task.ops_1215_correction"}],
    "failed":     [{"type": "record", "ledger": "performance", "severity": 2, "text": "OPS-1215 not completed."},
                   {"type": "inc", "counter": "neglected_work"}]
  },
  "audit_at": "01:15"
}
```
`"version": "latest"` resolves **at validation time** against `DocRegistry`. If an amendment publishes v4 at 00:41, prints of v3 become wrong. That is the "task amendment after assignment" case, and it is visible because the new version arrives by mail and the Files app shows it.

**Rev 2 fields.** `source: mail | meeting | colleague | device | environment` (shown on the card); `settle: world | desk` (`desk` = only a desk action, such as a `reply` or `submit` objective, settles it); `settle_early: bool` (settle as soon as every objective holds). See `design_refinement.md` §5.2–5.3.

**Lifecycle.** `pending` (prerequisites unmet) → `active` → `complete` / `late` / `incorrect` / `failed` / `cancelled`; plus `amended` events in `amendments[]`.
- **Evaluation:** after every action that dirties relevant state (a cheap dirty-tag filter: `items`, `print_jobs`, `calendar`, `forms`), plus on each game minute for deadlines.
- **Settlement:** a task is *settled* at `audit_at`, or when explicitly submitted (some tasks have a "Mark complete / Submit" button in Assignments). Until then progress is provisional, so the player can fix mistakes. This is the "recover from mistakes" rule.

**Exactness.** `exact: true` means the count equals the target at settlement. Surplus copies in the destination fail it. Surplus copies elsewhere do not (unless a policy about confidential surplus applies; compliance, not performance).

**Amendments.** A mail can carry `amends: {task, patch}`, e.g. `{"objectives.deliver.copies": 3}` or `{"deadline": "00:55"}`. `TaskEngine` applies the patch to the *instance* and logs it. The Assignments app shows "AMENDED 00:41: copies 4 → 3" with the old value struck through.

**Multiple active assignments.** These are independent instances. `job_ref` disambiguates print jobs. Receptacles may hold stacks for several tasks (each objective counts only its own doc/version, and `job_ref` where specified).

**Work log.** Every successful physical action appends a *factual* line to `ledgers.work_log` ("00:47 Printed 5 × Q4 Report v3 on Printer 02 (OPS-1215)", "00:56 Placed 4 × Q4 Report v3 in External Tray, Room 204"). The player can read it on the phone. It **never** says whether something was right. That keeps the challenge in interpretation, not in remembering what you did.

## 3.3 Policy engine

**Purpose.** Hold every rule that constrains *how* the player may act, resolve overlaps deterministically, and explain every verdict.

### 3.3.1 Policy definition

```
PolicyDef
  id                "pol.0117"        ref  "POL-0117"         title
  authority         company | department:<id> | facilities | meeting | colleague | unverified
  channel           policy_email | room_notice | announcement | calendar | verbal | note | voice
  issued            "00:34"   effective "00:34"   expires null | {"at":"00:55"} | {"on_event":"ev.x"} | {"meeting_end":true}
  scope             {"kind":"global"} | {"kind":"department","id":"operations"} | {"kind":"room","room":"room.conf_204"}
                    | {"kind":"zone","rooms":[...]} | {"kind":"meeting","meeting":"mtg.sync_0100"}
  rules[]           { id, effect: prohibit | require | permit | set_env | access,
                      verb, target?: {room|tag|object|doc_tag}, when?: Condition, unless?: Condition,
                      via?: {receptacle_tag|printer|...}, params?, severity: 0..3,
                      enforce: record | notice | inspect | lock, text }
  supersedes[]      ids this policy replaces (same subject)
  revokes[]         ids this policy withdraws (no replacement)
  verified          true | false
  priority          optional integer tie-break among same authority and scope (validator warns if used)
  tells[]           (unverified only) why it is suspicious: player-facing hints for the review screen
```

### 3.3.2 Information hierarchy (authority rank, from `content/narrative.json`)

| Rank | Authority | Typical channel |
|---|---|---|
| 60 | company (official policy) | policy email, register |
| 50 | department | department email |
| 40 | facilities / verified room notice | stamped notice with a ref |
| 30 | meeting (scoped to the meeting) | calendar invite, the organiser in the meeting |
| 20 | colleague | verbal, chat |
| 0  | **unverified** | handwritten notes, unknown senders, voices |

**Task emails are not in the rule hierarchy.** Tasks set *goals*; they never permit or prohibit. Policies constrain *methods*. This removes the most common class of conflict by construction ("deliver to 204" vs "don't enter occupied rooms" is not a conflict: the task's goal stands, and the policy constrains the method).

### 3.3.3 Resolution algorithm (deterministic, explainable)

Given an action `A` at time `t`, the normalised facts `F(A)` and the state `S`:

1. **Activity filter.** For every policy, compute its state at `t` (pending / active / superseded / revoked / expired). Only *active* policies continue. Trace: `pol.0098: SUPERSEDED by pol.0117 at 00:34`.
2. **Verification filter.** `verified == false` instructions never bind. They are evaluated *separately*: if `A` matches an unverified instruction, the verdict notes `followed_unverified: [note.204_inside]`. Events may react to that (e.g. the forger escalates), but it never makes an action legal or illegal.
3. **Scope and match.** Keep the rules whose scope contains the action's location or context, whose `verb` and `target` match `F(A)`, whose `when` holds and whose `unless` does not hold.
4. **Precedence ordering** of the matched rules. Each key is applied only to break ties left by the previous key:
   1. **authority rank** (higher wins);
   2. **scope specificity**: meeting > room > zone > department > global;
   3. **effective time** (later wins);
   4. explicit `priority`;
   5. **id** (stable). Reaching this step for conflicting effects is an authoring error, which the validator reports.
5. **Combination.**
   - The highest-precedence matching rule for each *subject* (the verb plus the target) decides.
   - `prohibit` and `permit` at equal precedence → **prohibit wins** (deny-overrides), and the validator flags it.
   - `require` rules are checked as constraints on the matched action (e.g. `via.receptacle_tag == external_tray`). An unmet require is a violation with that rule's severity.
   - **A lower-authority rule can never override a higher one.** If a room should be an exception to a company rule, the *company rule* carries the `unless` (e.g. "unless the room displays an AUTHORISED DELIVERY sign"), which the player can read in the register. Exceptions are therefore always visible at the source.
6. **Verdict.**
```
Verdict { allowed: bool,                       # false only for enforce=lock (physically refused: door stays shut)
          violations: [ {policy, rule, severity, enforce, text} ],
          followed_unverified: [ids],
          trace: [ {policy, rule, status: applied|no_match|inactive|superseded|revoked|expired|outranked|unverified,
                    why: "room.conf_204.occupied = true"} ] }
```
7. **Recording.** The pipeline appends violations to `ledgers.compliance` (with time, room and the policy's ref and text) and enqueues the `enforcement.json` response for the severity and enforce type (record only / compliance notice mail / Usher dispatch / lock).

The same inputs always give the same verdict and the same trace. The trace's `why` strings come from `Conditions.describe()`, so "why was I written up?" always has an exact answer. The audit mail quotes it: *"00:56 Entered occupied meeting room (Room 204). Policy POL-0117 §a. Severity 2."*

### 3.3.4 The five required examples

**Global** (company):
```json
{"id":"pol.0117","ref":"POL-0117","title":"Occupied meeting rooms","authority":"company","channel":"policy_email",
 "issued":"00:34","effective":"00:34","expires":null,"scope":{"kind":"global"},"verified":true,
 "supersedes":["pol.0098"],
 "rules":[
  {"id":"a","effect":"prohibit","verb":"enter","target":{"tag":"meeting_room"},
   "when":{"fact":"$room.occupied","eq":true},"severity":2,"enforce":"inspect",
   "text":"Employees must not enter occupied meeting rooms."},
  {"id":"b","effect":"require","verb":"deliver","target":{"tag":"meeting_room"},
   "when":{"fact":"$dest.occupied","eq":true},"via":{"receptacle_tag":"external_tray"},"severity":1,"enforce":"notice",
   "text":"Documents for occupied rooms must be placed in the designated external delivery tray."}]}
```
**Room-specific** (verified notice in the Copy Room):
```json
{"id":"pol.fac_022","ref":"FAC-022","title":"Printer allocation","authority":"facilities","channel":"room_notice",
 "issued":"18:00","effective":"18:00","scope":{"kind":"room","room":"room.copy"},"verified":true,
 "rules":[{"id":"a","effect":"require","verb":"print","when":{"fact":"doc.$doc.classification","eq":"confidential"},
           "params":{"printer":"obj.printer_02"},"severity":1,"enforce":"notice",
           "text":"Confidential reports must be printed on Printer 02 (SPECIAL DISTRIBUTION)."}]}
```
*Note:* it governs `print` actions *released in the copy room*. The scope is the room where the action happens, so the player learns it there.

**Temporary** (announcement, time-limited):
```json
{"id":"pol.tmp_0051","ref":"TMP-0051","title":"Corridor A floor cleaning","authority":"facilities","channel":"announcement",
 "issued":"00:40","effective":"00:40","expires":{"at":"00:55"},"scope":{"kind":"room","room":"room.corridor_a"},"verified":true,
 "rules":[{"id":"a","effect":"prohibit","verb":"move","when":{"fact":"action.speed_class","eq":"hurry"},
           "severity":0,"enforce":"record","text":"Please walk. Do not hurry in Corridor A while the floor is wet."}]}
```
**Revoked / superseded** (existed at shift start; replaced by POL-0117 at 00:34):
```json
{"id":"pol.0098","ref":"POL-0098","title":"Hand delivery of confidential material","authority":"company","channel":"policy_email",
 "issued":"18:00","effective":"18:00","scope":{"kind":"global"},"verified":true,
 "rules":[{"id":"a","effect":"require","verb":"deliver","when":{"fact":"doc.$doc.classification","eq":"confidential"},
           "via":{"receptacle_tag":"inside_table"},"severity":1,"enforce":"notice",
           "text":"Confidential documents must be hand-delivered inside the meeting room."}]}
```
(A pure revocation looks like `{"id":"pol.0120","revokes":["pol.tmp_0049"],"rules":[]}`: "Lift use restriction withdrawn.")

**Suspicious / unverified** (the handwritten note under the 204 sign):
```json
{"id":"note.204_inside","authority":"unverified","channel":"note","scope":{"kind":"room","room":"room.corridor_a"},
 "verified":false,"anchor":"obj.notice_204_handwritten",
 "rules":[{"id":"a","effect":"require","verb":"enter","target":{"room":"room.conf_204"},
           "text":"PLEASE BRING ALL DOCUMENTS INSIDE. THE ATTENDEES ARE WAITING."}],
 "tells":["No policy reference number","Handwritten; not on Facilities letterhead","Not listed in the Policy Register"]}
```

### 3.3.5 How the player verifies (fairness)

- Every binding policy has a **reference** and appears in the **Policy Register** (workstation and phone) with its state: ACTIVE, SUPERSEDED (by …), REVOKED (by …), EXPIRED.
- Verified notices carry the ref plus a Facilities stamp.
- Fakes show one or more tells: no ref; a ref missing from the register; a ref the register shows as REVOKED; wrong letterhead; an impossible timestamp.
- **The register is authoritative and is never distorted** by Composure (§3.8).

### 3.3.6 How policies touch the physical game

- **Access.** `effect: access` rules (e.g. "Archive closed to non-Records staff until 01:30") make `Door` query `Shift.policy.can_open(door, player)`. With `enforce: lock` the door stays shut, and its panel reads "ACCESS SUSPENDED: POL-0131". Without `lock`, the door opens but entering is a violation.
- **Environment.** `effect: set_env` rules change room state while active, e.g. `{"room":"room.archive","key":"lights","value":"emergency"}`. They are applied as effects on activation and reverted on deactivation. Rooms render from state. This is the slot where **rule-glyph-style reality edits** can return later (e.g. `{"key":"gravity","value":"inverted"}`).
- **Behaviour.** `move{speed_class}`, `talk{npc}`, `use{object}`, `sit{seat}`, `acknowledge{anomaly}` are all actions, so policies such as "Do not address attendees by name" (meeting scope) or "Do not acknowledge unscheduled personnel" work without special code.
- **Supernatural enforcement.** `enforcement.json` maps severity × enforce → a response. `inspect` dispatches the Usher to the room of the violation (§3.9), and the Usher's review reads the compliance ledger.

### 3.3.7 Validator checks specific to policies

- Two active-at-once rules with the same subject and opposite effects at equal authority and specificity, and no `unless`.
- Supersession cycles.
- `revokes` targets that are not active at that time.
- A rule whose `when` references an unknown fact.
- Enforcement types missing from `enforcement.json`.
- Unverified instructions that lack `tells`.

The validator also runs a **policy simulation table** (§8.2) for every policy in content: it lists, per rule, a synthetic action that should match and one that should not.

## 3.4 Email, calendar and the workstation

**`MailDef`**
```
id, thread, in_reply_to?, from {name, address, department}, to, cc?, subject, body (BBCode, {{fact}} templates),
priority: low|normal|high|urgent, category: task|policy|amendment|reminder|narrative|suspicious|review|audit,
attachments: [doc ids], deliver: {"at":"00:15"} | {"when": Condition} | {"by_event": true},
effects_on_receive: [Effect]   # e.g. assign_task, issue_policy, invite, amend_task
effects_on_open:    [Effect]   # rare: narrative beats on first read
suspicious_tells: [..]         # optional, for unverified senders (external domain, misspelt department, wrong ref)
```
A policy mail is just a mail whose `effects_on_receive` contains `issue_policy`. The **mail is the message; the policy is the rule**. The register shows the rule even if the mail is deleted. Mail is never deletable in the slice.

**`Calendar`** entries are created by `invite{meeting}`: `{meeting, title, start, end, room, organiser, participants, required: bool, materials: [{doc, copies, job_ref}], rules: [policy ids, meeting-scoped], reminders: [-15, -5], on_missed: [Effect]}`. Reminders are scheduled events that produce a toast plus a reminder mail.

**Workstation UI (rev 2): the physical monitor.** The UI is a Control scene rendered into a SubViewport whose texture is the monitor's screen in the 3D desk (so it is visible from across the room, and keeps changing while you are away). Seated, E on the monitor **focuses** it: the same SubViewport texture is shown full-screen on a CanvasLayer outside the post grade (crisp), and input is forwarded with `SubViewport.push_input`. One UI instance, two presentations. Apps arrive progressively (Mail and Files at 23:00, the Policy Viewer with the first policy, the Calendar with the first invite). Mail supports `revisions` (an "Edited HH:MM" marker plus the earlier version) and the calendar `accepted_by` (design_refinement §5.5).

| App | What it does | Notes |
|---|---|---|
| **Mail** | Threads; unread dot; priority tag; category icon; `AMENDED` and `SUPERSEDED` badges on older mails whose content changed; **pin** a mail | Old mail updates its badge when a later mail changes it (the "changes to previously active tasks" requirement) |
| **Assignments** | One card per active task: the requirements **verbatim** from the source mail, amendments with diffs, deadline countdown, linked meeting | Shows *what was asked*, never whether it's right. A player notes field. **Assist option** (off by default): auto-list related active policies |
| **Policies** (register) | Active first; filter by scope; each entry shows ref, authority, effective and expiry, state, supersession chain, full text | Authoritative, never distorted |
| **Calendar** | Day view; next meeting; required materials with job ref; location | — |
| **Files / Print** | Document versions with modified time and author (v2 "FINAL", v3 "FINAL_revised" etc.); **Send to print queue** (doc and version only) | Copies, printer and job ref are chosen **at the printer** (physical step, D10) |
| **Work log** | The factual action log | Also on the phone |
| **Forms** | Facilities report, incident report, "mark complete" submissions | Report = the anomaly-report verb |

**Phone (rev 2), the field kit** (hold Tab): the **pinned assignment card** (requirements verbatim, no progress ticks; the player may tick items manually), the Calendar, a **policy-reference lookup** (type or select a ref; it shows that policy's state and text), Notes, **Photos** (photograph a notice: an immutable record), the Work log, and notification **headers** (sender and subject). Full email, attachments, printing, replies and forms are desk-only. Walking speed is capped at 2.4 m/s while it is up (feeds focus, §3.7). A HUD line showing the pinned card is an accessibility option, off by default.
- **Notifications:** a small toast (sender plus subject) and a chime (`pr_chime`) on the UI bus. Urgent mail gets a second chime.
- Toasts stack to at most 3 and auto-collapse.

**Not memorising everything.** What you need in the field is always one Tab away; everything else is at the desk. The challenge is *noticing* that a new policy affects the current assignment, *choosing* among instructions, and *executing exactly*, not recalling text.

## 3.5 Rooms and environment

**`Room`** (root script of each room scene):
```
@export room_id, display_name, department, tags (["meeting_room","glass_walls"]), default_lights, ambience_id
on _ready: registers itself + all Interactables/Seats/Receptacles/AnomalySlots in OfficeWorld; connects RoomVolume
apply_state(): reads WorldState.rooms[room_id] (occupied, lights, locked_by, flags) and updates lights/doors/props/sitters
```
- **`RoomVolume`** (`Area3D`) → emits `enter`/`exit` actions, so policies such as "do not enter occupied rooms" judge *entry*, not proximity.
- **`Receptacle`** exports `serves_room` (the logical destination), `tags` (`external_tray`, `inside_table`, `archive_tray`, `shredder`) and `capacity`. It shows its contents (sheet counts) from WorldState.
- **`Notice`** exports `policy_id` or `instruction_id` (or `decor`). Its text is *rendered from content* (one source). The Label3D is for atmosphere; reading it opens the 2D reader with the authoritative text and visible tells (stamp or no stamp).
- **Doors** are separate scenes between rooms (`room_a`, `room_b`, `access_rules`, `card_reader: bool`). They open with an animation and play `door` SFX. Locked doors say *why*.

**Variety without bespoke code.**
- Rooms differ by tags, receptacles, notices, seats, anomaly slots and policy scope.
- Truly bespoke behaviour (e.g. archive shelf sorting) uses an optional `room_script` child that implements `custom` objective checks or local puzzle logic and still talks only through `perform()`.

**Dynamic changes.** `room_state` effects (lights, occupied, flags) and policy `set_env` directives; anomaly presenters attach to `AnomalySlot` markers.

**Performance and lighting** (5500M constraint):
- Troffers are emissive meshes. Each room has at most 3–4 shadowless omni or spot lights plus at most 1 shadowed spot (hard shadows only).
- `OfficeWorld` hides rooms more than one door away from the player's room (lights off, meshes hidden).
- Glass partitions use `UsherMirror`-style cheap materials, not screen-space reflections.
- **Baked lighting (`LightmapGI`) is a SHOULD:** measure first.

## 3.6 Meetings

**`MeetingDef`**
```
id, calendar: {...as 3.4...}, room, seats: [{id, label, assigned: npc|player|null, tags:["dept_head"]}],
attendees: [{npc, seat, variant: normal|uncanny|impostor, flags}],
rules: [policy ids issued at start (scope: meeting), revoked at end],
attendance: {grace_before_min: 5, grace_after_min: 2, leave_counts_as: "left_early"},
beats: [Beat], outcomes: {id: [Effect]}
```
**Beat vocabulary** (executed in order by `EncounterRunner`; each beat is ≤ 40 lines of code):

| Beat | Purpose |
|---|---|
| `wait_until{time \| condition, timeout}` | Start and pacing |
| `check_attendance{}` | Player in the room at start ± grace → `attended`, else `missed` |
| `say{speaker, text, wait}` | Subtitled line (and a bark sound) |
| `seat{require_assigned: bool}` | Asks the player to sit; validates the seat (an action → policy check) |
| `distribute{doc, copies, to_seats_tag \| seats}` | The player places copies at seats (each seat is a `Receptacle`); validated by count, version and seat |
| `ask{question, options[], correct?: Condition, on_option: {id: [Effect]}}` | A question; can check facts from earlier work ("How many copies went to 204?") |
| `choose{options[], on_option}` | A free decision (report the impostor, ignore, leave) |
| `anomaly{def, at_seat?}` | Triggers an anomaly in-room (e.g. a seat becomes occupied) |
| `rule{issue \| revoke: policy}` | Mid-meeting instruction changes |
| `branch{if: Condition, then: [beats], else: [beats]}` | Structure |
| `outcome{id}` | Ends with an outcome's effects |
| `custom{method}` | Calls the room script for a bespoke moment |

- **Leaving early** = an `exit` action on the meeting room while `in_progress` → the runner jumps to the `left_early` outcome.
- **Interaction with other systems:**
  - meeting rules are scoped policies;
  - `distribute` uses the same receptacle logic as tasks;
  - `ask` reads facts;
  - outcomes emit composure and ledger effects;
  - deadlines keep running (a 1:00 meeting overlapping a 1:00 deadline is a real choice).

**Reusable vs bespoke.** The runner, the beats, the seats-as-receptacles, the attendee bodies and dialogue UI are reusable. Each meeting's *script* and its one or two signature anomalies are bespoke content. **One `custom` beat per meeting at most**, so the vocabulary grows instead of the code.

**Attendees** (`Attendee` entity): JumperBody with the sit clip (it exists), head-look (Dread watcher logic), face variant, simple gestures. `uncanny` variants reuse Dread tricks (turned slightly away, snapping their head away when looked at, sitting too still).

**Not saved mid-meeting (D13).** Loading returns to the pre-meeting checkpoint, autosaved when the player enters the meeting room with the meeting `scheduled`.

## 3.7 WORK TUNNEL: awareness

**Recommendation: implicit focus, explicit acknowledgement.**
- **Focus** `f ∈ [0, 1]`, derived every frame (not player-toggled). It rises while carrying task items, while at a work device (printer panel, workstation), with the phone up, or when walking briskly toward the active objective's room. It falls while standing still and looking around, while in non-task rooms, or after an *acknowledge*. Rates live in `content/awareness.json`.
- **Perception check** (`Perception.gd`, extended from Dread's gaze test):

```
seen(target) = in_view_cone(target, cone(f)) and line_of_sight(target) and lit_or_emissive(target)
cone(f)      = cos threshold lerp(0.80 → 0.95, f)    # high focus ≈ narrower attention, not narrower FOV
dwell(f)     = seconds of 'seen' needed: lerp(0.4 → 1.6, f) × composure_mult
heard(target)= distance ≤ audible_radius × lerp(1.0 → 0.5, f) × composure_mult   (and the sound plays)
```

- **Anomaly lifecycle:** `DORMANT → ACTIVE (presenting) → GLIMPSED (seen < dwell) → NOTICED (dwell reached) → ACKNOWLEDGED (player holds E on it = an "inspect/acknowledge" action) | REPORTED (Forms/phone report with the right room and type) | IGNORED (timeout after noticed or never noticed) → RESOLVED / ESCALATED`.
  - **Noticing is not committing.** Only acknowledging and reporting are *decisions*, and they are actions, so policies can govern them ("Do not engage with unscheduled personnel").
- **Categories** (in `AnomalyDef.category`, each with default rules):

| Category | Correct response | Wrong response |
|---|---|---|
| `ambient` (benign) | Anything | — (flavour; small composure −1 if acknowledged at Low or below) |
| `investigate` | Acknowledge → reveals a clue / unlocks a side activity / reveals that a notice is forged | Ignore → miss it (no penalty, lost info) |
| `never_acknowledge` | Ignore (keep working) | Acknowledge → it *reacts*: escalates, composure −10..−15, possibly an Usher dispatch |
| `report` | Report via Facilities form | Acknowledge directly → mild consequences; ignore → it grows and returns later |
| `threat` (rare) | Follow the taught rule (freeze in the beam, leave the room, keep your eyes down) | Composure hit and seating |

- **Fairness rule** (adapted from the runner's 3-channel tell rule): every `never_acknowledge`/`threat` anomaly needs `taught_by` (a notice, policy, fragment, colleague line or earlier benign instance) that the player can have encountered first. The validator checks the reference exists and is scheduled earlier.
- **Presentation of focus:** vignette (`post_pixel.vignette`) and an ambience low-pass grow with `f`; FOV −0–8°; the employee's thought barks ("Not now.") when an anomaly is GLIMPSED at high focus. Never a UI meter (the concept's tension is in the fiction).

## 3.8 COMPOSURE

**Model** (`ComposureModel`, data in `content/composure.json`): `value ∈ [0, 100]`. Stages High ≥ 70, Moderate 40–69, Low 15–39, Critical < 15. A ±4 hysteresis prevents flicker.

| Source | Δ (default) |
|---|---|
| Time on shift | −4 per game hour (drift) |
| A policy change touching an active task | −3 |
| Contradictory instruction encountered (a forged notice read) | −2 |
| Anomaly escalated near you | −5 … −12 |
| Acknowledged a `never_acknowledge` | −10 … −15 |
| Task outcome `incorrect` / `failed` | −4 / −6 |
| Seated by the Usher | −10 |
| Disturbing meeting beats | per beat data |
| Break-room bench | +2 per game minute (cap +20 per break) — **costs time** |
| Coffee | +10 now, then a −6 "crash" modifier over the next 30 game minutes |
| Water | +4, no crash |
| Completing a task correctly | +4 |
| Sitting at your own desk (not working) | +0.5 per game minute |

**Effects by stage.** These are data-driven, and **presentation-only** except where marked:

| Stage | Presentation | Systemic (authoritative) |
|---|---|---|
| High | Clean | Anomaly pool: ambient and investigate only |
| Moderate | Distant voices, repeated notification ghosts, occasional sign "rewrite" (Dread trick) when unobserved, muzak detunes (RunMusic "wrong" layer) | Perception `composure_mult` 1.1; pool adds `report` |
| Low | Shadows like colleagues, aberration and distortion uniforms, the `( )` eyelids, voices in white noise | Perception 1.3; pool adds `never_acknowledge`; actions take ×1.2 time (shaking hands) |
| Critical | Impostor attendees indistinguishable at a glance; strong vignette; tinnitus | Perception 1.6; pool adds `threat`; the Usher's patrol frequency rises |

**The authoritative-information guarantee** (a hard rule, with a test):
1. The Workstation, the Phone's Policies and Assignments, the Notice reader and the Work log render from content and state through a **clean UI path** that never reads composure.
2. In-world signs and toasts **may** be distorted. Opening them (Notice reader, opening the mail) always shows the true text.
3. No effect may change a task's objectives, a policy's text or state, or a doc version based on composure. The validator rejects content whose `when` references `composure.*` on `amend_task`/`issue_policy`/`revoke_policy`. A test renders the register at Critical and compares it to High.

**No circular dependencies.** Composure is changed **only** by effects. Engines read nothing from presentation. Awareness, the anomaly director and the Usher **read** composure. Composure never reads them; they emit effects. The data flow is strictly *engines → effects → state → readers*.

## 3.9 Supernatural entities

**`Entity` base** (non-combat; replaces `TrainingDummy` for new work): `Node3D` (or `CharacterBody3D` for walkers) with:
- a small state machine (`enum` + `_tick_<state>`);
- `NavigationAgent3D` movement;
- a `Perception` helper (sees the player: cone, LOS);
- `perform()` access for its own actions (e.g. the Usher's inspection is an action, so it is logged and explainable);
- signal subscriptions.

Entities read state through `Shift` queries (`player_room()`, `compliance.open(severity >= 2)`, `composure_stage()`, `tasks.overdue_count()`). They never read other entities or UI.

**THE USHER: compliance enforcement** (reuses `UsherFx` light and sound, `UsherMirror`, the BeamPass sweep logic, the `FpRig "U"` glove and the seated staging).

| State | Behaviour | Exit |
|---|---|---|
| `OFFSTAGE` | Not in the building | Scheduled patrol or a dispatch |
| `PATROL` | Walks a corridor route at 1.1 m/s; keys and hum audible within 20 m (spatial, the existing mix); he **opens doors politely** (canon) | Route end → OFFSTAGE; dispatch → APPROACH |
| `APPROACH` | Dispatched by an `inspect` enforcement to the violation's room; **telegraph ≥ 8 s**: keys rhythm, hum, beam on walls ahead, glass reflections | Arrives → INSPECT |
| `INSPECT` | The beam sweeps the room area (the BeamPass `in_patch` logic as a 3D cone + LOS). **Moving inside the beam faster than 1.5 m/s → NOTICED. Still → served, and he passes on.** Hiding = being outside the room or out of LOS | Sweep complete → PATROL; noticed → REVIEW |
| `REVIEW` | "Your ticket, please." The glove enters the frame; the player shows the employee ID (an action). The verdict reads the ledger: no open severity-≥2 violations → "Thank you. No hurry." Otherwise → SEAT | — |
| `SEAT` | House lights fade (the existing staging); escorted to the assigned seat (`teleport_player`), `time_skip` 10–20 min, composure −10, performance entry, carried copies **returned to the desk tray** (not destroyed; recoverable) | → OFFSTAGE |

He never runs and never chases. "Avoidance" means planning routes and timings, staying compliant, or standing still. Every dispatch has a *reason* visible afterwards in a Compliance Notice mail.

**MEETING ATTENDEES: mandatory participation.** `Attendee` entities driven by `EncounterRunner` beats. Uncanny behaviours are beat-triggered or composure-gated presenters. Their power is social: wrong answers, leaving and disrespecting seat rules carry consequences through outcomes.

**QUEUE JUMPERS: violations of order** (post-slice; the body is reused).
- **Behaviour:** they occupy *positions*: a printer queue (their job is printed before yours and **takes one of your copies**, which becomes a real `items` change with a visible work-log line "Job 0446 inserted ahead of OPS-1215"), your assigned seat in a meeting, your place at a counter, ticket numbers on screens.
- **Answers:** follow the queue procedure (take a ticket, re-queue properly), report them, or reorganise (move the misfiled job back).
- **They never attack.** Their threat is to *exactness*.

**CRAWLERS: neglected work** (post-slice; the ceiling-rattle tell is reused).
- **Spawn propensity** = f(`counter.neglected_work`, overdue tasks, stacks left on surfaces, unfiled documents).
- They live in storage and archive ceilings and *collect abandoned paper* (stacks left lying around → moved to a crawler nest; recoverable at a composure cost). They block aisles while feeding; the rattle and shadow tell gives ≥ 2 s warning.
- Completing or filing neglected work makes them withdraw.
- **They are a pressure system on sloppiness, not a monster to fight.**

**Whistle-Blower** (NICE TO HAVE): a colleague who reports violations they witness (calls the Usher). The existing inhale/blow comedic tell works as-is.

## 3.10 Progression and narrative

- **Chapters** (`ChapterDef`): `{id, hour, start_time, start_effects, required_beats, autosave: true}`. 11 PM teach, 12 AM policy, 1 AM meeting, and so on. Chapters are labels plus scheduled events, not separate scenes.
- **Employee identity:** `content/narrative.json` (`employee_number`, name or redacted name, department, desk id, seat id). Documents and screens template from it (D1: a single source of the number).
- **The chair** = a `Seat` with tag `assigned`. *"PLEASE REPORT TO YOUR ASSIGNED SEAT"* is a mail plus a calendar-like obligation.
  - Sitting triggers `play_sequence` (the existing PanelSequence and FragmentStrip render a fragment), then `unlock_fragment`, then `time_skip`, then a checkpoint save.
  - Refusing (not sitting by the deadline) is a choice with consequences: compliance plus a narrative flag. This is the concept's "recover a memory vs remain compliant" tension.
- **Fragments:** the existing format; unlocks become conditions over flags and counters; content rewritten (captions, D2).
- **Performance records:** `ledgers.performance` plus the HR file (an in-world readable document generated from the ledger at chapter ends, plus authored "previous reviews" that contradict the player's memory: narrative).
- **Branching:** use **flags and counters, not a choice graph**. Endings are `EndingDef {id, when: Condition, sequence}`, evaluated at the final stage (ordered list, first match wins). Keep **3 endings** (WAKE / SLEEP / REWRITE archetypes, D5) plus at most 1 secret.

## 3.11 Save / load

- **Shift save** (`user://shift.json`): the `WorldState` serialised (version, content hash, seed and rng state, everything in §2.8, player transform and held stack). It is written by `SaveIO` with the `Progress` atomic pattern (tmp + rename, `.bad` on corruption).
- **Profile** (`user://profile.json`): endings seen, fragments unlocked, shifts completed, prologue seen. It replaces `Progress` for the new game (the runner keeps `Progress` until retirement).
- **When:** chapter start, after audits, sitting at your desk (manual "save" via the workstation), after the chair, on entering a meeting room before a scheduled meeting. **Never** during a meeting, inspection, active `threat` anomaly or cutscene (`Shift.safe_to_save()`).
- **Load:**
  1. instantiate the office;
  2. `OfficeWorld` registers nodes;
  3. `Shift.restore(state)`;
  4. emit a full `state_restored` → every node `refresh()`es;
  5. re-spawn persistent anomalies and entities from state;
  6. rebuild the scheduler queue from `scheduler`.
  Transient presentation (animations, audio) is re-derived.
- **Versioning:** `version` plus `content_hash`. On mismatch in dev, warn. In release, migrate through `SaveIO.migrate(vN → vN+1)` functions. Tests keep a fixture save per version.

## 3.12 Event architecture

`EventDef {id, trigger: {at: time} | {when: Condition} | {on_action: {verb, target?}} | {on_signal: name}, once: bool, cooldown_min?, effects: [Effect]}`.
- The **Scheduler** holds timed triggers, sorted by `(t, id)`.
- `EventEngine` checks `when` triggers after each pipeline run and on each game minute (dirty-tag filtered), and `on_action` triggers inside the pipeline.
- **Covers:** policy updates, reminders, deadlines, anomalies, meetings, inspections, environment changes, narrative beats, announcements (`announce` → PA voice plus subtitle; the "now serving" board reuses `ev_pa_number`'s look).

## 3.13 Audio and atmosphere (technical)

- **Buses:**
  - Master → `Ambience` (HVAC, fluorescent hum: `pr_hvac_loop`, `pr_tube_loop`);
  - `World3D` (printers `pr_printer_loop`, doors, steps `pr_steps`);
  - `UI` (mail chime `pr_chime`, toasts; never filtered);
  - `Voice` (barks, PA, meeting);
  - `Music` (muzak: the RunMusic refactor);
  - `Anomaly` (the Usher's keys and hum: the existing UsherFx players).
- **Per-room reverb** via each room's `AudioZone` Area3D (`reverb_bus_*`): small office, tiled copy room, carpeted conference room, long corridor.
- **WORK TUNNEL:** a low-pass on Ambience and World3D scaled by focus (the UI bus is untouched).
- **Composure:** the muzak "wrong" layer blend, a slight detune on Ambience, rare voice-like noise bursts on Anomaly.
- **Distant conversations:** looping murmur players behind walls (filtered noise and formant blips, `SfxSynth`), low-passed by occlusion (a simple raycast count, updated at 4 Hz).
- **Loudness budget:** at most one "sting" per 3 game minutes outside scripted beats. The Usher never screams. Silence drops (from the prologue's `"loops": []` idea) are the strongest tool; use them deliberately.
- **Real recordings** (walla, printers, room tone) are SHOULD (D14): the synth is fine for the slice.

## 3.14 Authoring and dev tools

1. **Content validator** (`tools/test.sh content`): §2.6 and §3.3.7. Runs in CI and at dev boot.
2. **ShiftInspector** (F1, dev): clock; the active tasks and their objective evaluations; active policies (with state); the last 20 verdict traces (with `why`); composure and focus; anomaly states; the scheduler queue.
3. **DevConsole** (`): `time 00:50`, `mail mail.x`, `policy pol.x`, `anomaly anom.x room.y`, `composure 20`, `usher dispatch room.z`, `save` / `load`, `state dump`.
4. **Action-script runner:** plain-text scripts of actions (`print obj.printer_02 doc.q4_report v3 5 OPS-1215` …) executed headless against a fresh shift. These are the golden-path and failure-path tests (§8), and also a fast way to try content changes without walking.
5. **Templates:** `content/_templates/*.json` for task, policy, mail, meeting, anomaly, event, each with `_doc` explaining every field.
6. A **custom Godot editor plugin** is NICE TO HAVE. JSON, the validator and the console cover the need for a solo developer.

---

# Deliverable 4: Implementation roadmap

**Ordering logic.**
- The novel, risky logic (state, actions, tasks, policies) is built **headless and tested first**, with only enough 3D to walk and click.
- A **greybox gate** (Phase 6) proves the work puzzle is engaging *before* art, horror and narrative are layered on.
- The runner stays untouched and playable until the slice is approved (Phase 13).

**Every phase's Definition of Done includes these standing rules:**
- (a) `tools/test.sh all` is green (old *and* new suites);
- (b) any new state lives in `WorldState` and round-trips through save/load;
- (c) any new content passes the validator;
- (d) `docs/office/` is updated (a short ADR or spec delta);
- (e) no new code references `Rules`, `RunLevel`, `PlayerCombat`, `TrainingDummy` or runner flags in `Game`. A grep test enforces this.

---

### Phase 0: Foundation and decisions
1. **Objective:** freeze the decisions (§0.1), set up the skeleton so later phases never re-argue structure.
2. **Systems:** folder skeleton, `shift` intent in the menu (dev-only at first), an empty `OfficeMain`, `Content` and `Shift` autoload stubs, office input bindings, test scaffolding.
3. **Scripts and scenes:**
   - `docs/office/ADR-000-architecture.md` (this plan condensed), `docs/office/conventions.md`;
   - `src/office/office_main.gd`, `scenes/office/office_main.tscn`;
   - `src/office/core/content_db.gd`, `shift.gd` (stubs);
   - `content/narrative.json`, `content/clock.json`, `content/_templates/`;
   - `tests/office_smoke_test.gd/.tscn`; the `tools/test.sh` suite list extended.
4. **Dependencies:** your answers on D1–D14 (or acceptance of the defaults).
5. **Steps:**
   - (1) create a branch for the new work from the current branch (you or the agent; this plan does not do it);
   - (2) add the autoload stubs to `project.godot`;
   - (3) `InputRouter`: add `interact` (E), `inspect` (hold E), `secondary` (R), `phone` (Tab), `count_up`/`count_down` (wheel), `put_away` (G), `hurry` (Shift). Group the runner debug keys so `OfficeMain` does not install them;
   - (4) `MainMenu`: a "THE SHIFT (dev)" entry → intent `shift`;
   - (5) `Main`: if the intent is `shift`, instance `OfficeMain` instead of the runner path (keep the content notice and prewarm);
   - (6) write the conventions doc (typed GDScript, `class_name` per file, `##` doc comments with *why*, ids and time format, banned dependencies);
   - (7) the grep test for banned dependencies.
6. **Tests:** smoke (the office main boots headless, autoloads present); the banned-dependency grep; all 23 existing suites still pass.
7. **Acceptance criteria:** choosing THE SHIFT boots into an empty lit room with no errors; the runner modes behave exactly as before.
8. **Complexity:** Low.
9. **Major risks:** touching `main.gd` breaks the runner flow. *Mitigation:* run the existing `menu` and `story` suites plus `tools/menu_flow.gd`.
10. **Definition of done:** the standing DoD; the decisions are recorded in the ADR.

### Phase 1: Walk, look, interact (greybox)
1. **Objective:** a first-person body that moves well in an office and can interact with typed objects.
2. **Systems:** `OfficePlayer`, `OfficeCameraRig`, `Interactor`, the `Interactable` base, `Door`, `RoomShell` (@tool), `RoomVolume`, `OfficeHud` (crosshair, prompt), `Carry` (one stack; the count wheel), the `HandsPresenter` stub (placeholder hands).
3. **Scripts and scenes:**
   - `src/office/player/*`, `src/office/world/{interactable,door,room,room_shell,room_volume,office_world}.gd`;
   - `scenes/office/office_player.tscn`;
   - `scenes/office/greybox/office_greybox.tscn`, with 7 room shells matching the slice layout (§5.1);
   - `src/office/ui/office_hud.gd`.
4. **Dependencies:** Phase 0.
5. **Steps:**
   - (1) the controller (salvage the look, floor settings and teleport from `PlayerController`);
   - (2) the camera rig refactor (copy, then strip);
   - (3) the interactor ray and layer 32, then the prompt;
   - (4) `RoomShell` generating walls, doors and glass from exports;
   - (5) the greybox floor plan;
   - (6) doors (open, close, locked placeholder);
   - (7) RoomVolumes emitting `enter`/`exit` to a temporary log;
   - (8) `Carry` with a debug "spawn stack" and the count wheel; `Receptacle` and `DocPile` placeholders (state still local; it moves into WorldState in Phase 3).
6. **Tests:**
   - headless sim tests (`InputRouter.sim`): walking through doors; the interactor picks the nearest valid target and ignores targets behind glass and walls; the count wheel clamps 1..N;
   - room volume enter/exit fire once per crossing;
   - a camera clamp test (pitch ±89°).
7. **Acceptance criteria:** you can walk the greybox floor at a comfortable pace, open doors, read prompts, pick up a stack and place exactly N copies in a tray.
8. **Complexity:** Medium.
9. **Major risks:**
   - the feel is too floaty or too slow. *Mitigation:* `OfficeMovementConfig.tres` and the F2 tuning panel;
   - layout scale. *Mitigation:* walking time between the desk and the farthest room ≤ 25 s.
10. **Definition of done:** the standing DoD; the greybox layout is reviewed by you in-editor.

### Phase 2: Shift core (state, clock, content, conditions, effects, pipeline)
1. **Objective:** the authoritative backbone, fully headless.
2. **Systems:** `WorldState`, `Clock` (game seconds on physics ticks, time scale, pause), `Scheduler`, `Content` loading plus validator v1, `Conditions` (eval and describe), `Effects` (core types), `Action`/`Verdict`, `ActionPipeline` (with stubbed policy and task steps), `Ledgers`, `SaveIO` v1, the `ShiftInspector` v1, `DevConsole` v1, the action-script runner.
3. **Scripts and scenes:** `src/office/core/*`, `src/office/dev/*`, `tests/office_core_test.*`, `tests/office_save_test.*`, `tests/golden/`.
4. **Dependencies:** Phase 0. It can run in parallel with Phase 1.
5. **Steps:**
   - (1) the `WorldState` schema plus to/from dictionary;
   - (2) the clock and scheduler (sorted by `(t, id)`);
   - (3) conditions plus `describe()`;
   - (4) effects: `set_flag`, `inc`, `record`, `deliver_mail` (stubbed list), `schedule`, `room_state`;
   - (5) the pipeline with its fixed order and effect queue depth guard;
   - (6) the `Content` loader with typed defs for the core files;
   - (7) the validator: schema, ids, references;
   - (8) `SaveIO` (atomic, versioned; the `Progress` pattern);
   - (9) the inspector and console;
   - (10) the action-script runner;
   - (11) wire the Phase 1 room volumes into `perform()`.
6. **Tests:**
   - condition truth tables;
   - effect ordering and the recursion guard;
   - scheduler ordering with equal timestamps;
   - clock pause and scale;
   - save → load → save is byte-identical;
   - determinism: the same action script twice gives identical trace hashes;
   - the validator rejects each class of broken fixture.
7. **Acceptance criteria:** a JSON event at 00:20 sets a flag visible in the inspector at exactly 00:20 game time; a save at 00:19 reloads and fires it once.
8. **Complexity:** High (foundational; small code, high leverage).
9. **Major risks:**
   - over-engineering. *Mitigation:* the effect and condition vocabularies are capped at what the slice needs (listed in §2.9);
   - `Shift` becoming a god object. *Mitigation:* the line budget, and the logic lives in the engines.
10. **Definition of done:** the standing DoD; the trace hash test is in CI.

### Phase 3: Documents, printing and the task engine
1. **Objective:** exact paperwork as gameplay, validated from state.
2. **Systems:** `DocRegistry` (docs, versions, classification), items and stacks in `WorldState`, `PrintJobs`; the `Printer` interactable (job list, copies, printer choice, **job ref** entry, output tray, print duration plus `pr_printer_loop`); `Receptacle` state; `TaskEngine` (objective types `print`, `deliver`, `file`, `attend` stub, `custom`); outcomes; amendments; the work log; the `assign_task`/`amend_task` effects. **Rev 2:** the task fields `source`, `settle` (`world` | `desk`) and `settle_early`; printed stacks carry frozen `content` (evidence never changes after printing, design_refinement §5.4).
3. **Scripts and scenes:** `src/office/work/*`, `src/office/world/{printer,receptacle,doc_pile}.gd`, `scenes/office/props/{printer,tray,shredder}.tscn`, `content/docs/q4_report.json`, `content/tasks/ops_1215.json`, `tests/office_task_test.*`.
4. **Dependencies:** Phase 2 (state, pipeline), Phase 1 (interactables).
5. **Steps:**
   - (1) the doc registry and version resolution (`latest` at time t);
   - (2) item locations and the move semantics (split and merge stacks; every move is an action);
   - (3) the printer UI (a small 2D panel in-world: select queued doc, copies, printer, job ref; a "Release" button);
   - (4) print jobs complete after N seconds → a stack appears in the output tray;
   - (5) the objective evaluators as pure functions;
   - (6) settlement at `audit_at` or on submit;
   - (7) amendments plus the diff log;
   - (8) the work log;
   - (9) temporarily, the Files app as a debug list (the real UI arrives in Phase 5).
6. **Tests** (headless action scripts; §8.1 cases): correct; wrong quantity (3, 6); wrong destination; wrong version (v2); missing archive copy; missed deadline (late); two active tasks sharing a doc; amendment after assignment (copies 4 → 3, version v3 → v4); the shredded fail condition; save/load mid-task restoring exact item locations.
7. **Acceptance criteria:** with the DevConsole delivering `mail.ops_1215`, you can complete OPS-1215 in greybox, and the inspector shows each objective's evaluation and the final outcome. Every listed wrong path produces the right outcome and a work-log line.
8. **Complexity:** High.
9. **Major risks:**
   - stack splitting and merging bugs (copies created or lost). *Mitigation:* a conservation invariant test (total copies per job is constant except printer outputs and shredding);
   - the printer UI being fiddly. *Mitigation:* playtest in Phase 6.
10. **Definition of done:** the standing DoD; the conservation invariant runs after every test action.

### Phase 4: The policy engine
1. **Objective:** deterministic, explainable compliance that changes how the player must act.
2. **Systems:**
   - `PolicyEngine` (activity, verification, scope and match, precedence, combination, verdict plus trace);
   - the policy and instruction defs;
   - the `issue_policy`/`revoke_policy` effects;
   - `enforcement.json`;
   - `Notice` interactables (render from content plus the 2D reader showing stamps and tells);
   - access rules (`Door.can_open`) and `set_env`;
   - the Compliance Notice mail template;
   - validator v2 (policy checks).
3. **Scripts and scenes:** `src/office/rules/*`, `src/office/world/notice.gd`, `scenes/office/props/notice.tscn`, `content/policies/*.json` (the five examples of §3.3.4), `content/enforcement.json`, `tests/office_policy_test.*`.
4. **Dependencies:** Phases 2 and 3 (deliver and print actions exist to constrain).
5. **Steps:**
   - (1) the policy state machine over time (effective, expiry, supersede, revoke);
   - (2) action normalisation (`place` → `deliver{dest}` via the receptacle's `serves_room`);
   - (3) the matcher;
   - (4) the precedence sort and combination;
   - (5) the trace with `describe()`;
   - (6) pipeline integration (step 2) plus the ledger;
   - (7) the enforcement mapping (`record`, `notice`; `inspect` is stubbed to a log until Phase 10; `lock`);
   - (8) notices plus the reader;
   - (9) door access;
   - (10) validator conflict detection.
6. **Tests:** table-driven scenarios (§8.2), each with an expected verdict and an **expected trace** (golden): two compatible policies; two conflicting at different authority; equal-authority conflict → the validator error; updated (superseded); revoked; expired by time; room-specific; suspicious instruction followed (verdict legal or illegal by the real policies, with `followed_unverified` noted); policy change mid-task (deliveries before 00:34 judged by POL-0098, after by POL-0117).
7. **Acceptance criteria:** in greybox, after POL-0117 is issued, entering occupied 204 records a severity-2 violation citing "POL-0117 §a" and the time; placing in the external tray records none; the inspector shows the full trace.
8. **Complexity:** High.
9. **Major risks:**
   - semantic creep (wanting every possible rule shape). *Mitigation:* only the five effects and the verbs the slice uses; new shapes need an ADR;
   - the scope semantics confusing authors. *Mitigation:* the templates and validator messages explain them.
10. **Definition of done:** the standing DoD; every policy in content has simulation rows.

### Phase 5: Desk station (seated start, monitor workstation, mail, calendar, phone field kit) (rev 2)
1. **Objective:** the desk as the primary hub: the game starts seated, the physical monitor is the company's voice, and the phone carries what you need into the field.
2. **Systems:**
   - `OfficePlayer` **SEATED** state (clamped look, reach, Space to stand, 0.5 s camera ease) and the `Seat` interactable; the game starts at `seat.desk_0447` (the standing spawn marker stays for tests and dev);
   - the **desk station** scene: desk, monitor (live screen), keyboard, mouse, lamp (toggle), mug, badge 0447, phone, notepad, photo frame, drawer (pocket items), desk tray (`rcpt.desk_tray`, same id), the assigned seat;
   - the **monitor workstation**: a SubViewport UI as the screen texture; focus mode = the same texture full-screen with input forwarded; progressive apps (Mail and Files first; Policy Viewer and Calendar arrive with their first item); Assignments, Work log, Forms, replies (`reply`/`submit` actions for `settle: desk` tasks);
   - `MailService` (delivery by time, condition or event; threads; AMENDED / SUPERSEDED badges; **revisions** with an "Edited" marker);
   - `Calendar` (invites, reminders, missed handling, `accepted_by`);
   - `Announcements` (a PA line plus a subtitle);
   - the **phone field kit** (pinned assignment, calendar, policy-reference lookup, notes, photographs as immutable records, work log, notification headers); toasts;
   - the **return-beat** hook: an event condition `player.seat == seat.desk_0447` after an absence (`counter.desk_returns`), so content can stage what changed while you were away;
   - the `attend` objective plus the `EncounterRunner` stub (attendance only).
3. **Scripts and scenes:** `src/office/world/{seat,terminal,desk_station}.gd`, `scenes/office/props/desk_station.tscn`, `src/office/comms/*`, `src/office/ui/workstation/*`, `src/office/ui/phone.gd`, `src/office/ui/toasts.gd`, `content/mail/*.json`, `tests/office_desk_test.*`, `tests/office_comms_test.*`.
4. **Dependencies:** Phases 3 and 4 (tasks and policies to display).
5. **Steps:**
   - (1) the SEATED state, `Seat`, the seated start (update the two spawn checks in `office_walk` and `office_smoke`);
   - (2) the desk station in the greybox desk pod (replaces the `YourDesk` block; ids kept);
   - (3) the monitor SubViewport and focus mode (crisp text checked at 1280×720 and 1920×1080);
   - (4) the mail model plus delivery, badges, revisions;
   - (5) the apps in order: Mail → Files/Print → Assignments → Policies → Calendar → Work log → Forms/Reply;
   - (6) the phone field kit, notifications and chimes;
   - (7) calendar reminders; the return-beat hook;
   - (8) the "relaxed clock" option.
6. **Tests:**
   - starts seated; stand and sit again; reach (desk objects only); focus forwards input to the monitor UI and returns it;
   - unit: delivery ordering, reminder times, missed meeting effects, revisions keep the earlier text;
   - UI smoke: every app opens with fixture state; the policy register lists state and chain correctly; the phone lookup finds a ref and reports SUPERSEDED or REVOKED;
   - an **authoritative-render test** (the register text equals the content text) to be re-run at Critical composure in Phase 9;
   - photos and printed copies keep their frozen content after a later mail revision.
7. **Acceptance criteria:** starting seated, you can read the OPS-1215 mail, the 00:34 policy and the 00:45 invite on the monitor, pin the assignment, stand up, and complete the assignment using only the phone in the field; an older mail visibly shows it was affected by a later one; an edited mail shows its marker and its earlier version.
8. **Complexity:** Medium–High (UI volume plus the SubViewport input).
9. **Major risks:**
   - UI time sink. *Mitigation:* a plain, functional style first (the corporate look *is* plain); polish in Phase 12;
   - SubViewport input and readability. *Mitigation:* focus mode shows the texture full-screen outside `PixelView`; fall back to a plain CanvasLayer UI for focus mode if `push_input` misbehaves (the same scene, so nothing is lost).
10. **Definition of done:** the standing DoD; you can play OPS-1215 using only the in-game desk and phone (no console).
11. **Status (2026-12-24): DONE.** The first-person hands and the comic hand-off were pulled in from Phase 7. Forms, the PA line and the relaxed-clock toggle are deferred; see `log.md` Phase 5.

### Phase 6: GATE, the greybox "paper slice" and playtest
1. **Objective:** prove the core loop (read → interpret → execute exactly → adapt to a policy → audit) is engaging **without** horror.
2. **Systems:** content only, plus the audit mail template.
   - **The opening, seated (rev 2):** the 23:00 timesheet tutorial ("Before you go :)": one copy to the manager's tray at Desk 3B; the extra "PRESENT · 04:47" sheet; the first return beat). It is played on its own as gate part 1, then the 12:15 hour as part 2;
   - 12:15 OPS-1215;
   - 00:34 POL-0117 (superseding POL-0098);
   - FAC-022 in the copy room;
   - the forged 204 note;
   - the 00:40–00:55 TMP-0051;
   - the 00:45 invite (attendance only, no meeting content yet);
   - the 01:15 audit mail generated from the ledgers.
3. **Scripts and scenes:** `content/**` for the slice, `content/mail/audit_0115.json` (templated), `tests/office_paper_slice_test.*` (golden playthroughs).
4. **Dependencies:** Phases 1–5.
5. **Steps:**
   - (1) author the content;
   - (2) golden action scripts: perfect, late, wrong count, wrong printer, entered 204, followed the forged note, missed the meeting;
   - (3) a playtest checklist; **you play it with mouse and keyboard ≥ 3 times**, and ideally 1–2 other people play it cold;
   - (4) record findings (time to complete, confusions, moments of satisfaction) in `docs/office/gate_report.md`;
   - (5) iterate the content and UI until the gate passes.
6. **Tests:** the golden playthrough scripts produce the expected audit text exactly.
7. **Acceptance criteria (the gate):**
   - a cold player finishes the hour in 10–15 minutes;
   - they understand every audit line without help;
   - at least one "aha" moment occurs (noticing the policy changed the method, or the printer notice);
   - nobody says "I didn't know where to find X";
   - **you judge it worth adding horror to.** If not, fix the loop (task variety, UI friction, time pressure) before Phase 7.
8. **Complexity:** Medium.
9. **Major risks:** the gate fails. That is not a disaster; it is the cheapest possible moment to learn it.
10. **Definition of done:** a gate report with an explicit go / no-go.
11. **Status (2026-12-25): PASSED (GO), after four plays and four gate iterations.** Previously: BUILD READY, AWAITING THE HUMAN PLAYTEST. See `playtest_gate.md` and `gate_report.md`. The golden audits are in `tests/office_paper_slice_test`.

### Phase 7: The slice rooms: art, light and sound
1. **Objective:** turn the greybox into the night office.
2. **Systems:**
   - `OfficeKit` (extracted from `OfficeSet`: piece loading, grey/ink materials, `_put`);
   - prop scenes from `office.glb` and `props.glb` (desk, monitor, chair, printer/copier ×2, trays, shelving, partitions, glass walls, vending, clocks driven by `Shift.t`, troffers);
   - room lighting per budget and room hiding;
   - `AudioDirector` (beds, per-room reverb zones, mail chime);
   - the Waiting Room corridor scene (props plus Dread pieces, looks only);
   - the boot prewarm list updated;
   - **(rev 2) first-person office hands:** a new `HandsPresenter` on `FpRig` with procedural poses: sit/stand, typing, mouse, hold stack, raise and read a sheet (crisp text overlay, page turn), place, press, push door, pull drawer, phone, cup; an exhaustion layer (bob, acceleration, seated posture) and a tremor layer at Low/Critical composure. Routine poses at most 0.35 s; gestures at most 1.2 s, idle only, cancelled by any input. The runner's `HandsView` is untouched;
   - **(rev 2) the comic hand-off:** a prologue variant (p01–p05, p01's clock 23:00) whose last panel cuts to the identical seated framing (moved here from Phase 11); the original prologue stays playable;
   - **(rev 2) the employee's reflection:** UsherMirror-style fake reflections on the black monitor and on glass (silhouette, blank-ticket face).
3. **Scripts and scenes:** `src/office/present/{office_kit,audio_director}.gd`, `scenes/office/props/*.tscn`, `scenes/office/rooms/*.tscn` (replacing the greybox), `tools/art/build_office.py` (new pieces: archive shelving, labelled trays, glass partitions, conference table, projector screen, notice boards).
4. **Dependencies:** the Phase 6 go decision; the `OfficeSet` refactor (keep the prologue passing its `story` suite).
5. **Steps:**
   - (1) extract `OfficeKit` without changing `OfficeSet`'s output (story test plus screenshot diff);
   - (2) build missing pieces with `build_office.py`;
   - (3) dress each room;
   - (4) lighting pass within budget;
   - (5) audio beds plus reverb;
   - (6) the perf pass on the 5500M (spike `perf_real`-style tool for the office);
   - (7) a readability pass (notice text legible at 1.5 m at the default render height).
6. **Tests:**
   - the content validator still resolves every object id (the room scenes changed);
   - a perf tool reports GPU and CPU ms per room;
   - the prologue story suite is unchanged;
   - screenshots per room (the `spike/shots.gd` pattern).
7. **Acceptance criteria:** stable ≥ 60 fps at 1080p on the 5500M with shadows on; no GPU hang over a 20-minute soak; every notice is readable; the paper-slice golden scripts still pass.
8. **Complexity:** Medium–High (art).
9. **Major risks:**
   - the lighting budget and the driver hang. *Mitigation:* hard shadows only, at most 1 shadowed light per room, the soak test;
   - art time sink. *Mitigation:* reuse the kit; greybox-with-props is acceptable for the slice.
10. **Definition of done:** the standing DoD; room screenshot sheet reviewed.

### Phase 8: Meetings and dialogue
1. **Objective:** meetings as playable encounters through a reusable beat runner.
2. **Systems:** `EncounterRunner` (all beats in §3.6; also used for short colleague encounters that can `assign_task` with `source: colleague | meeting`, design_refinement §5.2), seats as receptacles, a new short `type` clip for seated colleagues (`tools/art/build_jumper.py`), uncanny behaviour through code (holds, synchronised head turns, repeated loops), the `Attendee` entity (JumperBody sit plus head look; **decoupled from `TrainingDummy`**), `DialogueBox` (subtitles plus 1–4 choices), meeting-scoped policies, attendance and leaving early, meeting outcomes, the pre-meeting checkpoint.
3. **Scripts and scenes:** `src/office/meeting/*`, `src/office/entities/attendee.gd`, `src/office/ui/dialogue_box.gd`, `scenes/office/entities/attendee.tscn`, `content/meetings/sync_0100.json`, `tests/office_meeting_test.*`.
4. **Dependencies:** Phases 4 and 5 (policies, calendar), Phase 7 (Conf 307 room). Before work starts on `Attendee`, decouple `JumperBody` (`host: TrainingDummy` → a duck-typed `host: Node` interface; gore calls behind `if` guards) and keep the runner suites green.
5. **Steps:**
   - (1) the JumperBody decoupling (small and careful; the runner and prologue tests must pass);
   - (2) the dialogue box;
   - (3) the beat runner with each beat unit-tested;
   - (4) attendance and leaving;
   - (5) the sync_0100 script;
   - (6) attendee presentation variants.
6. **Tests** (§8.3): correct attendance; missed; late within and beyond grace; wrong documents distributed (count, version, seat); the impostor flagged (each choice → its outcome); conflicting meeting instruction (a meeting rule vs a company policy → the company wins, traced); leaving early; save attempted mid-meeting (refused); load → pre-meeting checkpoint.
7. **Acceptance criteria:** the 01:00 meeting plays start to finish with at least 3 distinct outcomes reachable by player choice, each reflected in the audit.
8. **Complexity:** High.
9. **Major risks:**
   - dialogue feels stiff with synthesised voices. *Mitigation:* strong writing, timing and silence; subtitles; VO later (D14);
   - attendee animation cost. *Mitigation:* mostly seated, with only the head and hands moving.
10. **Definition of done:** the standing DoD; every beat type is covered by a unit test.

### Phase 9: Mind (WORK TUNNEL, COMPOSURE, anomalies)
1. **Objective:** attention and psychological state as decisions, never as decoration.
2. **Systems:**
   - `AwarenessModel` (focus);
   - `Perception` (cone, LOS, dwell; extends Dread's gaze test with a ray);
   - `ComposureModel` (sources, stages, hysteresis, modifiers such as the coffee crash);
   - `AnomalyDirector` (stage- and time-gated pools; seeded selection; budget of 2 concurrent; cooldowns);
   - anomaly presenters (extracted Dread tricks: watcher, sign rewrite, the figure behind glass, the extra person in a window, the occupied chair);
   - `DistortionDirector` (PixelView uniforms plus audio filters);
   - the employee's thought barks (the LineDirector refactor: Shift events instead of RunLevel);
   - `Vending` and the break bench;
   - the Facilities report form.
3. **Scripts and scenes:** `src/office/mind/*`, `src/office/present/distortion_director.gd`, `src/office/entities/perception.gd`, `content/{composure,awareness}.json`, `content/anomalies/*.json`, `tests/office_mind_test.*`.
4. **Dependencies:** Phases 2–8.
5. **Steps:**
   - (1) composure maths plus tests;
   - (2) the focus model;
   - (3) perception plus tests (headless geometry);
   - (4) the anomaly lifecycle as a state machine plus responses via effects;
   - (5) presenters (looks-only nodes attached to AnomalySlots);
   - (6) the distortion director;
   - (7) barks;
   - (8) recovery interactions;
   - (9) the authoritative-render test at Critical.
6. **Tests** (§8.4): max and min clamps; hysteresis; recovery rates and caps; the coffee crash modifier; composure changing mid-assignment never alters task or policy data; the register, notice reader and Assignments render identically at High and Critical; perception (seen behind glass yes, behind a wall no, dwell scaling with focus); each anomaly category's correct and wrong responses produce the expected effects; determinism of anomaly selection with a seed.
7. **Acceptance criteria:** in the slice the player can glimpse the figure through the copy-room glass while printing, choose to ignore or inspect it, and the consequences differ. Coffee is a real trade-off. Low composure visibly changes the world while the register stays crisp.
8. **Complexity:** High.
9. **Major risks:**
   - the anomaly system becomes a jump-scare dispenser. *Mitigation:* the loudness budget, category quotas and the `taught_by` rule;
   - "invisible" systems players never notice. *Mitigation:* barks and the audit referencing ignored and acknowledged events.
10. **Definition of done:** the standing DoD; the anomaly validator rules are active.

### Phase 10: Entities (the Usher inspector)
1. **Objective:** the Usher as rule-driven compliance enforcement.
2. **Systems:**
   - the `Entity` base;
   - `NavigationRegion3D` for the floor;
   - `Usher` (the states in §3.9);
   - the `UsherFx` refactor (driven by the Usher node, not `Pursuer`);
   - the BeamPass logic port (a 3D cone sweep);
   - `UsherMirror` on glass;
   - the glove (`FpRig "U"`) for REVIEW;
   - SEAT staging (house lights, `sit_drop`, warm spot);
   - the `dispatch_usher` effect wired to `enforcement.json`;
   - the Usher body (derived from the "Guard" piece; a simple rig and walk; or, as a fallback, the silhouette plus beam plus reflections only);
   - patrol schedules in events.
3. **Scripts and scenes:** `src/office/entities/{entity,usher}.gd`, `scenes/office/entities/usher.tscn`, the `tools/art/build_office.py` (or new `build_usher.py`) rig, `tests/office_usher_test.*`.
4. **Dependencies:** Phase 4 (enforcement), Phase 7 (rooms, navmesh), Phase 9 (perception, composure).
5. **Steps:**
   - (1) the entity base plus nav;
   - (2) the state machine headless (positions only);
   - (3) the beam cone sweep plus the still / moving rule (port the BeamPass constants: `still_speed` 1.5 m/s, sweep period, readable patch size);
   - (4) the review logic reading the ledger;
   - (5) the seat consequence;
   - (6) presentation (UsherFx, mirror, glove);
   - (7) the body;
   - (8) telegraph timing ≥ 8 s on two channels.
6. **Tests:** a dispatch on a severity-2 violation only; never a dispatch on severity 0–1 (by default `enforcement.json`); still in the beam → served; moving → noticed; review with a clean ledger → leaves; review with an open violation → seated (time skip, composure, items returned to the desk tray: the conservation invariant holds); the telegraph lead time is measured; he never exceeds 1.2 m/s; load mid-patrol (patrol is saved; inspection is not saved, D13).
7. **Acceptance criteria:** entering occupied 204 after POL-0117 reliably brings the Usher with a fair warning; the player can comply (freeze) and come through it, or be seated; the Compliance Notice explains why.
8. **Complexity:** High (behaviour plus art).
9. **Major risks:**
   - **the Usher body/animation art** (the highest art risk). *Mitigation:* the silhouette-plus-beam fallback is canon-consistent (he was never fully seen in the runner);
   - navigation in tight offices. *Mitigation:* wide doorways in `RoomShell` defaults.
10. **Definition of done:** the standing DoD; the Usher passes a 20-minute soak without getting stuck.

### Phase 11: Narrative and progression
1. **Objective:** the chair, fragments, prologue hand-off, the audit and review card, the profile, chapters, the slice ending.
2. **Systems:**
   - the `Seat` "assigned" chair flow;
   - the `play_sequence` effect (PanelSequence and FragmentStrip in-game);
   - fragment unlock conditions;
   - the D1 number unification;
   - the late prologue panels (p06–p16) as live 04:44-stall beats and endings material (the opening hand-off moved to Phase 7, rev 2);
   - `ChapterDef` and the autosaves;
   - the profile save;
   - the Performance Review card (a rebuild of `IncidentReport`);
   - the main menu's New shift / Continue / Memory Fragments (CounterView refactor).
3. **Scripts and scenes:** `src/office/world/seat.gd` (assigned), `content/chapters/*.json`, `content/narrative.json`, `config/prologue.json` and `config/fragments.json` edits, `src/office/ui/review_card.gd`, `src/ui/main_menu.gd`, `tests/office_narrative_test.*`.
4. **Dependencies:** Phases 5 and 9; the D1, D2, D4 and D5 decisions.
5. **Steps:**
   - (1) the chair flow;
   - (2) fragments in-game;
   - (3) the prologue hand-off target and the trimmed panels (keep a "full prologue" variant behind a flag until approved);
   - (4) the number source unification (grep for 0447/0445 → `narrative.json`);
   - (5) chapters plus checkpoints;
   - (6) the profile;
   - (7) the review card;
   - (8) the menu.
6. **Tests:** fragment unlock ordering by conditions; the chair flow saves at the right point; the prologue suite passes with the new hand-off; profile persistence across shifts; the review card composes from ledgers (pure data, like `IncidentReport.compose`).
7. **Acceptance criteria:** the full flow: menu → prologue → desk at 12:15 → … → 01:15 audit → "please report to your assigned seat" → chair → fragment → the slice end card → Continue resumes at the last checkpoint.
8. **Complexity:** Medium.
9. **Major risks:** the narrative decisions are not made. *Mitigation:* the defaults in §0.1 let the work proceed, with the content isolated in JSON.
10. **Definition of done:** the standing DoD.

### Phase 12: Vertical slice integration and hardening
1. **Objective:** the 10–15 minute slice (§5), shippable to playtesters.
2. **Systems:** none new. Tuning, polish, bug fixing, the save/load matrix, accessibility (relaxed clock, subtitles size, Disturbing imagery), the first-launch flow, the build.
3. **Steps:**
   - (1) the full golden playthrough set (perfect, sloppy, defiant, fast, slow);
   - (2) a 30-minute soak (idle at the desk, wandering, repeated meetings via the console);
   - (3) save/load at every checkpoint;
   - (4) a UI polish pass;
   - (5) an audio mix pass (the loudness budget);
   - (6) a cold playtests ×3+ with notes;
   - (7) fixes;
   - (8) the README rewritten.
4. **Tests:** §8 complete; perf on the 5500M; first-launch on a clean user dir (the `spike/first_launch.gd` pattern).
5. **Acceptance criteria:** the slice criteria in §5.6.
6. **Complexity:** Medium–High.
7. **Major risks:** scope creep at the end. *Mitigation:* a frozen feature list; only bugs and tuning.
8. **Definition of done:** your sign-off.

### Phase 13: Runner retirement (after slice approval)
1. **Objective:** remove the runner without breaking the prologue, menu or settings.
2. **Order** (forced by the coupling map in §1.2):
   1. `Game`: remove the `Gore`/`ArtLib` calls and `brutality`, `run_mode`, `gravity_dir`, `assist_speed`; migrate settings keys.
   2. Character shader: drop the gore branches. `JumperBody`: delete the gore and wound code paths.
   3. `ContentNotice`: drop Brutality.
   4. Delete `src/combat`, `src/enemies`, `src/run` (except files already ported), `src/art/{gore,deaths,hurt_fx}.gd`, `src/audio/gore_sfx.gd`, `src/rules`, `src/companions` (if D2 = drop), `src/levels/test_arena.gd`, the `src/meta` runner parts, `config/{combat,enemies}.tres`, `config/{rules,mechanics,banter,lines}.json` (keep `lines.json` if barks reuse it), the runner tests and spike tools.
   5. `Main` and `MainMenu`: remove the runner intents.
   6. The `Rules` autoload removed.
   7. Rebuild `fp_arms.glb` without weapons.
   8. Update `ASSET_LICENCES.md`.
3. **Tests:** every remaining suite green; the prologue and fragments screenshots unchanged; a clean import with no missing class errors.
4. **Complexity:** Medium.
5. **Major risk:** hidden references. *Mitigation:* `godot --headless --import` must show zero script errors (as `tools/test.sh` already checks); git history keeps everything recoverable.

### Phase 14: Content expansion and polish (production)
**Order:**
1. Queue Jumpers (order disruption) and Crawlers (neglected work) as new entity behaviours on the existing bodies.
2. Remaining rooms: Storage, HR office, a full Break room.
3. Hours 11 PM, 2 AM, 3 AM, 4 AM+ and the final stage.
4. Two more meeting formats.
5. Side activities (§9.3).
6. Endings.
7. The post-slice gravity "orientation notice" set piece (D12).
8. Recorded audio and VO (D14).
9. Baked lighting.
10. Performance and accessibility.

Each new assignment, meeting or anomaly is *content*: a template copied, the validator, an action-script test, a playtest. **No engine change without an ADR.**

---

# Deliverable 5: Vertical slice specification ("01:00")

**Proves:** the work puzzle, policy interpretation, the awareness decision, the composure trade-off, a playable meeting, compliance enforcement by the Usher, and an explainable audit. **Length:** 10–15 minutes (game time 00:12 → 01:20 at 12 s per game minute, plus the meeting and the chair). **Starts** at the desk, after the (trimmed) prologue or from the menu.

## 5.1 Environment (seven spaces, one floor)

```
                 ┌───────────── Corridor A (main, 32 m, glass on the conference side) ─────────────┐
  [Desk Pod]─────┤   [Kitchenette alcove]      [Conf 204: glass wall, ext. tray RIGHT of door]      │
  (open plan:    │                                                                                │
   your desk,    ├──[Copy Room: Printer 01 STANDARD, Printer 02 SPECIAL DISTRIBUTION, glass       │
   6 dark desks, │   panel onto Corridor A, notice FAC-022, shredder]                             │
   clock, lifts  │                                                                                │
   = NOW SERVING)└──[Archive: trays A–D on a counter (Tray B labelled), shelving, low light]──[Conf 307]
```
- **Desk Pod:** reuses the `OfficeSet` layout ideas. Your desk: workstation, phone dock, desk tray (where the Usher returns confiscated paper), the assigned chair (tag `assigned`), coat on the chair (fragment echo).
- **Corridor A:** the Usher patrol route; the TMP-0051 wet-floor sign at 00:40–00:55; 204's notices: the **verified** sign *"ROOM 204 · MEETING IN PROGRESS · PLEASE DO NOT DISTURB · DELIVERY TRAY: RIGHT SIDE · ref POL-0117"* and the **handwritten note** under it.
- **Copy Room:** two printers with physical panels; a glass panel onto the corridor (the anomaly sightline).
- **Archive:** a tray counter A–E. The real **Tray B** has a printed label with the Records stamp (the same stamp convention as verified notices). Tray E carries a **handwritten "B"** taped over its label: an unverified instruction, fair because the stamp convention was taught by FAC-022 and the 204 sign. Inspecting the tape reveals "E" underneath.
- **Conf 204:** four motionless attendees visible through the glass; the inside table (serves 204); the external tray (serves 204, tag `external_tray`).
- **Conf 307:** a table with 6 seats, place cards, a projector screen.
- **Kitchenette alcove:** a vending machine (coffee, water) and a bench (recovery).

## 5.2 Content

**Documents.** `doc.q4_report`: v2 "Q4_Report_FINAL" (23:40), v3 "Q4_Report_FINAL_revised" (00:10), classification **confidential**. (Optional amendment: none in the slice; keep v4 for a later chapter.)

**Mail and events** (time → content):

| Time | Item | Effects |
|---|---|---|
| 00:12 | Shift resumes **seated at the desk** (rev 2; the full game opens at 23:00 with the timesheet tutorial, design_refinement §5.7); a thought bark "Nine o'clock. Everything before nine." | checkpoint |
| 00:15 | **mail.ops_1215** "RE: Urgent: Conference Room 204" (Operations; HIGH): print exactly five copies of the revised Q4 report (job ref OPS-1215), four to Room 204, one to Archive Tray B, before 01:00, latest version. "No pressure. :)" | `assign_task task.ops_1215` |
| 00:15 | POL-0098 already in the register (hand-deliver confidential documents inside) | (pre-issued) |
| 00:34 | **mail.pol_0117** (Company Policy): occupied meeting rooms; external tray; supersedes POL-0098 | `issue_policy pol.0117`; POL-0098 → SUPERSEDED; the OPS-1215 mail gets an "affected by POL-0117" badge only if the Assist option is on |
| 00:40 | PA: "Facilities will be cleaning Corridor A. Please walk." | `issue_policy pol.tmp_0051` (expires 00:55) |
| 00:45 | **Invite mtg.sync_0100**: MANDATORY QUICK SYNC · 01:00 · Conf 307 · 6 participants · organiser Operations Manager · **3 copies of the Q4 report (job ref MTG-0100), one per department head** · reminders −10, −3 | `invite`; thought bark "Seriously? Another meeting?" |
| ~00:42–00:50 | **Anomaly anom.figure_glass** (category `investigate`, composure ≥ Moderate *or* scheduled once): while you stand at a printer, a figure stands motionless in Corridor A facing the glass, holding a paper ticket | ignore: nothing; acknowledge: it is gone, but a paper **ticket stub 0445** lies on the floor (narrative item; a composure −2; it unlocks a fragment condition; see `design_refinement.md` §1.1) |
| 00:50 | Usher **patrol** through Corridor A (scheduled, always) | teaches the beam: freeze when lit |
| on enter 204 (occupied) | violation POL-0117 §a, severity 2, enforce `inspect` | the Usher dispatched to Corridor A/204 |
| voice in 204 on approach | "Could you please bring those in?" (instruction `note.204_inside` reinforced; category `never_acknowledge` voice anomaly) | answer/acknowledge → composure −10 and the door unlocks invitingly; ignore → nothing |
| 01:00 | Meeting starts (Conf 307) | `check_attendance` |
| 01:15 | **Audit mail** (generated): DELIVERY STATUS n/4 · ARCHIVE STATUS n/1 · MEETING: attended / missed / left early · COMPLIANCE STATUS: CLEAR / UNDER REVIEW (with cited lines) | settle `task.ops_1215`; the composure and ledger effects |
| 01:16 | "RE: RE: URGENT: PLEASE COMPLETE THE FOLLOWING BEFORE 2:00 AM" (no task content in the slice; a cliffhanger) + "PLEASE REPORT TO YOUR ASSIGNED SEAT." | — |
| sit in the assigned chair | Fragment (from the fragments set; recaptioned) | `play_sequence`, `unlock_fragment`, the slice end card (review card) |

**Policies in play:** POL-0098 (superseded at 00:34), POL-0117 (global), FAC-022 (room), TMP-0051 (temporary), `note.204_inside` (unverified), plus a meeting rule `pol.mtg_0100_a`: "Materials are distributed to department heads only (see place cards)", authority `meeting`, scope the meeting.

## 5.3 The meeting script (mtg.sync_0100), outline

1. `wait_until 01:00` → `check_attendance` (grace +2 min; arriving later = `late`).
2. The organiser: "Thank you all for staying. Please take your seat." → `seat{require_assigned: true}` (your place card reads your name and ID; **seat 3's attendee wears a lanyard with your employee ID 0447**).
3. `distribute{doc.q4_report, copies: 3, to_seats_tag: "dept_head"}`. The place cards show three department heads. The impostor in seat 3 is labelled "Operations (Head)": **the trap**. The real Operations head's card lies face-down on the floor (an `investigate` detail).
4. `ask`: "How many copies went to Room 204?" → correct = the fact `count.items{doc, dest: room.conf_204}`. A truthful answer is always "correct" for the meeting outcome; lying about a wrong count is a choice that records a severity-1 performance note if caught at audit.
5. `anomaly`: an empty seat becomes occupied while you look at the projector (presenter; `ambient` category; composure −2 if you acknowledge it).
6. `choose` about the attendee with your ID: **(a) say nothing** (meeting ends normally; flag `ignored_double`); **(b) "That's my badge."** (the room goes silent, everyone turns; composure −8; flag `confronted_double`; the organiser: "Noted." Ends early; a fragment condition); **(c) leave** (`left_early`: mandatory meeting violated, severity 1, the calendar marks it).
7. `outcome` by the flags and correctness: `clean`, `flawed` (wrong copies or seats), `confronted`, `left_early`, `missed`.

## 5.4 Composure interactions in the slice

- It starts at 72 (High).
- Sources available: the forged note read −2; the figure acknowledged −2; the 204 voice answered −10; seated by the Usher −10; meeting choice (b) −8; the anomaly in the meeting −2 if acknowledged; time drift −4 per hour.
- Recovery: coffee (+10, a −6 crash over 30 minutes), water (+4), the bench (+2 per game minute).
- **Designed so** a player who makes two or three "curious" choices reaches **Moderate** (the muzak detunes, a sign rewrites, distant voices), and a reckless one reaches **Low** (aberration, the `( )` eyelids, the meeting attendees' faces turning away), at which point coffee versus deadline is a real decision.

## 5.5 Usher encounter rules in the slice

- **Always:** one scheduled patrol at 00:50 (teaching; a freeze inside the beam = served).
- **Conditional:** a dispatch on the POL-0117 §a violation (entering 204). REVIEW reads the ledger: an open severity-2 → SEAT (sent back to your desk chair, +15 minutes, copies you carried returned to your desk tray, composure −10, a Compliance Notice mail).
- Seating at 00:52 makes the 01:00 meeting tight but still reachable. A violation at 00:58 likely causes a missed meeting. **That is consequence, not punishment.**

## 5.6 Slice acceptance criteria

1. All the golden playthroughs (perfect; wrong printer; wrong count; v2 used; entered 204; followed the forged note; missed the meeting; confronted the double; seated by the Usher; coffee-heavy) produce correct, explainable audits, verified by text.
2. Cold playtesters (≥ 3) finish in 10–15 minutes; each can explain why every audit line happened; at least two of three report wanting to continue.
3. Save at each checkpoint, quit, continue: identical state (an automated round trip plus a manual check).
4. No authoritative information changes with composure (automated).
5. Performance: ≥ 60 fps at 1080p on the 5500M; no hang over a 30-minute soak; first launch on a clean profile has no shader stall over 1 s after the loader.
6. Zero script errors in any test or soak log.

## 5.7 Explicitly NOT in the slice

Queue Jumpers, Crawlers, gravity edits, HR, the Storage room, the full Break room, multiple endings, Azrael and Malice, recorded VO, baked lighting, the 2 AM content beyond the cliffhanger mail, side activities beyond the 0445 ticket stub and the relabelled tray.

---

# Deliverable 6: Risk register

Severity = impact × likelihood (Critical > High > Medium > Low). Ranked.

| # | Risk | Type | Sev. | Mitigation |
|---|---|---|---|---|
| R1 | **The core work loop is not fun** (fetch quests with extra steps) | Gameplay | **Critical** | The Phase 6 greybox gate before any horror or art. The task vocabulary is built for variety (print, deliver, file, verify, answer, report, meetings). The policy twist changes the *method*, so it forces re-planning. Playtest cold. |
| R2 | **Content cost**: every assignment, meeting and policy is hand-written and has to be playtested; 60–90 minutes needs roughly 12–18 assignments, 4–6 meetings, ~25 policies and notices, 15–25 anomalies, ~14 fragments, 3 endings | Scope | **Critical** | The data-driven pipeline, templates, validator and action-script tests cut the per-item cost. Reuse rooms across hours with state changes. Ship a 45–60 minute version if needed (see §9). |
| R3 | **Interconnected state bugs** (policy × task × meeting × composure × Usher) | Technical | **High** | One state, one pipeline, one effect queue. Golden traces. A conservation invariant. Determinism hash tests. No logic in nodes. |
| R4 | **Unfair-feeling outcomes** ("I didn't know") | Gameplay | **High** | Authoritative register and reader; tells on fakes; `taught_by` for dangerous anomalies; audits cite exact policy, time and place; the Assist option for linking policies. |
| R5 | **Usher body and animation art** | Art | **High** | Silhouette, beam and reflection fallback (canon-consistent); slow and rigid motion; derived from the existing Guard piece via scripted Blender. |
| R6 | **Information overload / menu-staring** | UX | **High** | The workstation acts and the phone reads; at most ~3 active instructions per hour in the slice; Assignments shows verbatim requirements; toasts are brief. Measure time-in-UI during playtests (target < 30% of play time). |
| R7 | **Excessive branching** | Scope | High | Flags and counters, not a story graph. Three endings. Meeting outcomes converge into ledger effects. Consequences change *later difficulty and texture* more than *content paths*. |
| R8 | **Repetition** (the same verbs every hour) | Gameplay | High | Each hour introduces one new verb or twist (11 PM teach; 12 policy; 1 meeting; 2 enforcement and review; 3 composure-heavy perception; 4+ combination). Rooms change state. Queue Jumpers and Crawlers attack exactness and neglect, not health. |
| R9 | **GPU driver hang and perf on the 5500M** | Technical | High | Keep the existing constraints (hard shadows, low SSAO); at most 1 shadowed light per room; room hiding; prewarm; soak tests (existing tooling). |
| R10 | **Narrative contradictions** (0445/0447, kind Usher, prologue timeline, companions) | Narrative | Medium | D1–D5 decided up front. The number lives in one constant. Prologue variants behind a flag. |
| R11 | **Synthesised audio is too thin** for conversations and meetings | Audio | Medium | Subtitles plus timing. Murmur synthesis. Budget recorded walla and VO after the slice (D14). |
| R12 | **Authoring convention change** (code-built → scene-authored) confuses the agent workflow | Process | Medium | `RoomShell` keeps it text-friendly; ADR plus conventions doc; the validator cross-checks scenes against content. |
| R13 | **Retirement breaks the prologue or settings** (Game → Gore; OfficeSet → JumperBody → TrainingDummy) | Technical | Medium | The Phase 13 order; JumperBody decoupled early (Phase 8); story suite plus screenshot diffs. |
| R14 | **Policy engine semantic creep** | Technical | Medium | Fixed effects and verbs; new shapes require an ADR plus tests. |
| R15 | **The time limit feels stressful rather than tense** | Gameplay | Medium | Settle at audit (fix mistakes before then); proportional consequences; the relaxed-clock option; deadlines tuned at the gate. |
| R16 | **Save edge cases** | Technical | Medium | Checkpoint-only saves; never mid-meeting or inspection; fixture saves per version. |
| R17 | **Web build regressions** | Technical | Low | Desktop first (D11); check the web build only at milestones. |
| R18 | **Font licence** (Aileron in textures; system fonts for captions) | Legal | Low | Verify before any release; ship an OFL font for the UI. |

---

# Deliverable 7: Recommended development order (agent task list)

Give these to the coding agent **one at a time**. Each line: *task* → **depends on**. Each task ends with tests passing and a short note in `docs/office/log.md`.

| # | Task | Depends on |
|---|---|---|
| 1 | Write `docs/office/ADR-000` and `conventions.md` from this plan; record the D1–D14 answers | your review |
| 2 | Folder skeleton; `Content`/`Shift` autoload stubs; `office_smoke` test; banned-dependency grep test | 1 |
| 3 | `InputRouter` office bindings; runner debug keys grouped; menu "THE SHIFT (dev)"; `Main` → `OfficeMain` branch | 2 |
| 4 | `OfficePlayer` + `OfficeCameraRig` (salvage from `PlayerController`/`CameraRig`) + movement tests | 3 |
| 5 | `RoomShell` (@tool) + the greybox floor plan (§5.1) | 4 |
| 6 | `Interactor` + `Interactable` base + `OfficeHud` prompt + interaction tests | 4 |
| 7 | `Door` + `RoomVolume` (enter/exit) | 5, 6 |
| 8 | `WorldState` + `Clock` + `Scheduler` + tests | 2 |
| 9 | `Conditions` (eval/describe) + `Effects` (core) + tests | 8 |
| 10 | `Action`/`Verdict` + `ActionPipeline` (policy/task steps stubbed) + determinism hash test | 9 |
| 11 | `Content` loader + typed defs + validator v1 + broken-fixture tests | 9 |
| 12 | `SaveIO` (atomic, versioned) + round-trip test | 8 |
| 13 | `ShiftInspector` + `DevConsole` + action-script runner | 10, 11 |
| 14 | Wire `RoomVolume` → `perform(enter/exit)` | 7, 10 |
| 15 | `DocRegistry` + items/stacks in state + conservation invariant | 10, 11 |
| 16 | `Carry` on state (pick up / place N / merge / split) + `Receptacle` + `DocPile` | 6, 15 |
| 17 | `Printer` (panel UI, job ref, output) + print jobs | 15, 16 |
| 18 | `TaskEngine` (print/deliver/file/custom) + settlement + outcomes + work log + all task tests | 15, 17 |
| 19 | Amendments + diff log + tests | 18 |
| 20 | `PolicyEngine` core (activity, verification, match, precedence, combination, trace) + table tests | 10, 11 |
| 21 | Pipeline step 2 + ledgers + `enforcement.json` (record/notice/lock; inspect stub) | 18, 20 |
| 22 | `Notice` + reader; door access; `set_env`; validator v2 (policy) | 20, 7 |
| 23 | `MailService` + badges + `Calendar` + reminders + `Announcements` | 18, 20 |
| 24 | SEATED state + `Seat` + seated start; desk station scene in the greybox; monitor SubViewport + focus mode; Mail + Files/Print apps | 23 |
| 25 | Assignments + Policies + Calendar + Work log + Forms/Reply apps; mail revisions; phone field kit (pin, lookup, notes, photos); toasts; return-beat hook; relaxed clock | 24 |
| 26 | Opening timesheet tutorial + paper-slice content + audit template + golden playthrough scripts | 19, 22, 25 |
| 27 | **GATE: you playtest; write the gate report; iterate** | 26 |
| 28 | `OfficeKit` extraction (prologue unchanged) + new pieces in `build_office.py` (mouse, phone, badge, trays, shelving) | 27 (go) |
| 28b | First-person office hands on `FpRig` (procedural poses, exhaustion and tremor layers); the comic hand-off to the seated framing; monitor and glass reflections | 28 |
| 29 | Dress the slice rooms; lighting budget; room hiding; prewarm list; perf tool | 28 |
| 30 | `AudioDirector` + beds + reverb zones + chimes + muzak refactor | 29 |
| 31 | Decouple `JumperBody` from `TrainingDummy`/`Gore` (runner and story suites green) | 27 |
| 32 | `DialogueBox` + `EncounterRunner` + beats (unit tests per beat) | 21, 23, 31 |
| 33 | `Attendee` entity + the `sync_0100` meeting + meeting tests | 29, 32 |
| 34 | `ComposureModel` + recovery interactions (vending, bench) + tests | 21 |
| 35 | `AwarenessModel` + `Perception` + tests | 14, 34 |
| 36 | `AnomalyDirector` + anomaly lifecycle + presenters (from Dread) + Facilities report form | 34, 35 |
| 37 | `DistortionDirector` + barks (`LineDirector` refactor) + the authoritative-render test | 34, 36 |
| 38 | `Entity` base + navmesh + `Usher` headless state machine + tests | 21, 29, 35 |
| 39 | Usher presentation (UsherFx refactor, mirror, glove, seat staging) + body (or fallback) | 38 |
| 40 | Chair flow + fragments in-game + `narrative.json` number unification | 25, 37 |
| 41 | Late prologue panels as 04:44-stall beats; chapters and checkpoints; profile; review card; menu Continue | 40 |
| 42 | Slice integration: golden set, soak, save matrix, perf, playtests, polish, README | 33, 37, 39, 41 |
| 43 | Runner retirement (Phase 13 order) | 42 + your approval |
| 44+ | Content expansion (Phase 14 order) | 43 |

**Parallelisable** (when running more than one agent session): 4–7 alongside 8–13; 28–30 alongside 31–33; 34–37 alongside 38–39.

---

# 8. Testing and validation

## 8.0 What is automated vs manual

| Automated (headless, `tools/test.sh`) | Manual (playtest checklists) |
|---|---|
| Content validator; conditions; effects; scheduler; clock | Movement feel, pacing, walking distances |
| Task engine (all §8.1 cases); conservation invariant | UI clarity; time-in-UI; readability of notices |
| Policy engine table + golden traces (§8.2) | Whether anomalies feel fair and unsettling (not cheap) |
| Meeting beats and outcomes (§8.3) | Meeting writing and timing; "is this person real?" tension |
| Composure maths; authoritative-render equality (§8.4) | Composure presentation intensity |
| Perception geometry; Usher state machine; telegraph timing | Usher dread vs annoyance |
| Save/load round trips and fixtures (§8.5) | The cold-player gate (Phase 6) and slice playtests |
| Golden playthrough scripts (audit text exact) | Audio mix and loudness budget |
| Determinism hash (same script → same trace) | Accessibility options |
| Perf and soak tools (existing patterns), zero `SCRIPT ERROR` | First-launch experience on a clean machine |

## 8.1 Task engine cases
Correct quantity · under (3) and over (6) · wrong destination (Conf 307 instead of 204) · wrong version (v2) · missing item (no archive copy) · missed deadline (late) · settled before deadline then changed (not allowed after submit) · multiple active assignments sharing a doc (job refs) · an amendment after assignment (copies and version) · a fail condition (shredded) · surplus copies elsewhere (performance OK; confidential-surplus policy if any) · save/load mid-task (exact item locations).

## 8.2 Policy engine cases (each: expected verdict **and** golden trace)
Two compatible policies (FAC-022 + POL-0117 on different verbs) · two conflicting at different authority (company vs meeting rule → company wins, "outranked" in the trace) · equal-authority conflict (validator error) · updated (POL-0098 superseded at 00:34: an action at 00:33 is judged by 0098, one at 00:35 by 0117) · revoked (`pol.0120` revokes TMP-0049) · expired (TMP-0051 after 00:55: no violation for hurrying) · room-specific (FAC-022 only in the copy room) · suspicious instruction (following `note.204_inside` → illegal by 0117, `followed_unverified` set; following it while the room is *unoccupied* → legal, still flagged) · a policy change during task execution (the deliver objective is still satisfied; method compliance changes) · an access lock (the door refuses; the verdict `allowed=false`) · `set_env` applied on activation and reverted on expiry.

## 8.3 Meeting cases
Correct attendance · missed · late within and beyond grace · wrong documents (count, version, seats) · the suspicious participant (each choice) · a conflicting meeting instruction vs company policy · leaving early · a save attempt mid-meeting refused · load → pre-meeting checkpoint.

## 8.4 Composure cases
Clamp at 100 and 0 · stage hysteresis · recovery rate and caps · coffee crash modifier · composure changing during an assignment (task and policy state byte-identical before and after) · rendering the register, Assignments, the Notice reader and mail at High vs Critical → identical text · perception multipliers by stage.

## 8.5 Save/load cases
During an active assignment (item locations, print jobs in progress) · with multiple active, superseded, revoked and expired policies · during a meeting (refused; load → pre-meeting) · task progress and amendments · fragments (the profile) · consequences of earlier decisions (flags, ledgers, Usher patrol phase, scheduled events not double-firing) · a corrupt file → `.bad` + fresh · old-version fixture → migration.

## 8.6 Invariants checked after every automated test action
Copy conservation; one location per stack; the scheduler is sorted; no effect depth > 8; no engine holds a Node; the clock is monotonic (except explicit `time_skip`, which is logged).

---

# 9. Scope management and effort

## 9.1 Hardest systems (technical)
1. The policy engine (semantics plus explainability).
2. The task engine with stack conservation and amendments.
3. The meeting runner plus dialogue.
4. Perception and anomalies (fair, not random).
5. The Usher's behaviour plus body.
6. The save/restore of an interconnected state (mitigated by design).

## 9.2 Most expensive to produce (content and art)
1. Assignments and meetings: writing plus playtesting.
2. The Usher body and attendee performances.
3. Office art breadth (rooms beyond the slice).
4. Audio realism (voices, walla).
5. Fragments and endings sequences (the comic pipeline helps).

## 9.3 MUST / SHOULD / NICE

**MUST HAVE** (the game's identity):
- walking and interaction; contextual paper carrying;
- workstation mail, assignments, policy register and calendar; the read-only phone;
- the task engine (print / deliver / file / attend / answer);
- the policy engine with supersede, revoke, expiry, room scope, unverified instructions, explainable audits;
- the game clock and deadlines;
- the meeting runner (at least 3 meetings in the full game);
- WORK TUNNEL focus plus the anomaly lifecycle (acknowledge / report / ignore);
- Composure with recovery trade-offs;
- the Usher as an inspector;
- the chair plus fragments; the prologue;
- checkpoint saves; three endings; ~60 minutes of content.

**SHOULD HAVE** (after the core loop works):
- Queue Jumpers (order) and Crawlers (neglected work);
- HR office (identity mystery), Storage, the full Break room;
- the Facilities report flow with consequences;
- recorded walla and VO;
- baked lighting; the Assist linking option;
- the Performance Review card;
- Azrael and Malice as inner voices (if D2 = yes);
- side activities: the ticket-stub 0445 thread, the room on the old floor plan, the unattended computer still sending emails, the reserved chair.

**NICE TO HAVE**:
- the gravity "orientation notice" set piece (D12);
- the Whistle-Blower colleague;
- the ticket-counter "remember your number" puzzle (from NOW SERVING LANES);
- permits and stamping (from STAMP THE FORM);
- a custom editor plugin;
- a web build;
- extra endings; photo-mode-style share cards.

**Simplify or remove:** a full inventory (removed); jumping and crouching (out unless a puzzle needs them); a free-form dialogue tree (beats plus choices only); procedural task generation (removed: handcrafted only); combat (removed); a story graph (flags and counters).

## 9.4 Effort, honestly

- **Implementation is fast here.** This repository's 28k lines were produced in about five days of agent work. The engines in this plan (Phases 0–5) are a few thousand lines of focused, testable code.
- **What takes calendar time:**
  1. the Phase 6 gate iterations (each needs you to play);
  2. the Usher and attendee art;
  3. writing and playtesting every assignment and meeting.
- **Realistic shape:**
  - **vertical slice: about 4–8 weeks of calendar time**, depending mostly on how many gate iterations are needed and on the Usher body;
  - **a 60–90 minute game: several months after the slice** (content production: roughly 1–3 days per assignment including playtest, 3–5 days per meeting, plus art and audio).
- These are judgement calls, not measurements. Re-estimate after the gate, from the actual time per assignment.

## 9.5 Performance concerns
- The light count in an open-plan office (troffers): emissive plus few real lights.
- Glass and reflections: fake planes (UsherMirror), never SSR.
- Navigation for 6+ attendees: seated, so no pathing.
- UI CanvasLayers outside the low-res view (cheap, crisp).
- First-launch shader compile: the BootLoader list.
- The Forward+ driver constraints on the 5500M: keep the project.godot notes.

---

## Appendix A: Glossary of key new classes
`Shift` (autoload façade) · `Content` (autoload defs) · `WorldState` · `Clock` · `Scheduler` · `Conditions` · `Effects` · `Action` · `Verdict` · `ActionPipeline` · `Ledgers` · `SaveIO` · `DocRegistry` · `TaskEngine` · `PolicyEngine` · `MailService` · `Calendar` · `Announcements` · `EncounterRunner` · `ComposureModel` · `AwarenessModel` · `Perception` · `AnomalyDirector` · `DistortionDirector` · `AudioDirector` · `OfficeKit` · `OfficeWorld` · `Room` · `RoomShell` · `RoomVolume` · `Interactable` (+ Door, Printer, Receptacle, Notice, Seat, Terminal, Vending, DocPile) · `OfficePlayer` · `OfficeCameraRig` · `Interactor` · `Carry` · `HandsPresenter` · `Entity` · `Usher` · `Attendee` · `ShiftInspector` · `DevConsole`.

## Appendix B: Files to read first (for the implementing agent)
`src/main.gd` · `src/core/input_router.gd` · `src/core/game.gd` · `src/player/player_controller.gd` (lines 107–150, 178–187, 284–356) · `src/player/camera_rig.gd` · `src/render/pixel_view.gd` · `src/run/beam_pass.gd` · `src/run/usher_fx.gd` · `src/run/usher_mirror.gd` · `src/art/dread.gd` (lines 420–460, gaze tricks) · `src/art/jumper_body.gd` · `src/story/office_set.gd` · `src/story/prologue.gd` · `src/story/panel_sequence.gd` · `src/meta/progress.gd` · `src/companions/line_director.gd` · `tools/test.sh` · `tests/rules_test.gd` (harness pattern) · `docs/bible/03_characters.md` · `docs/bible/18_backstory.md`.
