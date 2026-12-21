extends Node
## Performance of the REAL run with the new look: the player is carried at `speed`, up to 12 Queue Jumpers stay alive around them and are
## killed steadily. usage: ... res://spike/perf_real.tscn -- secs=40 grade=1 gore=1 vsync=0 [out=file] [boot=1]
var A := {"secs": "40", "grade": "1", "gore": "1", "vsync": "0", "out": "", "speed": "16", "boot": "1", "n": "12", "events": "0", "recipes": "1", "chunk_log": "0", "governor": "0", "variety": "0"}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		A[kv[0]] = kv[1]
	Game.is_test = true
	Game.force_boot = A.boot == "1"
	Game.grade = int(A.grade)
	Game.brutality = int(A.gore)
	Game.disturbing = true
	Gore.governor_in_tests = A.governor == "1"
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if A.vsync == "1" else DisplayServer.VSYNC_DISABLED)
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_window().size = Vector2i(1920, 1080)
	var t0 := Time.get_ticks_msec()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	while not main.get("ready_to_play"): await get_tree().process_frame
	var load_s := (Time.get_ticks_msec() - t0) / 1000.0
	var level: RunLevel = main.get("view").level
	InputRouter.sim = true
	level.pursuer.dev_pin = 4.0
	if A.variety == "1":
		# story-variety: every mechanic chunk, mixed with ordinary ones (their richest variants)
		level.force_sequence([["vault_row", 1.0, false, 0], ["beam_hall", 1.0, false, 1], ["ambush_lane", 1.0, false, 1], ["number_fork", 1.0, false, 1],
			["shutter_row", -1.0, false, 0], ["form_hall", 1.0, false, 1], ["beam_pews", -1.0, false, 0], ["door_fork", 1.0, false, 0],
			["crawler_drop", 1.0, false, 0], ["staff_corridor", -1.0, false, 0], ["quiet_hall", 1.0, false, 0], ["beam_hall", -1.0, false, 2]])
		level.start_run()
		await get_tree().process_frame
	level.player.set_physics_process(false)
	await get_tree().create_timer(1.0).timeout
	var last := Time.get_ticks_usec()
	var start := Time.get_ticks_msec()
	var w: Array[float] = []
	var acc := {}
	var cnt := 0
	var draws := 0
	var spikes := []
	var kills := 0
	var kt := 0.0
	var mx_g := 0
	var mx_d := 0
	var mx_crowd := 0
	var mx_lights := 0
	var mx_active := 0
	var ev_t := 0.0
	var n_ev := 0
	var mem_t := 0.0
	var mem := []
	Gore.reset_peak()
	while Time.get_ticks_msec() - start < float(A.secs) * 1000.0:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		w.append(ms)
		if ms > 30.0: spikes.append("%.0f@%.1fs" % [ms, (Time.get_ticks_msec() - start) / 1000.0])
		level.player.global_position += Vector3(0, 0, -float(A.speed) * minf(ms, 50.0) / 1000.0)
		level.player.velocity = Vector3(0, 0, -float(A.speed))
		var P := level.look.perf if level.look else null
		if P:
			for k in P.raw: acc[k] = acc.get(k, 0.0) + P.raw[k]
			cnt += 1
		draws = maxi(draws, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
		kt += ms / 1000.0
		if kt > 0.45:
			kt = 0.0
			var live := []
			for q in get_tree().get_nodes_in_group("enemy"):
				if q is QueueJumper and not q.dead and absf(q.global_position.z - level.player.global_position.z) < 40.0: live.append(q)
			while live.size() < int(A.n):
				var e := QueueJumper.new()
				level.add_child(e)
				e.global_position = level.player.global_position + Vector3(randf_range(-4, 4), 0.1, -randf_range(10, 30))
				live.append(e)
			live.sort_custom(func(a, b) -> bool: return a.global_position.z > b.global_position.z)
			var info := DamageInfo.new()
			info.amount = 500.0
			info.kind = ["melee", "heavy", "blast"][kills % 3]
			info.heavy = true
			info.direction = Vector3(0.2, 0, -1)
			if kills % 4 == 3: live[0].frozen_t = 1.0
			if A.recipes == "1":
				live[0].death_cause = Deaths.all()[kills % Deaths.all().size()]     # every recipe, in turn
			level.player.combat.viewmodel.play_melee(kills % 3, 0.05, 0.09, 0.17)
			live[0].take_hit(info)
			kills += 1
		mx_g = maxi(mx_g, Gore.live_gibs())
		mx_d = maxi(mx_d, Gore.live_decals())
		mx_crowd = maxi(mx_crowd, level.events.crowd)
		mx_lights = maxi(mx_lights, level.events.light_count())
		mx_active = maxi(mx_active, level.events.active.size())
		if A.events == "1":
			ev_t += ms / 1000.0
			if ev_t > 7.0 and level.events.active.size() < 2:
				ev_t = 0.0
				var id := level.events.force_next(n_ev % 5 == 4)
				if id != "":
					n_ev += 1
		if mem_t < (Time.get_ticks_msec() - start) / 1000.0:
			mem_t += 60.0
			mem.append("%d:%.0fMB/%.1fms/g%d" % [int(mem_t / 60.0), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, _win_avg(w, 600), Gore.governor])
	var s := w.duplicate()
	s.sort()
	var tot := 0.0
	for x in s: tot += x
	var over := 0
	for x in s: if x > 17.5: over += 1
	var sl := ""
	var g := 0.0
	for k in acc:
		sl += "%s %.2f  " % [k, acc[k] / cnt]
		g += acc[k] / cnt
	var line := "REAL grade=%s gore=%s vsync=%s | load %.1f s | %d frames, fps %.0f, avg %.2f p99 %.2f max %.1f ms, >17.5ms %d | GPU %.2f ms: %s| draws max %d | VRAM %.0f MB | kills %d, gibs max %d, decals max %d, governor %d | spikes>30ms: %s" % [A.grade, A.gore, A.vsync, load_s, s.size(), 1000.0 * s.size() / tot, tot / s.size(), s[int(s.size() * 0.99)], s[-1], over, g, sl, draws, SpikePerf.vram_mb(), kills, mx_g, mx_d, Gore.governor, str(spikes)]
	line += " | gore peak %s | events %d (survived %d), crowd max %d, event lights max %d, active max %d | RAM MB by minute %s | watchdog trips %d" % [str(Gore.peak), n_ev, level.events.survived, mx_crowd, mx_lights, mx_active, str(mem), level.look.gpu.trips if level.look else -1]
	print(line)
	if A.out != "":
		var f := FileAccess.open(A.out, FileAccess.READ_WRITE) if FileAccess.file_exists(A.out) else FileAccess.open(A.out, FileAccess.WRITE)
		f.seek_end()
		f.store_line(line)
	get_tree().quit()


func _win_avg(w: Array[float], n: int) -> float:
	var t := 0.0
	var k := 0
	for i in range(maxi(0, w.size() - n), w.size()):
		t += w[i]
		k += 1
	return t / maxf(k, 1)
