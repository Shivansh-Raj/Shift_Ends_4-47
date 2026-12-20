extends Node
## Frame time + draw calls while running through Run Mode (windowed, vsync off). Dev tools: tailwind + pinned Gap.
## usage: Godot --path . res://tests/perf_run.tscn -- [assist_speed] [render_height]

func _ready() -> void:
	Game.is_test = true
	Game.dev = true
	Game.force_boot = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var args := OS.get_cmdline_user_args()
	Game.assist_speed = float(args[0]) if args.size() > 0 else 16.0
	if args.size() > 1:
		Game.render_height = int(args[1])
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	var tb := Time.get_ticks_msec()
	while not main.get("ready_to_play"):
		await get_tree().process_frame
	print("READY after %.1f s" % ((Time.get_ticks_msec() - tb) / 1000.0))
	await get_tree().create_timer(0.5).timeout
	var level: RunLevel = main.get("view").level
	InputRouter.sim = true
	level.pursuer.dev_pin = 9.0
	# the player is moved along the corridor by hand (ignoring obstacles) so chunk streaming is exercised at speed
	level.player.set_physics_process(false)
	var times: Array[float] = []
	var draws: Array[int] = []
	var objs: Array[int] = []
	var t_end := Time.get_ticks_msec() + 25000
	var last := Time.get_ticks_usec()
	print("pipelines canvas/mesh/surface/draw/spec ", _pipes())
	while Time.get_ticks_msec() < t_end:
		await get_tree().process_frame
		level.player.global_position += Vector3(0, 0, -Game.assist_speed * (1.0 / 60.0))
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		times.append(ms)
		if ms > 60.0:
			print("   pipelines ", _pipes())
			print("   spike %.0f ms at t=%.1fs z=%.0f chunks=%d" % [ms, (Time.get_ticks_msec() - (t_end - 25000)) / 1000.0, level.player.global_position.z, level.chunks.size()])
		last = now
		draws.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		objs.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)))
	print("pipelines at end ", _pipes())
	times.sort()
	var n := times.size()
	var sum := 0.0
	for x in times: sum += x
	var dsum := 0
	var dmax := 0
	for d in draws:
		dsum += d
		dmax = maxi(dmax, d)
	var osum := 0
	for o in objs: osum += o
	print("PERF RUN  assist=%.0f  frames=%d  avg %.2f ms  p95 %.2f  p99 %.2f  max %.2f  | draw calls avg %d max %d | objects avg %d | distance %.0f m  chunks live %d" % [
		Game.assist_speed, n, sum / n, times[int(n * 0.95)], times[int(n * 0.99)], times[n - 1], dsum / n, dmax, osum / n, -level.player.global_position.z, level.chunks.size()])
	print("VRAM %.0f MB  render_height %d" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0, Game.render_height])
	get_tree().quit()


static func _pipes() -> Array:
	var out := []
	for k in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		out.append(RenderingServer.get_rendering_info(k))
	return out
