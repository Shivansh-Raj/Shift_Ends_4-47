# 7. Integration Plan

## 7.1 What we reuse (already built and tested, 122 headless checks)
| Existing system | Run Mode role |
|---|---|
| Movement state machine (ground/air/slide/dash/wall-run, gravity-agnostic) | The whole movement kit; **unchanged**. Gravity-agnosticism makes the Waiting Room Dial nearly free. |
| Sword combo, launcher, revolver, parry, projectiles | Combat verbs; need a **Run-Mode profile** (shorter hit-stop, no swing root). |
| Freeze / Ignite / Detonate | Companion powers; detonate is the "big moment". |
| Rusher, Echo, DummyShooter (TrainingDummy base) | -> Queue Jumper, Understudy, Curtain Twitcher base. |
| `Rules` autoload (modifier multipliers, buffs, per-rule sounds) | The Dial system's foundation. |
| `Companions` (banter JSON, votes, banner, buffs) | The dialogue system's foundation. |
| `Fx` pooling, prewarm, PixelView post shader | Performance and look; essential for web. |
| Headless test harness (`tools/test.sh`) | We will add a **bot run test** (the player bot runs N chunks and asserts no softlocks). |

## 7.2 New data definitions (simple, data-driven; JSON in `config/`)
### Zone `config/zones/waiting_room.json`
```json
{"id":"waiting_room","name":"THE WAITING ROOM","palette":["#3c4a3a","#d8d0b8","#6f8fa6"],
 "fog":{"color":"#101a14","density":0.012},
 "dial":"gravity","music":"muzak_60","chunk_pool":["wr_*"],
 "enemy_pool":{"queue_jumper":1.0,"crawler":0.6,"whistle":0.5},
 "hazards":["shutter","wet_floor"],"gate_boss":"next",
 "ramp":{"speed":[12,18],"density":[3,7],"telegraph":[2.2,1.6],"gap":[9,7]}}
```
### Dial (extends `rules.json`) `config/dials.json`
```json
{"id":"gravity","states":[
  {"id":"floor","label":"FLOOR","color":"#9ec8ff","apply":{"gravity_dir":[0,-1,0]}},
  {"id":"ceiling","label":"CEILING","color":"#ff9ec8","apply":{"gravity_dir":[0,1,0]}}],
 "sting":"dial_gravity","revert":"chunk_end","blend_s":0.4,"safe_frame_s":0.35}
```
### Enemy `config/enemies.json` (today `enemy_config.gd`, `.tres`; migrate to data, keep `.tres` for tuning)
```json
{"id":"queue_jumper","base":"rusher","hp":60,"telegraph_s":0.55,
 "ambush":{"axis":"side","trigger_dist":14},
 "tell":{"color":"#ff3030","sound":"ding","icon":"!"},
 "weakness":{"exposed_mult":1.75,"stun_on_parry":true},"gap_on_hit":-1.5,"gap_on_kill":0.3}
```
### Dialogue `config/lines.json` (extends `banter.json`)
```json
{"id":"near_miss_shutter","who":"malice","priority":2,
 "when":{"event":"near_miss","tag":"shutter"},"text":"Another inch, you'd be a rug.",
 "cooldown_s":20,"once":false,"requires":{"flags":[],"counters":{"runs":">=2"}},
 "reply":{"who":"azrael","text":"Noted.","delay":1.2},"max_words":8}
```
### Chunk `config/chunks/wr_017.json` (the *scene* is `scenes/chunks/wr_017.tscn`)
```json
{"id":"wr_017","scene":"res://scenes/chunks/wr_017.tscn","zone":"waiting_room",
 "length_m":48,"difficulty":3,"type":"test","skills":["slide","parry"],
 "entry":{"width":"wide","y":0},"exit":{"width":"wide","y":0},
 "dial_in":"any","dial_out":"same","quiet_windows":[[1.2,2.4],[3.1,3.9]],
 "spawns":[{"marker":"E1","enemy":"queue_jumper"},{"marker":"H1","hazard":"shutter"}]}
```
### Memory fragment `config/fragments.json`: `{"id":"f_001","zone":"waiting_room","image":"...","text":["..","..."],"voiced_by":"azrael","unlock":{"event":"first_seated"}}`

## 7.3 New systems (modules, not a rewrite)
| Module | Responsibility | Size |
|---|---|---|
| **RunDirector** | Streams chunks, applies pacing waves, owns Heat, zone transitions, floating origin | M |
| **Pursuer** (the Usher) | Gap model, phases, beam/audio/shadow presentation, reach/escape | M |
| **DialSystem** (extends `Rules`) | Dial states, glyph strikes, blends, reverts | S |
| **LineDirector** (extends `Companions`) | Priority queue, blackout windows, memory flags | M |
| **RunScore / Style** | Chains, near-miss detection, Stubs | S |
| **Hub (the Counter)** | One static scene, Permit shop, fragment viewer | S |
| **Save** | `user://progress.json` (permits, fragments, flags, PB) | S |

## 7.4 Changes to existing code (flagged)
1. **Player health -> Gap** [breaking]: `take_damage` becomes `Pursuer.penalise(amount)` in Run Mode; keep HP for the *sandbox/gym* mode with a flag (`Game.mode`).
2. **Hit-stop and swing root** need a **Run-Mode profile**: `Juice.hitstop` cap and `PlayerCombat` swing lock (config flag `combat.run_profile`).
3. **`Rules` is global and single-active**: needs **zone-scoped** state and *Dials* with per-state `apply` (gravity direction already supported; generic modifiers fit as-is).
4. **Gravity region**: today `Game.gravity_dir` is global; the Waiting Room Dial is fine globally, but Forgotten City/Archive layouts need **chunk-local swaps** (swap a child node set, not gravity).
5. **`TestArena` assumptions** (fixed bounds, respawn points, kill plane) don't apply; `kill_plane_y` becomes **relative to the current chunk**; add **catch-ledges**.
6. **Enemy spawning**: enemies are created at runtime (node + material creation) which caused hitches. For streaming, we **pool enemies and prewarm per zone** (extend `Fx`/prewarm pattern).
7. **Rusher attack tokens** (static counter) are fine, but need cleanup when chunks free enemies.
8. **`Companions`**: current banter is *trigger -> random line with a global cooldown*. Needs **priorities, blackout windows, flags/counters, staleness** (the dialogue spec in doc 3).
9. **Floating origin**: any code storing world positions (`respawn_xform`, `_home`, projectiles) must tolerate an origin shift or we rebase everything via a root node.
10. **Camera / PixelView**: add **glare vignette** (Usher), **look-back reflections**, **shadow-beam** shader uniforms (small).
11. **Audio**: need **spatial layers** (Usher keys/cough), music stems per zone; our SFX are code-generated; **music will need real tracks or a generator** (see open questions on audio sources/licences).
12. **Web build**: streaming memory budget, shader prewarm at zone entry, one threshold chunk hides loads; re-test every milestone as before.

## 7.5 Testing plan
Headless **run-bot** (a scripted controller that follows the safe route): runs N chunks per zone, asserts no soft-locks, no Gap underflow, no unreachable exits. Plus unit tests for Director rules, Gap model, dial blends, dialogue priority/blackouts.
