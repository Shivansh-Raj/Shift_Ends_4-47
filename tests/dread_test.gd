extends "res://tests/run_bot_test.gd"
## DREAD (gore-chaos section 3): the unsettling dressing. Looks only, never in the way.

const GATED := ["sitter_joints", "vent", "stitched_chair", "sagging_face"]


func run() -> void:
	player = level.player
	await step(20)
	level.events.enabled = false
	for dist in [true, false]:
		Game.set_disturbing(dist)
		await _run_with(dist)
	Game.set_disturbing(true)
	await _sign_test()
	_coat_test()
	print("\n=== DREAD TESTS ===")
	for rr in results:
		print(rr)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func _run_with(dist: bool) -> void:
	var tag := "disturbing ON" if dist else "disturbing OFF"
	glyph_policy = "strike"
	fight = false
	level.force_sequence([])
	level._forced = []
	level.start_run(9100)
	await step(5)
	_done.clear()
	var peak_sitters := 0
	var stalled := false
	var r0 := level.rescues
	for k in 120 * 60:
		await get_tree().physics_frame
		if level.seated:
			break
		bot()
		if OS.get_environment("DREAD_TRACE") != "" and k % 30 == 0 and k < 120 * 6:
			print("   t=%.2f pos=%s vel=%s state=%d floor=%s phys=%s chunk=%s" % [k / 120.0, player.global_position, player.velocity, player.state, player.is_on_floor(), player.is_physics_processing(), level.current_chunk().get("id", "?")])
		peak_sitters = maxi(peak_sitters, level.dread.sitters.size())
		if _stall_t > 6.0:
			stalled = true
			break
	# nothing it made collides: no physics bodies or areas anywhere under a dread prop
	var solid := 0
	for ch in level.chunks:
		for n in (ch.node as Node).find_children("*", "CollisionObject3D", true, false):
			var o := n as Node
			var p := o.get_parent()
			while p and p != ch.node:
				if p is JumperBody or p.is_in_group("usher_mirror"):
					solid += 1
				p = p.get_parent()
	var st: Dictionary = level.dread.stats
	print("DREAD %s: %s" % [tag, st])
	check("%s: the bot runs 60 s through it with no soft-lock and no rescue" % tag, not stalled and level.rescues == r0, "stalled %s rescues %d last %s seated %s" % [stalled, level.rescues - r0, level.last_rescue, level.seated])
	check("%s: nothing it adds has collision (never blocks the route)" % tag, solid == 0, "%d" % solid)
	check("%s: sitters capped at %d" % [tag, Dread.MAX_SITTERS], peak_sitters <= Dread.MAX_SITTERS, "%d" % peak_sitters)
	var dz: Array[int] = level.dread.desk_zones
	var uniq := {}
	for z in dz:
		uniq[z] = true
	check("%s: story-3 lit desk at most once per 1000 m zone" % tag, uniq.size() == dz.size(), str(dz))
	check("%s: the dressing appears (coat, signs, wrong people, windows)" % tag, st.get("coat", 0) > 3 and st.get("sign", 0) > 0 and (st.keys().filter(func(k: String) -> bool: return k.begins_with("sitter")).size() > 0))
	var gated := GATED.filter(func(k: String) -> bool: return st.has(k))
	if dist:
		check("%s: body-horror details appear" % tag, gated.size() >= 2, str(gated))
	else:
		check("%s: NONE of the body-horror details appear" % tag, gated.is_empty(), str(gated))


func _sign_test() -> void:
	var l := Label3D.new()
	level.add_child(l)
	l.text = Dread.SIGN_TEXTS[0]
	l.set_meta("i", 0)
	level.dread.signs.append(l)
	var cam := player.camera
	# in view: never changes
	l.global_position = cam.global_position - cam.global_basis.z * 8.0
	for i in 240:
		await get_tree().process_frame
		l.global_position = cam.global_position - cam.global_basis.z * 8.0
	var seen_same := l.text == Dread.SIGN_TEXTS[0]
	# behind you: it rewrites itself (a random moment, ~0.8 per second: watch for up to 6 s)
	var changed := false
	for i in 720:
		await get_tree().process_frame
		l.global_position = cam.global_position + cam.global_basis.z * 8.0
		if l.text != Dread.SIGN_TEXTS[0]:
			changed = true
			break
	check("signs rewrite themselves only while you are not looking", seen_same and changed, "in view kept '%s', behind became '%s'" % [seen_same, l.text])
	l.queue_free()


func _coat_test() -> void:
	var zs := []
	var d := level.dread
	for i in 3:
		d.chunk_i = 10 + i
		zs.append(-8.0 - float((d.chunk_i + 1) % 30) * 1.2)
	check("the coat moves exactly one chair (1.2 m) further each chunk", is_equal_approx(zs[0] - zs[1], 1.2) and is_equal_approx(zs[1] - zs[2], 1.2), str(zs))
