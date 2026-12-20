extends Node
## Echo tests (resists the category it just took). Run with tools/test.sh echo.

var arena: TestArena
var player: PlayerController
var results: Array[String] = []
var failed := 0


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


func fresh() -> Echo:
	InputRouter.sim_reset()
	for e in get_tree().get_nodes_in_group("enemy"):
		e.queue_free()
	await step(3)
	player.teleport(Vector3(0, 0.05, 8), 0.0, -0.05)
	player.health = player.max_health
	player.combat.powers.freeze_cd = 0.0
	player.combat.powers.ignite_cd = 0.0
	var e := Echo.new()
	arena.add_child(e)
	e.max_hp = 1000.0
	e.hp = 1000.0
	e.global_position = Vector3(0, 0.05, 0)
	e.immobile = true
	await step(30)
	return e


func hit(e: Echo, kind: String, amt := 40.0) -> float:
	var h := e.hp
	var i := DamageInfo.new()
	i.amount = amt
	i.kind = kind
	i.direction = Vector3.FORWARD
	e.take_hit(i)
	return h - e.hp


func run() -> void:
	player = arena.player
	await step(10)

	var e := await fresh()
	var d1 := hit(e, "melee")
	var d2 := hit(e, "melee")
	check("first hit of a category is full damage", is_equal_approx(d1, 40.0), "%.1f" % d1)
	check("repeating the category is resisted", is_equal_approx(d2, 10.0), "%.1f" % d2)
	var d3 := hit(e, "gun")
	check("switching category is full damage again", is_equal_approx(d3, 40.0), "%.1f" % d3)
	var d4 := hit(e, "melee")
	check("it now resists the new category only", is_equal_approx(d4, 40.0), "%.1f" % d4)
	var d5 := hit(e, "heavy")
	check("heavy counts as melee", is_equal_approx(d5, 10.0), "%.1f" % d5)
	check("label shows what it resists", e.countering == "melee")

	e = await fresh()
	hit(e, "gun")
	var d6 := hit(e, "reflect")
	check("reflected orbs count as gun", is_equal_approx(d6, 10.0), "%.1f" % d6)

	# powers through the real cast path
	e = await fresh()
	InputRouter.sim_press("freeze")
	await step(10)
	check("freeze teaches the echo", e.countering == "freeze" and e.is_frozen())
	var t_full := e.frozen_t
	e.clear_frozen()
	player.combat.powers.freeze_cd = 0.0
	InputRouter.sim_press("freeze")
	await step(10)
	check("repeated freeze is much shorter", e.frozen_t < t_full * 0.5, "%.2f vs %.2f" % [e.frozen_t, t_full])

	# detonation is never resisted
	e = await fresh()
	e.countering = "ignite"
	InputRouter.sim_press("freeze")
	await step(10)
	e.countering = "ignite"
	InputRouter.sim_press("ignite")
	await step(10)
	var c := player.combat.cfg
	check("detonation ignores resistance", e.max_hp - e.hp >= c.detonate_damage - 1.0, "%.1f" % (e.max_hp - e.hp))

	# behaviour: keeps distance and fires parry-able orbs
	e = await fresh()
	e.immobile = false
	e.global_position = Vector3(0, 0.05, 8 - 10)
	var orbs := 0
	for i in 900:
		await get_tree().physics_frame
		for p in get_tree().get_nodes_in_group("projectile"):
			orbs = maxi(orbs, 1)
		player.health = player.max_health
	check("echo fires orbs", orbs > 0)

	print("\n=== ECHO TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)
