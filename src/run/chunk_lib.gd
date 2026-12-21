class_name ChunkLib
extends RefCounted
## The Waiting Room greybox chunks (M1a). Each is 48 m: entry (z=0) -> exit (z=-48).
## Rules every chunk obeys (the Director/validator in M4 will enforce): first 6 m and last 4 m are
## clear full-width floor; every hazard has a route in `route`; threats register for the chaos check.

const LEN := 48.0

const IDS := ["vault_row", "shutter_row", "wallrun_pit", "double_gap", "ambush_lane", "wet_shutters",
	"crawler_drop", "whistle_line", "bell_lane", "mattress_gap", "pew_maze", "coat_rail", "turnstiles", "quiet_hall",
	"beam_hall", "beam_pews", "number_fork", "form_hall", "door_fork", "staff_corridor"]

## M4 Director metadata. heat 0 = breather (quiet window for dialogue, safe place to rebase the origin), 3 = hardest.
## skill = the main thing the chunk asks of you (the Director never deals the same skill three times in a row).
## variants = how many enemy/layout variants the chunk has (built via ChunkBuilder.variant).
const META := {
	"vault_row": {"heat": 1, "skill": "vault", "variants": 2}, "pew_maze": {"heat": 1, "skill": "weave", "variants": 2},
	"coat_rail": {"heat": 1, "skill": "slide", "variants": 1}, "double_gap": {"heat": 1, "skill": "gap", "variants": 1},
	"shutter_row": {"heat": 2, "skill": "slide", "variants": 2}, "wallrun_pit": {"heat": 2, "skill": "wallrun", "variants": 1},
	"ambush_lane": {"heat": 2, "skill": "fight", "variants": 2}, "wet_shutters": {"heat": 2, "skill": "slide", "variants": 1},
	"mattress_gap": {"heat": 2, "skill": "gap", "variants": 1}, "bell_lane": {"heat": 2, "skill": "fight", "variants": 1},
	"crawler_drop": {"heat": 3, "skill": "fight", "variants": 2}, "whistle_line": {"heat": 3, "skill": "fight", "variants": 1},
	"turnstiles": {"heat": 3, "skill": "vault", "variants": 1}, "quiet_hall": {"heat": 0, "skill": "rest", "variants": 1},
	"rewrite_hall": {"heat": 1, "skill": "rewrite", "variants": 1}, "records_threshold": {"heat": 0, "skill": "rest", "variants": 1},
	# variety (doc 19): mechanic chunks. Data and teach/twist gating in config/mechanics.json (Mechanics); they host no events
	"beam_hall": {"heat": 2, "skill": "beam", "variants": 3, "mechanic": "beam"}, "beam_pews": {"heat": 3, "skill": "beam", "variants": 1, "mechanic": "beam"},
	"number_fork": {"heat": 2, "skill": "lanes", "variants": 3, "mechanic": "lanes"},
	"form_hall": {"heat": 1, "skill": "forms", "variants": 3, "mechanic": "forms"},
	"door_fork": {"heat": 1, "skill": "doors", "variants": 2, "mechanic": "doors"},
	"staff_corridor": {"heat": 1, "skill": "staff", "variants": 1, "mechanic": "staff"},
}


## M3: chunks that also work upside down (built in a holder rolled 180 deg about the run axis). Crawlers, Whistle-Blowers,
## wet floors, bells and mattresses still assume a floor below them, so those chunks only appear the right way up.
const FLIP_OK := ["vault_row", "shutter_row", "wallrun_pit", "double_gap", "ambush_lane", "quiet_hall", "beam_hall", "beam_pews", "number_fork", "form_hall", "door_fork", "staff_corridor"]
const GLYPH_IDS := ["rewrite_hall"]
## height of the walkable surface in a flipped chunk: the glyph chunk's LOW ceiling, so a flip is a 3 m fall, not a 7 m one
const FLIP_F := 3.2


static func build(id: String, parent: Node3D, mirror: float, variant := 0, ctx := {}) -> ChunkBuilder:
	var c := ChunkBuilder.new(parent, LEN, mirror)
	c.variant = variant
	c.id = id
	c.ctx = ctx
	match id:
		"vault_row": _vault_row(c)
		"shutter_row": _shutter_row(c)
		"wallrun_pit": _wallrun_pit(c)
		"double_gap": _double_gap(c)
		"ambush_lane": _ambush_lane(c)
		"wet_shutters": _wet_shutters(c)
		"crawler_drop": _crawler_drop(c)
		"whistle_line": _whistle_line(c)
		"bell_lane": _bell_lane(c)
		"mattress_gap": _mattress_gap(c)
		"start": _start(c)
		"rewrite_hall": _rewrite_hall(c)
		"pew_maze": _pew_maze(c)
		"coat_rail": _coat_rail(c)
		"turnstiles": _turnstiles(c)
		"quiet_hall": _quiet_hall(c)
		"records_threshold": _records_threshold(c)
		"beam_hall", "beam_pews": _beam(c)
		"number_fork": _number_fork(c)
		"form_hall": _form_hall(c)
		"door_fork": _door_fork(c)
		"staff_corridor": _staff_corridor(c)
	c.lights()
	return c


## THE GLYPH CHUNK. First half: ordinary corridor with one easy vault. The glyph floats at z=-18, beside the lane.
## The whole chunk has a LOW ceiling (3.2 m, FLIP_F) that is walkable: striking the glyph lifts you about 1.4 m onto it
## instead of across a 7 m room. The glyph only arms once you are inside (under the low ceiling). Nothing after it is a threat
## in either state (doc 02 2.6: no hazard within 1 s of a glyph). The next chunk is built for whichever state you chose.
static func _rewrite_hall(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -LEN)
	c.walls([], false)
	c.box(Vector3(0, FLIP_F + 0.5, -LEN * 0.5), Vector3(ChunkBuilder.HALF_W * 2.0 + 2.0, 1.0, LEN), "ceiling")
	# entry header: the previous chunk is 7 m tall, this one is low all the way through
	c.box(Vector3(0, (FLIP_F + 8.0) * 0.5 + 0.5, -0.15), Vector3(ChunkBuilder.HALF_W * 2.0, 8.0 - FLIP_F, 0.3), "wall", false, false)
	c.box(Vector3(0, -2.75, -0.15), Vector3(ChunkBuilder.HALF_W * 2.0, 3.5, 0.3), "wall", false, false)
	# bulkheads at the exit: the next chunk may be built for either state, so close off whatever lies outside this passage
	c.box(Vector3(0, -2.75, -LEN + 0.2), Vector3(ChunkBuilder.HALF_W * 2.0, 3.5, 0.4), "wall", false, false)
	c.box(Vector3(0, (FLIP_F + 1.0 + 8.0) * 0.5, -LEN + 0.2), Vector3(ChunkBuilder.HALF_W * 2.0, 8.0 - FLIP_F - 1.0, 0.4), "wall", false, false)
	for z in [-8.0, -24.0, -40.0]:
		c.box(Vector3(0, FLIP_F - 0.05, z), Vector3(3.0, 0.1, 1.4), "light", false, false)
	c.bench(-6.0, -6.0, -1.0)
	c.step(-6.0, 2.5, "none")
	var g := RuleGlyph.new()
	g.position = Vector3(c.mx(2.4), 1.9, -18.0)
	g.arm_z = -2.0                         # it only listens once you are inside this chunk (under the low ceiling)
	c.root.add_child(g)
	c.glyph = g
	# the GHOST of the next state: the strip of low ceiling you would land on, lit in the next state's colour
	for x in [-1.2, 1.2]:
		var s := c.box(Vector3(x, FLIP_F - 0.02, -30.0), Vector3(0.25, 0.04, 34.0), "marker", false, false)
		g.ghosts.append(s)
	c.step(-18.0, 1.4, "glyph")
	c.threat(-18.0, "glyph", 1.0)
	c.sign("REALITY IS BEING REVISED.\nPLEASE MIND THE CEILING.", Vector3(-5.9, 3.0, -10.0), 90.0, 0.016, Color(0.75, 1.0, 0.9))


## M4. Half-width benches alternate sides: you WEAVE (no jump needed), or jump them if you hold the lane.
## THE BEAM PASS (doc 19 2.1), built from config/mechanics.json: beams from doorways, optional wet floor or pews.
## Beams are threats with a "beam" route step (the bot reads the BeamPass itself to thread the dark part).
static func _beam(c: ChunkBuilder) -> void:
	var vs := Mechanics.variants(c.id)
	var v: Dictionary = vs[clampi(c.variant, 0, vs.size() - 1)] if not vs.is_empty() else {}
	c.floor_seg(0.0, -LEN)
	c.walls()
	for b: Dictionary in v.get("beams", []):
		c.beam(float(b.z), float(b.side), float(b.get("period_k", 1.0)), float(b.get("phase", 0.0)))
	if v.has("wet"):
		var w: Array = v.wet
		c.wet(float(w[0]), float(w[1]), -ChunkBuilder.HALF_W, ChunkBuilder.HALF_W)
		c.threat(float(w[0]), "wet", 1.0, absf(float(w[1]) - float(w[0])))
		c.step(float(w[0]) + 0.5, 0.0, "beam_wet", {"until": float(w[1])})
	var left := true
	for z: Variant in v.get("pews", []):
		c.bench(float(z), -6.0 if left else 0.5, -0.5 if left else 6.0)
		c.step(float(z) + 2.5, 3.2 if left else -3.2, "none")
		left = not left
	c.window(-40.0, -1.0)
	if v.has("sign"):
		c.sign(String(v.sign), Vector3(5.9, 3.0, -8.0), -90.0, 0.015, Color(1.0, 0.95, 0.8))


## NOW SERVING LANES (doc 19 2.2): a three-lane fork. Dividers from z -16 to -40; the called lane is clear, the others
## are a queue (two benches each). c.ctx may carry "rng" and "memory_number" (the Director's).
static func _number_fork(c: ChunkBuilder) -> void:
	var vs := Mechanics.variants(c.id)
	var v: Dictionary = vs[clampi(c.variant, 0, vs.size() - 1)] if not vs.is_empty() else {}
	var cfg := NumberLanes.load_cfg()
	var rng: RandomNumberGenerator = c.ctx.get("rng", RandomNumberGenerator.new())
	c.floor_seg(0.0, -LEN)
	c.walls()
	var nl := NumberLanes.new()
	nl.memory = v.get("memory", false)
	var xs: Array = cfg.lanes_x
	for x: Variant in xs:
		nl.lanes_x.append(c.mx(float(x)))
	while nl.numbers.size() < xs.size():
		var n := NumberLanes.make_number(rng)
		if not nl.numbers.has(n) and n != NumberLanes.YOURS:
			nl.numbers.append(n)
	nl.called = rng.randi() % xs.size()
	if nl.memory and String(c.ctx.get("memory_number", "")) != "":
		nl.numbers[nl.called] = String(c.ctx.memory_number)
	if v.get("yours", false):
		nl.yours = (nl.called + 1 + rng.randi() % (xs.size() - 1)) % xs.size()
		nl.numbers[nl.yours] = NumberLanes.YOURS
	c.root.add_child(nl)
	c.lanes = nl
	for sx in [-2.0, 2.0]:
		c.box(Vector3(sx, 1.2, -28.0), Vector3(0.3, 2.4, 24.0), "wall")
	c.threat(-15.0, "fork", 1.5)
	c.step(-12.0, float(xs[nl.called]), "lane")
	c.step(-28.0, float(xs[nl.called]), "none")
	for i in xs.size():
		if i == nl.called:
			continue
		var lx := float(xs[i])
		c.box(Vector3(lx, 0.45, -23.0), Vector3(3.4, 0.9, 1.2), "hazard")
		c.box(Vector3(lx, 0.45, -33.0), Vector3(3.4, 0.9, 1.2), "hazard")
	c.threat(-23.0, "queue_bench", 0.5)
	c.threat(-33.0, "queue_bench", 0.5)
	c.window(-44.0, 1.0)


## STAMP THE FORM (doc 19 2.4): one or two lecterns beside the lane, halfway down a plain hall (forms: config/mechanics.json)
static func _form_hall(c: ChunkBuilder) -> void:
	var vs := Mechanics.variants(c.id)
	var v: Dictionary = vs[clampi(c.variant, 0, vs.size() - 1)] if not vs.is_empty() else {}
	var rng: RandomNumberGenerator = c.ctx.get("rng", RandomNumberGenerator.new())
	c.floor_seg(0.0, -LEN)
	c.walls()
	var pool: Array = FormLectern.RULES.duplicate()
	var fs: Array = v.get("forms", ["shutters"])
	var xs: Array = v.get("x", [2.6])
	for i in fs.size():
		var f := String(fs[i])
		if f == "random":
			f = pool[rng.randi() % pool.size()]
			pool.erase(f)
		c.lectern(-24.0, float(xs[i]), f)
	c.bench(-38.0, -6.0, -1.5)
	c.step(-38.0, 2.5, "jump")
	c.window(-14.0, -1.0)
	c.sign("ALL FORMS MUST BE STAMPED.\nTHANK YOU.", Vector3(-5.9, 3.0, -6.0), 90.0, 0.015, Color(1.0, 0.95, 0.8))


## TWO DOORS (doc 19 2.3): a divider from the decision line splits the hall; each lane ends in a door. Azrael's lane is
## the left one (before mirroring). Nothing past it is built until you choose (RunLevel.waiting_doors).
static func _door_fork(c: ChunkBuilder) -> void:
	var vs := Mechanics.variants(c.id)
	var v: Dictionary = vs[clampi(c.variant, 0, vs.size() - 1)] if not vs.is_empty() else {}
	c.floor_seg(0.0, -LEN)
	c.walls()
	var df := DoorFork.new()
	df.decide_z = -24.0
	df.door_z = -42.0
	df.azrael_side = signf(c.mx(-1.0))
	df.rewrite = v.get("rewrite", false)
	c.root.add_child(df)
	c.doors = df
	c.box(Vector3(0, 1.3, -33.0), Vector3(0.4, 2.6, 18.0), "wall")
	c.threat(-24.0, "doors", 1.0)
	c.step(-22.0, -3.2, "door")          # (the bot's default: Azrael's lane; tests pick either)
	c.step(-36.0, -3.2, "none")
	c.window(-12.0, 1.0)


## THE STAFF CORRIDOR (doc 19 2.5): a quiet main hall (one bench) and, behind its right-hand wall (before mirroring),
## a narrow service corridor x 7..10 with a low ceiling: entry opening z -8..-16 (closed by the panel until broken),
## the employee's desk, a 0.9 m maintenance trench under a wall-runnable (violet) outer wall, exit z -36..-46.
static func _staff_corridor(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -LEN)
	c.box(Vector3(-6.5, 3.0, -24.0), Vector3(1.0, 10.0, LEN), "wall")
	for seg: Vector2 in [Vector2(0.0, -8.0), Vector2(-16.0, -36.0), Vector2(-46.0, -LEN)]:
		c.box(Vector3(6.5, 3.0, (seg.x + seg.y) * 0.5), Vector3(1.0, 10.0, absf(seg.y - seg.x)), "wall")
	for seg: Vector2 in [Vector2(-8.0, -16.0), Vector2(-36.0, -46.0)]:
		c.box(Vector3(6.5, 6.1, (seg.x + seg.y) * 0.5), Vector3(1.0, 3.8, absf(seg.y - seg.x)), "wall")     # lintels
	c.box(Vector3(0, ChunkBuilder.CEIL_Y + 0.5, -LEN * 0.5), Vector3(ChunkBuilder.HALF_W * 2.0 + 2.0, 1.0, LEN), "ceiling")
	# the service corridor
	for seg: Vector2 in [Vector2(-6.0, -26.0), Vector2(-32.0, -46.5)]:
		c.box(Vector3(8.0, -0.5, (seg.x + seg.y) * 0.5), Vector3(4.0, 1.0, absf(seg.y - seg.x)), "carpet")
	c.box(Vector3(8.0, -1.4, -29.0), Vector3(4.0, 1.0, 6.0), "trim")                     # the trench's grate floor (0.9 m down)
	# ...and a ramp out at its far end (missing the jump costs time, never a stall)
	var th := atan2(0.9, 2.4)
	var nrm := Vector3(0, cos(th), sin(th))
	LevelBuilder.box(c.root, Vector3(c.mx(8.0), -0.45, -30.8) - nrm * 0.2, Vector3(4.0, 0.4, 2.6), "trim", false, Basis(Vector3.RIGHT, th), true)
	for seg: Vector2 in [Vector2(-5.5, -23.0), Vector2(-35.0, -47.0)]:
		c.box(Vector3(10.5, 1.9, (seg.x + seg.y) * 0.5), Vector3(1.0, 5.0, absf(seg.y - seg.x)), "wall")
	c.box(Vector3(10.5, 1.9, -29.0), Vector3(1.0, 5.0, 12.0), "wallrun", true)            # wall-run past the trench
	c.box(Vector3(8.5, 4.45, -26.0), Vector3(5.0, 0.5, 41.5), "ceiling")
	c.box(Vector3(8.5, 2.1, -5.75), Vector3(5.0, 4.2, 0.5), "wall")
	c.box(Vector3(8.5, 2.1, -46.75), Vector3(5.0, 4.2, 0.5), "wall")
	for z in [-12.0, -28.0, -41.0]:
		c.box(Vector3(8.5, 4.17, z), Vector3(1.2, 0.06, 2.0), "light", false, false)
	var sc := StaffCorridor.new()
	sc.side = signf(c.mx(1.0))
	c.root.add_child(sc)
	c.staff = sc
	# the main hall: quiet, one bench
	c.bench(-30.0, -6.0, 1.0)
	c.step(-30.0, 3.5, "jump")
	c.threat(-12.0, "staff", 0.5)
	c.step(-12.0, 0.0, "none")
	c.window(-40.0, -1.0)


static func _pew_maze(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -LEN)
	c.walls()
	var zs := [-10.0, -18.0, -26.0, -34.0] if c.variant == 0 else [-10.0, -16.0, -22.0, -28.0, -34.0]
	for i in zs.size():
		var left := i % 2 == 0
		c.bench(zs[i], -6.0 if left else 0.5, -0.5 if left else 6.0)
		c.step(zs[i] + 2.5, 3.2 if left else -3.2, "none")
	c.window(-40.0, 1.0)
	c.sign("PLEASE DO NOT\nSTAND IN THE AISLE.", Vector3(-5.9, 3.0, -4.0), 90.0, 0.015)


## M4. A coat rail at chest height across the hall, twice: slide under it.
static func _coat_rail(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -LEN)
	c.walls()
	for z in [-16.0, -32.0]:
		c.box(Vector3(0, 1.55, z), Vector3(ChunkBuilder.HALF_W * 2.0, 0.7, 0.5), "hazard")        # bottom at 1.2 m: standing hits it, sliding passes
		c.threat(z, "rail", 1.0)
		c.step(z, 0.0, "slide")
	c.bench(-42.0, 1.0, 6.0)
	c.step(-42.0, -3.5, "jump")
	c.sign("COATS MAY NOT BE LEFT\nUNATTENDED.", Vector3(5.9, 3.0, -8.0), -90.0, 0.015)


## M4 (heat 3). Turnstiles: two low shutters with a bench between them and a Queue Jumper behind the last.
static func _turnstiles(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -LEN)
	c.walls()
	c.shutter(-12.0, false, 0.0)
	c.bench(-22.0, -6.0, 6.0)
	c.shutter(-32.0, false, 0.6)
	c.step(-12.0, 0.0, "jump")
	c.step(-22.0, 0.0, "jump")
	c.step(-32.0, 0.0, "jump")
	c.queue_jumper(-40.0, -5.5, 18.0)
	c.sign("ONE AT A TIME.", Vector3(5.9, 3.2, -6.0), -90.0, 0.018, Color(1.0, 0.7, 0.4))


## M4 breather: nothing to do but run. The Director uses it to breathe, the dialogue to talk, the engine to rebase.
static func _quiet_hall(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -LEN)
	c.walls()
	c.window(-14.0, 1.0)
	c.window(-30.0, -1.0)
	c.sign("YOU ARE DOING VERY WELL.\nPLEASE KEEP GOING.", Vector3(-5.9, 3.0, -22.0), 90.0, 0.016, Color(0.85, 0.95, 0.85))
	c.quiet = [6.0, 44.0]


## M4 zone threshold STUB: the end of the Waiting Room. Later zones attach here; for now it is a doorway and a sign.
static func _records_threshold(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -LEN)
	c.walls()
	for x in [-4.0, 4.0]:
		c.box(Vector3(x, 3.5, -24.0), Vector3(4.0, 7.0, 0.6), "wall")
	c.box(Vector3(0, 6.0, -24.0), Vector3(4.0, 2.0, 0.6), "wall")
	c.sign("RECORDS DEPARTMENT\n(CLOSED FOR REFURBISHMENT)", Vector3(0, 5.2, -23.6), 0.0, 0.02, Color(1.0, 0.9, 0.6))
	c.step(-24.0, 0.0, "none")
	c.quiet = [6.0, 44.0]


static func _start(c: ChunkBuilder) -> void:
	c.length = 30.0
	c.floor_seg(0.0, -30.0)
	c.walls()
	c.window(-18.0, 1.0)
	c.sign("NOW SERVING\n    0000", Vector3(0, 4.5, -29.0), 0.0, 0.05)
	c.sign("PLEASE TAKE A NUMBER.\nPLEASE TAKE ANOTHER.", Vector3(-5.9, 3.2, -12.0), 90.0, 0.018)


static func _vault_row(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -LEN)
	c.walls()
	c.bench(-12.0, -6.0, 1.0)
	c.bench(-24.0, -1.0, 6.0)
	c.bench(-36.0, -6.0, 1.5)
	if c.variant == 1:
		c.queue_jumper(-30.0, 5.5, 20.0)      # enemy variant: someone is waiting behind the last row
	c.step(-12.0, 3.5, "jump")
	c.step(-24.0, -3.5, "jump")
	c.step(-36.0, 3.5, "jump")
	c.window(-30.0, 1.0)
	c.sign("STAFF WELCOME.\nSTAFF, YOU ARE LATE.", Vector3(-5.9, 3.0, -20.0), 90.0, 0.016)


static func _shutter_row(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -LEN)
	c.walls()
	c.shutter(-12.0, true, 0.0)
	c.shutter(-25.0, false, 0.5)
	c.shutter(-38.0, true, 1.0 if c.variant == 0 else 0.3)     # variant: the last one is out of phase
	c.step(-12.0, 0.0, "slide")
	c.step(-25.0, 0.0, "jump")
	c.step(-38.0, 0.0, "slide")
	c.sign("SLIDE UNDER THE HIGH ONES\nJUMP THE LOW ONES", Vector3(5.9, 3.0, -6.0), -90.0, 0.014, Color(1.0, 0.7, 0.4))


static func _wallrun_pit(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -14.0)
	c.floor_seg(-30.0, -LEN)
	c.pit(-14.0, -30.0)
	c.walls([[-10.0, -34.0]])      # violet wall-run stretch over and around the pit
	c.threat(-14.0, "pit", 2.0, 16.0)
	c.step(-13.2, 0.0, "gap", {"len": 16.0})
	c.bench(-42.0, -6.0, 1.0)
	c.step(-42.0, 3.5, "jump")
	c.sign("WALL-RUN (violet)", Vector3(-5.9, 3.2, -8.0), 90.0, 0.016, Color(0.75, 0.55, 1.0))


static func _double_gap(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -12.0)
	c.floor_seg(-18.0, -30.0)
	c.floor_seg(-39.0, -LEN)
	c.pit(-12.0, -18.0)
	c.pit(-30.0, -39.0)
	c.walls()
	c.window(-24.0, 1.0)
	c.threat(-12.0, "pit", 2.0, 6.0)
	c.threat(-30.0, "pit", 2.0, 9.0)
	c.step(-11.4, 0.0, "gap", {"len": 6.0})
	c.step(-29.4, 0.0, "gap", {"len": 9.0})


static func _ambush_lane(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -LEN)
	c.walls()
	# cover rows against the side walls: Queue Jumpers wait in the 1 m gap behind them
	c.box(Vector3(-3.6, 0.5, -14.0), Vector3(2.8, 1.0, 12.0), "concrete")
	c.box(Vector3(3.6, 0.5, -30.0), Vector3(2.8, 1.0, 12.0), "concrete")
	c.queue_jumper(-14.0, -5.5, 20.0)
	c.queue_jumper(-30.0, 5.5, 20.0)
	if c.variant == 1:
		c.queue_jumper(-22.0, 5.5, 22.0)      # enemy variant: three in the queue
	c.bench(-42.0, -6.0, 1.0)
	c.step(-42.0, 3.5, "jump")
	c.step(-14.0, 0.0, "none")
	c.window(-22.0, -1.0)
	c.sign("PLEASE FORM AN ORDERLY QUEUE", Vector3(5.9, 3.2, -20.0), -90.0, 0.014, Color(1.0, 0.7, 0.5))


static func _wet_shutters(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -LEN)
	c.walls()
	c.wet(-6.0, -30.0, -3.0, 3.0)
	c.window(-20.0, -1.0)
	c.shutter(-33.0, true, 0.0)
	c.shutter(-42.0, false, 0.7)
	c.step(-6.0, 0.0, "slide_hold", {"until": -35.5})
	c.step(-42.0, 0.0, "jump")
	c.threat(-6.0, "wet", 0.5, 24.0)


static func _crawler_drop(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -LEN)
	c.walls()
	c.window(-20.0, 1.0)
	c.crawler(-14.0, 0.0)
	c.crawler(-27.0, 2.5)
	if c.variant == 1:
		c.crawler(-33.0, -2.5)
	c.bench(-40.0, -6.0, 1.0)
	c.step(-40.0, 3.5, "jump")
	c.sign("MIND THE CEILING.\nSTAFF ONLY ABOVE THIS POINT.", Vector3(-5.9, 3.2, -8.0), 90.0, 0.014)


static func _whistle_line(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -LEN)
	c.walls()
	c.window(-30.0, -1.0)
	c.whistle(-14.0, 1.5)
	c.bench(-26.0, -6.0, 1.0)
	c.step(-26.0, 3.5, "jump")
	c.whistle(-38.0, -2.0)
	c.sign("PLEASE DO NOT\nBLOW THE WHISTLE.", Vector3(5.9, 3.2, -8.0), -90.0, 0.015, Color(1.0, 0.8, 0.5))


static func _bell_lane(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -LEN)
	c.walls()
	c.bell(-8.0, 0.0)
	c.shutter(-17.0, true, 0.0)
	c.shutter(-28.0, false, 0.5)
	c.queue_jumper(-38.0, 5.5, 20.0)
	c.step(-17.0, 0.0, "slide")
	c.step(-28.0, 0.0, "jump")
	c.sign("RING FOR SERVICE", Vector3(5.9, 3.2, -4.0), -90.0, 0.016, Color(1.0, 0.85, 0.4))


static func _mattress_gap(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -14.0)
	c.floor_seg(-27.0, -LEN)
	c.pit(-14.0, -27.0)
	c.walls()
	c.window(-36.0, 1.0)
	c.mattress(-10.0, -4.0, 4.0)
	c.threat(-14.0, "pit", 2.0, 13.0)
	c.bench(-40.0, -6.0, 1.0)
	c.step(-9.0, 0.0, "mattress")
	c.step(-40.0, 3.5, "jump")
	c.sign("COMPLIMENTARY BOUNCE", Vector3(-5.9, 3.2, -6.0), 90.0, 0.016, Color(1.0, 0.6, 0.8))
