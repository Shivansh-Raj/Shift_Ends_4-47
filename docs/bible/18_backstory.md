# 18. Backstory: the prologue ("THE NIGHT SHIFT")

**Status:** APPROVED and BUILT (story-1 .. story-3, branch `story-variety`). The hybrid: an in-engine comic from 3D sets
through `shaders/comic.gdshader`; fragments as panels. Data: `config/prologue.json`, `config/fragments.json`.
Pages: `docs/story/prologue_page1-4.jpg`; fragments: `docs/story/fragments_*.jpg`. What is weak: `docs/BLOCKERS.md` #8.

**Branch:** `story-variety` (from `gore-chaos`).

**Content rules (unchanged):**
- Adult horror, with dark office humour.
- No sexual content, no harm to children, no real people, companies or brands, no hateful imagery.
- The collapse is fictional and comes from exhaustion. It is never self-inflicted, never shown as something to aspire to, and never instructive.

---

## 1. The reading: the employee IS the Dreamer

Your preferred reading works. It fits every existing pillar better than any alternative I tried. It does need four small fixes, listed in §1.3.

### 1.1 The night

**The employee.**
- Never named: their badge is smudged, just as the Anomaly's wristband is smudged in doc 03.
- Never seen face-on. In reflections they have a blank ticket for a face, exactly like the Anomaly.
- They stay alone at the office for an all-nighter. A deadline set by someone who went home at six.

**Around 4 a.m. the office goes wrong:**
- the clock reads 4:44 for a long time;
- colleagues' chairs are occupied, but not by colleagues;
- the printer will not stop;
- the numbers on everything start to agree with each other.

**At 4:47 they put their head down "for one minute" and do not wake.**
- The night security guard finds them on his round: a tall, stooped, very polite man with a torch. He was the "someone kind at the door" of fragment 006.
- An ambulance, a corridor that smells of soap (fragment 001), a ward, a wristband: **No. 0447**.

### 1.2 The Sleeping World is the office and the hospital fused

| In the run | Comes from |
|---|---|
| **The Waiting Room** | The open-plan floor + the hospital waiting area: carpet tiles, chair rows, the Now-Serving board, fluorescent troffers. |
| **Numbered tickets, Queue Jumper bibs** | Employee numbers + hospital queue tickets. **47** is the employee's ticket (fragment 005); **0447** is their wristband and badge: 04:47, the minute they went down. |
| **The clock with thirteen fours** (fragment 003) | The office wall clock that read 4:44 "forever" that night. |
| **The Usher** | The **night guard with the torch**, fused with the hospital porter who wheeled them in. A beam for a face; white gloves; keys; "No hurry." He is kind; he was always kind. He seats people because, the last time he saw this person, the kindest thing anyone could have done was to make them sit down. |
| **Mr. Dunmore** | The night-shift facilities clerk who signs visitors in: a previous all-nighter who "chose to be seated" years ago and now works the desk. (Doc 03's secret, unchanged.) |
| **`( )` eyelids** | The employee's own eyes closing at the desk: the last thing they saw, in brackets. |
| **Shutters** | The floor's security shutters, which come down at 05:00. |
| **The Gap** | The time before 9 a.m.: before anyone arrives and finds them. Before they are "found" in the other sense. |
| **Wrong people** (gore-chaos Dread) | The colleagues who should have been there that night. |
| **The coat that moves one chair** | The employee's own coat, left on the back of a chair. |

### 1.3 Does it hold? A check against every pillar

| Pillar | Fit | Note or fix |
|---|---|---|
| **Azrael = acceptance** | Strong. She is the calm voice that has been saying *"Go home. Lie down."* all night, born from the employee's tidy notepad: the fountain-pen **circle** doodled on a to-do list (her halo), the letterhead (her wings). | — |
| **Malice = refusal** | Strong. He is the *"One more hour. You've got this. Who needs sleep?"* voice, born from a struck **match** from a restaurant matchbook in the desk drawer (the employee does not smoke; they light it to stay awake and watch it burn). | **Fix 1:** the match must not read as glamorising staying up. Malice is charming *and wrong*: in the prologue his last line before the collapse is cut off mid-word. The player feels that. |
| **The Anomaly = the decision** | Strong. The thing the employee never got to make: stop, or go on. | — |
| **The Usher stays kind** | Holds. He is the guard who finds them and is gentle about it. | **Fix 2:** he must **never** appear to cause the collapse. In the prologue he arrives *after* it, and his first line is help. |
| **Fragments 001–006** | All already fit (soap corridor, humming, the clock of fours, the upside-down room, ticket 47, the polite man at the door). Later fragments can now be concrete: the desk, the email thread, the matchbook, the card from a parent. | — |
| **Moth** (doc 03: "child-height", a childhood lullaby) | Fits as the employee's own childhood memory of being sung to sleep. | **Fix 3:** keep Moth a memory, never in peril, never harmed, never in a scene of violence. |
| **Ending: WAKE** | Becomes literal and humane: a hospital ceiling, a monitor, someone's hand, and the employee choosing a different life. | Bright, painful, hopeful. It must not be "back to work". |
| **Ending: SLEEP** | Gentle: the guard's torch turning off; *"Noted. Thank you."* | **Fix 4:** this must read as *peace*, never as an endorsement of not waking. Malice's silence and a single line from the person holding their hand ("We're here.") keep it bittersweet, not aspirational. |
| **Ending: REWRITE** | The employee becomes the new Usher: the one who tells the next all-nighter *"No hurry. Go home."* A kinder rule for the world. | Strong. It gives the theme a constructive answer. |
| **Twist B** (previous Anomalies) | Fits: the other all-nighters, the colleague in 14B, Dunmore. | — |

**A better fit I considered:** the employee as **the Usher's previous case**, with the player being someone else. I rejected it: it breaks the Anomaly = decision idea and makes the endings about a stranger. Your reading is the right one.

**One risk to keep in mind:** overwork is a real-world harm. The prologue treats it as tragedy and horror, never as a joke on the person, and never as admirable.
- The humour is aimed at the **office** (the emails, the posters, the printer).
- It is never aimed at the employee's exhaustion.

---

## 2. How to present it: three options

### Option 1: an in-engine manga / comic-panel sequence

**How it looks:**
- Black-and-white ink pages with halftone and screentone, a little red only for warm threats and the white-gold of the glyphs.
- Panels slide in on a page; the camera pans and zooms inside a panel; layers move with parallax.
- Lettered balloons and captions; sound-effect lettering ("KA-CHUNK", "tik tik tik"); real sound under it.

**How it is made:**
- Every panel is a small **3D scene** (an office set built in Blender by script, like the Waiting Room) rendered through the **ink/paper grade** we already have.
- On top: a new **comic shader pass** (thicker contour lines, halftone shading, panel paper texture) and a `PanelSequence` player (page layouts, camera keys, lettering, timing, skip).

**What I can build:**
- the system;
- page layouts, camera moves and parallax;
- lettering, balloons and sound effects;
- the office set and props (desk, monitor, chair, printer, vending machine, posters, clock, lift, stairwell);
- figures posed from our existing rig.

**What I cannot do:** hand-draw manga art. Faces, expressive hands and close-up emotion are where hand-drawn manga shines and 3D-through-shader looks stiff.

**Mitigation:** the script is written so the employee's face is **never shown** (back views, hands, the screen, reflections with the ticket-face). That is true to the game and plays to what renders well.

**What you supply:** nothing required. Optionally, an illustrator for 3–5 **key panels** (listed in §4), at any time later. The system takes a drawn PNG per layer as a drop-in replacement.

**Cost:** about 4–6 days (shader pass, player, set, 16 panels, audio, tests).

**Risk:** low to medium. The look is the same pipeline as the game. The risk is panels that read "3D with a filter"; heavy screentone, tight crops and lettering reduce it.

### Option 2: a short in-engine 3D cinematic

**How it looks:** a continuous camera through the office at night, in the game's look, with animated characters, then the collapse and the hand-off.

**Cost:** about 8–12 days. It needs real animation (walking, sitting, typing, collapsing), facial performance we don't have, and long takes where stiffness shows.

**Risk:** high. My clips are key poses; in a continuous cinematic they would look amateur, which is exactly what you asked me to be honest about.

**What you supply:** nothing required, but it would really need an animator.

### Option 3: hybrid (RECOMMENDED)

**How it looks:**
- A **manga-style prologue** (Option 1's system), about 2.5 minutes and 16 panels, played once before the first run, skippable, and replayable from the Counter and the Esc menu.
- The **same panel system** then replaces the placeholder memory-fragment cards on the Seated screen: each fragment becomes **one or two comic panels** with Azrael's or Malice's caption.
- So the backstory keeps paying off in play, in the same visual language.

**Why I recommend it:**
- One system, two uses.
- It is the cheapest way to make the fragments look finished.
- Panels hide what 3D-through-shader does badly (motion, faces).
- An illustrator can replace any panel later without code changes.

**Cost:** Option 1 plus about 1–2 days for the fragment integration (40 fragments at one or two panels each come over time; the first 6 ship with the prologue).

**Risk:** low.

---

## 3. The prologue script: "THE NIGHT SHIFT" (16 panels, about 2:30)

**How to read this:**
- Each block below is one panel or shot. **Camera** is the motion within the panel.
- **SFX** is lettered sound; **Audio** is what you hear.
- Captions are the employee's thoughts, in a plain typewriter face.
- Balloons are other voices.
- Each panel holds for about 7–11 s, or until you press a key (Space advances; Esc skips).

**Visual language:**
- The world is cool: paper, ink, grey-green.
- **Warm = threat** (only in the escalation).
- **White-gold** = the glyph and the guard's torch.
- **`( )`** appears as eyelids, as the closing brackets of an email, as the clock's hands.

### PAGE 1: BEGINNING (the office is just an office)

**1. Wide.**
- **Panel:** An open-plan floor at night. One desk lamp on, in a sea of dark desks. A wall clock: **23:58**.
- **Camera:** a slow push in from the dark toward the lit desk.
- **Caption:** *Everyone said goodnight at six. Someone said "you're a star".*
- **Audio:** HVAC hum; a fluorescent tube buzzing; far away, a lift settling.

**2. Close: the monitor.**
- **Panel:** An email:
  > **RE: RE: RE: FW: URGENT** "Just need this before 9! No pressure :) ( ) "
- **Camera:** a pan down the thread; each reply's signature is the same smiley.
- **Caption:** *No pressure.*
- **SFX:** tik tik tik (typing).

**3. Insert: the desk.**
- **Panel:** Hands only (cream cuffs, a smudged badge on a lanyard: **No. 04_7**). A notepad with a to-do list. On it, a fountain-pen **circle**, doodled over and over and never closed.
- **Camera:** a slow drift across the circle.
- **Caption:** *List. Tick. List.*
- **FIRST HINT OF AZRAEL:** the circle. No dialogue yet.

**4. Wide: the posters.**
- **Panel:** A motivational poster: **THERE IS NO "I" IN OVERTIME.** Another: **SMILE! THE CLIENT CAN HEAR IT.**
- **Camera:** a pan from one poster to the next.
- **Audio:** a vending machine compressor kicks in.
- **Humour beat.**

### PAGE 2: THE OFFICE GOES WRONG (escalation, part one)

**5. The vending machine.**
- **Panel:** A coin goes in; the coil turns; nothing falls. The display reads `SOLD OUT`. The coin comes back **cold**. The glass reflects the employee as a figure with a **blank ticket for a face**.
- **Camera:** a push on the reflection.
- **Caption:** *Cold. Why is it cold.*
- **SFX:** whirr... clunk.

**6. The clock.**
- **Panel:** Wide. The wall clock reads **4:44**. Next to it, a second clock, then a third, and every clock in the office reads 4:44.
- **Camera:** a slow pull back reveals more clocks.
- **Caption:** *It has been 4:44 for a while.*
- **Audio:** the hum drops out. Silence (the gore-chaos "silence drop", used here first).

**7. The printer.**
- **Panel:** The printer feeds page after page. Each one says `PLEASE REMAIN SEATED.` The pile spills to the floor.
- **Camera:** parallax: the falling sheets on a near layer, the printer behind.
- **SFX:** ka-CHUNK ka-CHUNK ka-CHUNK.
- **Caption:** *I didn't print that.*
- **Humour turning to dread.**

**8. The desks.**
- **Panel:** The dark desks. In every chair a colleague-shape sits facing its screen: **too still**, faces turned slightly away. One wears a bib with the number **47**.
- **Camera:** a slow pan along the row.
- **Caption:** *Everyone went home at six.*
- **Settings:**
  - **Disturbing ON:** one of them has an arm too long, resting on the next desk.
  - **Disturbing OFF:** they are only still.

### PAGE 3: ESCALATION, PART TWO (warm enters)

**9. The email again.**
- **Panel:** New mail, no sender:
  > **RE: you** "We're all so proud of you for staying. Please remain seated. ( )"
- **Camera:** a push on the brackets, which become **closing eyelids**.
- **Audio:** a three-note chime, the Now-Serving chime the player will learn in the run.

**10. The board.**
- **Panel:** Above the lifts, the floor-number display has become a **NOW SERVING** board. It counts: 0444... 0445... 0446...
- **Camera:** a tilt up to the board.
- **SFX:** ding.
- **Caption:** *That's my number.*

**11. The match.**
- **Panel:** The drawer: a restaurant matchbook. A match **strikes**: the first warm colour in the prologue. The flame has a **face** that flares into a grin.
- **Camera:** a close insert; the flame flickers (the 2D layer animates).
- **FIRST APPEARANCE OF MALICE.**
  - **MALICE (balloon, flame-shaped):** *"One more hour, champ. Who needs sleep?"*
- **Caption:** *Who said that.*

**12. The notepad answers.**
- **Panel:** The circle on the notepad **closes** for the first time. The paper folds itself up into a small ash-white figure with letterhead wings.
- **Camera:** a still, then a tiny push.
- **FIRST APPEARANCE OF AZRAEL.**
  - **AZRAEL (balloon, ruled):** *"Noted. Go home. Lie down."*
  - **MALICE:** *"Don't listen to the stationery."*
- **Humour beat; the argument that becomes the game.**

### PAGE 4: THE NIGHT ENDS (the collapse, and the hand-off)

**13. The head goes down.**
- **Panel:** Side view: the employee's head on the folded arms on the desk. The screen still lit. The clock: **4:47**.
- **Camera:** none. A long hold. (This is the one still panel.)
- **Caption:** *One minute. Just one.*
- **MALICE (smaller, fading):** *"Hey. Hey, champ, don't—"* (cut off mid-word: fix 1)
- **Audio:** everything slows; the HVAC hum detunes half a step flat (the Usher's hum).
- **Settings:** no blood, no injury, at any setting. It is a person asleep at a desk. That is the horror.

**14. The torch.**
- **Panel:** Far down the dark floor, a **white-gold torch beam** sweeps between the desks. A tall, stooped silhouette, keys at the belt.
- **Camera:** the beam crosses the panel (an animated light layer).
- **SFX:** jingle... jingle.
- **Audio:** carpet-muffled footsteps.

**15. The guard.**
- **Panel:** Close, low angle: white gloves, the torch, a kind voice. We never see his face: the torch is where his face would be.
- **Camera:** a slow push on the glove reaching down.
- **THE GUARD (balloon, small, polite):** *"Hello. Hello, can you hear me? It's alright. There's no hurry. I'll call someone."*
- **Then (caption, from far away):** *There was a hurry.* (fragment 006's line, now earned)
- **Kindness first: fix 2.**

**16. The hand-off.**
- **Panel:** The camera falls *into* the desk. The carpet tiles become the Waiting Room's carpet. The desk-lamp light becomes a troffer. The Now-Serving board reads **0447**.
- **Camera:** a continuous zoom through a panel border into the **3D first-person view** of the run start, where the in-game title card appears. Azrael and Malice are already on the shoulders.
- **MALICE:** *"Ladies, gentlemen, Boss. Run."*
- **AZRAEL:** *"There are no ladies here."*
  (These are the existing run-start lines, so the first run continues the prologue's last beat.)
- **Audio:** the first breath; the run music fades in.

**Running time:** 16 panels × about 9 s average ≈ 2:25, plus lettering reveals ≈ **2:30**.

### Settings in the prologue

| Setting | Panel | Effect |
|---|---|---|
| **Disturbing imagery OFF** | 8 | The figures are only still: no long arm. |
| | 5 | The reflection's ticket-face becomes a plain blur. |
| | 9 | The eyelid transition is a simple cut. |
| **Brutality** | all | There is no gore in the prologue at any setting. |
| **Comfort** | 14 | The beam sweep is slower and dimmer. |

There are no strobes anywhere.

---

## 4. Panels where an illustrator would help (optional)

Rendered from 3D, these five panels are the weakest:
- **3:** hands and a doodle: drawn hands read far better.
- **11–12:** Malice's flame face and Azrael folding up. The 3D versions use the in-game figures; a drawn version would be more expressive.
- **13:** the head on the desk. The emotional centre; a drawn panel would be stronger.
- **15:** the gloved hand reaching down.

The system takes PNG layers per panel. An illustrator would supply 2–4 layers per panel at 2048 px, in black, white and grey, with spot colour as a separate layer.

---

## 5. The backstory in play (it has to pay off)

**Echoes in the run** (data-driven, added to the Dread dressing and the fragments):
- **The desk:** a lit desk with a notepad (the unclosed circle) appears once per zone at the side of a breather chunk. In the Staff Corridor secret route (doc 19), it is the employee's own desk.
- **The clock:**
  - Wall clocks in the run read 4:44.
  - In the chunk where the Usher reaches you, they read **4:47**.
  - After a WAKE ending they read the right time.
- **The email thread:** some of the self-rewriting signs (gore-chaos) become email subjects: `RE: RE: URGENT`, `RE: you`, `Please remain seated ( )`.
- **The wristband number:** the Anomaly's wristband, the Now-Serving PA (it already calls "your number") and the patient wearing your number all use **0447** (it is currently 400 + run count). The ticket in fragment 005 stays **47**.
- **The matchbook:** in a quiet moment, Malice flares and says *"Remember the matchbook?"* (once, after the prologue).
- **The posters:** `THERE IS NO "I" IN OVERTIME` appears on Waiting Room walls, slightly wrong each time.

**Fragments rendered as panels:**
- f_001–f_006 become one or two panels each.
- New fragments, in story order, at the same unlock milestones:
  - f_007 **THE EMAIL THREAD**
  - f_008 **THE MATCHBOOK**
  - f_009 **THE GUARD'S ROUND**
  - f_010 **A CARD FROM HOME** (*"Don't work too hard, love." The humming woman of fragment 002.*)
  - f_011 **THE LIFT THAT ONLY GOES DOWN**
  - f_012 **YOUR COAT ON THE CHAIR**

**Replay:** the prologue can be replayed from **the Counter** ("Mr. Dunmore: *Form 0. The night in question. Please do not read it.*") and from the **Esc menu**.

---

## 6. Build plan (after your approval)

| Stage | Tag | Contents |
|---|---|---|
| story-1 | `story-1` | `PanelSequence` player (data: `config/prologue.json`); comic shader pass; lettering and balloons; skip, replay and settings; tests: timing, skip, replay entry points, settings variants. |
| story-2 | `story-2` | The office set (Blender script); the 16 panels; audio cues (procedural, as the rest); the hand-off into the run. |
| story-3 | `story-3` | Fragments as panels (f_001–f_012); echoes in the run (desk, clocks, email signs, 0447, posters); tests. |
