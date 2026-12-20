extends "res://tests/run_bot_test.gd"
## M3 exit tests: the Dial + Rule Glyph (gravity rewrite).
##  - strike by sword, gun, power  - Gap +1.0 on a rewrite  - the blend: >= 0.4 s, peak roll rate <= 700 deg/s, comfort 0.9 s
##  - a flip never puts the player inside geometry  - the safe frame  - the Director pauses past an unresolved glyph and
##    builds what comes next for the state you chose  - the bot traverses the glyph chunk and every flippable chunk in BOTH states

var gap_log: Array = []


func _ready() -> void:
	super._ready()


func run() -> void:
	player = level.player
	player.fell.connect(func() -> void: fall_count += 1)
	level.pursuer.gap_changed.connect(func(d: float, r: String) -> void: gap_log.append([d, r]))
	await step(30)
	if OS.get_environment("M3_ONLY") == "traverse":
		await _traverse_test()
		get_tree().quit()
		return
	for how in ["sword", "gun", "power"]:
		await _strike_test(how)
	await _blend_test(false)
	await _blend_test(true)
	await _director_test()
	await _traverse_test()
	print("\n=== M3 TESTS ===")
	for rr in results:
		print(rr)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func _glyph_run(extra: Array = []) -> RuleGlyph:
	InputRouter.sim_reset()
	Game.comfort_roll = false
	level.force_sequence([["rewrite_hall", 1.0]] + extra)
	level.start_run()
	await step(6)
	level.pursuer.dev_pin = 0.0
	level.pursuer.gap = 6.0
	for g in get_tree().get_nodes_in_group("glyph"):
		return g
	return null


## stand 4 m before the glyph, in line with it, facing down the corridor
func _stand_before(g: RuleGlyph, dist := 4.0) -> void:
	player.teleport(Vector3(g.global_position.x - 0.8, 0.05, g.global_position.z + dist), 0.0, 0.0)
	await step(4)


func _strike_test(how: String) -> void:
	var g := await _glyph_run()
	check("glyph chunk built with a glyph", g != null)
	if g == null:
		return
	gap_log.clear()
	await _stand_before(g, 2.2 if how == "sword" else 8.0)
	await step(2)
	match how:
		"sword":
			player.head.rotation.x = 0.25
			tap("attack")
		"gun":
			_aim_at(g.global_position)
			tap("shoot")
		"power":
			_aim_at(g.global_position)
			player.combat.powers.freeze_cd = 0.0
			tap("freeze")
	await step(40)
	var rewrite := gap_log.filter(func(e: Array) -> bool: return e[1] == "rewrite")
	check("glyph struck by %s" % how, g.was_struck and level.dial.flipped, "struck=%s flipped=%s" % [g.was_struck, level.dial.flipped])
	check("Gap +1.0 on rewrite (%s)" % how, rewrite.size() == 1 and is_equal_approx(rewrite[0][0], Pursuer.D_REWRITE), str(rewrite))
	check("gravity points up and the INVERSION rule is active (%s)" % how, Game.gravity_dir.is_equal_approx(Vector3.UP) and Rules.active.get("id", "") == "inversion")


func _overlaps() -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = PlayerController.RADIUS - 0.03
	cap.height = player._shape.height - 0.06
	q.shape = cap
	q.transform = player._col.global_transform
	q.collision_mask = PlayerController.LAYER_WORLD
	q.exclude = [player.get_rid()]
	return not player.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _blend_test(comfort: bool) -> void:
	var g := await _glyph_run()
	Game.comfort_roll = comfort
	await _stand_before(g, 6.0)
	# strike while running, at speed, wherever the run has put you: worst case is mid-stride near a wall
	InputRouter.sim_hold("move_forward", true)
	for x in [0.0, 4.4]:
		if x > 0.0:
			g = await _glyph_run()
			Game.comfort_roll = comfort
			player.teleport(Vector3(x, 0.05, g.global_position.z + 6.0), 0.0, 0.0)
			InputRouter.sim_hold("move_forward", true)
			await step(4)
		var peak := 0.0
		var t := 0.0
		var inside := 0
		var immune := true
		var blending := false
		var dur := 0.0
		g.strike()
		for i in 240:
			await get_tree().physics_frame
			if player._blend_t >= 0.0:
				blending = true
				dur = player._blend_t
				peak = maxf(peak, player.last_roll_rate_deg)
				if player.take_damage(5.0, player.global_position):
					immune = false
			if _overlaps():
				inside += 1
		var tag := "%s, x=%.1f" % ["comfort" if comfort else "normal", x]
		check("blend ran (%s)" % tag, blending)
		check("blend >= %.1f s (%s)" % [0.9 if comfort else 0.4, tag], dur >= (0.89 if comfort else 0.39), "%.2f s" % dur)
		check("peak roll rate <= %d deg/s (%s)" % [int(PlayerController.MAX_ROLL_RATE_DEG), tag], peak <= PlayerController.MAX_ROLL_RATE_DEG, "%.0f deg/s" % peak)
		check("never inside geometry during or after the flip (%s)" % tag, inside == 0, "%d frames overlapping" % inside)
		check("no damage during the rewrite (safe frame) (%s)" % tag, immune)
		check("standing on the ceiling afterwards (%s)" % tag, player.is_on_floor() and player.up.y < -0.99 and absf(player.global_position.y - ChunkLib.FLIP_F) < 0.2, "y=%.2f up=%s" % [player.global_position.y, player.up])
	InputRouter.sim_reset()
	Game.comfort_roll = false


func _director_test() -> void:
	var g := await _glyph_run([["vault_row", 1.0]])
	var gl_end: float = level.chunks[1].z0 - level.chunks[1].len
	check("streaming pauses after an unresolved glyph", is_equal_approx(level.next_z0, gl_end) and level.chunks.size() == 2, "chunks %d" % level.chunks.size())
	g.strike()
	check("the glyph ignores hits until you are inside its chunk", not g.resolved)
	await _stand_before(g, 6.0)
	g.strike()
	await step(3)
	check("after a strike, the next chunk is built upside down", level.chunks.size() > 2 and level.chunks[2].flip, "chunks %d" % level.chunks.size())
	g = await _glyph_run([["vault_row", 1.0]])
	player.teleport(Vector3(0, 0.05, g.global_position.z - 2.0), 0.0, 0.0)
	await step(5)
	check("after a miss, the next chunk is built the right way up", g.resolved and not g.was_struck and level.chunks.size() > 2 and not level.chunks[2].flip)
	check("the glyph is never within 1 s of a threat in either state", _glyph_spacing_ok())


func _glyph_spacing_ok() -> bool:
	var b := ChunkLib.build("rewrite_hall", Node3D.new(), 1.0)
	for t in b.threats:
		if t.kind != "glyph" and absf(t.z - (-18.0)) < 22.0 and t.z < -18.0:
			return false
	return b.glyph != null


func _traverse_test() -> void:
	# glyph (struck) -> every flippable chunk, both mirrors, upside down -> glyph (built upside down, struck) -> back the right way up
	glyph_policy = "strike"
	var seq := [["rewrite_hall", 1.0]]
	for id in ChunkLib.FLIP_OK:
		seq.append([id, 1.0])
		seq.append([id, -1.0])
	seq.append(["rewrite_hall", -1.0])
	seq.append(["vault_row", 1.0])
	seq.append(["rewrite_hall", 1.0])          # finally one that the bot SKIPS: stays the right way up
	seq.append(["shutter_row", 1.0])
	level.force_sequence(seq)
	level.start_run()
	await step(10)
	_done.clear()
	var flips_box := [0]                       # (a lambda captures ints by value: count in an array)
	level.dial.rewritten.connect(func(_f: bool) -> void: flips_box[0] += 1)
	var end_z := -(30.0 + ChunkLib.LEN * seq.size() - 8.0)
	var f0 := fall_count
	var n := 0
	var stalled := false
	var flipped_at_end := false
	var true_z := func() -> float: return player.global_position.z - level.origin_shift     # M4 rebases the origin
	while true_z.call() > end_z and n < 120 * 200:
		await get_tree().physics_frame
		n += 1
		if level.seated:
			break
		# the last glyph is skipped on purpose
		if glyph_policy == "strike" and level.chunks.size() > 0 and true_z.call() < -(30.0 + ChunkLib.LEN * (seq.size() - 3)):
			glyph_policy = "skip"
		bot()
		if _stall_t > 6.0:
			stalled = true
			break
	var flipped_chunks := level.chunks.filter(func(c: Dictionary) -> bool: return c.flip).size()
	check("bot traverses the glyph chunk + all %d flippable chunks x 2 mirrors upside down, and back" % ChunkLib.FLIP_OK.size(),
		not stalled and not level.seated and true_z.call() <= end_z, "z=%.0f stalled=%s seated=%s t=%.0fs" % [true_z.call(), stalled, level.seated, n / 120.0])
	check("two rewrites happened (down->up, up->down), the skipped glyph changed nothing", flips_box[0] == 2 and not level.dial.flipped, "flips %d flipped %s" % [flips_box[0], level.dial.flipped])
	check("no falls while traversing", fall_count == f0, "falls %d" % (fall_count - f0))
	print("TRAVERSE  %.0f m in %.0f s (avg %.1f m/s), %d rewrites" % [-true_z.call(), n / 120.0, -true_z.call() / maxf(n / 120.0, 0.1), flips_box[0]])
