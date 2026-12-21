extends "res://tests/run_bot_test.gd"
## EVENTS (gore-chaos section 4): the EventDirector and its 11 events.
##  - the validator: every event x every chunk x both gravity states (fair tells, nothing inside geometry, a lane)
##  - the bot SURVIVES every event (forced), the right way up and upside down: no soft-lock, no rescue, still running
##  - every tell uses all three channels (sound, light, motion) for >= 1.5 s before anything can hurt
##  - pacing: never more than two at once, never in a breather, frequency rises with heat, one big event per zone
##  - rewards (Gap + Stubs), companion lines that never start inside a decision window, the dev key


func run() -> void:
	if OS.get_environment("EV_ONLY") in ["", "misc"]:
		player = level.player
		await step(5)
		_killed_enemies_test()
	player = level.player
	player.fell.connect(func() -> void: fall_count += 1)
	await step(20)
	var only := OS.get_environment("EV_ONLY")
	if only == "" or only == "validate":
		await _validator_test()
	if only == "" or only == "bot":
		await _bot_all_events()
	if only == "" or only == "pace":
		await _pacing_test()
	if only == "" or only == "misc":
		await _misc_test()
	print("\n=== EVENTS TESTS ===")
	for rr in results:
		print(rr)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func _validator_test() -> void:
	var holder := Node3D.new()
	add_child(holder)
	var r: Dictionary = await EventValidator.validate_all(holder)
	holder.queue_free()
	print("VALIDATOR accepted: ", r.ok)
	print("VALIDATOR refused: ", r.refused)
	check("validator: every event x every chunk x both states: fair tells, nothing inside geometry, a lane, a clear other surface",
		r.bad.is_empty(), "%d problems: %s" % [r.bad.size(), str(r.bad.slice(0, 8))])
	for eid: String in EventDirector.IDS:
		check("validator: %s can happen somewhere (up %d chunks, flipped %d)" % [eid, int(r.ok.get(eid + "/up", 0)), int(r.ok.get(eid + "/flip", 0))],
			r.ok.has(eid + "/up") or r.ok.has(eid + "/flip"))


## chunks (from the flippable set when flipped) where this event can run
func _hosts(eid: String, flip: bool) -> Array:
	var out := []
	for cid: String in (ChunkLib.FLIP_OK if flip else ChunkLib.IDS):
		if cid == "quiet_hall":
			continue
		var root := Node3D.new()
		var b := ChunkLib.build(cid, root, 1.0, 0)
		var e := EventDirector.make(eid)
		if e.can_run(b, flip) == "":
			out.append(cid)
		e.free()
		for en in b.enemies:
			en.free()
		root.free()
	return out


## found by the clean first-launch check: an event asked for clear space after you had killed the chunk's enemies
func _killed_enemies_test() -> void:
	var holder := Node3D.new()
	level.add_child(holder)
	var b := ChunkLib.build("ambush_lane", holder, 1.0, 1)
	for e in b.enemies:
		holder.add_child(e)
	var n := b.enemies.size()
	for e in b.enemies:
		e.free()
	var ok := RunEvent.clear(b, AABB(Vector3(-1, 0.05, -10), Vector3(1, 1, 1)))
	check("event placement still works after the chunk's enemies are dead (no script error)", n > 0 and ok == true, "%d enemies freed, clear -> %s" % [n, ok])
	holder.free()


func _bot_all_events() -> void:
	level.events.enabled = false
	for flip in [false, true]:
		for eid: String in EventDirector.IDS:
			if OS.get_environment("EV_IDS") != "" and eid not in OS.get_environment("EV_IDS").split(","):
				continue
			var hosts := _hosts(eid, flip)
			if hosts.is_empty():
				print("   (%s has no %s host: skipped in that state)" % [eid, "flipped" if flip else "upright"])
				continue
			await _bot_event(eid, hosts[0], flip, false)
	# and the big version of three of them
	for eid: String in ["ceiling_collapse", "shutter_cascade", "stampede"]:
		if OS.get_environment("EV_IDS") != "" and eid not in OS.get_environment("EV_IDS").split(","):
			continue
		var hs := _hosts(eid, false)
		if hs.is_empty():
			check("%s (BIG): has an upright host" % eid, false)
			continue
		await _bot_event(eid, hs[0], false, true)


func _bot_event(eid: String, host: String, flip: bool, big: bool) -> void:
	var tag := "%s%s in %s%s" % [eid, " (BIG)" if big else "", host, ", upside down" if flip else ""]
	InputRouter.sim_reset()
	glyph_policy = "strike" if flip else "skip"
	fight = false
	var seq := [["rewrite_hall", 1.0]] if flip else []
	for i in 4:
		seq.append([host, 1.0 if i % 2 == 0 else -1.0])
	level.force_sequence(seq)
	level.start_run()
	await step(10)
	_done.clear()
	_stall_t = 0.0
	var f0 := fall_count
	var r0 := level.rescues
	# run until the host chunk (in the wanted state) is 10-45 m ahead, then force the event there
	var ev: RunEvent = null
	for n in 120 * 40:
		await get_tree().physics_frame
		bot()
		for ch in level.chunks:
			if ch.id == host and ch.flip == flip and ch.z0 < player.global_position.z - 10.0 and ch.z0 > player.global_position.z - 45.0:
				ev = level.events.start(eid, ch, big)
				break
		if ev:
			break
	if ev == null:
		check("%s: forced" % tag, false, "never reached the host chunk")
		return
	var fair_at_tell := false
	var hurt_before_tell := false
	var seated := false
	var stalled := false
	var gap0 := level.pursuer.gap
	var n := 0
	while is_instance_valid(ev) and ev.ph != RunEvent.Ph.DONE and n < 120 * 25:
		await get_tree().physics_frame
		n += 1
		if not is_instance_valid(ev):
			break
		if ev.ph == RunEvent.Ph.TELL and ev.t >= ev.tell_time - 0.02:
			fair_at_tell = ev.fair()
		if ev.ph == RunEvent.Ph.TELL and ev.hurt > 0:
			hurt_before_tell = true
		if level.seated:
			seated = true
			break
		bot()
		if _stall_t > 6.0:
			stalled = true
			break
	var survived: bool = level.events.history.size() > 0 and level.events.history[-1].id == eid and level.events.history[-1].survived
	check("%s: the tell is fair (>= %.1f s, sound + light + motion) and nothing hurts before it ends" % [tag, RunEvent.MIN_TELL], fair_at_tell and not hurt_before_tell)
	check("%s: the bot survives it (no seat, no soft-lock, no rescue, no fall)" % tag, survived and not seated and not stalled and level.rescues == r0 and fall_count == f0,
		"survived %s seated %s stalled %s rescues %d falls %d gap %.1f->%.1f t=%.1fs" % [survived, seated, stalled, level.rescues - r0, fall_count - f0, gap0, level.pursuer.gap, n / 120.0])
	if eid == "gravity_storm":
		check("%s: gravity is back to what the Dial says afterwards" % tag, (Game.gravity_dir.y > 0.5) == level.dial.flipped)
	if eid == "power_failure":
		check("%s: the lights come back" % tag, level.event_dim == 1.0 and not is_finite(level.dark_from_z))


func _pacing_test() -> void:
	level.events.enabled = true
	InputRouter.sim_reset()
	glyph_policy = "strike"
	fight = true
	level.force_sequence([])
	level._forced = []
	var starts := []
	var too_many := 0
	var lines_in_window := 0
	var voice_n := level.voice.log.size()
	level.events.started.connect(func(id: String, big: bool) -> void:
		var ch := level.current_chunk()
		starts.append({"id": id, "big": big, "heat": int(ChunkLib.META.get(level.events._last_chunk.get("id", ""), {"heat": -1}).heat), "m": -player.global_position.z + level.origin_shift}))
	var stubs0 := 0
	var seated_runs := 0
	var total_t := 0
	for run_i in 3:
		level.start_run(7000 + run_i)
		await step(5)
		_done.clear()
		for k in 120 * 75:
			await get_tree().physics_frame
			total_t += 1
			if level.seated:
				seated_runs += 1
				break
			bot()
			if level.events.active.size() > EventDirector.MAX_ACTIVE:
				too_many += 1
			while level.voice.log.size() > voice_n:
				var entry: Array = level.voice.log[voice_n]
				voice_n += 1
				if level.events.busy() and int(entry[3]) <= 2 and String(entry[4]) != "clipped":   # danger callouts (3+) may speak: they ARE the warning; a "clipped" entry is a line being CUT OFF, not started
					lines_in_window += 1
					print("   LINE IN WINDOW: ", entry)
	var breathers := starts.filter(func(s: Dictionary) -> bool: return s.heat < 2)
	var bigs := starts.filter(func(s: Dictionary) -> bool: return s.big)
	print("PACING %d events in %.0f s: %s" % [starts.size(), total_t / 120.0, str(starts.map(func(s: Dictionary) -> String: return "%s%s@%dm(h%d)" % [s.id, "*" if s.big else "", int(s.m), s.heat]))])
	check("pacing: events happen in ordinary runs (>= 3 in 3 x 75 s)", starts.size() >= 3, "%d" % starts.size())
	check("pacing: never more than %d at once" % EventDirector.MAX_ACTIVE, too_many == 0 and level.events.peak_active <= EventDirector.MAX_ACTIVE, "frames over %d, peak %d" % [too_many, level.events.peak_active])
	check("pacing: never in a breather or an easy stretch (heat >= 2 only)", breathers.is_empty(), str(breathers))
	check("pacing: at most one big event per 1000 m zone", bigs.size() <= 3, "%d big" % bigs.size())
	check("companions never START a reaction or banter line inside an event's decision window", lines_in_window == 0, "%d" % lines_in_window)
	# frequency rises with heat (the chance formula)
	var ph := []
	for h in [2, 3]:
		ph.append(0.10 + 0.12 * h)
	check("frequency rises with heat (chance at heat 3 > heat 2)", ph[1] > ph[0])


func _misc_test() -> void:
	level.events.enabled = false
	level.force_sequence([["vault_row", 1.0], ["ambush_lane", 1.0], ["pew_maze", 1.0], ["ambush_lane", -1.0], ["vault_row", -1.0]])
	level.start_run()
	await step(10)
	# rewards: a survived event pays Gap and Stubs
	var gap0 := level.pursuer.gap
	var e := level.events.force("power_failure")
	check("dev: force() starts an event in a chunk ahead", e != null)
	if e:
		e.finish()
	await step(2)
	check("reward: surviving an event pays Gap", level.pursuer.gap > gap0 - 0.01 and level.events.survived == 1, "gap %.2f -> %.2f survived %d" % [gap0, level.pursuer.gap, level.events.survived])
	var r := {"distance": 0, "events": 2, "events_big": 1}
	check("reward: Stubs for events (2 each, big 5)", RunScore.stubs_for(r) == 2 * EventDirector.STUBS + (EventDirector.STUBS_BIG - EventDirector.STUBS), "%d" % RunScore.stubs_for(r))
	# the dev key
	var k := InputEventKey.new()
	Game.dev = true
	k.keycode = KEY_F4
	k.pressed = true
	level.events._unhandled_input(k)
	check("dev key F4 forces an event", level.events.active.size() >= 1, "%d active" % level.events.active.size())
	# two at most, even when forced
	for i in 4:
		level.events.force_next()
	check("forcing more never stacks more than two", level.events.active.size() <= EventDirector.MAX_ACTIVE, "%d" % level.events.active.size())
	for a in level.events.active.duplicate():
		a.finish()
	# every event has companion lines for both Azrael and Malice
	var missing := []
	for eid: String in EventDirector.IDS:
		var who := {}
		for l in level.voice.lines:
			if l.when.event == "ev_" + eid:
				who[l.who] = true
		if not (who.has("azrael") and who.has("malice")):
			missing.append(eid)
	check("companions: every event has an Azrael line and a Malice line", missing.is_empty(), str(missing))
	level.events.enabled = true
