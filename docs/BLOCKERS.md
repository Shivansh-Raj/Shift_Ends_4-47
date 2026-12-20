# Blockers and questions (most important first)

0. **Rare GPU driver hang still possible on `nightly` (art + all milestones).**
   - Measured: **1 in about 840 level rebuilds** (12 runs; the 8 later runs, 4 with SSAO on and 4 off, were all clean) in the stress test (`tools/stress.sh`; it rebuilds the run every 1.2 s, far more than real play).
   - Before the merge, art-spike plus M3 showed 0 in about 600. The sample is small, so I cannot say whether M4-M7 raised the rate.
   - Mitigated: if the game ever ends without closing cleanly, the next launch starts without fog and shadows and says so.
   - Not tried: other Macs; Godot updates; turning off the Usher's shadowed spot (the strongest suspect from the earlier bisect).
   - **Needs:** your call on shipping risk, and ideally a run on a second Mac.

1. **Pick the look.**
   - Queue Jumper face: **N**; default is the mask.
   - Grade: **F5**; default is ink/paper.
   - Brutality: **B**; default is Stylised.
   - Screens are in `docs/spike/`. Everything stays switchable until you choose.
2. **Merge decision.** The art spike lives on `art-spike` and is not merged into `main`, as you asked. The milestones M3+ live on `mpr-dev` (no new art). `nightly` combines both for playing. Tell me if you would rather keep them apart.
3. **Rare soft-lock upside down (M4 soak).** 3 of 200 soak runs, plus 1 of 60 flip-heavy runs: the bot ends up pressed against a bench in an **upside-down `vault_row`**, always at the same place (z = -406.9 after rebases). It is on the floor and moving, but does not advance, and re-jumping does not free it.
   - Tried: replaying the seed (runs are not fully deterministic: line choices depend on the save); a forced 800 m upside-down run with a rebase inside it (no stall); a bot retry-jump.
   - Possibly a bot-only steering corner case, or a real snag on a bench edge while inverted. **Please try running upside down into the vault benches near their edges.**
4. **GPU hang on this machine.** Fixed with hard positional shadows (doc 14). It needs a check on any other Mac you care about.
5. **First launch is about 60 s** behind the loading screen on this Mac (later launches: 3 s). Shrinking it means fewer distinct shaders; a proper fix is a pre-built pipeline cache at export time. Not done yet.
6. **Aileron font licence**: believed CC0, not verified tonight (`docs/ASSET_LICENCES.md`).
7. **Queue Jumper telegraph timing** changed with the new art to the doc 11 rule (0.8 s from about 12 m, was 0.44 s from about 6.5 m). Needs your hand-test.
8. Still open from before: drop web builds for good? Does the "sensitivity jumps while attacking" bug still happen?
