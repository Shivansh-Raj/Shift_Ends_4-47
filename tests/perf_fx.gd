extends Node
## Which effect causes hitches? Spawns each effect type repeatedly and reports frame spikes.
var player: PlayerController


func run(label: String, secs: float, every: float, spawn: Callable) -> void:
	var t0 := Time.get_ticks_usec()
	var last := t0
	var nxt := 0.0
	var worst := 0.0
	var big := 0
	var n := 0
	while (Time.get_ticks_usec() - t0) < secs * 1e6:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		n += 1
		worst = maxf(worst, ms)
		if ms > 60.0:
			big += 1
		var t := (now - t0) / 1e6
		if t >= nxt:
			nxt = t + every
			spawn.call()
	print("%-26s avg %.1f ms  worst %.0f ms  frames>60ms: %d" % [label, (last - t0) / 1000.0 / n, worst, big])


func _ready() -> void:
	Game.is_test = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	player = get_tree().get_first_node_in_group("player")
	InputRouter.sim = true
	player.teleport(Vector3(0, 0.05, 8), 0.0, 0.0)
	var level: Node = player.get_parent()
	var pos := Vector3(0, 1.5, 4)
	await run("baseline", 2.0, 99.0, func() -> void: pass)
	await run("Fx.burst", 4.0, 0.3, func() -> void: Fx.burst(level, pos, Color(1, 0.5, 0.5), 10, 5.0))
	await run("Fx.light_flash", 4.0, 0.3, func() -> void: Fx.light_flash(level, pos, Color.WHITE, 3.0, 6.0, 0.07))
	await run("tracer (Revolver)", 4.0, 0.3, func() -> void: player.combat.revolver._tracer(level, pos, pos + Vector3(0, 0, -10)))
	await run("Label3D popup", 4.0, 0.3, func() -> void:
		var d := get_tree().get_nodes_in_group("enemy")[0] as TrainingDummy
		var info := DamageInfo.new()
		info.amount = randi() % 90
		d._popup(info))
	await run("viewmodel play_shot", 4.0, 0.3, func() -> void: player.combat.viewmodel.play_shot())
	await run("Juice.play sfx", 4.0, 0.3, func() -> void: Juice.play("shot"))
	await run("Projectile spawn", 4.0, 0.5, func() -> void:
		var p := Projectile.new()
		p.velocity = Vector3(0, 0, -5)
		level.add_child(p)
		p.global_position = pos)
	get_tree().quit()
