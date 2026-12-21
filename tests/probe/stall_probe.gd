extends "res://tests/run_bot_test.gd"
## Probe for BLOCKERS #3: put the player at the recorded stall spot in an upside-down vault_row.

func run() -> void:
	player = level.player
	glyph_policy = "strike"
	level.force_sequence([["rewrite_hall", 1.0], ["vault_row", 1.0], ["vault_row", -1.0], ["vault_row", 1.0], ["vault_row", -1.0]])
	level.start_run()
	await step(10)
	_done.clear()
	var c: Dictionary = {}
	for n in 120 * 40:
		await get_tree().physics_frame
		bot()
		for ch in level.chunks:
			if ch.id == "vault_row" and ch.flip and player.global_position.z < ch.z0 - 2.0 and player.global_position.z > ch.z0 - 10.0:
				c = ch
		if not c.is_empty():
			break
	print("in flipped vault_row: ", not c.is_empty(), " mirror ", c.get("mirror"), " up ", player.up)
	for xs in [1.0, -1.0, 0.98, 1.05]:
		player.global_position = Vector3(xs, 3.2, c.z0 - 22.9)
		player.velocity = Vector3(3.7 * signf(xs), 0, -13.5)
		_stall_t = 0.0
		var p0 := player.global_position
		for k in 240:
			await get_tree().physics_frame
			bot()
		print("x0=%.2f -> moved %.2f m, now x=%.2f z=%.2f y=%.2f state=%d stall_t=%.1f floor=%s" % [xs, (player.global_position - p0).length(), player.global_position.x, player.global_position.z - c.z0, player.global_position.y, player.state, _stall_t, player.is_on_floor()])
	get_tree().quit()
