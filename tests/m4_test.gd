extends "res://tests/run_bot_test.gd"
## M4 tests: chunk validator, Director rules (heat waves, breathers, no skill triple, no repeat, seeding), streaming depth,
## origin rebase, zone threshold. The long soak is tests/soak_test (run in the background: tools/soak.sh).

func run() -> void:
	player = level.player
	await step(20)
	_validator()
	await _director()
	await _rebase()
	await _bot_new_chunks()
	print("\n=== M4 TESTS ===")
	for rr in results:
		print(rr)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func _validator() -> void:
	var all_ok := true
	var n := 0
	for id: String in ChunkLib.IDS + ChunkLib.GLYPH_IDS + ["records_threshold"]:
		for m in [1.0, -1.0]:
			for v in int(ChunkLib.META[id].variants):
				var bad := ChunkValidator.validate(id, m, v)
				n += 1
				if not bad.is_empty():
					all_ok = false
					print("   VALIDATOR %s mirror %d variant %d: %s" % [id, m, v, bad])
	check("validator: every chunk x mirror x variant obeys the authoring rules", all_ok, "%d builds" % n)
	check("at least 14 Waiting Room chunks", ChunkLib.IDS.size() >= 14, "%d" % ChunkLib.IDS.size())


func _deal(seed: int, n: int) -> Array:
	level.force_sequence([])
	level._forced = []
	level.start_run(seed)
	await step(2)
	while level.history.size() < n:
		level.waiting_glyph = null
		level._add_next()
		while level.chunks.size() > 8:
			var ch: Dictionary = level.chunks.pop_front()
			(ch.node as Node).queue_free()
		if level.history.size() % 40 == 0:
			await step(1)
	return level.history.map(func(h: Dictionary) -> String: return "%s/%d" % [h.id, h.variant])


func _director() -> void:
	var a := await _deal(1234, 300)
	var hist := level.history.duplicate(true)
	var viol := level.violations.duplicate()
	var counts := {}
	var triples := 0
	var repeats := 0
	var breathers := 0
	var heat_err := 0.0
	for i in hist.size():
		var h: Dictionary = hist[i]
		counts[h.id] = counts.get(h.id, 0) + 1
		if i >= 2 and hist[i - 1].skill == h.skill and hist[i - 2].skill == h.skill and h.skill != "rest" and h.skill != "rewrite":
			triples += 1
		if i >= 1 and hist[i - 1].id == h.id:
			repeats += 1
		if h.heat == 0:
			breathers += 1
	var line := ""
	var ids := counts.keys()
	ids.sort()
	for id in ids:
		line += "%s %d, " % [id, counts[id]]
	print("DISTRIBUTION (300 chunks, seed 1234): ", line)
	print("   heat sequence (first 30): ", hist.slice(0, 30).map(func(h: Dictionary) -> int: return h.heat))
	check("Director: no skill triple in 300 chunks", triples == 0 and viol.is_empty(), "triples %d, logged %s" % [triples, viol])
	check("Director: never the same chunk twice in a row", repeats == 0, "repeats %d" % repeats)
	check("Director: a breather in every wave (about 1 chunk in 5)", breathers >= 300 / 5 - 12, "%d breathers" % breathers)
	# (variety mechanic chunks are gated by distance and teach-first: this deal never moves the player; variety_test covers them)
	check("Director: every chunk gets dealt", ChunkLib.IDS.all(func(id: String) -> bool: return counts.get(id, 0) > 0 or ChunkLib.META[id].has("mechanic")), "%d kinds" % counts.size())
	var b := await _deal(1234, 60)
	var c := await _deal(98765, 60)
	check("Director: same seed -> same run", a.slice(0, 60) == b)
	check("Director: different seed -> different run", b != c)
	# waves get hotter: mean target heat of the 3rd wave above the 1st
	var w1 := 0.0
	var w3 := 0.0
	for i in 4:
		w1 += hist[i].heat
		w3 += hist[10 + i].heat
	check("Director: waves heat up", w3 > w1, "wave 1 heat %.0f, wave 3 heat %.0f" % [w1, w3])


func _rebase() -> void:
	level.force_sequence([["quiet_hall", 1.0]])
	level.start_run(7)
	await step(4)
	var dist0 := level.telemetry.distance
	# carry the player down the corridor until past the rebase line
	var target := -(level.REBASE_AT + 40.0)
	while player.global_position.z > target and level.rebases == 0:
		player.global_position.z -= 2.0
		player.velocity = Vector3(0, 0, -14)
		await get_tree().physics_frame
		check_streaming()
	for i in 30:
		await get_tree().physics_frame
	var ch := level.current_chunk()
	var q := PhysicsRayQueryParameters3D.create(player.global_position + Vector3(0, 1, 0), player.global_position + Vector3(0, -3, 0), 1)
	var floor_ok := not player.get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	check("origin rebase happened during a breather", level.rebases >= 1 and absf(player.global_position.z) < 100.0, "rebases %d z %.0f shift %.0f" % [level.rebases, player.global_position.z, level.origin_shift])
	check("after the rebase you are still inside a chunk, on a floor", not ch.is_empty() and floor_ok, "chunk %s" % ch.get("id", "-"))
	check("the rebase did not count as distance", level.telemetry.distance - dist0 < level.REBASE_AT + 120.0, "%.0f m" % (level.telemetry.distance - dist0))
	check("streaming always kept 5 chunks ahead", _stream_ok, _stream_msg)
	level.start_run(8)
	await step(2)
	check("a new run undoes the shift", is_zero_approx(level.origin_shift) and absf(level.chunks[0].z0) < 0.01)


var _stream_ok := true
var _stream_msg := ""

func check_streaming() -> void:
	var ahead := player.global_position.z - level.next_z0
	if level.waiting_glyph == null and ahead < (level.AHEAD_CHUNKS - 1) * ChunkLib.LEN:
		_stream_ok = false
		_stream_msg = "only %.0f m built ahead at z %.0f" % [ahead, player.global_position.z]


func _bot_new_chunks() -> void:
	var seq := []
	for id in ["pew_maze", "coat_rail", "turnstiles", "quiet_hall", "records_threshold"]:
		seq.append([id, 1.0])
		seq.append([id, -1.0])
	level.force_sequence(seq)
	level.start_run(3)
	await step(10)
	_done.clear()
	var r := await run_for(80.0, -(30.0 + ChunkLib.LEN * seq.size() - 8.0))
	check("bot traverses the 5 new chunks x 2 mirrors", not r.stalled and r.seated == 0 and player.global_position.z < -(30.0 + ChunkLib.LEN * seq.size() - 10.0), "z=%.0f stalled=%s falls=%d seated=%d" % [r.z, r.stalled, r.falls, r.seated])
