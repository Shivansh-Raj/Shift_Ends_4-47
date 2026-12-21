extends "res://tests/run_bot_test.gd"
## FIRST LAUNCH FROM A CLEAN SAVE, as a player gets it (the real Main; not test mode): loading screen, content notice,
## the prologue at real speed, the tutorial, then the first real run. Run it with a throwaway HOME so it is truly clean
## and your own save is never touched:  HOME=/tmp/x Godot --path . res://spike/first_launch.tscn -- out=<dir>
var out := ""
var t0 := 0
var fails := 0
var frame_ms: Array[float] = []
var _last := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	t0 = Time.get_ticks_msec()
	process_mode = Node.PROCESS_MODE_ALWAYS
	DirAccess.make_dir_recursive_absolute(out)
	print("CLEAN user dir: ", OS.get_user_data_dir())
	_ok("the save is clean", not FileAccess.file_exists("user://progress.json") and not FileAccess.file_exists("user://settings.cfg"))
	Game.tuning_open = true                  # (stops Main pausing for mouse capture: this probe never grabs your mouse)
	get_window().size = Vector2i(1920, 1080)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child.call_deferred(main)
	var notice := false
	var seq: PanelSequence = null
	while seq == null:
		await get_tree().process_frame
		for c in main.get_children():
			if c is ContentNotice and not notice:
				notice = true
				_log("content notice on screen (loader warm-up done)")
				await get_tree().create_timer(1.0, true, false, true).timeout
				_shot("1_notice")
				c.close()
			if c is PanelSequence:
				seq = c
		if _s() > 600.0:
			break
	_ok("content notice shown on a clean save", notice)
	_log("prologue starts (level built and prewarmed)")
	_ok("the prologue plays on a clean save", seq != null)
	if seq:
		var p0 := _s()
		var shot := false
		_last = Time.get_ticks_usec()
		while is_instance_valid(seq) and not seq.done:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			frame_ms.append((now - _last) / 1000.0)
			_last = now
			if not shot and is_instance_valid(seq) and seq.index == 4 and seq.t > 5.0:
				shot = true
				_shot("2_prologue_p05")
		_log("prologue finished after %.0f s" % (_s() - p0))
		_perf("prologue")
	await get_tree().create_timer(0.5, true, false, true).timeout
	level = main.get("view").level
	player = level.player
	InputRouter.sim = true
	fight = true
	_ok("the first run is the tutorial", level.tutorial.active)
	_shot("3_tutorial_start")
	var r0 := level.rescues
	var fell := [0]
	player.fell.connect(func() -> void: fell[0] += 1)
	var t1 := _s()
	var furthest := 0.0
	var mid := false
	while not level.seated and _s() - t1 < 240.0:
		await get_tree().physics_frame
		_frame()
		bot()
		furthest = maxf(furthest, level.tutorial.dist())
		if not mid and furthest > 300.0:
			mid = true
			_shot("4_tutorial_300m")
	_log("tutorial: seated=%s at %.0f m after %.0f s (rescues %d, falls %d, hints %d)" % [level.seated, furthest, _s() - t1, level.rescues - r0, fell[0], level.tutorial.hints_shown])
	_perf("tutorial")
	_ok("the tutorial reaches its scripted catch (~600 m)", level.seated and furthest > 540.0)
	_ok("the tutorial is marked done", Progress.flag("tutorial_done"))
	await get_tree().create_timer(2.5, true, false, true).timeout
	_shot("5_seated")
	InputRouter.sim_reset()
	level.start_run()                            # "AGAIN?"
	await get_tree().physics_frame
	_ok("the second run is a real one (not the tutorial)", not level.tutorial.active)
	_done.clear()
	_stall_t = 0.0
	r0 = level.rescues
	var t2 := _s()
	var deaths := 0
	furthest = 0.0
	mid = false
	while _s() - t2 < 90.0:
		await get_tree().physics_frame
		_frame()
		if level.seated:
			deaths += 1
			level.start_run()
			_done.clear()
			continue
		bot()
		furthest = maxf(furthest, -player.global_position.z + level.origin_shift)
		if not mid and _s() - t2 > 30.0:
			mid = true
			_shot("6_first_run")
	_log("first run: reached %.0f m in 90 s (seated %d, rescues %d, Director violations %d)" % [furthest, deaths, level.rescues - r0, level.violations.size()])
	_perf("first run")
	_ok("the first real run plays (> 500 m, no rescue)", furthest > 500.0 and level.rescues == r0)
	_ok("it will not show the prologue or notice again", Progress.flag("prologue_seen") and Game.content_notice_seen)
	print("FIRST LAUNCH: %d failed" % fails)
	get_tree().quit(1 if fails > 0 else 0)


func _s() -> float:
	return (Time.get_ticks_msec() - t0) / 1000.0


func _log(m: String) -> void:
	print("LAUNCH %6.1f s  %s" % [_s(), m])


func _ok(n: String, v: bool) -> void:
	print("%s  %s" % ["PASS" if v else "FAIL", n])
	if not v:
		fails += 1


func _frame() -> void:
	var now := Time.get_ticks_usec()
	if Engine.get_process_frames() != _pf:
		_pf = Engine.get_process_frames()
		if _last > 0:
			frame_ms.append((now - _last) / 1000.0)
		_last = now

var _pf := 0


func _perf(tag: String) -> void:
	if frame_ms.size() < 10:
		return
	var s := frame_ms.duplicate()
	s.sort()
	var sum := 0.0
	var hitches := 0
	for f in s:
		sum += f
		if f > 30.0:
			hitches += 1
	print("LAUNCH PERF %s: %d frames avg %.1f ms p99 %.1f max %.0f, over 30 ms: %d" % [tag, s.size(), sum / s.size(), s[int(s.size() * 0.99)], s[-1], hitches])
	frame_ms.clear()
	_last = 0


func _shot(n: String) -> void:
	get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [out, n], 0.85)
