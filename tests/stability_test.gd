extends "res://tests/run_bot_test.gd"
## STABILITY (gore-chaos section 0): regressions for BLOCKERS #3, the upside-down vault_row soft-lock.
##  - running into a bench corner at a shallow angle slides you past it (Godot's 15 deg grounded wall stop is gone), both states
##  - the stuck guard frees you from a wall you cannot pass, onto clear floor, both states
##  - the guard never fires in ordinary play (bot)


func run() -> void:
	player = level.player
	player.fell.connect(func() -> void: fall_count += 1)
	await step(20)
	for flip in [false, true]:
		await _corner_test(flip)
		await _guard_test(flip)
	await _bot_no_rescue()
	_gpu_guard_test()
	await _rebase_test()
	print("\n=== STABILITY TESTS ===")
	for rr in results:
		print(rr)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


## A run of vault_rows, upside down if `flip` (the bot strikes the opening glyph). Returns the first matching chunk once the
## player is inside it.
func _vault_chunk(flip: bool) -> Dictionary:
	InputRouter.sim_reset()
	level.stuck_guard = true
	glyph_policy = "strike" if flip else "skip"
	var seq := [["rewrite_hall", 1.0]] if flip else []
	for i in 6:
		seq.append(["vault_row", 1.0 if i % 2 == 0 else -1.0])
	level.force_sequence(seq)
	level.start_run()
	await step(10)
	_done.clear()
	for n in 120 * 40:
		await get_tree().physics_frame
		bot()
		for ch in level.chunks:
			if ch.id == "vault_row" and ch.flip == flip and player.global_position.z < ch.z0 - 1.0 and player.global_position.z > ch.z0 - 8.0:
				return ch
	return {}


## Aim the player along the floor: `deg` off straight ahead (-z), toward x side `side` (+1/-1).
func _face(deg: float, side: float) -> void:
	var d := Vector3(sin(deg_to_rad(deg)) * side, 0.0, -cos(deg_to_rad(deg)))
	var f := (-player.global_basis.z).slide(player.up).normalized()
	player.rotate_object_local(Vector3.UP, f.signed_angle_to(d, player.up))
	player.head.rotation.x = 0.0


func _corner_test(flip: bool) -> void:
	var tag := "upside down" if flip else "upright"
	var ch := await _vault_chunk(flip)
	check("reached a %s vault_row" % tag, not ch.is_empty())
	if ch.is_empty():
		return
	# bench 2 (z -24): spans x -1..6 in the chunk; mirror and the flip each swap the side. Its corner is where the stall was.
	var m: float = ch.mirror * (-1.0 if flip else 1.0)
	var corner_x := -1.0 * m              # the bench's end; the open lane is beyond it
	var open_side := -m
	var face_z: float = ch.z0 - 24.0 + 0.7
	var surf := ChunkLib.FLIP_F if flip else 0.0
	level.stuck_guard = false
	var worst := ""
	for deg in [6.0, 10.0, 15.5, 20.0]:
		InputRouter.sim_reset()
		player.catch_at(Vector3(corner_x, surf, face_z + PlayerController.RADIUS + 0.02) + player.up * 0.02, Vector3.ZERO)
		_face(deg, open_side)
		player.velocity = (-player.global_basis.z).slide(player.up).normalized() * 14.0
		InputRouter.sim_hold("move_forward", true)
		var passed := false
		for k in 180:
			await get_tree().physics_frame
			if player.global_position.z < face_z - 1.6:
				passed = true
				break
		if not passed:
			worst += " %.1f deg (stuck at x=%.2f z=%.2f)" % [deg, player.global_position.x, player.global_position.z - ch.z0]
	InputRouter.sim_reset()
	level.stuck_guard = true
	check("%s: running into the bench corner 6-20 deg off its face slides you past it within 1.5 s" % tag, worst == "", worst)


func _guard_test(flip: bool) -> void:
	var tag := "upside down" if flip else "upright"
	var ch := await _vault_chunk(flip)
	if ch.is_empty():
		check("%s guard: reached the chunk" % tag, false)
		return
	# an unclimbable wall right in front of you, wall to wall, floor to ceiling of the walkable band
	var wall := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(12.0, 2.6, 0.6)
	cs.shape = bx
	wall.add_child(cs)
	level.add_child(wall)
	var surf := ChunkLib.FLIP_F if flip else 0.0
	var pz := player.global_position.z
	wall.global_position = Vector3(0, surf + player.up.y * 1.3, pz - 1.2)
	var r0 := level.rescues
	var t := 0
	while level.rescues == r0 and t < 120 * 4:
		await get_tree().physics_frame
		InputRouter.sim_hold("move_forward", true)
		t += 1
	var freed := level.rescues > r0
	var p := player.global_position
	check("%s guard: a blocking wall triggers a rescue within 2.5 s" % tag, freed and t <= 300, "rescued %s after %.2f s" % [freed, t / 120.0])
	check("%s guard: you land past the wall, on the walkable side" % tag, freed and p.z < pz - 1.6 and (p.y - surf) * player.up.y > -0.01, "z %.2f (wall %.2f) y %.2f" % [p.z, pz - 1.2, p.y])
	await step(30)
	check("%s guard: and you keep running (not inside anything)" % tag, player.global_position.z < p.z - 2.0, "moved %.2f m" % (p.z - player.global_position.z))
	wall.queue_free()
	InputRouter.sim_reset()


func _bot_no_rescue() -> void:
	InputRouter.sim_reset()
	level.stuck_guard = true
	level.force_sequence([])
	level._forced = []
	glyph_policy = "strike"
	level.start_run(1402)            # the seed that stalled in the soak
	await step(5)
	_done.clear()
	var stalled := false
	for k in 120 * 90:
		await get_tree().physics_frame
		if level.seated:
			break
		bot()
		if _stall_t > 6.0:
			stalled = true
			break
	check("bot, 90 s on the stall seed (strikes every glyph): no soft-lock and no rescue needed", not stalled and level.rescues == 0,
		"stalled %s rescues %d %s" % [stalled, level.rescues, level.last_rescue])


## BLOCKERS #0 containment: the watchdog logic (the real hang cannot be produced headless; tools/gpu_regress.sh does that)
func _gpu_guard_test() -> void:
	var g := GpuGuard.new()
	var trips_loading := g.feed(9000.0, 0.016, true)
	var trips_grace := g.feed(4500.0, 0.016, false)
	for i in 300:
		g.feed(9.0, 0.016, false)
	var normal := g.tripped
	var trip := g.feed(4482.0, 0.016, false)
	var again := g.feed(4482.0, 0.016, false)
	check("GPU watchdog: loading frames and the post-restart grace never trip; a normal run never trips",
		not trips_loading and not trips_grace and not normal, "loading %s grace %s normal %s" % [trips_loading, trips_grace, normal])
	check("GPU watchdog: one 4.5 s frame (the recorded near-hang) trips it, once", trip and not again and g.trips == 1, "trip %s again %s trips %d" % [trip, again, g.trips])


## the origin rebase moves the player ~600 m in coordinates: the stuck guard must not read that as "not moving"
func _rebase_test() -> void:
	level.force_sequence([["quiet_hall", 1.0]])
	level.start_run()
	await step(10)
	_done.clear()
	InputRouter.sim_reset()
	var r0 := level.rescues
	var b0 := level.rebases
	for k in 120 * 60:
		await get_tree().physics_frame
		bot()
	check("a rebase (and a new run) never triggers the stuck guard (>= 1 rebase, 0 rescues)", level.rebases >= b0 + 1 and level.rescues == r0, "rebases %d rescues %d %s" % [level.rebases - b0, level.rescues - r0, level.last_rescue])
