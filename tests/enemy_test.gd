extends Node
## Headless Rusher tests. Run with tools/test.sh enemy.

var arena: TestArena
var player: PlayerController
var results: Array[String] = []
var failed := 0
var events: Array[String] = []


func step(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func until(cond: Callable, max_ticks: int) -> int:
	for i in max_ticks:
		if cond.call():
			return i
		await get_tree().physics_frame
	return -1


func check(name: String, ok: bool, detail := "") -> void:
	if not ok:
		failed += 1
	results.append("%s  %s  %s" % ["PASS" if ok else "FAIL", name, detail])
	print(results[-1])


func _ready() -> void:
	Game.is_test = true
	Game.run_mode = false   # these suites test the Movement Gym (HP-based)
	InputRouter.sim = true
	Juice.hitstop_enabled = false
	arena = load("res://scenes/levels/test_arena.tscn").instantiate()
	add_child(arena)
	run.call_deferred()


func clear_enemies() -> void:
	for e in get_tree().get_nodes_in_group("enemy"):
		e.queue_free()
	await step(3)
	Rusher._attackers = 0


func spawn_rusher(dist: float, side := 0.0) -> Rusher:
	var r := Rusher.new()
	arena.add_child(r)
	r.global_position = Vector3(side, 0.05, 8.0 - dist)
	return r


func setup(dist := 9.0) -> Rusher:
	InputRouter.sim_reset()
	Game.reset_gravity()
	await clear_enemies()
	player.teleport(Vector3(0, 0.05, 8), 0.0, 0.0)
	player.health = player.max_health
	events.clear()
	var r := spawn_rusher(dist)
	await step(20)
	return r


func run() -> void:
	player = arena.player
	player.combat.hit_landed.connect(func(k: String, w: bool, killed: bool) -> void: events.append("%s%s%s" % [k, "+weak" if w else "", "+kill" if killed else ""]))
	player.combat.parried.connect(func() -> void: events.append("parried"))
	await step(10)

	await t_chase_telegraph_lunge()
	await t_parry()
	await t_dash()
	await t_exposed()
	await t_launch()
	await t_tokens()
	await t_kill()

	print("\n=== ENEMY TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func t_chase_telegraph_lunge() -> void:
	var r := await setup(14.0)
	var d0 := r.global_position.distance_to(player.global_position)
	await step(30)
	check("rusher chases the player", r.global_position.distance_to(player.global_position) < d0 - 1.5)
	var t0 := await until(func() -> bool: return r.st == Rusher.St.TELEGRAPH, 600)
	check("rusher telegraphs when in range", t0 >= 0)
	var tt := await until(func() -> bool: return r.st == Rusher.St.LUNGE, 200)
	var secs := float(tt) / 120.0
	check("telegraph lasts >= 0.4 s (readable)", tt >= 0 and secs >= 0.4, "%.2f s" % secs)
	await until(func() -> bool: return r.st == Rusher.St.RECOVER, 200)
	check("lunge deals damage on contact", is_equal_approx(player.health, player.max_health - Rusher.cfg.rusher_damage), "hp=%.0f" % player.health)


func t_parry() -> void:
	var r := await setup(14.0)
	await until(func() -> bool: return r.st == Rusher.St.TELEGRAPH, 600)
	await until(func() -> bool: return r.st == Rusher.St.TELEGRAPH and r.st_t > Rusher.cfg.rusher_telegraph - 0.06, 200)
	InputRouter.sim_press("parry")
	await until(func() -> bool: return r.st == Rusher.St.STUN or player.health < 100.0, 200)
	check("parry stuns the rusher and avoids damage", r.st == Rusher.St.STUN and player.health == player.max_health, "st=%d hp=%.0f" % [r.st, player.health])


func t_dash() -> void:
	var r := await setup(14.0)
	await until(func() -> bool: return r.st == Rusher.St.LUNGE, 800)
	# step out of the way: dash sideways right as it lunges
	InputRouter.sim_hold("move_right", true)
	InputRouter.sim_press("dash")
	await until(func() -> bool: return r.st == Rusher.St.RECOVER, 200)
	InputRouter.sim_hold("move_right", false)
	check("dash i-frames / sidestep avoid the lunge", player.health == player.max_health, "hp=%.0f" % player.health)


func t_exposed() -> void:
	var r := await setup(14.0)
	await until(func() -> bool: return r.st == Rusher.St.RECOVER, 1000)
	check("rusher exposed after lunge", r.st == Rusher.St.RECOVER)
	var hp0 := r.hp
	var info := DamageInfo.new()
	info.amount = 20.0
	info.kind = "melee"
	info.source_pos = player.global_position
	r.take_hit(info)
	check("exposed takes bonus damage", absf((hp0 - r.hp) - 20.0 * Rusher.cfg.rusher_exposed_mult) < 0.1, "%.1f" % (hp0 - r.hp))


func t_launch() -> void:
	var r := await setup(14.0)
	await until(func() -> bool: return r.st == Rusher.St.CHASE or r.st == Rusher.St.CIRCLE, 100)
	var info := DamageInfo.new()
	info.amount = 5.0
	info.kind = "melee"
	info.launch = 9.0
	info.heavy = true
	info.source_pos = player.global_position
	r.take_hit(info)
	await step(10)
	check("launcher launches the rusher", r.launched and r.velocity.y > 1.0 or r.global_position.y > 0.5, "y=%.2f" % r.global_position.y)


func t_tokens() -> void:
	await setup(14.0)
	for i in 3:
		spawn_rusher(11.0 + i, -3.0 + i * 3.0)
	var max_seen := 0
	for i in 600:
		await get_tree().physics_frame
		var n := 0
		for e in get_tree().get_nodes_in_group("enemy"):
			if e is Rusher and (e.st == Rusher.St.TELEGRAPH or e.st == Rusher.St.LUNGE):
				n += 1
		max_seen = maxi(max_seen, n)
		player.health = player.max_health
	check("at most max_attackers rushers attack at once", max_seen >= 1 and max_seen <= Rusher.cfg.max_attackers, "max=%d" % max_seen)


func t_kill() -> void:
	var r := await setup(2.0)
	r.max_hp = 30.0
	r.hp = 30.0
	var died := [false]
	if r.has_signal("died"):
		r.connect("died", func() -> void: died[0] = true)
	for i in 4:
		InputRouter.sim_press("attack")
		InputRouter.sim_release("attack")
		await step(50)
	var gone := not is_instance_valid(r) or r.is_queued_for_deletion()
	check("sword kills a rusher (freed, no respawn)", gone or r.dead, "gone=%s" % gone)
	check("died signal fired", died[0])
