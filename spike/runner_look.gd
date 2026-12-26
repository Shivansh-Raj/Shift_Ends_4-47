extends Node
## 2026-12-26: the runner aligned with THE SHIFT, in the real game: office signs and cabinets on the walls, the office
## cast's faces on the runner's people. usage: ... res://spike/runner_look.tscn -- out=<abs dir>
var out := "user://runner_look"
var level: RunLevel


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	DirAccess.make_dir_recursive_absolute(out)
	Game.is_test = true
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	while not main.get("ready_to_play"):
		await get_tree().process_frame
	level = main.get("view").level
	InputRouter.sim = true
	level.pursuer.dev_pin = 8.0
	level.events.enabled = false
	level.start_run()
	await get_tree().create_timer(0.8).timeout
	var shots := 0
	var z := -20.0
	while shots < 6 and z > -900.0:
		level.player.teleport(Vector3(0, 0.05, z), 0.0, 0.0)
		for i in 20:
			await get_tree().physics_frame
			level.player.velocity = Vector3.ZERO
		var near_body := false
		for q in get_tree().get_nodes_in_group("enemy"):
			if q is Node3D and absf((q as Node3D).global_position.z - z + 10.0) < 12.0:
				near_body = true
		var has_sign := false
		for l: Label3D in level.find_children("*", "Label3D", true, false):
			if l.text in SpikeLook.OFFICE_ROOMS and absf(l.global_position.z - z + 8.0) < 10.0:
				has_sign = true
		if near_body or has_sign or shots == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/run_%02d.png" % [out, shots])
			print("shot %d at z %.0f body=%s sign=%s" % [shots, z, near_body, has_sign])
			shots += 1
		z -= 14.0
	get_tree().quit()
