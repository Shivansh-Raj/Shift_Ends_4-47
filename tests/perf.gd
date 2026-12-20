extends Node
## Frame-time probe (desktop, windowed, vsync off). usage: Godot --path . res://tests/perf.tscn
var player: PlayerController
var view: PixelView


func spikes(label: String, secs: float, action: Callable) -> void:
	var t0 := Time.get_ticks_usec()
	var last := t0
	var n := 0
	var bad := []
	var tick := 0.0
	while (Time.get_ticks_usec() - t0) < secs * 1e6:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		n += 1
		if ms > 22.0:
			bad.append("%.0f@%.2fs" % [ms, (now - t0) / 1e6])
		action.call((now - t0) / 1e6)
	var total := (Time.get_ticks_usec() - t0) / 1000.0
	print("%-22s avg %.2f ms  frames>22ms: %d  %s" % [label, total / n, bad.size(), str(bad.slice(0, 12))])


func measure(label: String, secs := 3.0) -> void:
	var n := 0
	var worst := 0.0
	var t0 := Time.get_ticks_usec()
	var last := t0
	while (Time.get_ticks_usec() - t0) < secs * 1e6:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
		n += 1
	var total := (Time.get_ticks_usec() - t0) / 1000.0
	print("%-34s avg %.2f ms (%.0f fps)  worst %.1f ms  draws=%d objs=%d" % [label, total / n, 1000.0 * n / total, worst,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)])


func _ready() -> void:
	Game.is_test = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	view = main.get("view")
	player = get_tree().get_first_node_in_group("player")
	InputRouter.sim = true
	var turret: DummyShooter
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is DummyShooter:
			turret = e
			turret.enabled = false
	var dummy := get_tree().get_nodes_in_group("enemy")[0] as TrainingDummy
	dummy.max_hp = 100000.0
	dummy.hp = 100000.0
	player.teleport(Vector3(0, 0.05, 8), 0.0, -3.0)
	await get_tree().create_timer(1.0).timeout
	await spikes("idle", 3.0, func(_t: float) -> void: pass)
	await spikes("movement", 5.0, func(t: float) -> void:
		InputRouter.sim_hold("move_forward", true)
		if fmod(t, 1.5) < 0.03: InputRouter.sim_press("jump")
		if fmod(t, 2.0) < 0.03: InputRouter.sim_press("dash")
		if fmod(t, 3.0) < 0.03: InputRouter.sim_look(Vector2(120, 0)))
	InputRouter.sim_reset()
	player.teleport(Vector3(0, 0.05, 8), 0.0, -3.0)
	dummy.global_position = Vector3(0, 0, 6.0)
	await get_tree().create_timer(0.5).timeout
	await spikes("melee spam", 5.0, func(t: float) -> void:
		if fmod(t, 0.25) < 0.02: InputRouter.sim_press("attack")
		dummy.global_position = Vector3(0, 0, 6.0))
	await spikes("gun spam", 5.0, func(t: float) -> void:
		if fmod(t, 0.31) < 0.02: InputRouter.sim_press("shoot"))
	player.teleport(Vector3(0, 0.05, 8), 0.0, 0.0)
	turret.enabled = true
	turret.fire_interval = 1.2
	await spikes("turret orbs (no parry)", 8.0, func(_t: float) -> void: player.health = 100.0)
	print("hitstop enabled: ", Juice.hitstop_enabled)
	get_tree().quit()
