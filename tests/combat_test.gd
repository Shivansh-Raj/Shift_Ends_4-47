extends Node
## Headless combat tests (melee combo, launcher, revolver, weak spot, weave,
## parry + reflect, dash i-frames, mouse sensitivity). Run with tools/test.sh.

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
	for p in get_tree().get_nodes_in_group("projectile"):
		p.queue_free()
	await step(2)


func spawn_dummy(pos: Vector3, hp := 1000.0) -> TrainingDummy:
	var d := TrainingDummy.new()
	d.max_hp = hp
	arena.add_child(d)
	d.global_position = pos
	return d


## fresh state: player at spawn facing -Z, one dummy ahead
func setup(dummy_dist := 2.0, pitch := 0.0, hp := 1000.0) -> TrainingDummy:
	InputRouter.sim_reset()
	Game.reset_gravity()
	await clear_enemies()
	player.teleport(Vector3(0, 0.05, 8), 0.0, pitch)
	player.health = player.max_health
	player.combat._next_combo = 0
	events.clear()
	var d := spawn_dummy(Vector3(0, 0, 8.0 - dummy_dist), hp)
	await step(40)
	return d


func run() -> void:
	player = arena.player
	player.combat.hit_landed.connect(func(k: String, w: bool, killed: bool) -> void: events.append("%s%s%s" % [k, "+weak" if w else "", "+kill" if killed else ""]))
	player.combat.parried.connect(func() -> void: events.append("parried"))
	await step(10)

	await t_melee_combo()
	await t_launcher()
	await t_gun()
	await t_weave()
	await t_parry()
	await t_dash_iframes()
	await t_sensitivity()

	print("\n=== COMBAT TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func t_melee_combo() -> void:
	var d := await setup(2.0)
	InputRouter.sim_press("attack")
	await step(8)   # let the first swing connect
	InputRouter.sim_release("attack")
	await step(int(0.35 * 120))
	check("light attack hits", d.hp < d.max_hp and events.has("melee"), "hp=%.0f ev=%s" % [d.hp, str(events)])
	check("hit 1 damage", is_equal_approx(d.max_hp - d.hp, player.combat.cfg.dmg_1), "%.1f" % (d.max_hp - d.hp))

	# full 3-hit combo, tapping at a steady rhythm
	d = await setup(1.8)
	for i in 3:
		InputRouter.sim_press("attack")
		InputRouter.sim_release("attack")
		await step(int(0.2 * 120))
	await step(int(0.5 * 120))
	var expected := player.combat.cfg.dmg_1 + player.combat.cfg.dmg_2 + player.combat.cfg.dmg_3
	check("3-hit combo lands all hits", absf((d.max_hp - d.hp) - expected) < 0.5, "dealt %.1f of %.1f ev=%s" % [d.max_hp - d.hp, expected, str(events)])
	check("finisher is a heavy hit", events.has("heavy"), str(events))
	check("hits knock the target back", d.global_position.z < 8.0 - 1.8 - 0.5, "z=%.2f" % d.global_position.z)

	# swinging in mid-air (look down at the target, as a player would)
	d = await setup(2.0, -30.0)
	InputRouter.sim_press("jump")
	await step(20)
	events.clear()
	InputRouter.sim_press("attack")
	InputRouter.sim_release("attack")
	await step(30)
	check("melee works mid-air", events.has("melee"), str(events))


func t_launcher() -> void:
	var d := await setup(2.0)
	InputRouter.sim_hold("attack", true)
	var maxy := 0.0
	var pmax := 0.0
	for i in 150:
		await step(1)
		maxy = maxf(maxy, d.global_position.y)
		pmax = maxf(pmax, player.global_position.y)
	InputRouter.sim_hold("attack", false)
	check("hold attack launches the target", maxy > 1.5 and events.has("heavy"), "target max y=%.2f ev=%s" % [maxy, str(events)])
	check("launcher hops the player up too", pmax > 0.3, "player peak y=%.2f" % pmax)


func t_gun() -> void:
	var d := await setup(6.0, -4.0)   # aim at the body (pitch 0 lines up with the head!)
	InputRouter.sim_press("shoot")
	await step(6)
	check("revolver hits", is_equal_approx(d.max_hp - d.hp, player.combat.cfg.gun_damage) and events.has("gun"), "%.1f ev=%s" % [d.max_hp - d.hp, str(events)])

	# weak spot (head): aim slightly up
	d = await setup(6.0, 1.9)
	InputRouter.sim_press("shoot")
	await step(6)
	var dealt := d.max_hp - d.hp
	check("weak spot = double damage", is_equal_approx(dealt, player.combat.cfg.gun_damage * player.combat.cfg.weak_mult), "%.1f ev=%s" % [dealt, str(events)])

	# fire rate limit
	d = await setup(6.0, -4.0)
	InputRouter.sim_press("shoot")
	await step(5)
	InputRouter.sim_press("shoot")
	await step(5)
	check("cooldown blocks rapid fire", is_equal_approx(d.max_hp - d.hp, player.combat.cfg.gun_damage), "%.1f" % (d.max_hp - d.hp))
	await step(int(0.4 * 120))
	check("fires again after cooldown", d.max_hp - d.hp > player.combat.cfg.gun_damage + 1.0, "%.1f" % (d.max_hp - d.hp))

	# mid-air
	d = await setup(6.0, -15.0)
	InputRouter.sim_press("jump")
	await step(18)
	InputRouter.sim_press("shoot")
	await step(6)
	check("revolver works mid-air", d.hp < d.max_hp and player.state == PlayerController.State.AIR, "hp=%.0f state=%d" % [d.hp, player.state])


func t_weave() -> void:
	var d := await setup(2.0, -4.0)
	InputRouter.sim_press("attack")
	InputRouter.sim_release("attack")
	await step(int(0.28 * 120))   # swing 1 done / recovering
	var hp_before := d.hp
	InputRouter.sim_press("shoot")
	await step(8)
	var dealt := hp_before - d.hp
	var cfgc := player.combat.cfg
	check("gun weaves into melee recovery with bonus", absf(dealt - cfgc.gun_damage * cfgc.weave_mult) < 0.5, "%.1f (expected %.1f)" % [dealt, cfgc.gun_damage * cfgc.weave_mult])

	# gun is blocked during the swing's windup/active frames
	d = await setup(6.0, -4.0)
	InputRouter.sim_press("attack")
	InputRouter.sim_press("shoot")
	await step(3)
	check("gun waits during swing", d.hp == d.max_hp)
	await step(int(0.4 * 120))
	check("...then fires (buffered)", d.hp < d.max_hp, "hp=%.0f" % d.hp)


func _spawn_orb(from_z: float, speed := 15.0) -> Projectile:
	var p := Projectile.new()
	p.damage = 12.0
	p.velocity = Vector3(0, 0, speed)
	arena.add_child(p)
	p.global_position = Vector3(0, 1.5, from_z)
	return p


func t_parry() -> void:
	var d := await setup(30.0)   # target far ahead (-Z), behind the orb's origin
	d.global_position = Vector3(0, 0, -14)
	var orb := _spawn_orb(-4.0)  # starts 12 m ahead of the player, flying at them
	# press parry when it's ~5 m away (inside the generous window)
	await until(func() -> bool: return orb.global_position.z > 3.0, 400)
	InputRouter.sim_press("parry")
	await until(func() -> bool: return events.has("parried") or player.health < 100.0, 200)
	check("parry reflects the orb", events.has("parried") and orb.owner_kind == "player" and player.health == player.max_health, "ev=%s hp=%.0f owner=%s" % [str(events), player.health, orb.owner_kind])
	await until(func() -> bool: return d.hp < d.max_hp, 400)
	check("reflected orb damages the enemy", is_equal_approx(d.max_hp - d.hp, player.combat.cfg.reflect_damage), "%.1f" % (d.max_hp - d.hp))

	# parry too early (window over before it arrives) -> take the hit
	d = await setup(30.0)
	orb = _spawn_orb(-6.0)
	await until(func() -> bool: return orb.global_position.z > -2.0, 400)   # ~10 m away
	InputRouter.sim_press("parry")
	await step(int(1.2 * 120))
	check("early parry misses (window is finite)", player.health < player.max_health and not events.has("parried"), "hp=%.0f" % player.health)

	# riposte: after a parry the next melee hit is stronger
	d = await setup(2.0)
	var d2 := spawn_dummy(Vector3(0, 0, -14))
	orb = _spawn_orb(-4.0)
	await until(func() -> bool: return orb.global_position.z > 3.0, 400)
	InputRouter.sim_press("parry")
	await until(func() -> bool: return events.has("parried"), 100)
	events.clear()
	InputRouter.sim_press("attack")
	InputRouter.sim_release("attack")
	await step(14)
	var cfgc := player.combat.cfg
	check("riposte: boosted hit after parry", absf((d.max_hp - d.hp) - cfgc.dmg_1 * cfgc.riposte_mult) < 0.5, "%.1f (expected %.1f)" % [d.max_hp - d.hp, cfgc.dmg_1 * cfgc.riposte_mult])
	check("parry refunds a dash charge", player.dash_charges_float() >= float(player.cfg.dash_charges) - 0.01, "%.2f" % player.dash_charges_float())


func t_dash_iframes() -> void:
	var d := await setup(30.0)
	d.global_position = Vector3(0, 0, -20)
	var orb := _spawn_orb(-2.0)
	await until(func() -> bool: return orb.global_position.z > 6.2, 400)
	InputRouter.sim_press("dash")   # dash (toward -Z, i.e. into the orb)
	await step(int(0.5 * 120))
	check("dash i-frames dodge the orb", player.health == player.max_health, "hp=%.0f" % player.health)


func t_sensitivity() -> void:
	await setup(10.0)
	player.teleport(Vector3(0, 0.05, 8), 0.0, 0.0)
	Game.mouse_sens = 1.0
	InputRouter.sim_look(Vector2(100, 0))
	await step(3)
	var yaw1 := absf(player.rotation.y)
	player.teleport(Vector3(0, 0.05, 8), 0.0, 0.0)
	Game.mouse_sens = 2.0
	InputRouter.sim_look(Vector2(100, 0))
	await step(3)
	var yaw2 := absf(player.rotation.y)
	Game.mouse_sens = 1.0
	check("sensitivity slider scales mouse-look", yaw1 > 0.1 and absf(yaw2 / yaw1 - 2.0) < 0.02, "yaw@1x=%.3f yaw@2x=%.3f" % [yaw1, yaw2])
