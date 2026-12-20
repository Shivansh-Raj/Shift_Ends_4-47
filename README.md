# BAD OMEN — vertical slice (Godot 4.8, Compatibility / WebGL2)

Status: **M0–M5 done** + **M6 (rule rewriting + companions + Shoulder Votes)**, pending approval. Next: M7 (arenas + boss).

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
