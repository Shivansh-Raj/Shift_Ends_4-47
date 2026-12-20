# Asset and tool licences

Every asset in this repository was **made for this project by scripts in `tools/art/`**: geometry, rigs and animation by Blender Python, and textures painted with numpy and Pillow.
**No third-party models, textures, animations or sounds are included.**
No Mixamo, Quaternius, Kenney, Poly Haven or ambientCG asset has been used so far; if one is added, it gets a row below.

## Assets (all original, generated)
| Asset | Path | Made by | Licence |
|---|---|---|---|
| Queue Jumper (body, 3 heads, rig, 12 clips) | `assets/models/queue_jumper.glb`, `assets/models/src/queue_jumper.blend` | `tools/art/build_jumper.py` | project-owned |
| First-person arms (player and Usher), APPEAL, FINAL NOTICE | `assets/models/fp_arms.glb`, `assets/models/src/fp_arms.blend` | `tools/art/build_arms.py` | project-owned |
| Waiting Room props (chairs, coat, clock, radiator, troffer, signs) | `assets/models/props.glb` | `tools/art/build_props.py` | project-owned |
| All textures (characters, kit, splats, paper, particles) | `assets/textures/*.png` | `tools/art/make_textures.py` | project-owned |
| Shaders (character, world, post grade) | `shaders/` | hand-written | project-owned |
| Procedural audio (unchanged from M2) | `src/core/sfx_synth.gd` | code | project-owned |

**Font inside some textures.** The bib, ticket, signs, clock and weapon engravings were rendered with **Aileron Regular**, which Pillow bundles as `ImageFont.load_default()` (source: dotcolon.net/fonts/aileron).
I understand Aileron to be **CC0**, but I have not checked the licence page tonight. **To verify before shipping.**
The font is not redistributed; only its rendered shapes appear inside textures.

## Tools (installed locally in `.engine/`, git-ignored)
| Tool | Version | Source | Licence | Notes |
|---|---|---|---|---|
| Godot Engine | 4.8 stable | godotengine.org | MIT | already present |
| Blender | 4.5.18 LTS, macOS Intel | download.blender.org | GPL-3.0-or-later | SHA-256 matched the official checksum; Apple notarised. Output files are not covered by the GPL. |
| Python | 3.12.10 | system | PSF | used to create the virtual environment only |
| numpy | 2.2.6 | PyPI | BSD-3-Clause (bundled parts: MIT, Zlib, LGPL/GPL-with-exception runtime libraries) | texture painting |
| Pillow | 11.3.0 | PyPI | MIT-CMU | texture painting, font rendering |

## Reproduce the setup
```
tools/setup_art_tools.sh      # downloads and checksums Blender into .engine/, makes .engine/venv with tools/art/requirements.txt
tools/art/build_all.sh        # repaints every texture, rebuilds every model, re-imports into Godot (about 3 minutes)
```
Nothing is installed system-wide and no account or password is needed. To uninstall, delete `.engine/Blender.app` and `.engine/venv`.
