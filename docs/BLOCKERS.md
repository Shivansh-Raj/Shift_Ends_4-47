# Blockers and questions (most important first)

1. **Pick the look.**
   - Queue Jumper face: **N**; default is the mask.
   - Grade: **F5**; default is ink/paper.
   - Brutality: **B**; default is Stylised.
   - Screens are in `docs/spike/`. Everything stays switchable until you choose.
2. **Merge decision.** The art spike lives on `art-spike` and is not merged into `main`, as you asked. The milestones M3+ live on `mpr-dev` (no new art). `nightly` combines both for playing. Tell me if you would rather keep them apart.
3. **GPU hang on this machine.** Fixed with hard positional shadows (doc 14). It needs a check on any other Mac you care about.
4. **First launch is about 60 s** behind the loading screen on this Mac (later launches: 3 s). Shrinking it means fewer distinct shaders; a proper fix is a pre-built pipeline cache at export time. Not done yet.
5. **Aileron font licence**: believed CC0, not verified tonight (`docs/ASSET_LICENCES.md`).
6. **Queue Jumper telegraph timing** changed with the new art to the doc 11 rule (0.8 s from about 12 m, was 0.44 s from about 6.5 m). Needs your hand-test.
7. Still open from before: drop web builds for good? Does the "sensitivity jumps while attacking" bug still happen?
