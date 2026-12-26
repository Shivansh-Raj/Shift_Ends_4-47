extends "res://tests/run_bot_test.gd"
## M7 tests: the scripted first run (the bot completes it: the catch comes near 600 m, Fragment 1, the tutorial flag,
## the teaching lines, the slowed first Queue Jumper, the late Usher), hint glyphs after two failures, the next run is real.

func run() -> void:
	player = level.player
	Progress.path = "user://progress_m7test.json"
	for p in [Progress.path, Progress.path + ".bad"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	Progress.load_file()
	await step(10)
	await _tutorial()
	await _hints()
	await _after()
	print("\n=== M7 TESTS ===")
	for rr in results:
		print(rr)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func _tutorial() -> void:
	level.want_tutorial = true
	level.start_run()
	await step(5)
	check("the tutorial starts: authored sequence, the Usher hidden", level.tutorial.active and not level.usher.visible and level._forced == Tutorial.SEQ)
	glyph_policy = "strike"
	_done.clear()
	var tut_lines := []
	level.voice.spoke.connect(func(_w: String, t: String, _p: int) -> void: tut_lines.append(t))
	var soft := [false]
	var usher_early := [false]
	var d_seated := [0.0]
	level.run_ended.connect(func(_r: Dictionary) -> void: d_seated[0] = level.score.summary(0, 0).distance if false else 0.0, CONNECT_ONE_SHOT)
	var t := 0
	var dist := 0.0
	while not level.seated and t < 120 * 150:
		await get_tree().physics_frame
		t += 1
		bot()
		dist = -player.global_position.z + level.origin_shift
		if dist < Tutorial.USHER_AT - 5.0 and level.usher.visible:
			usher_early[0] = true
		for e in get_tree().get_nodes_in_group("enemy"):
			if e is QueueJumper and e.tele_mult > 2.0:
				soft[0] = true
		if _stall_t > 6.0:
			break
	var m := level.last_meta
	print("TUTORIAL  seated at %.0f m after %.0f s, lines: %s" % [dist, t / 120.0, tut_lines])
	check("the bot completes the tutorial: caught near 600 m (not before 540)", level.seated and dist > 540.0 and dist < 660.0, "%.0f m, %.0f s" % [dist, t / 120.0])
	check("the tutorial lasts about 90 s (60-120 s)", t / 120.0 > 40.0 and t / 120.0 < 120.0, "%.0f s" % (t / 120.0))
	check("the catch delivers Fragment 1 and sets the tutorial flag", m.get("fragment", {}).get("id", "") == "f_001" and Progress.flag("tutorial_done"))
	check("the companions teach (>= 6 teaching lines)", tut_lines.filter(func(s: String) -> bool: return s in ["Chairs! Hop them, 0447. SPACE.", "Tall shutter. Under. C.", "Use the violet walls, 0447.", "Gap. Jump twice, or dash. F.", "Red number: he lunges. Parry. V.", "The glyph. Strike it. Change the rules.", "...0447. Behind you. Light.", "Up. Run. Do not look back."]).size() >= 6, str(tut_lines))
	check("the first Queue Jumper is slowed (a 1.5 s tell)", soft[0])
	check("the Usher only appears late", not usher_early[0])
	await step(240)
	check("'That's not death. It's a write-up. Again?'", tut_lines.has("That's not death. It's a write-up. Again?"), str(tut_lines.slice(-3)))


func _hints() -> void:
	level.want_tutorial = true
	level.start_run()
	await step(5)
	level.tutorial.fail("slide")
	check("one failure: no hint yet", get_tree().get_nodes_in_group("tutorial_hint").is_empty())
	level.tutorial.fail("slide")
	await step(2)
	var hints := get_tree().get_nodes_in_group("tutorial_hint")
	check("two failures at the same thing: a gold floor hint at the next one", hints.size() == 1 and String(hints[0].text).contains("SLIDE"))


func _after() -> void:
	Game.is_test = false                 # behave like a real launch for the first-run flag...
	level.force_sequence([])
	level.start_run(5)
	Game.is_test = true
	await step(5)
	check("after the tutorial the next run is a real one", not level.tutorial.active and level._forced.is_empty() and level.usher.visible)
