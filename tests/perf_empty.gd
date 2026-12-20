extends Node
func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await get_tree().create_timer(1.0).timeout
	var t0 := Time.get_ticks_usec()
	var last := t0
	var bad := 0
	var n := 0
	while (Time.get_ticks_usec() - t0) < 4e6:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		if (now - last) / 1000.0 > 22.0:
			bad += 1
		last = now
		n += 1
	print("EMPTY scene: %d frames in 4s (avg %.1f ms), frames>22ms: %d" % [n, 4000.0 / n, bad])
	get_tree().quit()
