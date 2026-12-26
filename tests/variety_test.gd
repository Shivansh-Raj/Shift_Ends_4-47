extends "res://tests/run_bot_test.gd"
## GAMEPLAY VARIETY (doc 19). variety-1: THE BEAM PASS.
##  - validator: every variant x both mirrors
##  - rules: still in the beam = seated (the Gap does not drain); moving = noticed once per pass (Gap, a glove reach that
##    breaks with a dash/slide for no reward); sliding is moving
##  - tells: the doorway and patch, keys and hum >= 1.5 s ahead at Overdrive; >= 75% of the width dark; at any point the
##    dark lasts >= 0.55 s between sweeps, at every speed tier
##  - teach then twist: not before 800 m; only the teaching variant until one has been passed; never first inside a combo;
##    no wet variant upside down; no events in mechanic chunks
##  - the bot threads every beam, right way up at Cruise, Flow and Overdrive, and upside down: no notice, no soft-lock

var only := ""


func run() -> void:
	player = level.player
	only = OS.get_environment("VAR_ONLY")
	await step(20)
	level.events.enabled = false
	Game.dev = true                                   # (the speed-tier tool is a dev tool)
	if only == "" or only == "beam":
		_beam_data_tests()
		_beam_path_test()
		_gating_tests()
		await _director_tests()
		await _beam_rule_tests()
		await _beam_bot_tests()
	if only == "" or only == "forms":
		_forms_data_tests()
		await _forms_rule_tests()
		await _forms_bot_tests()
	if only == "" or only == "doors":
		_doors_data_tests()
		await _doors_rule_tests()
		await _burst_test()
		await _doors_bot_tests()
	if only == "" or only == "staff":
		_staff_data_tests()
		await _staff_rule_tests()
		await _staff_bot_tests()
	if only == "" or only == "lanes":
		_lanes_data_tests()
		await _lanes_rule_tests()
		await _lanes_memory_tests()
		await _lanes_bot_tests()
	Game.assist_speed = 0.0
	print("\n=== VARIETY TESTS ===")
	for rr in results:
		print(rr)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func _beam_data_tests() -> void:
	var bad := []
	for id: String in ["beam_hall", "beam_pews"]:
		for v in Mechanics.variants(id).size():
			for m in [1.0, -1.0]:
				var errs := ChunkValidator.validate(id, m, v)
				if not errs.is_empty():
					bad.append("%s v%d m%.0f: %s" % [id, v, m, errs])
	check("beam: every variant x both mirrors passes the chunk validator", bad.is_empty(), str(bad))
	var c := BeamPass.load_cfg()
	var dark := 1.0 - float(c.patch_w) / (BeamPass.HALF_W * 2.0)
	check("beam: at least 75% of the width is dark at any moment", dark >= 0.75, "%.2f" % dark)
	check("beam: the tell reaches >= 1.5 s ahead at 22 m/s", float(c.tell_m) / 22.0 >= 1.5, "%.2f s" % (float(c.tell_m) / 22.0))
	# at every moment of the sweep there is a lane (patch + 0.3 m margin either side) that stays dark for 0.55 s, every tier
	var b := BeamPass.new()
	b.side = 1.0
	var bad_at := []
	for spd: float in [14.0, 18.0, 22.0]:
		for k in 200:
			if not b.dark_lane_exists(k / 200.0, spd, 0.55):
				bad_at.append("%.0f m/s @%.2f" % [spd, k / 200.0])
	b.free()
	check("beam: at every moment a lane stays dark for 0.55 s, every tier", bad_at.is_empty(), str(bad_at.slice(0, 5)))


func _gating_tests() -> void:
	var seen := Progress.flag("seen_beam")
	Progress.set_flag("seen_beam", false)
	check("teach: no beam before 800 m", not Mechanics.allowed("beam_hall", 500.0, false, 2))
	check("teach: first beam only as the teaching variant", Mechanics.allowed_variants("beam_hall", 3000.0, false) == [0])
	check("teach: never introduced inside a combo (heat 3)", not Mechanics.allowed("beam_hall", 1200.0, false, 3) and Mechanics.allowed("beam_hall", 1200.0, false, 2))
	Progress.set_flag("seen_beam", true)
	check("twist: crossed beams from 1600 m, wet from 2400 m", Mechanics.allowed_variants("beam_hall", 1700.0, false) == [0, 1] and Mechanics.allowed_variants("beam_hall", 2500.0, false) == [0, 1, 2])
	check("twist: no wet beam upside down", not Mechanics.allowed_variants("beam_hall", 2500.0, true).has(2))
	check("twist: beam over pews from 1600 m", Mechanics.allowed("beam_pews", 1700.0, false, 3) and not Mechanics.allowed("beam_pews", 1000.0, false, 3))
	check("no events in mechanic chunks", ChunkLib.META.beam_hall.has("mechanic") and FileAccess.get_file_as_string("res://src/run/event_director.gd").contains("has(\"mechanic\")"))
	check("beam chunks work in both gravity states", ChunkLib.FLIP_OK.has("beam_hall") and ChunkLib.FLIP_OK.has("beam_pews"))
	Progress.set_flag("seen_beam", seen)


## The Director deals the mechanic chunks once the run is far enough: the first one is the teaching variant
func _director_tests() -> void:
	var seen := Progress.flag("seen_beam")
	Progress.set_flag("seen_beam", false)
	level.force_sequence([])
	level._forced = []
	level.start_run(4242)
	await step(2)
	level.origin_shift = 2600.0                     # as if 2.6 km in (the Director reads distance from it)
	var first_variant := -1
	var beams := 0
	var back_to_back := 0
	var prev := ""
	while level.history.size() < 160:
		level.waiting_glyph = null
		level._add_next()
		var h: Dictionary = level.history[-1]
		if String(h.id).begins_with("beam_"):
			beams += 1
			if first_variant < 0:
				first_variant = int(h.variant)
				Progress.set_flag("seen_beam")        # (as if the player passed it)
			for k in range(maxi(0, level.history.size() - 5), level.history.size() - 1):
				if String(level.history[k].id).begins_with("beam_"):
					back_to_back += 1
		prev = h.id
		while level.chunks.size() > 8:
			var ch: Dictionary = level.chunks.pop_front()
			(ch.node as Node).queue_free()
		if level.history.size() % 40 == 0:
			await step(1)
	check("Director deals beam passes far into a run", beams >= 4, "%d in 160 chunks" % beams)
	check("the first beam dealt is the teaching variant", first_variant == 0, "%d" % first_variant)
	check("at most one beam chunk in any five", back_to_back == 0, "%d" % back_to_back)
	level.origin_shift = 0.0
	Progress.set_flag("seen_beam", seen)
	level.start_run()
	await step(2)


## the beam chunk built, the player teleported into the patch
func _beam_chunk(variant: int) -> BeamPass:
	InputRouter.sim_reset()
	glyph_policy = "skip"
	level.force_sequence([["vault_row", 1.0, false, 0], ["beam_hall", 1.0, false, variant], ["quiet_hall", 1.0, false, 0]])
	level.start_run()
	await step(6)
	level.pursuer.gap = 8.0
	for ch: Dictionary in level.chunks:
		if ch.id == "beam_hall" and not (ch.builder as ChunkBuilder).beams.is_empty():
			return (ch.builder as ChunkBuilder).beams[0]
	return null


func _into_patch(bp: BeamPass, moving: bool) -> void:
	var par := bp.get_parent() as Node3D
	bp.phase = 0.25                           # patch in the middle
	var at := par.to_global(Vector3(bp.patch_x(0.25), 0.05, bp.z + 0.3))
	player.teleport(at, 0.0, 0.0)
	player.velocity = Vector3(0, 0, -12.0) if moving else Vector3.ZERO


func _beam_rule_tests() -> void:
	var bp := await _beam_chunk(0)
	if OS.get_environment("VAR_TRACE") != "":
		bp.tree_exiting.connect(func() -> void: print("   BEAM EXITING  player z=%.1f chunks=%s seated=%s" % [player.global_position.z, level.chunks.map(func(c: Dictionary) -> String: return "%s@%.0f" % [c.id, c.z0]), level.seated]); print_stack())
		print("   beam chunk: ", level.chunks.map(func(c: Dictionary) -> String: return "%s@%.0f" % [c.id, c.z0]), " bp global ", bp.global_position)
	check("beam chunk built with its beam", bp != null)
	if bp == null:
		return
	# STILL: seated, the Gap holds
	await _into_patch(bp, false)
	var g0 := level.pursuer.gap
	var ok_still := true
	for k in 120:
		InputRouter.sim_hold("move_forward", false)
		bp.phase = 0.25                       # keep the patch on you for the test
		player.velocity = Vector3.ZERO
		await get_tree().physics_frame
	var g1 := level.pursuer.gap
	check("STILL in the beam: not noticed", bp.noticed == 0, "%d" % bp.noticed)
	check("STILL in the beam: the Gap does not drain (seated, he passes on)", g1 >= g0 - 0.05, "%.2f -> %.2f" % [g0, g1])
	check("STILL in the beam: counted as seated", bp.seated_t > 0.5, "%.2f s" % bp.seated_t)
	# for contrast: standing still OUTSIDE the beam does drain
	player.teleport(player.global_position + Vector3(0, 0, 8.0), 0.0, 0.0)
	var g2 := level.pursuer.gap
	for k in 120:
		player.velocity = Vector3.ZERO
		await get_tree().physics_frame
	check("(contrast) standing still outside it drains the Gap", level.pursuer.gap < g2 - 0.5, "%.2f -> %.2f" % [g2, level.pursuer.gap])
	# MOVING: noticed once, a reach, no reward for breaking it
	bp = await _beam_chunk(0)
	await _into_patch(bp, true)
	var gm := level.pursuer.gap
	InputRouter.sim_hold("move_forward", true)
	for k in 6:
		bp.phase = 0.25
		await get_tree().physics_frame
	check("MOVING in the beam: noticed", bp.noticed == 1, "%d" % bp.noticed)
	check("MOVING in the beam: Gap -0.8", level.pursuer.gap <= gm - 0.75, "%.2f -> %.2f" % [gm, level.pursuer.gap])
	check("MOVING in the beam: his glove reaches whatever the Gap", level.pursuer.reach_amount() > 0.0, "gap %.1f" % level.pursuer.gap)
	for k in 30:
		bp.phase = 0.25
		await get_tree().physics_frame
	check("noticed only once per pass", bp.noticed == 1, "%d" % bp.noticed)
	var gb := level.pursuer.gap
	tap("dash")
	await step(3)
	check("a dash breaks the beam's grip", level.pursuer.reach_amount() == 0.0)
	check("breaking it is never a reward (no Gap gained)", level.pursuer.gap <= gb + 0.35, "%.2f -> %.2f" % [gb, level.pursuer.gap])
	InputRouter.sim_reset()
	# SLIDING is moving
	bp = await _beam_chunk(0)
	await _into_patch(bp, true)
	InputRouter.sim_hold("move_forward", true)
	InputRouter.sim_press("slide")
	for k in 8:
		bp.phase = 0.25
		await get_tree().physics_frame
	check("SLIDING in the beam counts as moving", bp.noticed == 1, "%d" % bp.noticed)
	InputRouter.sim_reset()
	# unbroken grip costs more
	bp = await _beam_chunk(0)
	await _into_patch(bp, true)
	for k in 4:
		bp.phase = 0.25
		await get_tree().physics_frame
	player.teleport(player.global_position + Vector3(0, 0, -6.0), 0.0, 0.0)
	var gg := level.pursuer.gap
	for k in int(120 * 1.6):
		player.velocity = Vector3(0, 0, -14.0)
		await get_tree().physics_frame
	check("an unbroken grip costs Gap when it closes", level.pursuer.last_reason == "beam_grip" or level.pursuer.gap < gg - 0.6, "last %s %.2f -> %.2f" % [level.pursuer.last_reason, gg, level.pursuer.gap])
	# LIGHTS OUT (forms, variety-3): a disabled beam does nothing
	bp = await _beam_chunk(0)
	bp.set_enabled(false)
	await _into_patch(bp, true)
	for k in 6:
		await get_tree().physics_frame
	check("a beam that is switched off notices nobody", bp.noticed == 0)


## The bot runs beam chunks and threads them, at every speed tier and upside down.
func _beam_bot_tests() -> void:
	var tiers := [["Cruise", 0.0], ["Flow", 18.0], ["Overdrive", 22.0]]
	for t: Array in tiers:
		Game.assist_speed = float(t[1])
		var seq := [["vault_row", 1.0, false, 0], ["beam_hall", 1.0, false, 0], ["beam_hall", -1.0, false, 1], ["beam_pews", 1.0, false, 0], ["beam_hall", -1.0, false, 2], ["beam_hall", 1.0, false, 1], ["quiet_hall", 1.0, false, 0]]
		await _bot_beams("%s (%s)" % [t[0], "assist %d m/s" % int(t[1]) if t[1] > 0 else "unassisted"], seq, false)
	Game.assist_speed = 0.0
	await _bot_beams("upside down", [["rewrite_hall", 1.0], ["beam_hall", 1.0, null, 0], ["beam_hall", -1.0, null, 1], ["beam_pews", 1.0, null, 0], ["beam_hall", 1.0, null, 1], ["quiet_hall", 1.0, null, 0]], true)


func _bot_beams(tag: String, seq: Array, flip: bool) -> void:
	InputRouter.sim_reset()
	glyph_policy = "strike" if flip else "skip"
	fight = false
	level.force_sequence(seq)
	level.start_run()
	await step(8)
	_done.clear()
	_stall_t = 0.0
	var r0 := level.rescues
	var seated := false
	var stalled := false
	var speeds: Array[float] = []
	var beams_seen := {}
	for k in 120 * 40:
		await get_tree().physics_frame
		bot()
		if level.seated:
			seated = true
			break
		if _stall_t > 6.0:
			stalled = true
			break
		for ch: Dictionary in level.chunks:
			for bp: BeamPass in (ch.builder as ChunkBuilder).beams:
				if is_instance_valid(bp):
					beams_seen[bp.get_instance_id()] = [bp, bp.noticed, bp.passes, (ch.node as Node3D).global_basis.y.y < 0.0]
		var ch := level.current_chunk()
		if String(ch.get("id", "")).begins_with("beam_"):
			speeds.append(player.horizontal_speed())
		if ch.get("id", "") == "quiet_hall" and (not flip or level.dial.flipped):
			break
	var noticed := 0
	var passed := 0
	var flipped_ok := not flip
	for e: Array in beams_seen.values():
		noticed += int(e[1])
		passed += int(e[2])
		if flip and e[3] and int(e[2]) > 0:
			flipped_ok = true
	var avg := 0.0
	for s in speeds:
		avg += s
	avg /= maxf(speeds.size(), 1)
	check("bot, %s: runs every beam chunk (no soft-lock, no rescue, not seated)" % tag, not seated and not stalled and level.rescues == r0, "seated %s stalled %s rescues %d %s" % [seated, stalled, level.rescues - r0, level.last_rescue if level.rescues > r0 else ""])
	check("bot, %s: passes the beams (%d) and threads them all (noticed %d)" % [tag, passed, noticed], passed >= 4 and noticed == 0, "avg speed in beam chunks %.1f m/s" % avg)
	if flip:
		check("bot, upside down: the beams really were upside down", flipped_ok)



# ------------------------------------------------------------------ variety-2: NOW SERVING LANES

func _lanes_data_tests() -> void:
	var bad := []
	for v in Mechanics.variants("number_fork").size():
		for m in [1.0, -1.0]:
			var errs := ChunkValidator.validate("number_fork", m, v)
			if not errs.is_empty():
				bad.append("v%d m%.0f: %s" % [v, m, errs])
	check("lanes: every variant x both mirrors passes the chunk validator", bad.is_empty(), str(bad))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var amb := 0
	for i in 500:
		if not NumberLanes.unambiguous(NumberLanes.make_number(rng)):
			amb += 1
	check("lanes: two huge digits, never 2, 5, 6 or 9 (they read the same upside down)", amb == 0 and not NumberLanes.unambiguous("46") and NumberLanes.unambiguous(NumberLanes.YOURS) and NumberLanes.make_number(rng).length() == 2)
	check("lanes: the fork works in both gravity states", ChunkLib.FLIP_OK.has("number_fork"))
	var seen := Progress.flag("seen_lanes")
	Progress.set_flag("seen_lanes", true)
	check("lanes: no memory fork unless a number was shown before", not Mechanics.allowed_variants("number_fork", 3000.0, false).has(2) and Mechanics.allowed_variants("number_fork", 3000.0, false, {"memory_number": "0314"}).has(2))
	check("lanes: a prepared memory fork is used at once", Mechanics.pick_variant("number_fork", 3000.0, false, rng, -1, {"memory_number": "0314"}) == 2)
	check("lanes: your-number lane only from 1200 m", not Mechanics.allowed_variants("number_fork", 1000.0, false).has(1) and Mechanics.allowed_variants("number_fork", 1300.0, false).has(1))
	Progress.set_flag("seen_lanes", seen)


func _fork(variant: int, flip_entry: Variant = false) -> NumberLanes:
	InputRouter.sim_reset()
	glyph_policy = "skip"
	level.force_sequence([["vault_row", 1.0, flip_entry, 0], ["number_fork", 1.0, flip_entry, variant], ["quiet_hall", 1.0, flip_entry, 0]])
	level.start_run()
	await step(6)
	level.pursuer.gap = 8.0
	for ch: Dictionary in level.chunks:
		if ch.id == "number_fork" and (ch.builder as ChunkBuilder).lanes:
			return (ch.builder as ChunkBuilder).lanes
	return null


## put the player in lane i just before the exit line, running out of it
func _leave_by(nl: NumberLanes, i: int) -> void:
	var par := nl.get_parent() as Node3D
	player.teleport(par.to_global(Vector3(nl.lanes_x[i], 0.05, nl.exit_z + 1.5)), 0.0, 0.0)
	for k in 30:
		player.velocity = Vector3(0, 0, -12.0)
		await get_tree().physics_frame


func _lanes_rule_tests() -> void:
	var nl := await _fork(0)
	check("lanes: the fork is built with three numbered lanes", nl != null and nl.numbers.size() == 3 and nl.lanes_x.size() == 3)
	if nl == null:
		return
	var labels := nl.find_children("Lane*", "Label3D", false, false)
	check("lanes: each lane shows its number; the board calls one", labels.size() == 3 and (nl.find_child("Called", false, false) as Label3D).text == nl.numbers[nl.called])
	var g := level.pursuer.gap
	await _leave_by(nl, nl.called)
	check("lanes: the called lane -> Gap +0.4", nl.taken == nl.called and level.pursuer.gap > g + 0.3, "%.2f -> %.2f" % [g, level.pursuer.gap])
	nl = await _fork(0)
	var wrong := (nl.called + 1) % 3
	g = level.pursuer.gap
	await _leave_by(nl, wrong)
	check("lanes: a queue lane -> Gap -0.3 (never deadly)", nl.taken == wrong and level.pursuer.gap < g - 0.2 and not level.seated, "%.2f -> %.2f" % [g, level.pursuer.gap])
	# your number
	var had := Progress.flag("took_your_lane")
	Progress.set_flag("took_your_lane", false)
	nl = await _fork(1)
	var full := nl.find_child("YourFull", false, false) as Label3D
	check("lanes (yours): one lane reads 47 with 0447 beneath, and it is not the called one", nl.yours >= 0 and nl.numbers[nl.yours] == "47" and full != null and full.text == "0447" and nl.yours != nl.called)
	g = level.pursuer.gap
	await _leave_by(nl, nl.yours)
	check("lanes (yours): taking it costs Gap -1.0", level.pursuer.gap < g - 0.9, "%.2f -> %.2f" % [g, level.pursuer.gap])
	check("lanes (yours): and unlocks the secret fragment", Progress.flag("took_your_lane") and Meta.next_secret().get("id", "") == "f_013")
	var have: Array = Progress.data.fragments
	have.erase("f_013")
	Progress.set_flag("took_your_lane", had)


func _lanes_memory_tests() -> void:
	var seen := Progress.flag("seen_lanes")
	Progress.set_flag("seen_lanes", true)
	level.force_sequence([])
	level._forced = []
	level.start_run(777)
	await step(2)
	level.origin_shift = 2000.0
	# a breather shows the number on a PA board ...
	level.force_sequence([["quiet_hall", 1.0], ["number_fork", 1.0, false, 2]])
	level.mech_ctx.clear()
	level._seq_i = 0
	level.waiting_glyph = null
	level._add_next()
	var shown := String(level.mech_ctx.get("memory_number", ""))
	var pa: Array = (level.chunks[-1].node as Node).find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.is_in_group("number_pa"))
	check("lanes (memory): a breather shows YOUR NUMBER on a PA board", shown != "" and pa.size() == 1, "number '%s'" % shown)
	# ... and the next fork calls it from memory
	level._add_next()
	var b: ChunkBuilder = level.chunks[-1].builder
	check("lanes (memory): the next fork's board only says PLEASE REMEMBER", b.lanes != null and b.lanes.memory and (b.lanes.find_child("Called", false, false) == null))
	check("lanes (memory): and the called lane is the number you were shown", b.lanes != null and b.lanes.numbers[b.lanes.called] == shown)
	check("lanes (memory): the number is used once", not level.mech_ctx.has("memory_number"))
	level.origin_shift = 0.0
	Progress.set_flag("seen_lanes", seen)
	level.force_sequence([])
	level.start_run()
	await step(2)


func _lanes_bot_tests() -> void:
	for t: Array in [["Cruise", 0.0], ["Overdrive", 22.0]]:
		Game.assist_speed = float(t[1])
		await _bot_lanes("%s" % t[0], [["vault_row", 1.0, false, 0], ["number_fork", 1.0, false, 0], ["number_fork", -1.0, false, 1], ["quiet_hall", 1.0, false, 0]], false)
	Game.assist_speed = 0.0
	await _bot_lanes("upside down", [["rewrite_hall", 1.0], ["number_fork", 1.0, null, 0], ["number_fork", -1.0, null, 1], ["quiet_hall", 1.0, null, 0]], true)


func _bot_lanes(tag: String, seq: Array, flip: bool) -> void:
	InputRouter.sim_reset()
	glyph_policy = "strike" if flip else "skip"
	level.force_sequence(seq)
	level.start_run()
	await step(8)
	_done.clear()
	_stall_t = 0.0
	var r0 := level.rescues
	var forks := {}
	var stalled := false
	for k in 120 * 30:
		await get_tree().physics_frame
		bot()
		if level.seated:
			break
		if _stall_t > 6.0:
			stalled = true
			break
		for ch: Dictionary in level.chunks:
			var nl: NumberLanes = (ch.builder as ChunkBuilder).lanes
			if nl and is_instance_valid(nl):
				forks[nl.get_instance_id()] = [nl.taken, nl.called, (ch.node as Node3D).global_basis.y.y < 0.0]
		if level.current_chunk().get("id", "") == "quiet_hall" and (not flip or level.dial.flipped) and forks.size() >= 2:
			break
	var right := 0
	var done := 0
	var upside := false
	for e: Array in forks.values():
		if int(e[0]) >= 0:
			done += 1
			if int(e[0]) == int(e[1]):
				right += 1
			upside = upside or e[2]
	check("bot, %s: runs the forks (no soft-lock, no rescue, not seated)" % tag, not stalled and not level.seated and level.rescues == r0)
	check("bot, %s: reads the board and takes the called lane every time" % tag, done >= 2 and right == done, "%d/%d" % [right, done])
	if flip:
		check("bot, upside down: the forks really were upside down", upside)



# ------------------------------------------------------------------ variety-3: STAMP THE FORM

func _forms_data_tests() -> void:
	var bad := []
	for v in Mechanics.variants("form_hall").size():
		for m in [1.0, -1.0]:
			var errs := ChunkValidator.validate("form_hall", m, v)
			if not errs.is_empty():
				bad.append("v%d m%.0f: %s" % [v, m, errs])
	check("forms: every variant x both mirrors passes the chunk validator", bad.is_empty(), str(bad))
	var seen := Progress.flag("seen_forms")
	Progress.set_flag("seen_forms", false)
	check("forms: none before 1200 m; the first is the teaching one (SHUTTERS)", not Mechanics.allowed("form_hall", 1000.0, false, 1) and Mechanics.allowed_variants("form_hall", 3000.0, false) == [0] and Mechanics.variants("form_hall")[0].forms == ["shutters"])
	Progress.set_flag("seen_forms", true)
	check("forms: a choice of two from 1600 m, Dunmore's 7-B from 2200 m", Mechanics.allowed_variants("form_hall", 1700.0, false) == [0, 1] and Mechanics.allowed_variants("form_hall", 2300.0, false) == [0, 1, 2])
	Progress.set_flag("seen_forms", seen)
	check("forms: each one-word title is readable at a glance (<= 11 letters)", FormLectern.FORMS.values().all(func(f: Dictionary) -> bool: return String(f.word).length() <= 11))


## a form hall with the given form, then `after` (the two chunks its rule covers), then one more
func _form_run(form: String, after: Array) -> Dictionary:
	InputRouter.sim_reset()
	form_policy = "skip"
	var seq := [["vault_row", 1.0, false, 0], ["form_hall", 1.0, false, 0]]
	for a: Variant in after:
		seq.append([a, 1.0, false, 0])
	level.force_sequence(seq)
	level.start_run()
	await step(6)
	for ch: Dictionary in level.chunks:
		if ch.id == "form_hall" and not (ch.builder as ChunkBuilder).lecterns.is_empty():
			var lec: FormLectern = (ch.builder as ChunkBuilder).lecterns[0]
			lec.form = form
			return {"lec": lec, "ch": ch}
	return {}


func _chunks_after(ch: Dictionary) -> Array:
	var i := level.chunks.find(ch)
	return level.chunks.slice(i + 1)


func _forms_rule_tests() -> void:
	# SHUTTERS, stamped with the sword (a melee hit): the next two chunks' shutters stay open, the third's do not
	var r := await _form_run("shutters", ["shutter_row", "shutter_row", "shutter_row"])
	check("forms: a form hall is built with its lectern", not r.is_empty())
	if r.is_empty():
		return
	var info := DamageInfo.new()
	info.kind = "melee"
	r.lec.take_hit(info)
	await step(2)
	var nxt := _chunks_after(r.ch)
	var jammed: Array = []
	for ch: Dictionary in nxt.slice(0, 3):
		var shs := (ch.node as Node3D).find_children("*", "Shutter", true, false)
		jammed.append(shs.all(func(sh: Shutter) -> bool: return sh.is_jammed()) and not shs.is_empty())
	check("forms (SHUTTERS, by sword): stamped", r.lec.done and r.lec.by_what == "melee")
	check("forms (SHUTTERS): the next two chunks' shutters stay open, then it lapses", jammed.size() == 3 and jammed[0] and jammed[1] and not jammed[2], str(jammed))
	# QUEUE, stamped by a shot: dormant jumpers never wake
	r = await _form_run("queue", ["ambush_lane", "ambush_lane", "ambush_lane"])
	var shot := DamageInfo.new()
	shot.kind = "gun"
	r.lec.take_hit(shot)
	await step(2)
	nxt = _chunks_after(r.ch)
	var asleep := []
	for ch: Dictionary in nxt.slice(0, 3):
		var js := (ch.node as Node3D).get_children().filter(func(e: Node) -> bool: return e is Rusher)
		asleep.append(not js.is_empty() and js.all(func(e: Rusher) -> bool: return e.trigger_dist == 0.0))
	check("forms (QUEUE, by shot): the next two chunks' Queue Jumpers stay asleep, then it lapses", asleep.size() == 3 and asleep[0] and asleep[1] and not asleep[2], str(asleep))
	# LIGHTS OUT + a beam pass: the beam is off and the hall is dark (the combo)
	var seen := Progress.flag("seen_beam")
	Progress.set_flag("seen_beam", true)
	r = await _form_run("lights", ["beam_hall", "vault_row", "beam_hall"])
	r.lec.stamp("test")
	await step(2)
	nxt = _chunks_after(r.ch)
	var b1: BeamPass = (nxt[0].builder as ChunkBuilder).beams[0]
	var b3: BeamPass = (nxt[2].builder as ChunkBuilder).beams[0]
	var z1: float = (nxt[0].node as Node3D).global_position.z - 10.0
	check("forms (LIGHTS) + beam: the next beam pass is dark (no beam)", not b1.enabled and b3.enabled)
	check("forms (LIGHTS): the next two chunks are dark", z1 <= level.dark_from_z and z1 >= level.dark_to_z, "band %.0f..%.0f, z %.0f" % [level.dark_from_z, level.dark_to_z, z1])
	Progress.set_flag("seen_beam", seen)
	# WET: every floor a boost lane
	r = await _form_run("wet", ["vault_row", "vault_row", "vault_row"])
	r.lec.stamp("test")
	await step(2)
	nxt = _chunks_after(r.ch)
	var wet := []
	for ch: Dictionary in nxt.slice(0, 3):
		wet.append((ch.node as Node3D).find_children("*", "WetFloor", true, false).size())
	check("forms (WET): the next two chunks' floors are wet, then it lapses", wet[0] > 0 and wet[1] > 0 and wet[2] == 0, str(wet))
	# 7-B: one of the four, revealed when stamped
	r = await _form_run("7b", ["vault_row", "vault_row"])
	r.lec.stamp("test")
	check("forms (7-B): Dunmore's form turns out to be one of the four", FormLectern.RULES.has(r.lec.rule))
	check("forms: a stamped form cannot be stamped twice", not r.lec.stamp("again"))
	form_policy = "stamp"


func _forms_bot_tests() -> void:
	await _bot_forms("right way up", [["vault_row", 1.0, false, 0], ["form_hall", 1.0, false, 0], ["shutter_row", 1.0, false, 0], ["form_hall", -1.0, false, 1], ["quiet_hall", 1.0, false, 0]], false)
	await _bot_forms("upside down", [["rewrite_hall", 1.0], ["form_hall", 1.0, null, 0], ["vault_row", 1.0, null, 0], ["form_hall", -1.0, null, 1], ["quiet_hall", 1.0, null, 0]], true)


func _bot_forms(tag: String, seq: Array, flip: bool) -> void:
	InputRouter.sim_reset()
	glyph_policy = "strike" if flip else "skip"
	form_policy = "stamp"
	level.force_sequence(seq)
	level.start_run()
	await step(8)
	_done.clear()
	_stall_t = 0.0
	var r0 := level.rescues
	var lecs := {}
	var stalled := false
	for k in 120 * 30:
		await get_tree().physics_frame
		bot()
		if level.seated:
			break
		if _stall_t > 6.0:
			stalled = true
			break
		for ch: Dictionary in level.chunks:
			for l: FormLectern in (ch.builder as ChunkBuilder).lecterns:
				if is_instance_valid(l):
					lecs[l.get_instance_id()] = [l.done, (ch.node as Node3D).global_basis.y.y < 0.0, l.global_position.z]
		if level.current_chunk().get("id", "") == "quiet_hall" and (not flip or level.dial.flipped):
			break
	var passed := lecs.values().filter(func(e: Array) -> bool: return float(e[2]) > player.global_position.z)
	var stamped := passed.filter(func(e: Array) -> bool: return e[0])
	check("bot, %s: runs the form halls (no soft-lock, no rescue, not seated)" % tag, not stalled and not level.seated and level.rescues == r0)
	check("bot, %s: stamps a form in each hall it passes (shooting at speed)" % tag, passed.size() >= 2 and stamped.size() >= 2, "%d stamped of %d passed" % [stamped.size(), passed.size()])
	if flip:
		check("bot, upside down: the halls really were upside down", passed.any(func(e: Array) -> bool: return e[1]))



# ------------------------------------------------------------------ variety-4: TWO DOORS

func _doors_data_tests() -> void:
	var bad := []
	for v in Mechanics.variants("door_fork").size():
		for m in [1.0, -1.0]:
			var errs := ChunkValidator.validate("door_fork", m, v)
			if not errs.is_empty():
				bad.append("v%d m%.0f: %s" % [v, m, errs])
	check("doors: every variant x both mirrors passes the chunk validator", bad.is_empty(), str(bad))
	check("doors: they work in both gravity states", ChunkLib.FLIP_OK.has("door_fork"))
	var seen := Progress.flag("seen_doors")
	Progress.set_flag("seen_doors", false)
	check("doors: none before 1400 m; the rewriting signs only after you have chosen once", not Mechanics.allowed("door_fork", 1000.0, false, 1) and Mechanics.allowed_variants("door_fork", 3000.0, false) == [0])
	Progress.set_flag("seen_doors", seen)


## the door chunk built (forced), the player put just before the decision line in a lane
func _door_run(variant: int, seq_after: Array = []) -> DoorFork:
	InputRouter.sim_reset()
	form_policy = "skip"
	level.force_sequence([["vault_row", 1.0, false, 0], ["door_fork", 1.0, false, variant]] + seq_after)
	level.start_run()
	await step(6)
	for ch: Dictionary in level.chunks:
		if ch.id == "door_fork" and (ch.builder as ChunkBuilder).doors:
			return (ch.builder as ChunkBuilder).doors
	return null


func _cross_in(df: DoorFork, who: String) -> void:
	var par := df.get_parent() as Node3D
	var side := df.azrael_side if who == "azrael" else -df.azrael_side
	player.teleport(par.to_global(Vector3(side * df.lane_x, 0.05, df.decide_z + 2.0)), 0.0, 0.0)
	for k in 40:
		player.velocity = Vector3(0, 0, -12.0)
		await get_tree().physics_frame


func _doors_rule_tests() -> void:
	var df := await _door_run(0)
	check("doors: the door chunk is built with its two doors", df != null)
	if df == null:
		return
	var n_before := level.chunks.size()
	var last_id: String = level.chunks[-1].id
	check("doors: nothing is built past the doors until you choose", last_id == "door_fork" and level.waiting_doors == df, "last %s" % last_id)
	var aff := Progress.count("affinity_azrael")
	level.pursuer.gap = 6.0
	var g := level.pursuer.gap
	await _cross_in(df, "azrael")
	await step(4)
	var after: Array = level.chunks.slice(level.chunks.find(level.chunks.filter(func(c: Dictionary) -> bool: return c.id == "door_fork")[0]) + 1)
	check("doors (Azrael's): chosen by the lane you are in", df.choice == "azrael" and level.doors_chosen == ["azrael"])
	check("doors (Azrael's): Gap +0.3, affinity Azrael +1", level.pursuer.gap >= g + 0.2 and Progress.count("affinity_azrael") == aff + 1, "gap %.2f -> %.2f" % [g, level.pursuer.gap])
	check("doors (Azrael's): the chunks after it are built now", level.chunks.size() > n_before)
	# the next two chunks follow the choice: Director heat 1
	level.force_sequence([])
	level._forced = []
	var heats := []
	level.door_plan = {"who": "azrael", "left": 2}
	for k in 2:
		heats.append(level.target_heat())
		level.door_plan.left = int(level.door_plan.left) - 1
	check("doors (Azrael's): the Director deals the next two at heat 1", heats == [1, 1], str(heats))
	# Malice's door: heat +1, a guaranteed event, the Stubs bonus
	df = await _door_run(0)
	level.events.enabled = true
	var affm := Progress.count("affinity_malice")
	await _cross_in(df, "malice")
	await step(2)
	check("doors (Malice's): chosen by the lane, affinity Malice +1, an event guaranteed", df.choice == "malice" and Progress.count("affinity_malice") == affm + 1 and level.events.guarantee)
	check("doors (Malice's): its chunks pay a Stubs bonus", level.score.doors_malice == 1 and RunScore.stubs_for({"doors_malice": 1}) == int(Mechanics.data("doors").stubs_malice))
	level.door_plan = {"who": "malice", "left": 2}
	var wave := level._wave_heat()
	check("doors (Malice's): the Director deals hotter chunks (heat +1)", level.target_heat() == mini(3, wave + 1), "%d vs wave %d" % [level.target_heat(), wave])
	level.door_plan = {}
	level.events.enabled = false
	level.events.guarantee = false
	# the twist: the signs swap once, before the decision window
	df = await _door_run(1)
	var side0 := df.azrael_side
	var par := df.get_parent() as Node3D
	player.teleport(par.to_global(Vector3(0.0, 0.05, df.decide_z + 60.0)), 0.0, 0.0)
	var swapped_at := -1.0
	for k in 120 * 5:
		player.velocity = Vector3(0, 0, -16.0)
		await get_tree().physics_frame
		var lp := par.to_local(player.global_position)
		if df.azrael_side != side0 and swapped_at < 0.0:
			swapped_at = (lp.z - df.decide_z) / 16.0
		if df.choice != "":
			break
	check("doors (rewrite): the signs swap once, >= 1.5 s before the decision line", swapped_at >= 1.5, "%.2f s before" % swapped_at)
	# the vote is early
	var voted_at := -1.0
	df = await _door_run(0)
	par = df.get_parent() as Node3D
	player.teleport(par.to_global(Vector3(-3.2, 0.05, df.decide_z + 70.0)), 0.0, 0.0)
	var n0 := level.voice.log.size()
	for k in 120 * 5:
		player.velocity = Vector3(0, 0, -16.0)
		await get_tree().physics_frame
		if voted_at < 0.0:
			for e: Array in level.voice.log.slice(n0):
				if String(e[2]) in ["The quiet door. Operations recommends it.", "Fire exit, 0447. Live a little."]:
					voted_at = (par.to_local(player.global_position).z - df.decide_z) / 16.0
		if df.choice != "":
			break
	check("doors: the companions vote before the decision window (>= 1.5 s), never in it", voted_at >= 1.5, "%.2f s before" % voted_at)


func _doors_bot_tests() -> void:
	for who in ["azrael", "malice"]:
		await _bot_doors("right way up, %s's door" % who, who, [["vault_row", 1.0, false, 0], ["door_fork", 1.0, false, 0], ["vault_row", 1.0, false, 0], ["door_fork", -1.0, false, 0], ["quiet_hall", 1.0, false, 0]], false)
	await _bot_doors("upside down", "malice", [["rewrite_hall", 1.0], ["door_fork", 1.0, null, 0], ["vault_row", 1.0, null, 0], ["door_fork", -1.0, null, 0], ["quiet_hall", 1.0, null, 0]], true)
	door_policy = "azrael"


func _bot_doors(tag: String, who: String, seq: Array, flip: bool) -> void:
	InputRouter.sim_reset()
	glyph_policy = "strike" if flip else "skip"
	door_policy = who
	level.force_sequence(seq)
	level.start_run()
	await step(8)
	_done.clear()
	_stall_t = 0.0
	var r0 := level.rescues
	var stalled := false
	var upside := false
	for k in 120 * 30:
		await get_tree().physics_frame
		bot()
		if level.seated:
			break
		if _stall_t > 6.0:
			stalled = true
			break
		for ch: Dictionary in level.chunks:
			if ch.id == "door_fork" and (ch.node as Node3D).global_basis.y.y < 0.0:
				upside = true
		if level.current_chunk().get("id", "") == "quiet_hall" and (not flip or level.dial.flipped):
			break
	check("bot, %s: runs the door forks (no soft-lock, no rescue, not seated)" % tag, not stalled and not level.seated and level.rescues == r0, "chosen %s" % [level.doors_chosen])
	check("bot, %s: takes that door both times" % tag, level.doors_chosen.size() >= 2 and level.doors_chosen.all(func(w: String) -> bool: return w == who), str(level.doors_chosen))
	if flip:
		check("bot, upside down: the door forks really were upside down", upside)



# ------------------------------------------------------------------ variety-5: THE STAFF CORRIDOR

func _staff_data_tests() -> void:
	var bad := []
	for m in [1.0, -1.0]:
		var errs := ChunkValidator.validate("staff_corridor", m, 0)
		if not errs.is_empty():
			bad.append("m%.0f: %s" % [m, errs])
	check("staff: the chunk passes the validator, both mirrors", bad.is_empty(), str(bad))
	check("staff: works in both gravity states; not before 1000 m", ChunkLib.FLIP_OK.has("staff_corridor") and not Mechanics.allowed("staff_corridor", 800.0, false, 1) and Mechanics.allowed("staff_corridor", 1200.0, false, 1))


func _staff_run(flip_entry: Variant = false) -> StaffCorridor:
	InputRouter.sim_reset()
	form_policy = "skip"
	staff_policy = "main"
	level.force_sequence([["vault_row", 1.0, flip_entry, 0], ["staff_corridor", 1.0, flip_entry, 0], ["quiet_hall", 1.0, flip_entry, 0]])
	level.start_run()
	await step(6)
	level.pursuer.gap = 6.0
	for ch: Dictionary in level.chunks:
		if ch.id == "staff_corridor" and (ch.builder as ChunkBuilder).staff:
			return (ch.builder as ChunkBuilder).staff
	return null


func _staff_rule_tests() -> void:
	var sc := await _staff_run()
	check("staff: the chunk is built with its corridor and panel", sc != null and is_instance_valid(sc.panel))
	if sc == null:
		return
	var par := sc.get_parent() as Node3D
	# the panel closes the entry until broken: run at it and you stay in the main hall
	player.teleport(par.to_global(Vector3(sc.side * 4.5, 0.05, -10.0)), 0.0, 0.0)
	for k in 60:
		player.velocity = par.global_basis * Vector3(sc.side * 8.0, 0, -2.0)
		await get_tree().physics_frame
	check("staff: the panel blocks the way in until it is broken", not sc.inside(par.to_local(player.global_position)))
	var info := DamageInfo.new()
	info.kind = "melee"
	check("staff: a hit breaks the panel", sc.panel.take_hit(info) == false and sc.panel.done)
	await step(3)
	var was_secret := Progress.flag("found_desk")
	Progress.set_flag("found_desk", false)
	# inside, past the desk
	player.teleport(par.to_global(Vector3(sc.side * 8.3, 0.05, -15.0)), 0.0, 0.0)
	for k in 120:
		player.velocity = par.global_basis * Vector3(0, 0, -6.0)
		await get_tree().physics_frame
		if sc.found_desk:
			break
	check("staff: inside, you find the employee's desk", sc.entered and sc.found_desk and Progress.flag("found_desk"))
	check("staff: the desk unlocks the secret fragment f_014", Meta.next_secret().get("id", "") in ["f_013", "f_014"])
	# the trench: missing it costs a little Gap and you can climb out (never death)
	var g := level.pursuer.gap
	player.teleport(par.to_global(Vector3(sc.side * 8.3, -0.85, -29.0)), 0.0, 0.0)
	await step(30)
	check("staff: dropping into the trench costs Gap -0.4 (never death)", sc.fell_in and level.pursuer.gap < g - 0.3 and not level.seated, "%.2f -> %.2f" % [g, level.pursuer.gap])
	# out: the Usher cannot follow
	player.teleport(par.to_global(Vector3(sc.side * 8.3, 0.05, -38.0)), 0.0, 0.0)
	await step(2)
	g = level.pursuer.gap
	for k in 120:
		player.velocity = par.global_basis * Vector3(-sc.side * 8.0, 0, -4.0)
		await get_tree().physics_frame
		if sc.exited:
			break
	check("staff: out through the exit -> Gap +1.0, once", sc.exited and level.pursuer.gap > g + 0.8, "%.2f -> %.2f" % [g, level.pursuer.gap])
	Progress.set_flag("found_desk", was_secret)
	var have: Array = Progress.data.fragments
	have.erase("f_014")


func _staff_bot_tests() -> void:
	await _bot_staff("right way up", [["vault_row", 1.0, false, 0], ["staff_corridor", 1.0, false, 0], ["vault_row", 1.0, false, 0], ["staff_corridor", -1.0, false, 0], ["quiet_hall", 1.0, false, 0]], false, "staff")
	await _bot_staff("upside down", [["rewrite_hall", 1.0], ["staff_corridor", 1.0, null, 0], ["vault_row", 1.0, null, 0], ["staff_corridor", -1.0, null, 0], ["quiet_hall", 1.0, null, 0]], true, "staff")
	await _bot_staff("ignoring it (main hall)", [["vault_row", 1.0, false, 0], ["staff_corridor", 1.0, false, 0], ["vault_row", 1.0, false, 0], ["staff_corridor", -1.0, false, 0], ["quiet_hall", 1.0, false, 0]], false, "main")
	staff_policy = "main"


func _bot_staff(tag: String, seq: Array, flip: bool, policy: String) -> void:
	InputRouter.sim_reset()
	glyph_policy = "strike" if flip else "skip"
	form_policy = "skip"
	staff_policy = policy
	level.force_sequence(seq)
	level.start_run()
	await step(8)
	_done.clear()
	_stall_t = 0.0
	var r0 := level.rescues
	var stalled := false
	var seen := {}
	for k in 120 * 35:
		await get_tree().physics_frame
		bot()
		if level.seated:
			break
		if _stall_t > 6.0:
			stalled = true
			break
		for ch: Dictionary in level.chunks:
			var sc: StaffCorridor = (ch.builder as ChunkBuilder).staff
			if sc and is_instance_valid(sc):
				seen[sc.get_instance_id()] = [sc.entered, sc.exited, sc.fell_in, (ch.node as Node3D).global_basis.y.y < 0.0, sc.global_position.z > player.global_position.z]
		if level.current_chunk().get("id", "") == "quiet_hall" and (not flip or level.dial.flipped):
			break
	var passed := seen.values().filter(func(e: Array) -> bool: return e[4])
	var through := passed.filter(func(e: Array) -> bool: return e[0] and e[1])
	check("bot, %s: runs the staff chunks (no soft-lock, no rescue, not seated)" % tag, not stalled and not level.seated and level.rescues == r0, "rescues %d %s" % [level.rescues - r0, level.last_rescue if level.rescues > r0 else ""])
	if policy == "staff":
		check("bot, %s: breaks the panel and runs the staff corridor every time" % tag, passed.size() >= 2 and through.size() == passed.size(), "%d of %d (fell in: %s)" % [through.size(), passed.size(), passed.map(func(e: Array) -> bool: return e[2])])
		if flip:
			check("bot, upside down: the corridors really were upside down", passed.any(func(e: Array) -> bool: return e[3]))
	else:
		check("bot, %s: the main hall alone is a fine run (the corridor is optional)" % tag, passed.size() >= 2 and through.is_empty())


## found by the release-candidate soak: everything owed after a door (or glyph) was built in ONE frame (a 100-240 ms hitch)
func _burst_test() -> void:
	var df := await _door_run(0)
	await _cross_in(df, "azrael")               # (builds as it goes)
	df = await _door_run(0)
	var par := df.get_parent() as Node3D
	player.teleport(par.to_global(Vector3(-3.2, 0.05, df.decide_z + 1.0)), 0.0, 0.0)
	var worst := 0
	var added := 0
	var z := level.next_z0
	for k in 60:
		player.velocity = Vector3(0, 0, -12.0)
		await get_tree().physics_frame
		var n := int(round((z - level.next_z0) / ChunkLib.LEN))
		z = level.next_z0
		worst = maxi(worst, n)
		added += n
	check("the chunks owed after a door are built one per frame, never in a burst", worst == 1 and added >= 2, "%d chunks, at most %d in a frame" % [added, worst])


## THREADABILITY, not just "a dark lane exists": for every beam hall and speed, from EVERY entry phase, is there one path
## through ALL its beams? Searched over x (0.25 m) along the run, steering no harder than 25 degrees (a player can do 45).
const STEER := 0.47               ## sideways metres per forward metre (tan 25 deg)

func _threadable(beams: Array, speed: float, phase0: float) -> bool:
	var c := BeamPass.load_cfg()
	var half_d := float(c.patch_d) * 0.5
	var half_w := float(c.patch_w) * 0.5
	var probes: Array = []
	var first := 0.0
	var last := -48.0
	for d: Dictionary in beams:
		var b := BeamPass.new()
		b.side = float(d.side)
		b.period_k = float(d.get("period_k", 1.0))
		probes.append([b, float(d.z), float(d.get("phase", 0.0))])
		first = minf(first, float(d.z)) if first != 0.0 else float(d.z)
	var z := 0.0                                              # from the chunk's entry
	var dz := 0.5
	var nx := 45                                              # x from -5.5 to 5.5
	var reach: Array[bool] = []
	reach.resize(nx)
	for i in nx:
		reach[i] = absf(-5.5 + i * 0.25) <= 2.0               # you come in somewhere near the middle
	var t := 0.0
	var spread := int(floor(STEER * dz / 0.25))
	var acc := 0.0
	while z > last:
		z -= dz
		t += dz / speed
		acc += STEER * dz / 0.25
		spread = int(floor(acc))
		acc -= spread
		var next: Array[bool] = []
		next.resize(nx)
		for i in nx:
			var ok := false
			for j in range(maxi(0, i - spread), mini(nx, i + spread + 1)):
				if reach[j]:
					ok = true
					break
			if ok:
				var x := -5.5 + i * 0.25
				for pr: Array in probes:
					var b: BeamPass = pr[0]
					if absf(z - float(pr[1])) < half_d and absf(x - b.patch_x(phase0 + float(pr[2]) + t / b.period_for(speed))) < half_w:
						ok = false
						break
			next[i] = ok
		reach = next
		if not reach.has(true):
			break
	for pr: Array in probes:
		(pr[0] as BeamPass).free()
	return reach.has(true)


func _beam_path_test() -> void:
	var bad := []
	for id: String in ["beam_hall", "beam_pews"]:
		for v: Dictionary in Mechanics.variants(id):
			for spd: float in [14.0, 18.0, 22.0]:
				var stuck := 0
				for k in 64:
					if not _threadable(v.beams, spd, k / 64.0):
						stuck += 1
				if stuck > 0:
					bad.append("%s/%s at %.0f m/s: no path from %d of 64 phases" % [id, v.name, spd, stuck])
	check("beam: a path through ALL of a hall's beams exists from every entry phase, at every speed (25 deg steering)", bad.is_empty(), str(bad))
