class_name RunLevel
extends Node3D
## RUN MODE level (M1a greybox): streams authored 48 m chunks of The Waiting Room along -Z, spawns
## the player, owns the Gap (Pursuer) + the Usher's presence + telemetry. Falling is caught (not
## fatal): you reappear past the pit with a Gap penalty. Gap 0 = SEATED.

signal run_started
signal prewarmed
signal run_ended(summary: Dictionary)

const AHEAD_CHUNKS := 4
const KEEP_BEHIND := 70.0
const START_LEN := 30.0
const KILL_BOOST := 2.5
const CRUISE := 14.0           ## Run-Mode base sprint speed ("Cruise" tier; Flow/Overdrive arrive with M2)

var player: PlayerController
var pursuer: Pursuer
var usher: UsherFx
var telemetry: RunTelemetry
var dial: DialSystem
## M3 Director state: how the NEXT chunk will be built, and the glyph we are waiting on (streaming pauses past it)
var planned_flip := false
var waiting_glyph: RuleGlyph = null
var _since_glyph := 0
var _glyph_every := 6
var look: SpikeLook              ## art spike: lighting, fog, breathing lamps, eyelids (null headless / old look)
var chunks: Array[Dictionary] = []     # {id, mirror, z0, len, node, builder}
var next_z0 := 0.0
var _last_id := ""
var dev_chunk := ""                    ## DEV (F10): force every chunk to this id
var _forced: Array = []                # forced [id, mirror] sequence (tests / validator)
var _seq_i := 0
var _rng := RandomNumberGenerator.new()
var seated := false
var best := {}
var run_count := 0
var prewarm_done := false
var _world_env: WorldEnvironment
var _sun: DirectionalLight3D
var _chair: Node3D
var _house := 1.0             ## 1 = house lights up, 0 = dark (SEATED scene fades them down)
var _house_target := 1.0
var seated_at_ms := 0
const SUN_E := 0.85
const AMB_E := 0.75


func _ready() -> void:
	add_to_group("run_level")
	_rng.randomize()
	_build_environment()
	# ONE directional "fluorescent" light: a constant light count means no per-object shader-variant compiles
	# (the Compatibility renderer builds a new variant whenever the number of lights hitting a mesh changes)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(0.85, 1.0, 0.9)
	sun.light_energy = 0.85
	sun.shadow_enabled = false
	sun.rotation_degrees = Vector3(-62.0, 18.0, 0.0)
	add_child(sun)
	_sun = sun
	_build_chair()
	player = PlayerController.new()
	player.name = "Player"
	player.cfg = (load("res://config/movement.tres") as MovementConfig).duplicate()
	player.cfg.sprint_speed = CRUISE
	player.kill_plane_y = -8.0
	player.kill_plane_up = ChunkLib.FLIP_F + 8.0
	add_child(player)
	player.fell.connect(_on_fell)
	Fx.attach(self)
	Gore.attach(self)
	pursuer = Pursuer.new()
	pursuer.name = "Pursuer"
	add_child(pursuer)
	pursuer.seated.connect(_on_seated)
	usher = UsherFx.new()
	usher.name = "UsherFx"
	add_child(usher)
	usher.setup(player, pursuer)
	dial = DialSystem.new()
	dial.name = "Dial"
	dial.level = self
	add_child(dial)
	if Game.new_art and RenderingServer.get_rendering_device() != null:
		look = SpikeLook.new()
		look.name = "SpikeLook"
		add_child(look)
		look.setup(self)
	telemetry = RunTelemetry.new()
	telemetry.name = "Telemetry"
	add_child(telemetry)
	_hook_juice_events()
	start_run.call_deferred()
	_prewarm.call_deferred()


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.04, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.62, 0.58)
	env.ambient_light_energy = 0.75
	env.fog_enabled = true
	env.fog_light_color = Color(0.05, 0.09, 0.07)
	env.fog_density = 0.016
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_world_env = WorldEnvironment.new()
	_world_env.environment = env
	add_child(_world_env)


## The chair you end up in. Built once (same placeholder materials as the chunks, so nothing compiles on first show).
func _build_chair() -> void:
	_chair = Node3D.new()
	_chair.name = "Chair"
	_chair.visible = false
	add_child(_chair)
	LevelBuilder.box(_chair, Vector3(0, 0.45, 0), Vector3(0.7, 0.1, 0.7), "hazard", false, Basis.IDENTITY, false)
	LevelBuilder.box(_chair, Vector3(0, 0.95, 0.32), Vector3(0.7, 0.9, 0.1), "hazard", false, Basis.IDENTITY, false)
	for dx in [-0.3, 0.3]:
		for dz in [-0.3, 0.3]:
			LevelBuilder.box(_chair, Vector3(dx, 0.2, dz), Vector3(0.08, 0.4, 0.08), "trim", false, Basis.IDENTITY, false)
	for dx in [-0.42, 0.42]:
		LevelBuilder.box(_chair, Vector3(dx, 0.7, 0.0), Vector3(0.08, 0.06, 0.6), "trim", false, Basis.IDENTITY, false)


func _prewarm() -> void:
	await get_tree().process_frame
	Fx.prewarm(player.camera)
	Gore.prewarm(player.camera.global_position - player.camera.global_basis.z * 3.0)
	Juice.prewarm_audio()
	player.combat.viewmodel.play_shot()
	if look:
		await look.prewarm()
	_chair.visible = true
	_chair.position = Vector3(0, -50, 0)
	if not "prewarm" in SpikeLook.debug_off:
		await _prewarm_chunks()
	_chair.visible = false
	prewarm_done = true
	prewarmed.emit()


## Compile every chunk material/light/shader variant BEFORE play: build one of each chunk far away and render it
## for a few frames through a tiny hidden viewport that shares the world (first-use compiles cost 200-900 ms).
func _prewarm_chunks() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(96, 96)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var cam := Camera3D.new()
	cam.fov = 100.0
	cam.far = 200.0
	vp.add_child(cam)
	var holder := Node3D.new()
	add_child(holder)
	var z := 2000.0
	var made: Array[Node3D] = []
	for id in ChunkLib.IDS:
		var h := Node3D.new()
		h.position = Vector3(0, 0, z)
		holder.add_child(h)
		var b := ChunkLib.build(id, h, 1.0)
		for e in b.enemies:
			h.add_child(e)
			(e as Node3D).global_position = h.global_position + (e.get_meta("local_pos") as Vector3)
		made.append(h)
		z += 100.0
	for h in made:
		cam.global_position = h.global_position + Vector3(0, 2.0, 3.0)
		cam.look_at(h.global_position + Vector3(0, 2.0, -30.0))
		for i in 3:
			await get_tree().process_frame
	holder.queue_free()
	vp.queue_free()


func _hook_juice_events() -> void:
	var c := player.combat
	c.hit_landed.connect(func(_k: String, _w: bool, killed: bool) -> void:
		telemetry.juice("kill" if killed else "hit")
		if killed:
			# KILLS ARE FUEL: every kill adds speed (and fills the gap a little via the Pursuer)
			player.boost_speed(KILL_BOOST, 24.0)
			Juice.shake(0.12))
	c.parried.connect(func() -> void: telemetry.juice("parry"))
	c.detonated.connect(func(_n: int, _k: int) -> void: telemetry.juice("detonate"))
	player.damaged.connect(func(_a: float) -> void: telemetry.juice("hurt"))
	player.dodged.connect(func() -> void: telemetry.juice("dodge"))
	player.dashed.connect(func() -> void: telemetry.juice("dash"))
	player.landed.connect(func(i: float) -> void:
		if i > 12.0:
			telemetry.juice("land"))
	player.state_changed.connect(func(_o: int, n: int) -> void:
		if n == PlayerController.State.WALLRUN or n == PlayerController.State.SLIDE:
			telemetry.juice("move"))


## Called (via the "run_level" group) by hazards/enemies that produce a juice event: bell, mattress, whistle...
func juice_event(kind: String) -> void:
	telemetry.juice(kind)


# ------------------------------------------------------------------ run lifecycle

func start_run() -> void:
	seated = false
	_chair.visible = false
	_house = 1.0
	_house_target = 1.0
	_apply_house()
	usher.seated_mode = false
	player.camera_rig.sit_drop = 0.0
	for ch in chunks:
		(ch.node as Node).queue_free()
	chunks.clear()
	for e in get_tree().get_nodes_in_group("enemy"):
		e.queue_free()
	for p in get_tree().get_nodes_in_group("projectile"):
		p.queue_free()
	Rusher._attackers = 0
	next_z0 = 0.0
	_seq_i = 0
	_last_id = ""
	player.set_physics_process(true)
	player.set_process(true)
	player.teleport(Vector3(0, 0.05, -3.0), 0.0, 0.0)
	player.health = player.max_health
	dial.reset()
	planned_flip = false
	waiting_glyph = null
	_since_glyph = 0
	_glyph_every = _rng.randi_range(5, 7)
	pursuer.begin(player)
	telemetry.begin(player)
	_add_chunk("start", 1.0)
	while waiting_glyph == null and next_z0 > -(AHEAD_CHUNKS * ChunkLib.LEN + START_LEN):
		_add_next()
	run_count += 1
	run_started.emit()


func end_run(reason: String) -> Dictionary:
	var rec := telemetry.finish(reason, {"min_gap": snappedf(pursuer.min_gap, 0.01), "run": run_count})
	return rec


func _apply_house() -> void:
	if look:
		look.house = _house
		return
	_sun.light_energy = SUN_E * _house
	(_world_env.environment as Environment).ambient_light_energy = AMB_E * _house


## where the player can stand again: under them, or past the pit if they are over one
func _floor_under(p: Vector3) -> Vector3:
	var g := Game.gravity_dir
	var q := PhysicsRayQueryParameters3D.create(p - g * 1.0, p + g * 20.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		return hit.position
	return _ledge_target(p) + Game.gravity_dir * 0.35


func _on_seated() -> void:
	seated = true
	seated_at_ms = Time.get_ticks_msec()
	Juice.play("seated", -2.0)
	# the SEATED scene: stop, sit in a chair under one warm spot while the house lights fade
	player.velocity = Vector3.ZERO
	var spot := _floor_under(player.global_position)
	player.teleport(Vector3(spot.x, spot.y + 0.05, spot.z), rad_to_deg(player.rotation.y), 0.0)
	_chair.position = Vector3(spot.x, spot.y, spot.z)
	_chair.rotation = Vector3(0, player.rotation.y, 0)
	_chair.visible = true
	usher.seated_mode = true
	_house_target = 0.08
	player.set_physics_process(false)
	var rec := end_run("seated")
	run_ended.emit(rec)


func _ledge_target(from: Vector3) -> Vector3:
	var pz := from.z
	var target_z := pz - 3.0
	var flip := false
	for ch in chunks:
		if pz <= ch.z0 and pz > ch.z0 - ch.len:
			flip = ch.get("flip", false)
		if pz <= ch.z0 and pz > ch.z0 - ch.len:
			for pit in ch.builder.pits:
				var za: float = ch.z0 + pit.x
				var zb: float = ch.z0 + pit.y
				if pz <= za + 2.0 and pz >= zb - 6.0:
					target_z = zb - 2.0
	return Vector3(clampf(from.x, -4.0, 4.0), ChunkLib.FLIP_F - 0.4 if flip else 0.4, target_z)


func _on_fell() -> void:
	# caught by the ledge beyond the pit: costs Gap, keeps the run alive
	player.catch_at(_ledge_target(player.global_position), Vector3(0, 0, -12.0))
	pursuer.change(Pursuer.D_FALL, "fall")
	Juice.shake(0.5)
	Juice.flash(Color(1.0, 0.3, 0.2), 0.3)
	telemetry.juice("fall")


# ------------------------------------------------------------------ chunks / director (minimal in M1a)

## DEV: from now on every chunk is `id` ("" = random); chunks already built far ahead are rebuilt so it shows up soon.
func dev_force_chunk(id: String) -> void:
	dev_chunk = id
	var pz := player.global_position.z
	while chunks.size() > 1 and chunks[-1].z0 < pz - 70.0 + 0.001 and chunks[-1].z0 <= pz - 70.0:
		var ch: Dictionary = chunks.pop_back()
		(ch.node as Node).queue_free()
		next_z0 = ch.z0


func force_sequence(seq: Array) -> void:
	_forced = seq


func _pick() -> Array:
	if not _forced.is_empty():
		var s: Array = _forced[_seq_i % _forced.size()]
		_seq_i += 1
		return s
	# M3: a glyph every 5-7 chunks (never the opener)
	_since_glyph += 1
	if _seq_i >= 2 and _since_glyph >= _glyph_every and dev_chunk == "":
		_since_glyph = 0
		_glyph_every = _rng.randi_range(5, 7)
		_seq_i += 1
		return ["rewrite_hall", 1.0 if _rng.randf() < 0.5 else -1.0]
	if dev_chunk != "":
		_seq_i += 1
		return [dev_chunk, 1.0 if _rng.randf() < 0.5 else -1.0]
	var ids := ChunkLib.IDS.duplicate() if not planned_flip else ChunkLib.FLIP_OK.duplicate()
	if _seq_i == 0:
		ids = ["vault_row", "shutter_row"]          # an easy opener
	ids.erase(_last_id)
	var id: String = ids[_rng.randi() % ids.size()]
	_seq_i += 1
	return [id, 1.0 if _rng.randf() < 0.5 else -1.0]


func _add_next() -> void:
	var p := _pick()
	if p.size() > 2:
		planned_flip = p[2]                       # tests / validator: build this one for an explicit state
	if planned_flip and not (p[0] in ChunkLib.FLIP_OK or p[0] in ChunkLib.GLYPH_IDS):
		p[0] = ChunkLib.FLIP_OK[_seq_i % ChunkLib.FLIP_OK.size()]
	_add_chunk(p[0], p[1])


func _add_chunk(id: String, mirror: float) -> void:
	var holder := Node3D.new()
	holder.name = "Chunk_" + id
	var flip := planned_flip and id != "start"
	holder.transform = Transform3D(Basis(Vector3(0, 0, 1), PI) if flip else Basis.IDENTITY, Vector3(0, ChunkLib.FLIP_F if flip else 0.0, next_z0))
	add_child(holder)
	var t0 := Time.get_ticks_usec()
	var b := ChunkLib.build(id, holder, mirror)
	var t1 := Time.get_ticks_usec()
	var len := b.length
	for th in b.threats:
		telemetry.register_threat(next_z0 + th.z, th.kind, th.w)
	for e in b.enemies:
		holder.add_child(e)
		var lp: Vector3 = e.get_meta("local_pos")
		if flip and e is TrainingDummy:
			e.surface_gravity = Vector3.UP                        # it lives on the ceiling of this chunk, whatever you are doing
			(e as Node3D).basis = holder.basis
		(e as Node3D).global_position = holder.global_transform * lp
	for sh in holder.find_children("*", "Shutter", true, false):
		sh.slammed.connect(func(high: bool, feet: float, spd: float) -> void:
			pursuer.change(Pursuer.D_SLAM, "slam_high" if high else "slam_low")
			if OS.get_environment("BOT_TRACE") != "":
				print("   SLAM high=%s feet=%.2f speed=%.1f state=%d" % [high, feet, spd, player.state])
			Juice.shake(0.45)
			Juice.flash(Color(1.0, 0.2, 0.1), 0.25)
			telemetry.juice("slam"))
		sh.near_miss.connect(func() -> void:
			pursuer.change(Pursuer.D_NEAR_MISS, "near_miss")
			telemetry.juice("near_miss"))
	if OS.get_environment("RUN_TRACE") != "":
		print("   chunk %s built in %.1f ms (nodes %d) + wiring %.1f ms" % [id, (t1 - t0) / 1000.0, holder.get_child_count(), (Time.get_ticks_usec() - t1) / 1000.0])
	if b.glyph:
		waiting_glyph = b.glyph
		b.glyph.next_color = Color("7affd9") if not flip else Color(1.0, 0.92, 0.65)
		b.glyph.struck.connect(func(_g: RuleGlyph) -> void: dial.rewrite("glyph"))
	if look:
		look.dress(b, holder, next_z0)
	chunks.append({"id": id, "mirror": mirror, "z0": next_z0, "len": len, "node": holder, "builder": b, "flip": flip})
	_last_id = id
	next_z0 -= len


func _process(dt: float) -> void:
	if seated:
		_house = lerpf(_house, _house_target, 1.0 - exp(-3.0 * dt))
		_apply_house()
		player.camera_rig.sit_drop = lerpf(player.camera_rig.sit_drop, 0.75, 1.0 - exp(-4.0 * dt))


func _physics_process(_dt: float) -> void:
	if player == null or seated:
		return
	var pz := player.global_position.z
	# DIRECTOR PAUSE: nothing is built past a glyph until it is resolved, so what comes next matches the state you chose
	if waiting_glyph:
		if not is_instance_valid(waiting_glyph):
			waiting_glyph = null
		elif not waiting_glyph.resolved and pz < waiting_glyph.global_position.z - 1.0:
			waiting_glyph.miss()
		if waiting_glyph and waiting_glyph.resolved:
			planned_flip = dial.flipped
			waiting_glyph = null
	while waiting_glyph == null and next_z0 > pz - AHEAD_CHUNKS * ChunkLib.LEN:
		_add_next()
	while chunks.size() > 2 and chunks[0].z0 - chunks[0].len > pz + KEEP_BEHIND:
		var ch: Dictionary = chunks.pop_front()
		(ch.node as Node).queue_free()


func current_chunk() -> Dictionary:
	var pz := player.global_position.z
	for ch in chunks:
		if pz <= ch.z0 and pz > ch.z0 - ch.len:
			return ch
	return {}


## Bot/validator view: the next route step ahead of `pz` (world coords), or {}.
func next_step(pz: float) -> Dictionary:
	var best_d := {}
	var best_z := -1e9
	for ch in chunks:
		for st in ch.builder.route:
			var wz: float = ch.z0 + st.z
			if wz < pz + 1.0 and wz > best_z:
				best_z = wz
				best_d = {"z": wz, "x": -st.x if ch.get("flip", false) else st.x, "act": st.act, "until": ch.z0 + st.get("until", st.z), "len": st.get("len", 0.0)}
	# we want the closest step still AHEAD (largest z that is < pz)
	return best_d
