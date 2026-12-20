# BAD OMEN — vertical slice (Godot 4.8, Compatibility / WebGL2)

Status: Gym milestones M0–M6 done. The game is now an **endless first-person parkour chase (Run Mode)**.
**MPR M2 (combat in motion + chaos layer) is ready for review.** M3 waits for approval. Plan: `docs/bible/10_milestone_plan.md`.

## Run Mode (default)
Never stop. SLIDE under orange-housed shutters, JUMP benches and low shutters, cross pits (double jump / dash),
parry or dash the Queue Jumpers. The Usher is behind you: watch your shadow, listen for the keys.
Hits, falls and shutter slams shrink the **Gap** (no HP). Under 4 s the screen edges glow warm; windows and wet floors show a tall silhouette; under 1.5 s a white glove reaches in (dash or slide to break it).
Combat: gun/powers have a wide assist cone, the sword passes through at speed, hits freeze only the enemy, kills add speed, a parry sends a shockwave down the lane. New threats: Drop-Ceiling Crawler, Whistle-Blower, Parry Bell, Bounce Mattress. F10 (dev) forces one chunk type.
Gap 0 = you are seated (chair, house lights fade, Space = again). R = run again. F9 = switch to the Movement Gym.
**M3 (gravity Dial):** every 5-7 chunks a low-ceilinged hall holds a white-gold **Rule Glyph**. Strike it (sword, gun or Q/E) and reality rewrites: you roll onto the ceiling (+1.0 s Gap) and the corridor ahead is built upside down. Run past it and nothing changes. F11 = comfort roll (gentler 0.9 s roll).
**M4-M7:** 14 Waiting Room chunks dealt by a Director in heat waves with breathers; the companions talk (and never over a decision); the muzak goes wrong as he closes in; the Seated screen credits **Stubs**, shows **memory fragments**, [I] saves an **Incident Report** PNG, [C] opens **the Counter**. The **first launch plays a 90-second tutorial** that ends with a catch (replay it from the Esc menu). Esc menu: sensitivity, volume, comfort roll, restart, replay tutorial, quit.
Desktop: `tools/run_desktop.sh` (add `-- --nodev` to hide dev tools, `-- --gym` for the Gym).
Web: `tools/build_web.sh && tools/serve_web.sh`, open http://127.0.0.1:8060/index.html (add `?dev` for dev tools).

**Dev tools (dev builds only):** F6 exact Gap number · F7 pin Gap (OFF/9/5/2.5/1) ·
F8 tailwind speed assist (OFF/12/16/20/22; off by default, red banner when on).
Readability table: `docs/readability_m1b.md` (regenerate: `Godot --path . res://tests/readability.tscn`).
Tests: `tools/test.sh all` (or `run`, `runbot`). Run logs: `user://run_log.jsonl`.

## Run

| What | Command |
|---|---|
| Desktop (bundled editor binary) | `tools/run_desktop.sh` |
| Desktop (your own Godot 4.4+) | `godot --path . --rendering-method gl_compatibility` |
| Open in editor | `.engine/Godot.app/Contents/MacOS/Godot --path . -e` |
| Headless movement tests | `tools/test.sh` (exit code 1 on failure) |
| Build web (single-threaded) | `tools/build_web.sh` → `build/web/` |
| Serve web locally | `tools/serve_web.sh` → http://localhost:8060 |

`.engine/` holds Godot 4.8 (downloaded from godotengine.org releases, MIT). Export templates are installed in
`~/Library/Application Support/Godot/export_templates/4.8.stable/`. Nothing here needs a network or account.

## Controls
WASD move · Mouse look · Space jump (again in air = double jump) · C / Ctrl slide · F / Alt dash ·
Shift = walk (auto-sprint is on) · F1 debug · F2 live tuning · R respawn · G cycle gravity (debug) · Esc release mouse.
LMB sword combo (hold = launcher) · RMB revolver · V parry (reflects orbs) · Q freeze · E ignite (ignite a frozen enemy = DETONATE)
Mouse sensitivity slider: start screen or F2 (saved).
Wall-run: jump at a **violet** wall holding forward; Space = wall-jump.

## Tuning
`config/movement.tres` + `config/combat.tres` (inspector) or F2 in game (live sliders, "Copy values", "Save to .tres" on desktop).
Definitions + ranges: `src/player/movement_config.gd`.

## Layout
- `src/core` autoloads (Game, InputRouter), placeholder art/audio generators
- `src/player` movement state machine, camera rig, tuning config
- `src/render` low-res SubViewport + post shader (`shaders/post_pixel.gdshader`)
- `src/levels` greybox builder + the Movement Gym
- `src/ui` HUD, tuning panel · `tests/` headless tests + screenshot tool · `web/shell.html` custom loading page

## Art/audio pipeline
Surfaces: `PlaceholderArt.material(kind)`; drop `art/textures/<kind>.png` to override. Audio is generated in code
(`SfxSynth`; no external assets, no licences). Visual grammar: violet+cyan = wall-runnable, cream line = ledge,
orange = hazard/slide, red glow = pit.
