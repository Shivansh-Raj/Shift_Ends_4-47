extends Node
## Run Mode bot: a scripted, UNASSISTED player that follows each chunk's `route` (jump/slide/gap).
## 1) coverage: every chunk x both mirrors must be traversable (no soft-lock, no endless falling);
## 2) a free run reports the speed a bot reaches with no help, and the chaos-check flags.
## It is a *proxy* for a human (a human will be slower/faster in different places): use the numbers as a floor.

var level: RunLevel
var player: PlayerController
var results: Array[String] = []
var failed := 0
var fall_count := 0
var _done := {}
var _hold_slide_until := 1e9
var _queued: Array = []         # [ticks_left, action]
var _dash_cd := 0
var _stall_t := 0.0
var _last_z := 0.0
var tick := 0
var fight := false           ## the combat bot shoots, slashes and parries (pass 3) so the chaos check sees kill juice
var kills := 0
var _shoot_cd := 0
var _swing_cd := 0


func check(name: String, ok: bool, detail := "") -> void:
	if not ok:
		failed += 1
	results.append("%s  %s  %s" % ["PASS" if ok else "FAIL", name, detail])
	print(results[-1])


func _ready() -> void:
	Game.is_test = true
	Game.dev = true
	InputRouter.sim = true
	Juice.hitstop_enabled = false
	level = load("res://scenes/levels/run_level.tscn").instantiate()
	add_child(level)
	run.call_deferred()


func step(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func tap(a: String) -> void:
	InputRouter.sim_press(a)
	_queued.append([36 if a == "jump" else 3, "rel_" + a])


## one bot tick
func bot() -> void:
	tick += 1
	if _dash_cd > 0:
		_dash_cd -= 1
	var pz := player.global_position.z
	var px := player.global_position.x
	var v := player.horizontal_speed()
	InputRouter.sim_hold("move_forward", true)
	var st := level.next_step(pz)
	var tx := 0.0
	if not st.is_empty():
		var d := pz - float(st.z)
		var key := int(round(float(st.z) * 10.0))
		if d < 16.0:
			tx = st.x
		match st.act:
			"jump":
				if d <= v * 0.2 + 0.8 and not _done.has(key):
					_done[key] = true
					tap("jump")
			"slide":
				if d <= v * 0.30 + 1.4 and not _done.has(key):
					_done[key] = true
					InputRouter.sim_press("slide")
					_hold_slide_until = float(st.z) - 2.5
			"slide_hold":
				if d <= 0.5 and not _done.has(key):
					_done[key] = true
					InputRouter.sim_press("slide")
					_hold_slide_until = float(st.until)
			"gap":
				if d <= 0.35 and not _done.has(key):
					_done[key] = true
					if OS.get_environment("BOT_TRACE") != "":
						print("   gap-jump at z=%.1f speed=%.1f state=%d y=%.2f" % [pz, v, player.state, player.global_position.y])
					tap("jump")
					var glen: float = st.len
					if glen > 7.0:
						_queued.append([int(0.42 * 120), "jump"])
					if glen > 12.0:
						_queued.append([int(0.80 * 120), "dash"])
	if _hold_slide_until < 1e8 and pz < _hold_slide_until:
		InputRouter.sim_release("slide")
		_hold_slide_until = 1e9
	for q in _queued.duplicate():
		q[0] -= 1
		if q[0] <= 0:
			_queued.erase(q)
			if str(q[1]).begins_with("rel_"):
				InputRouter.sim_release(str(q[1]).substr(4))
				continue
			if q[1] == "dash" and player.state != PlayerController.State.AIR:
				continue
			tap(q[1])
	if fight:
		_fight()
	# dodge a telegraphing ambusher
	if _dash_cd == 0 and not fight:
		for e in get_tree().get_nodes_in_group("enemy"):
			if e is Rusher and e.st == Rusher.St.TELEGRAPH and e.global_position.distance_to(player.global_position) < 7.0:
				tap("dash")
				_dash_cd = 120
				break
	# steer
	var dx := tx - px
	var yaw := atan2(-dx, 9.0)
	player.rotation.y = lerp_angle(player.rotation.y, clampf(yaw, -0.45, 0.45), 0.2)
	# stall detection
	if absf(pz - _last_z) > 0.5:
		_stall_t = 0.0
		_last_z = pz
	else:
		_stall_t += 1.0 / 120.0


func _fight() -> void:
	_shoot_cd = maxi(0, _shoot_cd - 1)
	_swing_cd = maxi(0, _swing_cd - 1)
	var eye := player.camera.global_position
	var look := -player.camera.global_basis.z
	var nearest: Node3D = null
	var nd := 1e9
	for g in ["enemy", "assist_target"]:
		for e in get_tree().get_nodes_in_group(g):
			if not (e is Node3D) or ("dead" in e and e.dead):
				continue
			var to: Vector3 = (e as Node3D).global_position + Vector3(0, 1.0, 0) - eye
			var d := to.length()
			if d < 30.0 and look.dot(to / d) > cos(deg_to_rad(9.0)) and d < nd:
				nd = d
				nearest = e
	if nearest != null:
		if nearest is Rusher and nearest.st == Rusher.St.TELEGRAPH and nd < 7.0 and _swing_cd == 0:
			tap("parry")
			_swing_cd = 30
		elif nd < 3.2 and _swing_cd == 0:
			tap("attack")
			_swing_cd = 36
		elif _shoot_cd == 0:
			tap("shoot")
			_shoot_cd = 40


func run_for(seconds: float, until_z := -1e9) -> Dictionary:
	level.telemetry.running = true
	var n := int(seconds * 120)
	var stalled := false
	var falls0 := fall_count
	var seated_events := 0
	for i in n:
		await get_tree().physics_frame
		if level.seated:
			seated_events += 1
			level.start_run()
			_done.clear()
			_stall_t = 0.0
			await get_tree().physics_frame
			continue
		bot()
		if _stall_t > 6.0:
			stalled = true
			break
		if player.global_position.z < until_z:
			break
	return {"stalled": stalled, "falls": fall_count - falls0, "seated": seated_events, "z": player.global_position.z, "t": level.telemetry.t}


func run() -> void:
	player = level.player
	player.fell.connect(func() -> void:
		fall_count += 1
		print("   fell at z=%.1f x=%.1f chunk=%s state=%d speed=%.1f" % [player.global_position.z, player.global_position.x, level.current_chunk().get("id", "?"), player.state, player.horizontal_speed()]))
	if OS.get_environment("BOT_TRACE") != "":
		level.pursuer.gap_changed.connect(func(d: float, r: String) -> void: print("   gap %+.2f (%s) -> %.2f  z=%.0f" % [d, r, level.pursuer.gap, player.global_position.z]))
	await step(30)

	# --- 1) coverage: all six chunks, both mirrors, in order
	var seq := []
	var only := OS.get_environment("BOT_ONLY")
	for id in ChunkLib.IDS:
		if only != "" and id != only:
			continue
		seq.append([id, 1.0])
		seq.append([id, -1.0])
	level.force_sequence(seq)
	level.start_run()
	await step(10)
	_done.clear()
	var r := await run_for(150.0, -(30.0 + ChunkLib.LEN * seq.size() - 8.0))
	check("bot traverses every chunk x 2 mirrors (no soft-lock)", not r.stalled and player.global_position.z < -(30.0 + ChunkLib.LEN * seq.size() - 10.0), "z=%.0f stalled=%s falls=%d seated=%d t=%.0fs" % [r.z, r.stalled, r.falls, r.seated, r.t])
	var cov := level.telemetry.finish("coverage")
	print("COVERAGE  avg %.1f m/s  peak %.1f m/s  over %.0f m  (falls %d, seated %d)" % [cov.get("avg_speed", 0), cov.get("peak_speed", 0), cov.get("distance_m", 0), r.falls, r.seated])
	check("bot reaches Cruise (>= 12 m/s average) with no assist", cov.get("avg_speed", 0) >= 12.0, "%.1f" % cov.get("avg_speed", 0))

	# --- 2) free run, random Director, unassisted: speed + chaos check
	level.force_sequence([])
	level._forced = []
	level.start_run()
	await step(10)
	_done.clear()
	var r2 := await run_for(120.0)
	var fr := level.telemetry.finish("free")
	print("FREE RUN  gap now %.1f (min %.1f)  avg %.1f m/s  peak %.1f m/s  distance %.0f m  time %.0f s  falls %d  seated %d" % [level.pursuer.gap, level.pursuer.min_gap, fr.get("avg_speed", 0), fr.get("peak_speed", 0), fr.get("distance_m", 0), fr.get("time_s", 0), r2.falls, r2.seated])
	print("CHAOS CHECK (floors: >=4 threats, >=5 juice, <=1.5 s empty per 10 s window):")
	for w in fr.get("windows", []):
		print("   t=%3.0fs  avg %.1f m/s  threats %.1f  juice %d  max-empty %.1f s" % [w.t0, w.avg_speed, w.threats, w.juice, w.max_empty_s])
	for f in fr.get("flagged", []):
		print("   FLAG ", f)
	check("free run does not soft-lock", not r2.stalled)

	# --- 3) the same free run with the COMBAT bot (shoots, slashes, parries): the chaos check with kill juice
	fight = true
	player.combat.hit_landed.connect(func(_k: String, _w: bool, killed: bool) -> void:
		if killed:
			kills += 1)
	level.start_run()
	await step(10)
	_done.clear()
	var r3 := await run_for(120.0)
	var fr3 := level.telemetry.finish("fight")
	print("FIGHT RUN  gap now %.1f (min %.1f)  avg %.1f m/s  peak %.1f m/s  distance %.0f m  time %.0f s  kills %d  falls %d  seated %d" % [level.pursuer.gap, level.pursuer.min_gap, fr3.get("avg_speed", 0), fr3.get("peak_speed", 0), fr3.get("distance_m", 0), fr3.get("time_s", 0), kills, r3.falls, r3.seated])
	print("CHAOS CHECK with combat (floors: >=4 threats, >=5 juice, <=1.5 s empty per 10 s window):")
	for w in fr3.get("windows", []):
		print("   t=%3.0fs  avg %.1f m/s  threats %.1f  juice %d  max-empty %.1f s" % [w.t0, w.avg_speed, w.threats, w.juice, w.max_empty_s])
	for f in fr3.get("flagged", []):
		print("   FLAG ", f)
	check("combat bot gets kills and does not soft-lock", kills > 0 and not r3.stalled, "kills %d" % kills)

	print("\n=== RUN BOT ===")
	for rr in results:
		print(rr)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)
