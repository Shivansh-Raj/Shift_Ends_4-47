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
var glyph_policy := "skip"      ## M3: "strike" = shoot every glyph, "skip" = run past
var form_policy := "stamp"      ## variety-3: "stamp" = shoot every form, "skip" = run past
var door_policy := "azrael"     ## variety-4: which door the bot takes
var staff_policy := "main"      ## variety-5: "staff" = break the panel and run the staff corridor


func _glyph_ahead() -> RuleGlyph:
	for g in get_tree().get_nodes_in_group("glyph"):
		var d: float = player.global_position.z - (g as Node3D).global_position.z
		if d > 0.0 and d < 20.0:
			return g
	return null


## look at a point (pitch only; the steering owns the yaw)
func _aim_at(p: Vector3) -> void:
	var to := player.camera.global_transform.affine_inverse() * p
	player.head.rotation.x = clampf(player.head.rotation.x + atan2(to.y, -to.z), -1.2, 1.2)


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
		if OS.get_environment("BOT_STEP") != "" and tick % 30 == 0:
			print("   step d=%.1f act=%s x=%.1f tx=%.1f px=%.2f pz=%.1f" % [d, st.act, st.x, tx, px, pz])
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
			"glyph":
				# M3: strike it from range with the gun (aim assist), as a player would at speed
				if glyph_policy == "strike" and d < 13.0 and d > 3.0 and tick % 8 == 0:
					var gl: RuleGlyph = _glyph_ahead()
					if OS.get_environment("BOT_TRACE") != "":
						var a := AimAssist.pick(player, player.combat.cfg.run_assist_cone, 120.0)
						print("   glyph act d=%.1f armed=%s pick=%s cd=%.2f can=%s look=%s to=%s" % [d, gl.armed if gl else false, a.get("target"), player.combat.revolver._cooldown, player.combat.can_shoot(), -player.camera.global_basis.z, (gl.global_position - player.camera.global_position).normalized() if gl else Vector3.ZERO])
					if gl and not gl.resolved:
						_aim_at(gl.global_position)
						tap("shoot")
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
	# variety-3: stamp the form ahead from range (shoot it, as a player would at speed)
	if form_policy == "stamp" and tick % 8 == 0:
		for lec: FormLectern in get_tree().get_nodes_in_group("form_lectern"):
			var ld: float = pz - lec.global_position.z
			if not lec.done and ld > 3.0 and ld < 15.0:
				_aim_at(lec.aim_point())
				tap("shoot")
				break
	# variety-4: take the chosen door (steer into its lane before the decision line)
	for df: DoorFork in get_tree().get_nodes_in_group("door_fork"):
		if df.get_parent() is Node3D:
			var par := df.get_parent() as Node3D
			var lp := par.to_local(player.global_position)
			if lp.z - df.decide_z < 30.0 and lp.z > df.door_z - 1.0:
				var want := door_policy if df.choice == "" else df.choice
				var side := df.azrael_side if want == "azrael" else -df.azrael_side
				tx = par.to_global(Vector3(side * df.lane_x, 0.0, lp.z)).x
	# variety-5: the staff corridor (smash the panel from range, veer in, jump the trench, out)
	if staff_policy == "staff":
		for sc: StaffCorridor in get_tree().get_nodes_in_group("staff_corridor"):
			var sx := sc.bot_x(player)
			if not is_nan(sx):
				tx = sx
				if is_instance_valid(sc.panel) and not sc.panel.done and tick % 8 == 0:
					var pd: float = pz - sc.panel.global_position.z
					if pd > 2.0 and pd < 16.0:
						_aim_at(sc.panel.aim_point())
						tap("shoot")
				if sc.bot_jump(player) and not _done.has("staff_trench_%d" % sc.get_instance_id()):
					_done["staff_trench_%d" % sc.get_instance_id()] = true
					tap("jump")
					_queued.append([int(0.35 * 120), "jump"])
	# variety-1: thread a beam's dark part (the side the patch will not be on when we arrive)
	var bx := _beam_target()
	if not is_nan(bx):
		tx = bx
	# steer
	# (M3) steer about the player's own UP, so it works on the ceiling too
	var want := Vector3(tx - px, 0.0, -9.0).normalized()
	var lim := 0.45
	var yaw := atan2(want.x, -want.z)
	want = Vector3(sin(clampf(yaw, -lim, lim)), 0.0, -cos(clampf(yaw, -lim, lim)))
	var cur := -player.global_basis.z
	cur -= player.up * cur.dot(player.up)
	if cur.length() > 0.1 and player._blend_t < 0.0:
		player.rotate(player.up, cur.normalized().signed_angle_to(want, player.up) * 0.2)
	# blocked on the ground for a second (a jump that did not take): try again, as a player would
	if _stall_t > 1.0 and player.is_on_floor() and tick % 60 == 0:
		if OS.get_environment("BOT_TRACE") != "" or OS.get_environment("SOAK") != "":
			print("   RETRY-JUMP at z=%.1f x=%.1f flip=%s chunk=%s blend=%.2f" % [pz, px, level.current_chunk().get("flip", false), level.current_chunk().get("id", "?"), player._blend_t])
		tap("jump")
	# stall detection
	if absf(pz - _last_z) > 0.5:
		_stall_t = 0.0
		_last_z = pz
	else:
		_stall_t += 1.0 / 120.0


## Where to run for the beam(s) ahead. One beam: its own best x. Two close together: choose the x at the first WITH the
## second in mind (the widest of the two tightest margins), as a player looking down the hall would.
func _beam_target() -> float:
	var ahead: Array = []
	for bp: BeamPass in get_tree().get_nodes_in_group("beam_pass"):
		if not bp.enabled or not (bp.get_parent() is Node3D):
			continue
		var d := (bp.get_parent() as Node3D).to_local(player.global_position).z - bp.z
		if d > -1.6 and d < 30.0:
			ahead.append([d, bp])
	if ahead.is_empty():
		return NAN
	ahead.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var first: BeamPass = ahead[0][1]
	if ahead.size() < 2 or ahead[1][1].get_parent() != first.get_parent():
		return first.bot_x(player)
	var second: BeamPass = ahead[1][1]
	var par := first.get_parent() as Node3D
	var px := par.to_local(player.global_position).x
	var v := maxf(player.horizontal_speed(), 6.0)
	var d1 := maxf(float(ahead[0][0]), 0.0)
	var d2 := float(ahead[1][0])
	var best := -1.0
	var best_x := px
	var xs := range(-9, 10).map(func(k: int) -> float: return k * 0.5)
	# the second beam's margins are computed ONCE each (inside the loop it cost ~10 000 sweep evaluations a tick and
	# showed up as 250 ms frames in the soak: the harness's own cost, not the game's)
	var m2: Array = xs.map(func(x: float) -> float: return _beam_margin(second, x, d2, v))
	for x1: float in xs:
		if absf(x1 - px) > 0.42 * d1 + 0.5:
			continue
		var c1 := _beam_margin(first, x1, d1, v)
		for i2 in xs.size():
			if absf(float(xs[i2]) - x1) > 0.42 * (d2 - d1) + 0.3:
				continue
			var score := minf(c1, float(m2[i2]))
			if score > best + 0.02 or (absf(score - best) <= 0.02 and absf(x1 - px) < absf(best_x - px)):
				best = score
				best_x = x1
	return par.to_global(Vector3(best_x, 0.0, par.to_local(player.global_position).z)).x


func _beam_margin(bp: BeamPass, x: float, d: float, v: float) -> float:
	var worst := 99.0
	for k in 7:
		worst = minf(worst, absf(x - bp.patch_x_in(maxf(d / v - 0.15 + k * 0.07, 0.0), v)))
	return worst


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
			if OS.get_environment("BOT_TRACE") != "":
				print("   SEATED at z=%.0f chunk=%s flipped=%s up=%s y=%.1f state=%d" % [player.global_position.z, level.current_chunk().get("id", "?"), level.dial.flipped, player.up, player.global_position.y, player.state])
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
		if player.global_position.z - level.origin_shift < until_z:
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
	level.pursuer.dev_pin = 9.0          # coverage is about traversability, not the Gap (the chunk list is long since M4)
	var r := await run_for(200.0, -(30.0 + ChunkLib.LEN * seq.size() - 8.0))
	level.pursuer.dev_pin = 0.0
	var tz: float = player.global_position.z - level.origin_shift
	check("bot traverses every chunk x 2 mirrors (no soft-lock)", not r.stalled and tz < -(30.0 + ChunkLib.LEN * seq.size() - 10.0), "z=%.0f stalled=%s falls=%d seated=%d t=%.0fs" % [tz, r.stalled, r.falls, r.seated, r.t])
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
