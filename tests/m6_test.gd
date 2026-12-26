extends "res://tests/run_bot_test.gd"
## M6 tests: Stubs maths, save/load round trip, corruption fallback, fragment unlock ORDER, the Incident Report from a
## fixed event log, the Seated screen crediting a real run, the Counter.

func run() -> void:
	player = level.player
	Progress.path = "user://progress_m6test.json"
	_wipe()
	await step(10)
	_stubs()
	_save_load()
	_corrupt()
	_fragments()
	_report()
	await _seated()
	_counter()
	_wipe()
	print("\n=== M6 TESTS ===")
	for rr in results:
		print(rr)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func _wipe() -> void:
	for p in [Progress.path, Progress.path + ".bad", Progress.path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	Progress.load_file()


func _stubs() -> void:
	var r := {"distance": 1234, "kills": 7, "near_misses": 3, "parries": 2, "rewrites": 1, "best_chain": 9, "pb": true}
	check("Stubs maths: 12 + 7 + 6 + 4 + 3 + 9 + 5 = 46", RunScore.stubs_for(r) == 46, str(RunScore.stubs_for(r)))
	check("Stubs: an empty run earns nothing", RunScore.stubs_for({"distance": 40}) == 0)


func _save_load() -> void:
	_wipe()
	Progress.inc("runs", 3)
	Progress.data.stubs = 77
	Progress.data.best.distance = 1500
	(Progress.data.fragments as Array).append("f_001")
	Progress.set_flag("last_was_pb", true)
	Progress.save()
	Progress.data = {}
	var ok := Progress.load_file()
	check("save/load round trip", ok and Progress.count("runs") == 3 and int(Progress.data.stubs) == 77 and int(Progress.data.best.distance) == 1500 and Progress.data.fragments == ["f_001"] and Progress.flag("last_was_pb"))
	check("the save is written atomically (no .tmp left behind)", not FileAccess.file_exists(Progress.path + ".tmp"))


func _corrupt() -> void:
	var f := FileAccess.open(Progress.path, FileAccess.WRITE)
	f.store_string("{ this is not json at all")
	f.close()
	var ok := Progress.load_file()
	check("corrupt save: falls back to a fresh one and keeps the broken file", not ok and int(Progress.data.stubs) == 0 and FileAccess.file_exists(Progress.path + ".bad"))
	f = FileAccess.open(Progress.path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 999, "stubs": 5}))
	f.close()
	check("unknown save version: falls back to fresh", not Progress.load_file() and int(Progress.data.stubs) == 0)
	_wipe()


func _fragments() -> void:
	_wipe()
	var got: Array[String] = []
	var runs := [{"distance": 50}, {"distance": 1200}, {"distance": 2000}, {"distance": 2000}, {"distance": 2000}]
	for i in runs.size():
		Progress.inc("runs")
		if i == 3:
			Progress.inc("kills_total", 10)
		var m := Meta.close_run(runs[i])
		got.append(m.fragment.get("id", "-"))
	check("fragments unlock strictly in story order (a met condition further on waits its turn)", got == ["f_001", "f_002", "-", "f_003", "-"], str(got))
	Progress.inc("rewrites_total")
	var m2 := Meta.close_run({"distance": 100})
	check("the next one in line unlocks as soon as its own condition is met", m2.fragment.get("id", "") == "f_004", str(m2.fragment.get("id", "")))
	check("credited Stubs accumulate", int(Progress.data.stubs) == m2.total_stubs and m2.total_stubs > 0)
	_wipe()


func _report() -> void:
	var s := RunScore.new()
	s.begin()
	for k in ["kill", "near_miss", "kill", "kill", "parry"]:
		s.style(k)
	s.highlight("broke his grip with 0.4 s to spare", 3.5)
	s.highlight("a shutter missed you at 21 m/s", 2.2)
	s.highlight("rewrote reality at 812 m", 2.5)
	s.highlight("minor thing", 0.1)
	var run := s.summary(1432.0, 128.0)
	run["pb"] = true
	var card := IncidentReport.compose(run, ["azrael", "Respectable."])
	check("Incident Report: distance, best chain, three best highlights, a companion quip",
		card.lines[0].contains("1432") and card.lines[2].contains("x5") and card.highlights.size() == 3 and not str(card.highlights).contains("minor") and str(card.highlights).contains("broke his grip") and str(card.highlights).contains("rewrote") and str(card.highlights).contains("chain of 5") and card.quip == 'OPERATIONS: "Respectable."' and card.verdict.contains("PERSONAL BEST"), str(card))
	s.free()


func _seated() -> void:
	_wipe()
	level.force_sequence([["vault_row", 1.0]])
	level.start_run(31)
	await step(10)
	level.score.style("kill")
	level.score.style("near_miss")
	level.pursuer.dev_pin = 0.0
	player.global_position.z = -450.0
	await step(2)
	level.pursuer.gap = 0.0
	var ended := [{}]
	level.run_ended.connect(func(r: Dictionary) -> void: ended[0] = r, CONNECT_ONE_SHOT)
	await step(20)
	var m := level.last_meta
	check("being seated credits the run (Stubs, best, fragment 1)", level.seated and m.get("stubs", 0) > 0 and int(Progress.data.stubs) == m.stubs and m.fragment.get("id", "") == "f_001", str(m.keys()))
	check("the run record carries the score for the Seated screen", ended[0].has("stubs") and ended[0].has("best_chain"), str(ended[0].keys()))
	var t0 := Time.get_ticks_msec()
	level.start_run(32)
	await step(1)
	check("retry is instant (< 4 s; start_run < 400 ms)", Time.get_ticks_msec() - t0 < 400 and not level.seated, "%d ms" % (Time.get_ticks_msec() - t0))


func _counter() -> void:
	var c := CounterView.new()
	add_child(c)
	c.open()
	var txt := c._list.text + c._body.text
	check("the Counter lists earned fragments by name and hides the rest", txt.contains("THE CORRIDOR SMELLS OF SOAP") and txt.contains("? ? ?") and txt.contains("PERMITS"))
	c.queue_free()
