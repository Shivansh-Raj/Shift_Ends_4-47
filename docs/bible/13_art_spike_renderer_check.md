# 13. Art spike, checkpoint 1: Forward+ renderer check

Branch `art-spike`, 21 Dec 2026. MacBookPro16,1, Radeon Pro 5500M (4 GB), Godot 4.8, Vulkan via MoltenVK.
Real 1920x1080 window, camera moving at 16 m/s through two repeated real chunks, with another job on the CPU (load 2-8).
Heavier than doc 12: triplanar normal-mapped materials, 20 omni lights, and the grade pass included.

**Verdict: go. 60 fps at 1080p holds with everything on. No cuts needed now.**

## Cost, features added one at a time (vsync off, 12 s each)
| Configuration | GPU avg / p99 ms | fps | Draws | VRAM MB |
|---|---|---|---|---|
| Corridor and grade only | 2.4 / 2.6 | 381 | 64 | 127 |
| + 20 corridor lights | 3.0 / 3.2 | 314 | 64 | 126 |
| + shadowed sun (2 cascades) | 3.4 / 3.6 | 274 | 87 | 136 |
| + shadowed Usher spot | 3.9 / 4.2 | 242 | 100 | 144 |
| + volumetric fog | 5.0 / 5.7 | 190 | 100 | 165 |
| + SSAO (very low, half-res) | 5.8 / 6.3 | 166 | 100 | 181 |
| + glow | 6.3 / 6.9 | 151 | 100 | 209 |
| + 96 decals | 6.4 / 7.0 | 151 | 100 | 209 |
| + 12 skinned characters (8k tris, 40 bones) | 7.5 / 8.3 | 129 | 136 | 210 |
| **+ 4,000 GPU particles = FULL** | **7.8 / 8.5** | **125** | 137 | 210 |
| FULL at 540p | 4.3 / 4.7 | 221 | 137 | 133 |

## FULL by slice
| Slice | ms | Budget |
|---|---|---|
| World, shadows, characters, decals (one engine pass, cannot be split) | 4.3 | 7.0 |
| Volumetric fog | 0.8 | 1.5 |
| SSAO, glow, tonemap | 1.1 | 2.0 |
| Particles (simulation + drawing) | 1.3 | 2.5 |
| Grade + UI | 0.4 | 1.0 |

## Pacing and stability
- vsync on, 6 minutes, 21,602 frames: 60 fps, worst frame 18.5 ms, no dropped frame.
- With vsync on the overlay reads ~12 ms GPU, not ~8. Likely the GPU lowering its clock when it has time to spare; not confirmed. Compare budgets with vsync off.
- 19 of 19 FULL 1080p launches finished with no GPU timeout or device lost, including ten in a row.
- NOT retested: default-quality SSAO and 1440p, which crashed in doc 12. Both stay banned.

## Problems
1. **First-ever launch froze for about 15 s** (frames of 5.8 s and 9.3 s) while shaders compiled. Clearing Godot's own caches gave only 1.5 + 0.7 s, so most of it is probably the macOS driver cache, which was not cleared. Needs a staged loading screen.
2. Every later launch has one 1.1-1.9 s first frame.
3. **The M2 game under Forward+ averages 3.0 ms but froze twice mid-run (1.2 s and 1.3 s)** in the first 5 s. Its prewarm was built for the old renderer. That run was at 540p: the game still clamps internal height to 540.
4. Native Metal is not in the Intel build of Godot, so MoltenVK is the only route.
5. MoltenVK logged "Error writing pipeline cache data" in 2 runs. No visible effect; unexplained.

## Not proven
Final character meshes and materials, gibs and ragdolls, viewmodel overdraw, the ink grade, other machines.
The Usher spot sits behind the camera here, so the fog is paid for but the visible beam has not been judged.

## Run
`.engine/Godot.app/Contents/MacOS/Godot --path . res://spike/feasibility.tscn`
Keys: 1-9 toggle features, R 1080p/540p, P overlay, V vsync, Space pause, Esc quit.
