extends Node
## Screenshots of the variety mechanics in the real corridor with the real look.
## usage: Godot --path . res://spike/variety_shots.tscn -- out=build/variety_shots [only=beam_hall:0,beam_hall:1]
## Each "chunk:variant" is shot from 4 m inside its entry, looking down the corridor, right way up and upside down.
var A := {"out": "build/variety_shots", "only": "beam_hall:0,beam_hall:1,beam_hall:2,beam_pews:0,number_fork:0,number_fork:1", "phase": "0.3", "gore": "1"}
var level: RunLevel

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		A[kv[0]] = kv[1] if kv.size() > 1 else ""
	Game.is_test = true
	Game.dev = true
	Game.set_brutality(int(A.gore))
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_window().size = Vector2i(1920, 1080)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	while not main.get("ready_to_play"):
		await get_tree().process_frame
	level = main.get("view").level
	level.events.enabled = false
	level.pursuer.dev_pin = 9.0
	level.player.combat.viewmodel.visible = false
	main.get("hud").visible = false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + A.out))
	for spec: String in A.only.split(","):
		var p := spec.split(":")
		for flip in [false, true]:
			if flip and not Mechanics.variants(p[0])[int(p[1])].get("flip_ok", true):
				continue
			level.force_sequence([["quiet_hall", 1.0, flip, 0], [p[0], 1.0, flip, int(p[1])], ["quiet_hall", 1.0, flip, 0]])
			level.start_run()
			for k in 4:
				await get_tree().physics_frame
			level.player.set_physics_process(false)
			for ch in level.chunks:
				if ch.id == p[0]:
					var h: Node3D = ch.node
					for bp: BeamPass in (ch.builder as ChunkBuilder).beams:
						bp.process_mode = Node.PROCESS_MODE_DISABLED
						bp.phase = float(A.phase)
						bp._place(0.0)
					var cam := Camera3D.new()
					level.add_child(cam)
					cam.fov = 70.0
					cam.current = true
					var eye := h.to_global(Vector3(0.0, 1.7, 4.0))
					var look := h.to_global(Vector3(0.0, 1.2, -30.0))
					cam.global_transform = Transform3D(Basis.IDENTITY, eye).looking_at(look, h.global_basis.y)
					break
			for k in 8:
				await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.save_jpg(ProjectSettings.globalize_path("res://%s/%s_v%s%s.jpg" % [A.out, p[0], p[1], "_flip" if flip else ""]), 0.85)
			level.player.set_physics_process(true)
			level.player.camera.current = true
	print("VARIETY SHOTS done")
	get_tree().quit()
