extends "res://tests/run_bot_test.gd"
## RELEASE CANDIDATE SOAK: the real Main (full look, HUD, audio), real time, vsync off, Extreme gore, events on, every
## mechanic unlocked, and the run bot playing (fighting, stamping, choosing doors). Records every frame over 30 ms with
## what was going on. Runs restart every `run_min` minutes (restarts are part of what a long session does).
## usage: HOME=<throwaway> Godot --path . res://spike/soak_rc.tscn -- secs=1800 run_min=6 out=<file>
var A := {"secs": "1800", "run_min": "6", "out": "", "gore": "2", "only": ""}   ## only=beam_hall,quiet_hall: force these chunks in a loop
var main: Node
var frames: Array[float] = []
var hitches: Array = []                 ## [t_s, ms, chunk, events, since_restart_s]
var _last := 0
var _t0 := 0
var _restart_ms := 0
var seen := {}                          ## chunk instance id -> chunk id (each built chunk the player entered)
var forks := {}                         ## instance id -> [taken, called, yours]
var beams := {}                         ## instance id -> [noticed, passes]
var halls := {}                         ## form lecterns: id -> done
var runs := 0
var seated := 0
var stalls := 0
var rescues := 0
var falls := 0
var per_min: Array[String] = []
var peaks := {"crowd": 0, "lights": 0, "active": 0, "draws": 0, "vram": 0.0, "ram": 0.0, "nodes": 0.0}
var events_done := 0
var events_ok := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		A[kv[0]] = kv[1]
	Progress.path = "user://progress_soak.json"
	Progress._loaded = false
	Progress.ensure()
	for f in ["tutorial_done", "prologue_seen", "seen_beam", "seen_lanes", "seen_forms", "seen_doors", "seen_staff"]:
		Progress.set_flag(f)
	Game.content_notice_seen = true
	Game.run_mode = true
	Game.dev = true                                  # (only so the Gap can be pinned: the soak must not end in the chair)
	Game.tuning_open = true                          # (no mouse capture)
	Game.set_brutality(int(A.gore))
	Game.disturbing = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_window().size = Vector2i(1920, 1080)
	main = load("res://scenes/main.tscn").instantiate()
	add_child.call_deferred(main)
	while not main.get("ready_to_play"):
		await get_tree().process_frame
	level = main.get("view").level
	player = level.player
	InputRouter.sim = true
	player.fell.connect(func() -> void: falls += 1)
	await get_tree().create_timer(2.0).timeout
	_t0 = Time.get_ticks_msec()
	_begin_run()
	_last = Time.get_ticks_usec()
	get_tree().process_frame.connect(_frame)
	var next_min := 60.0
	while _t() < float(A.secs):
		await get_tree().physics_frame
		if level.seated:
			seated += 1
			_begin_run()
			continue
		bot()
		if _stall_t > 6.0:
			stalls += 1
			print("SOAK STALL ", level.current_chunk().get("id", "?"), " ", player.global_position)
			_begin_run()
		if _t() - _restart_ms / 1000.0 > float(A.run_min) * 60.0:
			_begin_run()
		if Engine.get_physics_frames() % 30 == 0:
			_observe()
		if _t() >= next_min:
			next_min += 60.0
			_minute()
	get_tree().process_frame.disconnect(_frame)
	_report()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.path))
	get_tree().quit()


func _t() -> float:
	return (Time.get_ticks_msec() - _t0) / 1000.0


func _begin_run() -> void:
	if runs > 0:
		rescues += level.rescues
		events_done += level.events.history.size()
		events_ok += level.events.survived
	runs += 1
	_restart_ms = Time.get_ticks_msec() - _t0
	level.pursuer.dev_pin = 6.0
	glyph_policy = "strike" if runs % 2 == 1 else "skip"
	door_policy = "azrael" if runs % 2 == 1 else "malice"
	staff_policy = "staff" if runs % 3 == 0 else "main"
	fight = true
	InputRouter.sim_reset()
	level.force_sequence([])
	level._forced = []
	if A.only != "":
		var seq: Array = []
		var k := 0
		for id: String in String(A.only).split(","):
			var spec := id.split(":")                  # "beam_hall:2" = that variant only
			for v in int(ChunkLib.META[spec[0]].variants):
				if spec.size() > 1 and v != int(spec[1]):
					continue
				seq.append([spec[0], 1.0 if k % 2 == 0 else -1.0, false, v])
				k += 1
		level.force_sequence(seq)
	level.start_run(4000 + runs)
	_done.clear()
	_queued.clear()
	_stall_t = 0.0


func _frame() -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _last) / 1000.0
	_last = now
	frames.append(ms)
	if ms > 60.0 and OS.get_environment("RUN_TRACE") != "":
		print("HITCH %.0f ms in %s" % [ms, level.current_chunk().get("id", "?")])
	if ms > 30.0:
		var ev: Array = level.events.active.map(func(e: RunEvent) -> String: return e.id)
		hitches.append([snappedf(_t(), 0.1), snappedf(ms, 0.1), level.current_chunk().get("id", "?"), ",".join(ev), snappedf(_t() - _restart_ms / 1000.0, 0.1)])


func _observe() -> void:
	for ch: Dictionary in level.chunks:
		var b: ChunkBuilder = ch.builder
		if player.global_position.z > ch.z0:
			continue
		seen[(ch.node as Node).get_instance_id()] = ch.id
		if b.lanes and is_instance_valid(b.lanes):
			forks[b.lanes.get_instance_id()] = [b.lanes.taken, b.lanes.called, b.lanes.yours]
		for bp in b.beams:
			if is_instance_valid(bp):
				beams[bp.get_instance_id()] = [bp.noticed, bp.passes]
		for l in b.lecterns:
			if is_instance_valid(l):
				halls[l.get_instance_id()] = l.done
	peaks.crowd = maxi(peaks.crowd, level.events.crowd)
	peaks.lights = maxi(peaks.lights, level.events.light_count())
	peaks.active = maxi(peaks.active, level.events.active.size())


func _minute() -> void:
	var n := mini(frames.size(), 3000)
	var sum := 0.0
	for i in range(frames.size() - n, frames.size()):
		sum += frames[i]
	var ram := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var vram := SpikePerf.vram_mb()
	var nodes := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	peaks.ram = maxf(peaks.ram, ram)
	peaks.vram = maxf(peaks.vram, vram)
	peaks.nodes = maxf(peaks.nodes, nodes)
	peaks.draws = maxi(peaks.draws, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
	var line := "MIN %2d  avg %.1f ms  RAM %.0f MB  VRAM %.0f MB  nodes %.0f  governor %d  hitches %d  run %d  chunk %s" % [int(_t() / 60.0), sum / maxf(n, 1), ram, vram, nodes, Gore.governor, hitches.size(), runs, level.current_chunk().get("id", "?")]
	per_min.append(line)
	print("SOAK ", line)


func _report() -> void:
	rescues += level.rescues
	events_done += level.events.history.size()
	events_ok += level.events.survived
	var s := frames.duplicate()
	s.sort()
	var tot := 0.0
	var over17 := 0
	for f in s:
		tot += f
		if f > 17.5:
			over17 += 1
	var out := []
	out.append("RC SOAK %.0f s, gore %s, events on, vsync off, 1920x1080" % [_t(), A.gore])
	out.append("frames %d  fps %.0f  avg %.2f ms  p50 %.2f  p99 %.2f  p99.9 %.2f  max %.0f  over 17.5 ms %d (%.1f%%)  over 30 ms %d (%.2f%%)" % [s.size(), 1000.0 * s.size() / tot, tot / s.size(), s[s.size() / 2], s[int(s.size() * 0.99)], s[int(s.size() * 0.999)], s[-1], over17, 100.0 * over17 / s.size(), hitches.size(), 100.0 * hitches.size() / s.size()])
	out.append("gore peak %s  event crowd max %d  event lights max %d  events active max %d  draws max %d" % [str(Gore.peak), peaks.crowd, peaks.lights, peaks.active, peaks.draws])
	out.append("RAM max %.0f MB  VRAM max %.0f MB  nodes max %.0f  governor now %d  watchdog trips %d" % [peaks.ram, peaks.vram, peaks.nodes, Gore.governor, level.look.gpu.trips if level.look else -1])
	out.append("runs %d  seated %d  stalls %d  stuck-guard rescues %d  falls %d  events %d (survived %d)" % [runs, seated, stalls, rescues, falls, events_done, events_ok])
	var by := {}
	for k in seen.values():
		by[k] = int(by.get(k, 0)) + 1
	out.append("chunks entered %d: %s" % [seen.size(), str(by)])
	var left := forks.values().filter(func(e: Array) -> bool: return int(e[0]) >= 0)
	var right := left.filter(func(e: Array) -> bool: return int(e[0]) == int(e[1]))
	var noticed := 0
	var passes := 0
	for e: Array in beams.values():
		noticed += int(e[0])
		passes += int(e[1])
	out.append("lane forks left %d (called lane taken %d)  beams passed %d (noticed %d)  lecterns seen %d (stamped %d)" % [left.size(), right.size(), passes, noticed, halls.size(), halls.values().count(true)])
	# hitch analysis
	var restart := hitches.filter(func(h: Array) -> bool: return float(h[4]) < 3.0)
	var play := hitches.filter(func(h: Array) -> bool: return float(h[4]) >= 3.0)
	var ctx := {}
	var buckets := {"30-50": 0, "50-100": 0, "100-250": 0, "250+": 0}
	for h: Array in play:
		var k := "%s%s" % [h[2], (" + " + String(h[3])) if h[3] != "" else ""]
		ctx[k] = int(ctx.get(k, 0)) + 1
		var ms: float = h[1]
		buckets["30-50" if ms < 50 else ("50-100" if ms < 100 else ("100-250" if ms < 250 else "250+"))] += 1
	var keys := ctx.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return ctx[a] > ctx[b])
	out.append("hitches > 30 ms: %d in play, %d within 3 s of a restart. in play by size %s" % [play.size(), restart.size(), str(buckets)])
	out.append("in play, by where: " + ", ".join(keys.slice(0, 12).map(func(k: String) -> String: return "%s x%d" % [k, ctx[k]])))
	var worst := play.duplicate()
	worst.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	out.append("worst 10 in play [t s, ms, chunk, events, s since restart]: " + str(worst.slice(0, 10)))
	for l in out:
		print("SOAKSUM ", l)
	if A.out != "":
		var f := FileAccess.open(A.out, FileAccess.WRITE)
		f.store_string("\n".join(out) + "\n\n" + "\n".join(per_min) + "\n\nALL HITCHES\n" + "\n".join(hitches.map(func(h: Array) -> String: return str(h))) + "\n")
		f.close()
