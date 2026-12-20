# 12. Forward+ feasibility test (result)

Run in an **isolated copy** (`/Users/ssts/Projects/Bad_Omen_fplus`, outside this repo; the milestone project is untouched).
Machine: MacBook with **AMD Radeon Pro 5500M (4 GB)** + Intel UHD 630; Godot 4.8 picked the AMD ("Vulkan 1.2.357 - Forward+ - Using Device #0: AMD Radeon Pro 5500M", via MoltenVK/Metal).
Scene: the real `vault_row` + `crawler_drop` chunks, camera running at 14 m/s, rendered into an offscreen **1920x1080** SubViewport, vsync off, GPU/CPU times from `RenderingServer.viewport_get_measured_render_time_*`, 6 s sampled after a 24 s warm-up, one fresh process per configuration. Machine load average was 4-6 (the user's Python job), so treat sub-millisecond differences as **noise**.

## Results (1080p; ms per frame; avg / p99)
| Configuration | GPU ms | CPU-render ms | Notes |
|---|---|---|---|
| A base: lit corridor, sun with 2-cascade shadows | 1.3 / 2.1 | 0.2 | 54 MB VRAM |
| C + glow | 1.3 / 2.3 | 0.2 | within noise |
| D + shadowed Usher spot | 1.3 / 2.3 | 0.2 | stable |
| E + volumetric fog (96x54x64 froxels, beam shaft) | 2.5 / 3.5 | 0.2 | **+1.2 ms**, 84 MB |
| F + 96 decals | 2.4 / 2.7 | 0.3 | free at this count |
| G + 12 skinned enemies (8k tris, 24 bones, animated) | 2.7 / 3.3 | 0.3 | **+0.3 ms** |
| H + 4000 GPU particles (everything except SDFGI/SSAO) | 1.5-2.3 / 3.0 | 0.3 | within noise |
| **FULL = H + SSAO at VERY_LOW, half-res** (2 runs) | **2.2-2.3 / 2.9-3.4** | 1.0-1.1 | stable in 2/2 runs |
| I FULL + SDFGI | 3.3 / 10.4 (p95 10) | 0.4 | **410 MB VRAM, a 1.0 s stall when it builds**, spikes to 52 ms |
| K "low tier" (no fog, no SSAO, 1 shadow) | 0.7 / 1.3 | 0.2 | |
| J FULL @ 1440p | **GPU timeout / device lost** | | see below |

**Reading:** at 1080p the whole stack (shadows, volumetric beam, decals, 12 skinned characters, 4000 particles, bloom) cost **~2-3 ms GPU in this scene**. The 16.6 ms budget has enormous headroom *for this simple geometry*. The real game will cost more (real materials, overdraw, textures, 8-12k-tri characters with normal maps), so **this is a best case, not a forecast**: plan on 2-3x.

## The real problems (more important than the milliseconds)
1. **GPU timeouts / "Vulkan device was lost" under MoltenVK**, intermittent and feature-dependent:
   - **SSAO at default quality**: crashes about half the launches alone, and deterministically together with a *shadowed* spot light (`kIOAccelCommandBufferCallbackErrorTimeout`, last breadcrumb BLIT_PASS).
   - **SSAO at VERY_LOW, half-res** (`environment_set_ssao_quality(VERY_LOW, false, 0.5, ...)`): stable in 5/5 later runs. Small sample, so **not proven**.
   - **FULL at 1440p crashed** (1 run). Unexplained. Could be the same watchdog; not investigated further.
   - Everything else (shadowed sun, shadowed spot, volumetric fog, decals, skinned meshes, particles, glow) ran clean, repeatedly.
   - Practical consequence: **a crash-on-GPU-timeout is a shipping risk on macOS.** Mitigations: no default-quality SSAO; keep any single GPU pass short; a launch **safe-mode** (low tier) that engages automatically after a device-lost (write a flag file); test on the user's actual hardware every milestone.
2. **Cold-start compile stall.** The very first launch (empty shader/pipeline caches) had a **14.3 s first frame** (and then a device-lost). Later launches with warm caches had **zero** stalls over 100 ms. I did not clear the caches again to reproduce. So: *plausibly* a first-run cost of seconds, long enough to trip the OS GPU watchdog if done in one frame. Mitigation: compile behind a loading screen in small batches (we already have the prewarm pattern), and never let one frame contain all first-use shaders.
3. **SDFGI is expensive and bursty** (410 MB, 1 s build, 10 ms p95): not viable on this GPU. **Recommend no GI**; fake fill light + volumetric fog + careful ambient.
4. Variation between identical configs (e.g. FULL measured 1.5 vs 2.3 ms) shows the measurement noise on this loaded machine; absolute numbers should be re-taken on a quiet machine during the visual spike.

## Verdict
- **Forward+ is feasible on this machine at 1080p** for the proposed look, *with*: no SDFGI, SSAO only at very-low/half-res (or replaced by baked/vertex AO), volumetric fog on a modest froxel grid, shadowed sun + one shadowed spot, decals/particles/skinned characters at the caps in doc 11.
- **Stability, not speed, is the risk.** Budget time for a safe-mode fallback and an auto-detect of device-lost.
- 1440p needs investigation before it is offered as an option.
- Not tested: real art, normal-mapped characters, TAA/FSR, the Mobile renderer, Windows/Linux, a quiet machine.

Reproduce: `cd Bad_Omen_fplus && Godot --path . -- out.md cfg=<0..10> [skip=ssao,spotshadow,ssaolow,...]` (see `tests/fplus_bench.gd` there).
