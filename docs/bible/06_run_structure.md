# 6. Run Structure

## 6.1 Chunks: how they are authored and chained [CORE]
A **chunk** is a hand-authored Godot scene of **24-64 m**, built from the existing level helpers and tagged by data (doc 7 for format).

**Chunk contract**
- **Sockets:** an `entry` and `exit` with a **profile**: width (narrow/wide), floor height offset, and *the expected player speed band*. Only sockets with a compatible profile may join.
- **Rule state:** `dial_in` / `dial_out` (a chunk that contains a glyph says what state it leaves behind).
- **Tags:** `zone`, `difficulty (1-5)`, `skills` (vault, slide, wallrun, parry, shoot, power, rewrite), `type` (setup / test / combo / breather / glyph / threshold).
- **Safe route:** every chunk has **at least one traversable line in *each* Dial state** (author-verified).
- **Quiet windows:** timestamps where companions must stay quiet (telegraphed threats, glyph decisions).
- **Markers:** spawn points for enemies, glyph, Parry Bell, mattress, checkpoint-free.

**The Director** chains chunks with rules, not noise:
1. Pick the next **type** from the pacing wave (setup -> test -> combo -> breather).
2. Filter chunks by **zone, difficulty <= current Heat, compatible socket**.
3. **No skill tag three times in a row**; at least one **skill the player hasn't used** in the last 5 chunks (variety nudge).
4. **Seeded** (daily and tutorial use fixed seeds; normal runs random).
5. Keep **5 chunks (~200 m) streamed ahead**, free those behind; **floating origin** shift every ~1 km to avoid precision issues.

## 6.2 Pacing curves
A **45 s wave**: Setup 10 s (teach/introduce), Test 15 s (single skill), Combo 12 s (two threats chained), Breather 8 s (reward, read, joke). Heat rises **~1 per 30 m**, with each *zone* resetting pressure slightly: a **new zone starts easier** (a gift after a threshold).
**Gate boss every zone end**; a **mid-zone Glyph chunk** at ~40% and ~75%.

## 6.3 The Pursuer's behaviour rules
- **The Gap** is measured in **seconds** (distance / your speed), shown in the **shadow, beam, audio, glare** (not a number). Max **12 s**.
- **Start Gap:** 9 s (zone 1). The Usher's **baseline speed = your 5-second average speed x 0.92**, so standing still lets him close, and sustained speed never *lets him drop out of the game* completely (it just keeps a safe buffer).
- **Gap changes:**
  | Event | Delta |
  |---|---|
  | Hit by enemy | **-1.5 s** (and a shove) |
  | Fall / stumble | **-2.5 s** and re-spawn on a catch-ledge |
  | Slam into shutter | **-1.0 s** |
  | Whistle fired | **-1.5 s** |
  | Clean action chain (3+) | **+0.4 s** |
  | Kill | **+0.3 s** |
  | Near-miss | **+0.2 s** |
  | Rule rewrite | **+1.0 s** (the world *flinches*) |
  | Standing/slow (<6 m/s for 2 s) | **-0.5 s per second** |
- **Phases:** *Shadowing* (>6 s), *Closing* (3-6 s), *Reaching* (<1.5 s), **Seated** (0).
- **Reach break:** in *Reaching* a **white glove** enters the frame; a **dash, slide-kick or Barrier** breaks it once, restoring Gap to 3 s. **Cannot be abused**: a 12 s cooldown.
- **Rubber-banding is deliberate and bounded:** the Usher never exceeds speed *x 1.15* and never teleports.
- **He obeys rules:** shutters can *delay him* (he opens doors politely); low gravity slows his step; **REDACTION** can delete him for a chunk.

## 6.4 Fail states
| State | Result |
|---|---|
| **Seated** (Gap 0) | The run ends with the "house lights fade" scene; score, fragments, Stubs. |
| **Falling out of world** | Re-spawn on a **catch ledge** with a Gap penalty; **not** a hard death (keeps flow). |
| **Quit/restart** | Instant (a single key). The Counter is optional. |

**Retry loop target:** **< 4 seconds** from death screen to next run start (a chief anti-frustration measure).

## 6.5 The first-run tutorial (~90 s, authored, seeded)
No pop-ups. The companions teach; **tiny glyph hints** (a gold arrow, a button icon on the floor) appear *only* if the player fails twice.
| Time | Beat | Teaches |
|---|---|---|
| 0:00 | Wake in a chair; wristband; the corridor opens | Forward motion, look |
| 0:08 | Low seats | **Jump** |
| 0:18 | Shutter, tall | **Slide** (Azrael: "Under.") |
| 0:30 | Wall-run corridor | **Wall-run** (Malice: "Use the walls, Boss.") |
| 0:42 | Gap | **Double jump / dash** |
| 0:52 | First **Queue Jumper** (slowed in a 1.5 s "dramatic" window) | **Parry** or **shoot** |
| 1:08 | First **Rule Glyph** (gravity) | **Strike to rewrite** |
| 1:20 | The **Usher's beam** appears behind | The threat becomes real |
| 1:30 | **Scripted catch** (a wide chair, a fade) | The loop; Fragment 1; "Again?" |

**Rule:** the first run *must* end with a catch (taught as "that's not death"), within **~600 m**, then a 3-second restart.
