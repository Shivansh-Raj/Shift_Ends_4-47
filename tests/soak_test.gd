extends "res://tests/run_bot_test.gd"
## M4 SOAK: the bot plays N seeded runs of `secs` seconds each (half of them fighting, half striking glyphs).
## Per run: soft-lock (stall), falls, seated, dropped chunk (you ever got near the end of what was built), Director
## violations, rebases, threshold reached. Memory (objects, nodes, static) is sampled after every run.
## usage: Godot --headless --path . --fixed-fps 120 res://tests/soak_test.tscn -- runs=200 secs=180 out=<file>

func run() -> void:
	player = level.player
	player.fell.connect(func() -> void: fall_count += 1)
	var A := {"runs": "20", "secs": "180", "out": "", "start": "0", "policy": ""}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		A[kv[0]] = kv[1]
	await step(20)
	var stalls := 0
	var dropped := 0
	var viol := 0
	var mem: Array = []
	var t_wall := Time.get_ticks_msec()
	var f: FileAccess = null
	if A.out != "":
		f = FileAccess.open(A.out, FileAccess.WRITE)
	for i in range(int(A.start), int(A.start) + int(A.runs)):
		fight = i % 2 == 0
		glyph_policy = A.policy if A.policy != "" else ("strike" if i % 4 < 2 else "skip")
		level.force_sequence([])
		level._forced = []
		level.start_run(1000 + i)
		await step(5)
		_done.clear()
		_stall_t = 0.0
		var drop := false
		var n := int(float(A.secs) * 120)
		var seated := 0
		var stalled := false
		var f0 := fall_count
		for k in n:
			await get_tree().physics_frame
			if level.seated:
				seated += 1
				level.start_run(5000 + i * 10 + seated)
				_done.clear()
				await get_tree().physics_frame
				continue
			bot()
			if _stall_t > 6.0:
				stalled = true
				_dump_contacts()
				print("   STALL at z=%.1f x=%.1f y=%.2f chunk=%s flip=%s state=%d up=%s vel=%s on_floor=%s" % [player.global_position.z, player.global_position.x, player.global_position.y, level.current_chunk().get("id", "?"), level.current_chunk().get("flip", false), player.state, player.up, player.velocity, player.is_on_floor()])
				break
			if level.waiting_glyph == null and player.global_position.z - level.next_z0 < ChunkLib.LEN * 0.5:
				drop = true
		var dist := -player.global_position.z + level.origin_shift
		var rec := {"run": i, "seed": level.run_seed, "fight": fight, "stalled": stalled, "dropped": drop, "falls": fall_count - f0, "seated": seated,
			"violations": level.violations.size(), "rebases": level.rebases, "distance": int(dist), "threshold": level._threshold_done,
			"flipped": level.dial.flipped, "objects": Performance.get_monitor(Performance.OBJECT_COUNT), "nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			"static_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1), "wall_s": int((Time.get_ticks_msec() - t_wall) / 1000)}
		print("SOAK ", JSON.stringify(rec))
		if f:
			f.store_line(JSON.stringify(rec))
			f.flush()
		stalls += 1 if stalled else 0
		dropped += 1 if drop else 0
		viol += level.violations.size()
		mem.append(rec.nodes)
	# memory: compare the average of the first and last quarter (a single end-of-run snapshot depends on which chunks are loaded)
	var q := maxi(1, mem.size() / 4)
	var first := 0.0
	var last := 0.0
	for k in q:
		first += float(mem[mini(k + 1, mem.size() - 1)]) / q
		last += float(mem[mem.size() - 1 - k]) / q
	var growth := (last - first) / maxf(first, 1.0)
	check("soak: no soft-locks", stalls == 0, "%d" % stalls)
	check("soak: no dropped chunk", dropped == 0, "%d" % dropped)
	check("soak: Director never broke a rule", viol == 0, "%d" % viol)
	check("soak: node count bounded (last quarter within 10% of the first)", growth < 0.10, "%+.1f%% (first-quarter mean %.0f -> last-quarter mean %.0f nodes)" % [growth * 100.0, first, last])
	print("\n=== SOAK ===")
	for rr in results:
		print(rr)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


## BLOCKERS #3 forensics: everything the (slightly fattened) player capsule overlaps when it stalls.
func _dump_contacts() -> void:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = player.RADIUS + 0.15
	cap.height = player.STAND_HEIGHT + 0.3
	q.shape = cap
	q.transform = Transform3D(player.global_basis, player.global_position + player.up * player.STAND_HEIGHT * 0.5)
	q.exclude = [player.get_rid()]
	for hit in player.get_world_3d().direct_space_state.intersect_shape(q, 16):
		var o: Object = hit.collider
		var n := o as Node3D
		print("   CONTACT ", o, " path=", n.get_path() if n else "?", " pos=", n.global_position if n else "?", " class=", o.get_class(), " shape=", hit.shape)
		if n:
			for ch in n.get_children():
				if ch is CollisionShape3D:
					print("      shape ", (ch as CollisionShape3D).shape, " at ", (ch as CollisionShape3D).global_position, " size ", (ch as CollisionShape3D).shape.get("size"))
