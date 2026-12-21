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
		_gating_tests()
		await _director_tests()
		await _beam_rule_tests()
		await _beam_bot_tests()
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
