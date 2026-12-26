extends Node
## Run Mode unit tests: Gap model, Usher phases, shutters, wet floor, ledge-catch, ambusher, mode flag.

var level: RunLevel
var player: PlayerController
var results: Array[String] = []
var failed := 0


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


func fresh() -> void:
	InputRouter.sim_reset()
	level.force_sequence([["vault_row", 1.0]])
	level.start_run()
	await step(20)
	level.pursuer.dev_pin = 0.0
	level.pursuer.gap = 9.0
	level.pursuer.active = true


func run() -> void:
	player = level.player
	var p := level.pursuer
	await step(30)

	check("Run Mode is the default and HP is off", Game.run_mode)
	check("Cruise tier: Run-Mode sprint is 14 m/s", is_equal_approx(player.cfg.sprint_speed, 14.0))

	await fresh()
	p.change(-1.5, "hit")
	check("gap: hit costs seconds", is_equal_approx(p.gap, 7.5))
	p.change(Pursuer.D_KILL, "kill")
	check("gap: kill +0.3", is_equal_approx(p.gap, 7.8))
	p.change(100.0, "x")
	check("gap clamps at 12", is_equal_approx(p.gap, 12.0))
	p.change(-100.0, "x")
	check("gap 0 = SEATED", p.phase == Pursuer.Phase.SEATED and level.seated)

	await fresh()
	check("start gap 9 (SHADOWING)", is_equal_approx(p.gap, 9.0) and p.phase == Pursuer.Phase.SHADOWING)
	p.change(-4.0, "t")
	check("gap 5 = CLOSING", p.phase == Pursuer.Phase.CLOSING)
	p.change(-3.8, "t")
	check("gap 1.2 = REACHING", p.phase == Pursuer.Phase.REACHING)
	check("closeness rises as he closes", p.closeness() > 0.9, "%.2f" % p.closeness())

	# damage routes through the Gap, not HP
	await fresh()
	var hp0 := player.health
	player.take_damage(15.0, Vector3(0, 0, 5))
	check("player hit costs 1.5 s of Gap and no HP", is_equal_approx(p.gap, 7.5) and is_equal_approx(player.health, hp0), "gap=%.2f hp=%.0f" % [p.gap, player.health])
	player.state = PlayerController.State.DASH
	p.gap = 9.0
	player.take_damage(15.0, Vector3(0, 0, 5))
	check("dash i-frames still dodge", is_equal_approx(p.gap, 9.0))
	player.state = PlayerController.State.GROUND

	# passive dynamics
	await fresh()
	InputRouter.sim_hold("move_forward", false)
	player.velocity = Vector3.ZERO
	await step(240)
	check("standing still loses Gap fast", p.gap < 6.0, "%.2f" % p.gap)

	await fresh()
	InputRouter.sim_hold("move_forward", true)
	await step(240)
	check("running at Cruise holds the Gap", p.gap > 8.3, "%.2f" % p.gap)
	InputRouter.sim_hold("move_forward", false)

	# dev tools are inert unless Game.dev
	await fresh()
	Game.assist_speed = 0.0
	check("tailwind assist is OFF by default", Game.assist_speed == 0.0)
	p.dev_pin = 2.5
	await step(5)
	check("dev pin holds the Gap (dev only)", is_equal_approx(p.gap, 2.5))
	Game.dev = false
	p.dev_pin = 2.5
	p.gap = 8.0
	await step(5)
	check("dev pin is ignored when dev is off", p.gap > 3.0)
	Game.dev = true
	p.dev_pin = 0.0

	# shutters: slam costs Gap
	await fresh()
	var sh := Shutter.new()
	sh.high = true
	level.add_child(sh)
	sh.global_position = Vector3(0, 0, -20)
	var slams := [0]
	sh.slammed.connect(func(_h: bool, _f: float, _s: float) -> void: slams[0] += 1)
	player.teleport(Vector3(0, 0.05, -19.4), 0.0, 0.0)
	await step(2)
	sh.state = Shutter.S.CLOSED
	sh._t = 0.0
	await step(6)
	check("standing at a closed HIGH shutter is a slam", slams[0] == 1)
	sh.queue_free()
	var lo := Shutter.new()
	lo.high = false
	level.add_child(lo)
	lo.global_position = Vector3(0, 0, -40)
	var slams2 := [0]
	lo.slammed.connect(func(_h: bool, _f: float, _s: float) -> void: slams2[0] += 1)
	player.teleport(Vector3(0, 0.05, -39.4), 0.0, 0.0)
	await step(2)
	lo.state = Shutter.S.CLOSED
	lo._t = 0.0
	await step(6)
	check("walking into a raised LOW shutter is a slam", slams2[0] == 1)
	lo.queue_free()

	# wet floor boost
	await fresh()
	var wf := WetFloor.new()
	wf.size = Vector3(6, 3, 30)
	level.add_child(wf)
	wf.global_position = Vector3(0, 0, -30)
	player.teleport(Vector3(0, 0.05, -18), 0.0, 0.0)
	InputRouter.sim_hold("move_forward", true)
	await step(30)
	InputRouter.sim_press("slide")
	await step(5)
	await step(35)
	var sp := player.horizontal_speed()
	check("sliding on a wet floor speeds you up past Cruise", sp > 16.0, "%.1f m/s" % sp)
	InputRouter.sim_release("slide")
	InputRouter.sim_hold("move_forward", false)
	wf.queue_free()

	# ledge catch
	await fresh()
	level.force_sequence([["wallrun_pit", 1.0]])
	level.start_run()
	await step(10)
	p.dev_pin = 0.0
	p.gap = 9.0
	player.global_position = Vector3(0, -9.0, -30.0 - 22.0)   # fall in the pit of the first chunk after start (z0=-30, pit -14..-30 local)
	await step(4)
	check("falling is caught: Gap -2.5, run continues", absf(p.gap - 6.5) < 0.1 and not level.seated and player.global_position.y > -1.0, "gap=%.2f y=%.2f" % [p.gap, player.global_position.y])

	# ambusher sleeps until you are near
	await fresh()
	var qj := QueueJumper.new()
	level.add_child(qj)
	qj.global_position = Vector3(-5.5, 0.1, -60)
	player.teleport(Vector3(0, 0.05, -20), 0.0, 0.0)
	await step(30)
	check("ambusher stays dormant while you are far", qj.dormant and qj.st == Rusher.St.CHASE)
	player.teleport(Vector3(0, 0.05, -45), 0.0, 0.0)
	await step(20)
	check("ambusher wakes when you come near", not qj.dormant)
	qj.queue_free()

	# chunks stream and free
	await fresh()
	level.force_sequence([])
	level.start_run()
	await step(5)
	var n0 := level.chunks.size()
	player.teleport(Vector3(0, 0.05, -600), 0.0, 0.0)
	for i in 30:                                     # a 600 m teleport: streaming catches up over a few frames (it was
		await step(5)                                # timed to the old per-frame GPU-profile print, removed 2026-12-26)
		if level.next_z0 - player.global_position.z < -100.0 or (level.waiting_glyph != null and level.waiting_glyph.global_position.z < player.global_position.z):
			break
	check("chunks stream ahead and free behind", level.chunks.size() <= AHEAD() + 3 and (level.next_z0 - player.global_position.z < -100.0 or (level.waiting_glyph != null and level.waiting_glyph.global_position.z < player.global_position.z)), "n=%d next_z0=%.0f (origin shifted %.0f)" % [level.chunks.size(), level.next_z0, level.origin_shift])

	# ---- M1b: Reach glove + break
	await fresh()
	p.gap = 3.0
	check("no glove while the Gap is >= 1.5", is_equal_approx(p.reach_amount(), 0.0) and not p.try_break_reach())
	p.gap = 1.0
	p._update_phase()
	check("glove appears under 1.5 s", p.reach_amount() > 0.3)
	var broke := [0]
	p.reach_broken.connect(func() -> void: broke[0] += 1)
	player.dashed.emit()
	check("dash breaks the reach: Gap pushed back above 1.5", broke[0] == 1 and p.gap >= 2.5, "gap=%.2f" % p.gap)
	check("glove retracts during the cooldown", is_equal_approx(p.reach_amount(), 0.0))
	p.gap = 1.0
	check("cannot be broken again during the cooldown", not p.try_break_reach() and broke[0] == 1)
	p.reach_cd = 0.0
	player.state_changed.emit(PlayerController.State.GROUND, PlayerController.State.SLIDE)
	check("slide also breaks the reach", broke[0] == 2)

	# ---- M1b: edge glare, reflections, spatial audio
	await fresh()
	p.gap = 9.0
	await step(120)
	check("no edge glare at a safe Gap", Juice.glare < 0.05, "%.2f" % Juice.glare)
	p.dev_pin = 2.0
	await step(240)
	check("edge glare rises as the Gap falls under 4 s", Juice.glare > 0.4, "%.2f" % Juice.glare)
	check("reflections show him when close", float(UsherMirror.wall_mat.get_shader_parameter("presence")) > 0.5)
	var fwd := -player.global_basis.z
	var to_usher: Vector3 = level.usher._hum.global_position - player.global_position
	check("his hum is a 3D source BEHIND you", level.usher._hum.playing and to_usher.dot(fwd) < -2.0, "dot=%.1f" % to_usher.dot(fwd))
	p.dev_pin = 9.0
	await step(480)
	check("glare fades again when he falls back", Juice.glare < 0.2, "%.2f" % Juice.glare)
	p.dev_pin = 0.0

	# ---- M1b: SEATED scene + fast retry
	await fresh()
	var sat := [0]
	p.seated.connect(func() -> void: sat[0] += 1)
	p.change(-20.0, "test")
	await step(5)
	check("Gap 0 seats you: chair shown, spot on, you stop", level.seated and level._chair.visible and level.usher.seated_mode and sat[0] == 1)
	await step(240)
	check("house lights fade and you sink into the seat", level._house < 0.5 and player.camera_rig.sit_drop > 0.5, "house=%.2f drop=%.2f" % [level._house, player.camera_rig.sit_drop])
	var t_ms := level.seated_at_ms
	await get_tree().create_timer(0.5).timeout
	var ts0 := Time.get_ticks_usec()
	level.start_run()
	var build_ms := (Time.get_ticks_usec() - ts0) / 1000.0
	await step(2)
	var retry_ms := Time.get_ticks_msec() - t_ms
	check("restart itself is fast (start_run)", build_ms < 400.0, "%.0f ms" % build_ms)
	check("retry is under 4 s from SEATED to running again", retry_ms < 4000 and not level.seated, "%d ms" % retry_ms)
	check("house lights and eye height restored", is_equal_approx(level._house, 1.0) and is_equal_approx(player.camera_rig.sit_drop, 0.0) and not level._chair.visible)

	print("\n=== RUN TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func AHEAD() -> int:
	return RunLevel.AHEAD_CHUNKS
