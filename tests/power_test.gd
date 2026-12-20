extends Node
## Freeze / Ignite / Detonate tests. Run with tools/test.sh power.

var arena: TestArena
var player: PlayerController
var results: Array[String] = []
var failed := 0
var events: Array[String] = []


func step(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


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


func dummy(x: float, z: float, hp := 1000.0) -> TrainingDummy:
	var d := TrainingDummy.new()
	d.max_hp = hp
	d.respawns = false
	arena.add_child(d)
	d.global_position = Vector3(x, 0.05, z)
	return d


func setup() -> void:
	InputRouter.sim_reset()
	Game.reset_gravity()
	await clear_enemies()
	player.teleport(Vector3(0, 0.05, 8), 0.0, -0.05)
	player.health = player.max_health
	player.combat.powers.freeze_cd = 0.0
	player.combat.powers.ignite_cd = 0.0
	events.clear()
	await step(30)


func cast(action: String) -> void:
	InputRouter.sim_press(action)
	await step(8)


func run() -> void:
	player = arena.player
	player.combat.hit_landed.connect(func(k: String, w: bool, killed: bool) -> void: events.append("%s%s" % [k, "+kill" if killed else ""]))
	await step(10)

	await t_freeze()
	await t_ignite()
	await t_detonate()
	await t_chain()
	await t_rusher()
	await t_cooldowns()

	print("\n=== POWER TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func t_freeze() -> void:
	await setup()
	var d := dummy(0, -4)
	var near := dummy(2.0, -4)
	var far := dummy(9.0, -4)
	await step(30)
	await cast("freeze")
	check("freeze hits the aimed target", d.is_frozen())
	check("freeze spreads to neighbours in radius", near.is_frozen() and not far.is_frozen())
	var p0 := d.global_position
	var hp0 := d.hp
	var info := DamageInfo.new()
	info.amount = 40.0
	info.direction = Vector3.FORWARD
	d.take_hit(info)
	check("frozen targets are brittle (+25%)", absf((hp0 - d.hp) - 50.0) < 0.1, "%.1f" % (hp0 - d.hp))
	await step(int((player.combat.cfg.freeze_time + 0.5) * 120))
	check("freeze expires", not d.is_frozen())


func t_ignite() -> void:
	await setup()
	var d := dummy(0, -6)
	await step(30)
	await cast("ignite")
	check("ignite sets the target burning", d.is_burning())
	var hp0 := d.hp
	await step(240)
	var expect := player.combat.cfg.burn_dps * 2.0
	check("burning deals damage over time", absf((hp0 - d.hp) - expect) < 4.0, "%.1f (expected ~%.1f)" % [hp0 - d.hp, expect])
	player.combat.powers.freeze_cd = 0.0
	await cast("freeze")
	check("freezing a burning target puts it out", d.is_frozen() and not d.is_burning())


func t_detonate() -> void:
	await setup()
	var d := dummy(0, -6)
	var bystander := dummy(3.0, -6)    # inside blast radius, not frozen (freeze radius too, so unfreeze it)
	await step(30)
	await cast("freeze")
	bystander.frozen_t = 0.0
	d.hp = d.max_hp
	await step(60)
	events.clear()
	await cast("ignite")
	var c := player.combat.cfg
	check("ignite on frozen = DETONATE", events.has("detonate") or events.has("detonate+kill"), str(events))
	check("detonation deals big damage to the target", d.max_hp - d.hp >= c.detonate_damage - 1.0, "%.1f" % (d.max_hp - d.hp))
	check("detonation damages bystanders in radius", bystander.hp < bystander.max_hp, "%.1f" % (bystander.max_hp - bystander.hp))
	check("detonation launches the target", d.launched or d.global_position.y > 0.4, "y=%.2f" % d.global_position.y)
	check("detonation consumes the freeze", not d.is_frozen())


func t_chain() -> void:
	await setup()
	var a := dummy(0, -6)
	var b := dummy(2.2, -6)
	var far := dummy(5.0, -6)
	await step(30)
	await cast("freeze")       # freezes a and b (radius 3), not far (5 m)
	far.apply_freeze(5.0)      # frozen but outside freeze_radius; inside detonate_radius of b
	await step(30)
	await cast("ignite")
	var c := player.combat.cfg
	check("detonation chains into other frozen enemies", far.hp < far.max_hp and b.hp < b.max_hp, "b=%.0f far=%.0f" % [b.max_hp - b.hp, far.max_hp - far.hp])
	check("chain blast hits the primary full strength", a.max_hp - a.hp >= c.detonate_damage - 1.0)


func t_rusher() -> void:
	await setup()
	var r := Rusher.new()
	arena.add_child(r)
	r.global_position = Vector3(0, 0.05, 8 - 12)
	await step(30)
	await cast("freeze")
	check("freeze hits a rusher", r.is_frozen())
	var p0 := r.global_position
	await step(120)
	check("frozen rusher stands still", r.global_position.distance_to(p0) < 0.3, "%.2f" % r.global_position.distance_to(p0))
	check("frozen rusher is not attacking", player.health == player.max_health)
	await cast("ignite")
	await step(60)
	var gone := not is_instance_valid(r) or r.is_queued_for_deletion()
	check("freeze->ignite kills a rusher (combo)", gone or r.dead, "gone=%s" % gone)


func t_cooldowns() -> void:
	await setup()
	var d := dummy(0, -6)
	await step(30)
	await cast("freeze")
	var cd := player.combat.powers.freeze_cd
	check("freeze goes on cooldown", cd > 1.5, "%.2f" % cd)
	d.frozen_t = 0.0
	await cast("freeze")
	check("cannot freeze again during cooldown", not d.is_frozen())
