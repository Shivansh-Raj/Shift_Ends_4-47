extends Node
## THE SHIFT frame cost at fixed views (CPU and GPU render time, draw calls, primitives). -- label=<name>
## Works on any build that has OfficeMain (used to compare before/after a visual pass).

var label := "now"
var om: Node


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("label="):
			label = a.substr(6)
	Game.is_test = true
	InputRouter.sim = true
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	om = load("res://src/office/office_main.gd").new()
	add_child(om)
	for i in 30:
		await get_tree().process_frame
	var p: Node3D = om.world().player
	for l in ["begin 1 00:12", "advance 00:25"]:
		ActionScript.execute(l, Shift)       # the 204 meeting is on (attendees visible)
	var vps: Array[RID] = [get_viewport().get_viewport_rid()]
	for sv in om.find_children("*", "SubViewport", true, false):
		vps.append((sv as SubViewport).get_viewport_rid())
	for vp in vps:
		RenderingServer.viewport_set_measure_render_time(vp, true)
	var views := {"desk_seated": [], "corridor": [Vector3(1.0, 0.05, 1.5), Vector3(20.0, 1.3, 1.5)],
		"copy_room": [Vector3(9.3, 0.05, 6.5), Vector3(9.5, 0.8, 8.2)], "archive": [Vector3(19.0, 0.05, 5.0), Vector3(20.0, 0.9, 8.8)],
		"pod_overview": [Vector3(-1.0, 0.05, 5.0), Vector3(-8.0, 0.6, -3.0)],
		"meeting_204": [Vector3(16.6, 0.05, -1.2), Vector3(14.0, 0.95, -3.0)], "corridor_glass": [Vector3(15.0, 0.05, 1.6), Vector3(14.0, 1.0, -2.8)]}
	for v: String in views:
		var at: Array = views[v]
		if not at.is_empty():
			if p.get("seat") != null:
				p.call("stand_up", true)
				for i in 4:
					await get_tree().process_frame
			p.call("teleport", at[0], 0.0)
			for i in 4:
				await get_tree().process_frame
			p.call("look_at_point", at[1])
		for i in 60:
			await get_tree().process_frame
		var cpu := 0.0
		var gpu := 0.0
		var dc := 0.0
		var prim := 0.0
		var n := 120
		for i in n:
			await get_tree().process_frame
			cpu += RenderingServer.get_frame_setup_time_cpu()
			for vp in vps:
				cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
				gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
			dc += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			prim += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		print("PERF %s %s cpu_ms=%.2f gpu_ms=%.2f draws=%d prims=%d fps=%d" % [label, v, cpu / n, gpu / n, int(dc / n), int(prim / n), Engine.get_frames_per_second()])
	get_tree().quit()
