extends Node
## Rules, buffs, banter and Shoulder Vote tests. Run with tools/test.sh rules.

var arena: TestArena
var player: PlayerController
var comp: Companions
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


func reset() -> void:
	InputRouter.sim_reset()
	Rules.clear()
	Rules.clear_buffs()
	for e in get_tree().get_nodes_in_group("enemy"):
		e.queue_free()
	await step(3)
	player.teleport(Vector3(0, 0.05, 8), 0.0, -0.05)
	player.health = player.max_health
	player.combat.powers.freeze_cd = 0.0
	player.combat.powers.ignite_cd = 0.0
	await step(20)


func dummy(x: float, z: float) -> TrainingDummy:
	var d := TrainingDummy.new()
	d.max_hp = 1000.0
	d.respawns = false
	arena.add_child(d)
	d.global_position = Vector3(x, 0.05, z)
	return d


func melee_hit(d: TrainingDummy, amt := 40.0) -> float:
	var h := d.hp
	var i := DamageInfo.new()
	i.amount = amt
	i.kind = "melee"
	i.direction = Vector3.FORWARD
	d.take_hit(i)
	return h - d.hp


func run() -> void:
	player = arena.player
	comp = Companions.new()
	add_child(comp)
	await step(10)

	await reset()
	check("rules data loaded (5 normal + 3 boss-only)", Rules.defs.size() == 8 and Rules.defs.filter(func(d: Dictionary) -> bool: return d.boss_only).size() == 3, str(Rules.defs.size()))
	check("no rule = neutral modifiers", Rules.mod("gravity_scale") == 1.0 and Rules.mod("dmg_to_enemy") == 1.0)

	# LOW GRAVITY
	Rules.activate("low_gravity")
	check("low gravity scales gravity", is_equal_approx(Rules.mod("gravity_scale"), 0.45))
	player.teleport(Vector3(0, 6.0, 8), 0.0, 0.0)
	var y0 := player.global_position.y
	await step(30)
	var fall_low := y0 - player.global_position.y
	await reset()
	player.teleport(Vector3(0, 6.0, 8), 0.0, 0.0)
	y0 = player.global_position.y
	await step(30)
	var fall_norm := y0 - player.global_position.y
	check("player falls slower under low gravity", fall_low < fall_norm * 0.7, "%.2f vs %.2f" % [fall_low, fall_norm])

	# GLASS
	await reset()
	Rules.activate("glass")
	var d := dummy(0, -6)
	await step(5)
	check("glass: enemies take +50%", absf(melee_hit(d) - 60.0) < 0.1)
	player.take_damage(10.0, Vector3(0, 0, 0))
	await step(2)
	check("glass: player takes +50%", absf((player.max_health - player.health) - 15.0) < 0.1, "%.1f" % (player.max_health - player.health))

	# GUNSLINGER: sword off
	await reset()
	Rules.activate("gunslinger")
	var d2 := dummy(0, 6.0)
	await step(10)
	InputRouter.sim_press("attack")
	InputRouter.sim_release("attack")
	await step(40)
	check("gunslinger: sword is disabled", d2.hp == d2.max_hp and player.combat.state == PlayerCombat.S.IDLE)

	# GAG ORDER: powers off
	await reset()
	Rules.activate("gag_order")
	var d3 := dummy(0, -6)
	await step(20)
	InputRouter.sim_press("freeze")
	await step(10)
	check("gag order: powers disabled", not d3.is_frozen())

	# WILDFIRE: spread
	await reset()
	Rules.activate("wildfire")
	var a := dummy(0, -6)
	var b := dummy(2.0, -6)
	await step(20)
	a.apply_ignite(4.0, 9.0)
	await step(90)
	check("wildfire: fire spreads to neighbours", b.is_burning())
	check("wildfire: burn is hotter", is_equal_approx(a._burn_dps, 18.0))

	# OVERCLOCK speed
	await reset()
	Rules.activate("overclock")
	check("overclock raises enemy speed", is_equal_approx(Rules.mod("enemy_speed"), 1.35))

	# INVERSION flips gravity and restores
	await reset()
	Rules.activate("inversion")
	check("inversion flips gravity", Game.gravity_dir.y > 0.9)
	Rules.clear()
	check("clearing restores gravity", Game.gravity_dir.y < -0.9)

	# tell: signal + sound id per rule
	await reset()
	var got := []
	Rules.rule_changed.connect(func(def: Dictionary) -> void: got.append(def.get("id", "")))
	Rules.activate("glass")
	check("rule change emits the tell signal", got == ["glass"])
	var distinct := {}
	for def in Rules.defs:
		distinct[SfxSynth.get_sfx("rule_" + def.id)] = true
	check("every rule has its own sound", distinct.size() == Rules.defs.size(), str(distinct.size()))

	# banter
	await reset()
	var spoken := []
	comp.line_spoken.connect(func(who: String, text: String) -> void: spoken.append(who))
	comp.trigger("parry", true)
	await step(10)
	check("banter fires a line from data", spoken.size() >= 1)
	spoken.clear()
	comp.trigger("detonate", true)
	await step(260)
	check("banter replies (two voices)", spoken.has("azrael") and spoken.has("malice") or spoken.size() >= 2, str(spoken))
	Rules.activate("glass")
	await step(5)
	check("rule change triggers banter", spoken.size() >= 3)

	# votes: three types
	await reset()
	var types := {}
	for id in ["rule_a", "tactic", "risk"]:
		comp.vote = {}
		check("vote %s opens" % id, comp.offer(id))
		types[comp.vote.type] = true
		comp.vote = {}
		comp._vote_panel.visible = false
	check("three vote types (rule/tactic/risk)", types.size() == 3)

	comp.offer("rule_a")
	InputRouter.sim_press("vote_a")
	await step(5)
	check("pressing 1 picks Azrael's rule", comp.vote.is_empty() and Rules.active.get("id", "") == "glass", str(Rules.active.get("id", "")))

	await reset()
	comp._vote_gap = 0.0
	comp.offer("rule_a")
	InputRouter.sim_press("vote_b")
	await step(5)
	check("pressing 2 picks Malice's rule", Rules.active.get("id", "") == "low_gravity")

	await reset()
	comp.offer("tactic")
	InputRouter.sim_press("vote_a")
	await step(5)
	check("tactic vote grants a recharge buff", Rules.mod("freeze_cd_mult") < 0.5 and not Rules.buffs.is_empty())
	player.combat.powers.freeze_cd = 0.0
	var d4 := dummy(0, -6)
	await step(20)
	InputRouter.sim_press("freeze")
	await step(10)
	check("buff shortens freeze cooldown", player.combat.powers.freeze_cd < player.combat.cfg.freeze_cooldown * 0.5, "%.2f" % player.combat.powers.freeze_cd)
	Rules.buffs[0].left = 0.01
	await step(10)
	check("buffs expire", Rules.buffs.is_empty() and Rules.mod("freeze_cd_mult") == 1.0)

	await reset()
	player.health = 40.0
	comp.offer("risk")
	InputRouter.sim_press("vote_a")
	await step(5)
	check("risk vote: decline heals", is_equal_approx(player.health, 70.0), "%.0f" % player.health)
	comp.offer("risk")
	InputRouter.sim_press("vote_b")
	await step(5)
	check("risk vote: deal buffs damage both ways", Rules.mod("dmg_to_enemy") > 1.5 and Rules.mod("dmg_to_player") > 1.5)

	await reset()
	comp.offer("tactic")
	comp.vote_left = 0.05
	await step(15)
	check("ignored vote expires cleanly", comp.vote.is_empty() and Rules.buffs.is_empty())

	print("\n=== RULES TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)
