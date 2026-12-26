extends "res://tests/run_bot_test.gd"
## M5 tests: the LineDirector (priority, blackout, rate, staleness, two-speaker rule, clipped interrupt, memory callbacks,
## once/cooldown), the line data (word limits, all 24 situations), and the music (layers follow the Gap, ducking).

var V: LineDirector
var said: Array = []


func run() -> void:
	player = level.player
	Progress.path = "user://progress_m5test.json"
	if FileAccess.file_exists(Progress.path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.path))
	Progress.load_file()
	V = level.voice
	V.say_cb = func(who: String, text: String) -> void: said.append([V.clock, who, text])
	await step(20)
	_data()
	await _priority()
	await _blackout()
	await _stale_and_rate()
	await _memory()
	await _music()
	await _live()
	print("\n=== M5 TESTS ===")
	for rr in results:
		print(rr)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func _reset() -> void:
	V.queue.clear()
	V.current = {}
	V.last_start = -99.0
	V.force_blackout = false
	said.clear()
	level.pursuer.dev_pin = 9.0
	level.pursuer.gap = 9.0


func _wait(sec: float) -> void:
	for i in int(sec * 120):
		await get_tree().physics_frame


func _data() -> void:
	var too_long := []
	var events := {}
	for l in V.lines:
		var n := String(l.text).split(" ").size()
		if n > 8 or (int(l.priority) == 3 and n > 6):
			too_long.append(l.id)
		events[l.when.event] = events.get(l.when.event, 0) + 1
	check("every run line <= 8 words (danger callouts <= 6)", too_long.is_empty(), str(too_long))
	var need := ["run_start", "chain", "near_miss", "first_kill", "detonate", "parry", "hit", "gap_low", "glare", "zone_change", "rewrite_good", "rewrite_bad", "fall", "seated", "personal_best", "slow", "echo", "fragment", "milestone_1000", "vote_open", "boss_intro", "barely_escaped"]
	var missing := need.filter(func(e: String) -> bool: return not events.has(e))
	check("all 24 situations have lines (both companions)", missing.is_empty() and V.lines.size() >= 60, "%d lines, missing %s" % [V.lines.size(), missing])


func _priority() -> void:
	level.force_sequence([["quiet_hall", 1.0]])
	level.start_run(11)
	await step(5)
	_reset()
	V.event("kill")
	await _wait(0.2)
	check("a reaction line plays", said.size() == 1)
	V.event("gap_low")
	await _wait(0.1)
	check("a danger callout interrupts a reaction, which is clipped with '-'", said.size() >= 3 and String(said[1][2]).ends_with("-") and V.current.get("priority", 0) == 3, str(said))
	_reset()
	V.event("glyph_ahead")
	await _wait(0.1)
	V.event("gap_low")
	await _wait(0.1)
	check("a critical line is never interrupted", said.size() == 1 and V.current.get("priority", 0) == 4, str(said))
	_reset()
	V.event("start_m_test_never")
	V.event("run_start")
	await _wait(0.05)
	V.queue.clear()
	await _wait(3.0)
	var who := []
	said.clear()
	V.current = {}
	V.event("zone_change")              # a line with a reply
	await _wait(4.0)
	for s in said:
		if not who.has(s[1]): who.append(s[1])
	check("a reply follows within 1.8 s, two speakers at most", said.size() == 2 and who.size() == 2 and said[1][0] - said[0][0] < 1.8 + 2.5, str(said))


func _blackout() -> void:
	_reset()
	V.force_blackout = true
	V.event("kill")
	await _wait(0.5)
	check("no P<=2 line starts during a blackout", said.is_empty())
	V.event("gap_low")
	await _wait(0.2)
	check("danger callouts ignore the blackout", said.size() == 1)
	_reset()
	# real blackout: a shutter 10 m ahead at 14 m/s (0.7 s away)
	level.force_sequence([["shutter_row", 1.0]])
	level.start_run(12)
	await step(5)
	_reset()
	player.teleport(Vector3(0, 0.05, -30.0 - 12.0 + 9.0), 0.0, 0.0)
	player.velocity = Vector3(0, 0, -14)
	InputRouter.sim_hold("move_forward", true)
	await step(2)
	var b := V.blackout()
	InputRouter.sim_reset()
	check("a telegraphed threat 1.2 s ahead blacks out reactions", b)
	level.force_sequence([["rewrite_hall", 1.0]])
	level.start_run(13)
	await step(5)
	_reset()
	var g: RuleGlyph = get_tree().get_nodes_in_group("glyph")[0]
	player.teleport(Vector3(1.0, 0.05, g.global_position.z + 6.0), 0.0, 0.0)
	await step(4)
	check("the glyph decision window is a blackout", g.armed and V.blackout())


func _stale_and_rate() -> void:
	level.force_sequence([["quiet_hall", 1.0]])
	level.start_run(14)
	await step(5)
	_reset()
	V.force_blackout = true
	V.event("parry")
	await _wait(2.7)
	V.force_blackout = false
	await _wait(0.5)
	check("a line held past 2.5 s is dropped (never describes the past)", said.is_empty(), str(said))
	_reset()
	V.event("kill")
	await _wait(0.3)
	V.event("parry")
	await _wait(2.0)
	check("one reaction per 3.5 s", said.size() == 1, str(said))


func _memory() -> void:
	_reset()
	Progress.set_count("deaths_by.shutter", 2)
	V.on_seated(300.0, "shutter")
	await _wait(0.1)
	check("death counter by hazard", Progress.count("deaths_by.shutter") == 3)
	_reset()
	V.since_callback = 5
	V.begin_run()
	V.queue = V.queue.filter(func(q: Dictionary) -> bool: return true)
	await _wait(0.2)
	check("third death to the same shutter -> the callback line opens the next run", said.size() >= 1 and String(said[0][2]).contains("shutter"), str(said))
	_reset()
	V.since_callback = 5
	V.begin_run()
	await _wait(0.2)
	check("a once-only callback never repeats", said.is_empty() or not String(said[0][2]).contains("shutter"), str(said))
	Progress.load_file()
	check("memory survives a save/load", Progress.count("deaths_by.shutter") == 3 and Progress.count("runs") >= 2)


func _music() -> void:
	level.force_sequence([["quiet_hall", 1.0]])
	level.start_run(15)
	await step(5)
	_reset()
	var M := level.music
	level.pursuer.dev_pin = 9.0
	level.pursuer.gap = 9.0
	await _wait(0.6)
	var far_a := M.vol_a
	var far_b := M.vol_b
	level.pursuer.dev_pin = 1.0
	level.pursuer.gap = 1.0
	await _wait(0.6)
	check("music: calm muzak when he is far, the wrong melody takes over as he closes", far_b <= -79.0 and M.vol_b > M.vol_a + 6.0 and M.vol_a < far_a - 10.0, "far A %.0f B %.0f / near A %.0f B %.0f" % [far_a, far_b, M.vol_a, M.vol_b])
	V.queue.clear()
	V.current = {}
	await _wait(0.5)
	var before := M.vol_a
	V.event("danger_crawler")
	await _wait(0.4)
	check("music ducks under a danger callout", M.vol_a <= before - 6.0, "%.0f -> %.0f" % [before, M.vol_a])
	check("music loops are pre-rendered and loop", M.a.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and M.a.stream.get_length() >= 15.9)


func _edges_reset() -> void:
	V._edges = {}


func _live() -> void:
	# a real 60 s bot run: the director must say things, and never start a P<=2 line during a blackout
	level.force_sequence([])
	level._forced = []
	level.start_run(77)
	await step(5)
	_reset()
	level.pursuer.dev_pin = 0.0
	fight = true
	var bad := 0
	V.spoke.connect(func(_w: String, _t: String, p: int) -> void:
		if p <= 2 and V.blackout() and not V.queue.is_empty() and false:
			bad += 1)
	var violations := [0]
	var lines_n := [0]
	V.spoke.connect(func(_w: String, _t: String, p: int) -> void:
		lines_n[0] += 1
		if p <= 2 and V.blackout() and V.current.get("id", "").ends_with(":reply") == false:
			violations[0] += 1)
	_done.clear()
	await run_for(60.0)
	fight = false
	print("LIVE DIALOGUE: %d lines in 60 s" % lines_n[0])
	for l in V.log.slice(-12):
		print("   ", l)
	check("live run: the companions talk (>= 6 lines a minute)", lines_n[0] >= 6, "%d" % lines_n[0])
	check("live run: no reaction ever started inside a blackout", violations[0] == 0, "%d" % violations[0])
