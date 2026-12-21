extends Node
## Integration check of the FIRST LAUNCH flow with the real Main: loading -> THE NIGHT SHIFT -> hand-off -> the first run.
## Uses a throwaway save (user://progress_spike.json), never yours. Plays the comic fast (x12) and screenshots:
##   prologue start, a mid panel, the hand-off zoom, and the run 1 s after. Prints PASS/FAIL lines.
## usage: Godot --path . res://spike/prologue_flow.tscn -- [out=build/story_flow]
var out := "build/story_flow"
var fails := 0
var _settings := PackedByteArray()

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + out))
	Progress.path = "user://progress_spike.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.path))
	Progress._loaded = false
	Progress.ensure()
	_settings = FileAccess.get_file_as_bytes(Game.SETTINGS_PATH)     # restored at the end, byte for byte
	Game.content_notice_seen = true          # (in memory only: the notice has its own test)
	Game.run_mode = true
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_window().size = Vector2i(1920, 1080)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_ok("prologue needed on a fresh save", Prologue.needed())
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	var seq: PanelSequence = null
	for k in 60 * 120:
		await get_tree().process_frame
		seq = _find_seq(main)
		if seq:
			break
	_ok("the prologue starts after loading", seq != null)
	if seq == null:
		get_tree().quit(1)
		return
	_ok("the run waits behind it (tree paused)", get_tree().paused)
	await _frames(20)
	_shot("1_start")
	seq.speed = 12.0
	var handoff := [false]
	seq.handoff.connect(func() -> void: handoff[0] = true)
	var mid := false
	var frame_ms: Array[float] = []
	var last := Time.get_ticks_usec()
	while is_instance_valid(seq) and not seq.done:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		frame_ms.append((now - last) / 1000.0)
		last = now
		if not is_instance_valid(seq) or seq.done:
			break
		if not mid and seq.index == 10 and seq.t > 4.0:
			mid = true
			_shot("2_panel11")
		if seq.index == 15 and seq._phase == "handoff" and seq._phase_t > 0.9 and not handoff[0]:
			_shot("3_handoff")
	frame_ms.sort()
	if frame_ms.size() > 10:
		var sum := 0.0
		for f in frame_ms:
			sum += f
		print("PROLOGUE PERF frames %d avg %.2f ms p99 %.2f ms max %.1f ms" % [frame_ms.size(), sum / frame_ms.size(), frame_ms[int(frame_ms.size() * 0.99)], frame_ms[-1]])
	_ok("hands off into the run", handoff[0])
	await _frames(10)
	_ok("the tree runs again", not get_tree().paused and not Game.cutscene)
	_ok("Main is ready to play", main.get("ready_to_play"))
	var lvl := main.get("view").level as RunLevel
	_ok("the run is live (not seated)", lvl != null and not lvl.seated)
	await get_tree().create_timer(1.0).timeout
	_shot("4_run")
	_ok("the prologue is marked seen", Progress.flag("prologue_seen"))
	_ok("so it will not play again", not Prologue.needed())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.path))
	if _settings.size() > 0:
		var f := FileAccess.open(Game.SETTINGS_PATH, FileAccess.WRITE)
		f.store_buffer(_settings)
		f.close()
	print("PROLOGUE FLOW: %d failed" % fails)
	get_tree().quit(1 if fails > 0 else 0)


func _find_seq(n: Node) -> PanelSequence:
	for c in n.get_children():
		if c is PanelSequence:
			return c
	return null


func _ok(name: String, ok: bool) -> void:
	print("%s  %s" % ["PASS" if ok else "FAIL", name])
	if not ok:
		fails += 1


func _frames(n: int) -> void:
	for k in n:
		await RenderingServer.frame_post_draw


func _shot(name: String) -> void:
	get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path("res://%s/%s.jpg" % [out, name]), 0.85)
