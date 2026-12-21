extends Node
## Screenshots of every event: one frame in its TELL, one while ACTIVE, in the real game with the real look.
## usage: ... res://spike/event_shots.tscn -- out=build/event_shots [only=stampede,flood] [gore=1]
var A := {"out": "build/event_shots", "only": "", "gore": "1"}
var level: RunLevel


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		A[kv[0]] = kv[1] if kv.size() > 1 else ""
	Game.is_test = true
	Game.set_brutality(int(A.gore))
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_window().size = Vector2i(1920, 1080)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	while not main.get("ready_to_play"): await get_tree().process_frame
	level = main.get("view").level
	InputRouter.sim = true
	level.pursuer.dev_pin = 6.0
	level.events.enabled = false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + A.out))
	var ids: Array = EventDirector.IDS if A.only == "" else Array(A.only.split(","))
	for id: String in ids:
		await _one(id)
	print("EVENT SHOTS done: %d" % ids.size())
	get_tree().quit()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://%s/%s.png" % [A.out, name])


## carry the player forward at 9 m/s (looking down the corridor) for `secs`
func _carry(secs: float) -> void:
	var t := 0.0
	while t < secs:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		level.player.velocity = Vector3.ZERO


func _one(id: String) -> void:
	level.start_run()
	await get_tree().create_timer(0.6).timeout
	var e: RunEvent = null
	for k in 120:
		e = level.events.force(id)
		if e:
			break
		await _carry(0.25)
	if e == null:
		print("EVENT %s: no chunk ahead fits" % id)
		return
	# stand at the chunk's entrance, looking down it, so the tell is in view
	var ch: Dictionary = e.chunk
	# 12 m before the middle of what the event put in the chunk
	var zs := []
	for c in e.get_children():
		if c is Node3D and not (c is Light3D):
			zs.append((c as Node3D).position.z)
	var zm: float = -4.0 if zs.is_empty() else minf(-4.0, zs.reduce(func(a: float, b: float) -> float: return a + b, 0.0) / zs.size() + 12.0)
	var at := (ch.node as Node3D).to_global(Vector3(0, 0.05, zm))
	level.player.teleport(at, 0.0, 0.0)
	while is_instance_valid(e) and e.ph == RunEvent.Ph.TELL and e.t < e.tell_time - 0.3:
		await get_tree().physics_frame
	await _shot("%s_1_tell" % id)
	if is_instance_valid(e):
		var vis := []
		for c in e.get_children():
			if c is Node3D:
				vis.append("%s@%s vis=%s" % [c.get_class(), (c as Node3D).global_position.snapped(Vector3.ONE * 0.1), (c as Node3D).is_visible_in_tree()])
		print("   %s chunk %s flip %s player %s | %d children: %s" % [id, ch.id, ch.flip, level.player.global_position.snapped(Vector3.ONE * 0.1), vis.size(), str(vis.slice(0, 5))])
	while is_instance_valid(e) and e.ph == RunEvent.Ph.TELL:
		await _carry(0.05)
	await _carry(0.9)
	await _shot("%s_2_active" % id)
	print("EVENT %s: captured" % id)
	if is_instance_valid(e):
		e.finish()
	await get_tree().create_timer(0.3).timeout
