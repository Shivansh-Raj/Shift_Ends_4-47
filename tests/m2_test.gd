extends Node
## M2 tests: combat in motion + chaos layer (enemy-local hit-stop, aim assist, Crawler, Whistle-Blower, Parry Bell,
## Bounce Mattress, juice budget, parry shockwave, token release, threat plans, spawn cost, 12-enemy budget).

var level: RunLevel
var player: PlayerController
var results: Array[String] = []
var failed := 0
var gap_log: Array = []     # [delta, reason]
var dmg_log: Array = []


func check(name: String, ok: bool, detail := "") -> void:
	if not ok:
		failed += 1
	results.append("%s  %s  %s" % ["PASS" if ok else "FAIL", name, detail])
	print(results[-1])


func step(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	Game.is_test = true
	Game.dev = true
	InputRouter.sim = true
	Juice.hitstop_enabled = false
	level = load("res://scenes/levels/run_level.tscn").instantiate()
	add_child(level)
	run.call_deferred()


func clear_world() -> void:
	for e in get_tree().get_nodes_in_group("enemy"):
		e.queue_free()
	for b in get_tree().get_nodes_in_group("bell"):
		b.queue_free()
	for s in get_tree().get_nodes_in_group("shutter"):
		s.queue_free()
	await step(2)


func fresh(pos := Vector3(0, 0.05, -3)) -> void:
	InputRouter.sim_reset()
	level.force_sequence([["vault_row", 1.0]])
	level.start_run()
	await step(10)
	await clear_world()
	level.pursuer.dev_pin = 0.0
	level.pursuer.gap = 9.0
	level.pursuer.active = true
	player.teleport(pos, 0.0, 0.0)
	Juice.flash_amount = 0.0
	Juice.trauma = 0.0
	Juice._tele_t = 0.0
	await step(3)


func spawn(n: Node3D, pos: Vector3) -> Node3D:
	level.add_child(n)
	n.global_position = pos
	return n


func gap_count(reason: String) -> int:
	var c := 0
	for g in gap_log:
		if g[1] == reason:
			c += 1
	return c


func run() -> void:
	player = level.player
	var p := level.pursuer
	p.gap_changed.connect(func(d: float, r: String) -> void: gap_log.append([d, r]))
	player.damaged.connect(func(a: float) -> void: dmg_log.append(a))
	await step(30)

	# ---- enemy-local hit-stop
	await fresh()
	var dummy := TrainingDummy.new()
	dummy.respawns = false
	spawn(dummy, Vector3(0, 0.1, -20))
	await step(5)
	dummy.velocity = Vector3(0, 0, -5)
	var z0 := dummy.global_position.z
	Juice.hitstop_on(dummy, 0.06)
	check("Run Mode hit-stop never slows the world", is_equal_approx(Engine.time_scale, 1.0))
	await step(6)
	check("...but the struck enemy holds still for a beat", absf(dummy.global_position.z - z0) < 0.01 and dummy._hit_freeze > 0.0)
	await step(40)
	check("...then its knockback plays out", absf(dummy.global_position.z - z0) > 0.1, "%.2f" % absf(dummy.global_position.z - z0))
	dummy.queue_free()

	# ---- aim assist
	await fresh()
	var tgt := TrainingDummy.new()
	tgt.respawns = false
	spawn(tgt, Vector3(2.4, 0.1, -20))      # ~8 degrees off the crosshair
	await step(10)
	var hp0 := tgt.hp
	InputRouter.sim_press("shoot")
	await step(8)
	check("gun snaps to a target inside the Run-Mode assist cone", tgt.hp < hp0, "hp %.0f -> %.0f" % [hp0, tgt.hp])
	await step(60)
	Game.run_mode = false
	hp0 = tgt.hp
	InputRouter.sim_press("shoot")
	await step(8)
	check("...and does NOT in the Gym (no assist)", is_equal_approx(tgt.hp, hp0))
	Game.run_mode = true
	tgt.queue_free()

	# ---- Crawler: rattle -> shadow -> drop -> lands on you
	await fresh()
	dmg_log.clear()
	var cr := Crawler.new()
	spawn(cr, Vector3(0, 6.45, -28))
	await step(10)
	check("crawler starts RATTLING when you are in range", cr.c == Crawler.C.RATTLE and cr._shadow.visible)
	check("landing spot is on the floor, near you", cr.land_spot.y < 0.5 and absf(cr.land_spot.z - player.global_position.z) < 3.0, str(cr.land_spot))
	await step(120)
	check("tell lasts ~0.8 s then it drops", cr.c in [Crawler.C.FALL, Crawler.C.SKITTER])
	await step(90)
	check("landing on a standing player hurts (Gap)", dmg_log.size() >= 1 and cr.landed_hit, "hits=%d" % dmg_log.size())
	cr.queue_free()
	await fresh()
	dmg_log.clear()
	var dodged := [0]
	var dcb := func() -> void: dodged[0] += 1
	player.dodged.connect(dcb)
	var cr2 := Crawler.new()
	spawn(cr2, Vector3(0, 0.05, -3.2))
	await step(3)
	cr2._player = player
	cr2.global_position = Vector3(player.global_position.x, player.global_position.y, player.global_position.z)
	player._set_state(PlayerController.State.SLIDE)
	cr2._land_check()
	check("sliding through the landing is a dodge, no damage", dmg_log.is_empty() and dodged[0] == 1)
	player.dodged.disconnect(dcb)
	cr2.queue_free()
	await fresh()
	dmg_log.clear()
	var cr3 := Crawler.new()
	spawn(cr3, Vector3(0, 6.45, -28))
	var guard := 0
	while cr3.c != Crawler.C.FALL and guard < 400:
		await step(1)
		guard += 1
	var di := DamageInfo.new()
	di.amount = 100.0
	var killed := cr3.take_hit(di)
	await step(120)
	check("shooting it mid-fall kills it and nothing lands on you", killed and dmg_log.is_empty())

	# ---- Whistle-Blower
	await fresh()
	gap_log.clear()
	var wb := WhistleBlower.new()
	spawn(wb, Vector3(0, 0.1, -20))
	await step(30)
	check("whistle-blower inhales when you approach", wb.w == WhistleBlower.W.INHALE)
	await step(80)
	check("...then blows: Gap -1.5 s", gap_count("whistle") == 1 and is_equal_approx(gap_log.filter(func(g): return g[1] == "whistle")[0][0], -1.5))
	wb.queue_free()
	await fresh()
	gap_log.clear()
	var wb2 := WhistleBlower.new()
	spawn(wb2, Vector3(0, 0.1, -20))
	await step(30)
	var wi := DamageInfo.new()
	wi.amount = 100.0
	wb2.take_hit(wi)
	await step(100)
	check("killed before it blows: +0.5 s Gap and no whistle", gap_count("whistle_kill") == 1 and gap_count("whistle") == 0)
	await fresh()
	gap_log.clear()
	var wb3 := WhistleBlower.new()
	spawn(wb3, Vector3(0, 0.1, -20))
	await step(30)
	var wj := DamageInfo.new()
	wj.amount = 4.0
	wb3.take_hit(wj)
	await step(100)
	check("any hit before the blow stops it (no Gap loss)", wb3.w == WhistleBlower.W.STOPPED and gap_count("whistle") == 0 and not wb3.dead)
	wb3.queue_free()

	# ---- Parry Bell
	await fresh()
	gap_log.clear()
	var bell := ParryBell.new()
	spawn(bell, Vector3(0, 2.1, -12))
	var sh := Shutter.new()
	sh.high = true
	spawn(sh, Vector3(0, 0, -22))
	var rs := Rusher.new()
	spawn(rs, Vector3(1.5, 0.1, -9))
	await step(5)
	var rang := [0]
	bell.rang.connect(func(_by: String) -> void: rang[0] += 1)
	bell.take_hit(DamageInfo.new())
	await step(4)
	check("striking the bell rings it once and pays +0.4 Gap", rang[0] == 1 and gap_count("bell") == 1)
	check("the bell jams shutters ahead open", sh.is_jammed() and sh.state == Shutter.S.OPEN)
	check("the bell stuns/hurts enemies near you", rs.dead or rs.st == Rusher.St.STUN)
	bell.take_hit(DamageInfo.new())
	check("a bell only rings once", rang[0] == 1 and gap_count("bell") == 1)
	await step(700)
	check("the jam wears off after ~5 s", not sh.is_jammed())
	await fresh()
	var bell2 := ParryBell.new()
	spawn(bell2, Vector3(0, 2.1, -9))
	await step(3)
	player.combat._start_parry()
	await step(4)
	check("a PARRY near the bell rings it", not bell2.ready_to_ring)

	# ---- Bounce Mattress
	await fresh(Vector3(0, 0.05, -12))
	var mt := BounceMattress.new()
	spawn(mt, Vector3(0, 0, -16))
	await step(3)
	player.velocity = Vector3(0, 0, -14)
	InputRouter.sim_hold("move_forward", true)
	var launched := [0]
	mt.launched.connect(func() -> void: launched[0] += 1)
	var vmax := 0.0
	var spd := 0.0
	for i in 90:
		await step(1)
		vmax = maxf(vmax, player.velocity.y)
		spd = maxf(spd, player.horizontal_speed())
	InputRouter.sim_hold("move_forward", false)
	check("mattress launches you up", launched[0] >= 1 and vmax > 14.0, "vy=%.1f launches=%d" % [vmax, launched[0]])
	check("...and adds forward speed", spd > 14.5, "%.1f m/s" % spd)

	# ---- juice budget
	await fresh()
	Juice.flash_amount = 0.0
	Juice.trauma = 0.0
	Juice.flash(Color.WHITE, 1.0)
	Juice.shake(1.0)
	check("without a telegraph, effects are full strength", Juice.flash_amount > 0.9 and Juice.trauma > 0.9)
	Juice.flash_amount = 0.0
	Juice.trauma = 0.0
	Juice.telegraph_at(player.global_position + Vector3(0, 0, -10))
	Juice.flash(Color.WHITE, 1.0)
	Juice.shake(1.0)
	Juice.pulse(1.0, 0.05)
	check("a telegraph within 25 m caps flash, shake and pulse", Juice.flash_amount <= 0.17 and Juice.trauma <= 0.31 and Juice.distortion <= 0.16, "flash %.2f shake %.2f" % [Juice.flash_amount, Juice.trauma])
	Juice._tele_t = 0.0
	Juice.telegraph_at(player.global_position + Vector3(0, 0, -60))
	check("a telegraph beyond 25 m does not", not Juice.budget_active())

	# ---- parry shockwave clears the lane
	await fresh()
	var r1 := Rusher.new()
	var r2 := Rusher.new()
	spawn(r1, Vector3(0, 0.1, -9))
	spawn(r2, Vector3(2.5, 0.1, -11))
	await step(5)
	player.combat._parry_effects(Vector3(0, 1, -5))
	await step(2)
	check("a parry shockwave stuns/kills every rusher in front", (r1.dead or r1.st == Rusher.St.STUN) and (r2.dead or r2.st == Rusher.St.STUN))

	# ---- token release when enemies are freed
	await fresh()
	Rusher._attackers = 0
	var tk := Rusher.new()
	spawn(tk, Vector3(0, 0.1, -9))
	await step(2)
	tk._has_token = true
	Rusher._attackers = 1
	tk.queue_free()
	await step(3)
	check("attack token is released when an enemy is freed", Rusher._attackers == 0)

	# ---- threat plans + spawn cost for every chunk
	var worst_ms := 0.0
	for id in ChunkLib.IDS:
		for m in [1.0, -1.0]:
			var holder := Node3D.new()
			add_child(holder)
			var t0 := Time.get_ticks_usec()
			var b := ChunkLib.build(id, holder, m)
			for e in b.enemies:
				holder.add_child(e)
			var ms := (Time.get_ticks_usec() - t0) / 1000.0
			worst_ms = maxf(worst_ms, ms)
			if m == 1.0:
				var plan := ThreatPlan.of(b)
				print("   PLAN %-13s threats %d  weight %.1f  per100 %.1f  longest-empty %.0f m  first %.0f  last %.0f  %s" % [id, plan.count, plan.weight, plan.per100, plan.longest_empty_m, plan.first_m, plan.last_m, plan.classes])
				if int(ChunkLib.META[id].heat) == 0:
					check("breather has a long quiet window: %s" % id, plan.longest_empty_m >= 30.0)
					continue
				if ChunkLib.META[id].has("mechanic"):
					# variety (doc 19): a mechanic's TEACHING variant is deliberately one thing alone in a hall
					check("mechanic plan ok (teaching variant: one thing, room to see it): %s" % id, plan.count >= 1 and plan.first_m >= 6.0 and plan.last_m >= 4.0 and plan.longest_empty_m <= 30.0, "longest empty %.0f m" % plan.longest_empty_m)
					continue
				check("threat plan ok: %s" % id, plan.count >= 2 and plan.first_m >= 6.0 and plan.last_m >= 4.0 and plan.longest_empty_m <= 26.0,
					"longest empty %.0f m" % plan.longest_empty_m)
			holder.queue_free()
	check("building any chunk (both mirrors) costs < 25 ms (no pooling needed)", worst_ms < 25.0, "worst %.1f ms" % worst_ms)
	await step(3)

	# ---- 12 live enemies + effect spam stay inside the frame budget (CPU side, headless)
	await fresh()
	p.dev_pin = 9.0
	var made: Array[Node] = []
	for i in 6:
		var rr := Rusher.new()
		spawn(rr, Vector3(-4 + i * 1.6, 0.1, -8 - i * 2.0))
		made.append(rr)
	for i in 3:
		var cc := Crawler.new()
		spawn(cc, Vector3(-3 + i * 3.0, 6.45, -26 - i * 4.0))
		made.append(cc)
	for i in 3:
		var ww := WhistleBlower.new()
		spawn(ww, Vector3(-3 + i * 3.0, 0.1, -14 - i * 3.0))
		made.append(ww)
	await step(30)
	var samples: Array[float] = []
	var tprev := Time.get_ticks_usec()
	for i in 360:
		Fx.burst(level, player.global_position + Vector3(0, 1, -6), Color.WHITE, 24, 5.0)
		if i % 20 == 0:
			Fx.shockwave(player.global_position, Color.CYAN, 10.0, 0.3)
			Juice.play("hit", -30.0)
		await step(1)
		var tn := Time.get_ticks_usec()
		samples.append((tn - tprev) / 1.0e6)       # wall time of one whole frame (headless: pure CPU cost of game logic + physics)
		tprev = tn
	samples.sort()
	var avg := 0.0
	for s in samples:
		avg += s
	avg /= samples.size()
	var p99: float = samples[int(samples.size() * 0.99)]
	check("12 live enemies + effect spam: CPU frame under budget", avg < 0.008 and p99 < 0.025, "avg %.2f ms  p99 %.2f ms  (%d enemies)" % [avg * 1000.0, p99 * 1000.0, get_tree().get_nodes_in_group("enemy").size()])

	print("\n=== M2 TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)
