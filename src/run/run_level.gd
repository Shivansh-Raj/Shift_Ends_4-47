class_name RunLevel
extends Node3D
## RUN MODE level (M1a greybox): streams authored 48 m chunks of The Waiting Room along -Z, spawns
## the player, owns the Gap (Pursuer) + the Usher's presence + telemetry. Falling is caught (not
## fatal): you reappear past the pit with a Gap penalty. Gap 0 = SEATED.

signal run_started
signal prewarmed
signal run_ended(summary: Dictionary)

const AHEAD_CHUNKS := 5
const KEEP_BEHIND := 70.0
const START_LEN := 30.0
const KILL_BOOST := 2.5
const CRUISE := 14.0           ## Run-Mode base sprint speed ("Cruise" tier; Flow/Overdrive arrive with M2)

var player: PlayerController
var pursuer: Pursuer
var usher: UsherFx
var telemetry: RunTelemetry
var dial: DialSystem
var voice: LineDirector         ## M5: run dialogue
var music: RunMusic             ## M5: procedural muzak that goes wrong as he closes in
var score: RunScore             ## M6: chains, kills, near-misses, highlights -> Stubs
var last_meta := {}             ## M6: what the last run credited (stubs, pb, fragment)
var tutorial: Tutorial          ## M7: the first run
var want_tutorial := false      ## start the next run as the tutorial
## M3 Director state: how the NEXT chunk will be built, and the glyph we are waiting on (streaming pauses past it)
var planned_flip := false
var waiting_glyph: RuleGlyph = null
var _since_glyph := 0
var _glyph_every := 6
var look: SpikeLook              ## art spike: lighting, fog, breathing lamps, eyelids (null headless / old look)
## M4 DIRECTOR
signal rebased(dz: float)
const REBASE_AT := 600.0          ## when the player is this far from the origin, shift the world back (during a breather)
const THRESHOLD_AT := 2400.0      ## zone threshold stub: the end of the Waiting Room
var run_seed := 0
var origin_shift := 0.0           ## metres the world has been shifted back so far (true distance = -z + origin_shift)
var history: Array[Dictionary] = []   ## every chunk dealt: {id, heat, skill, variant, flip}
var violations: Array[String] = []    ## Director rule breaches (should stay empty)
var nudge_skill := ""             ## the skill you last failed at (fall/slam): dealt again soon, gently
var _threshold_done := false
var rebases := 0
## STUCK GUARD (BLOCKERS #3 safety net): if you are trying to run but have not moved STUCK_MOVE m in STUCK_T s, you are
## lifted to the nearest clear spot ahead (progress is measured along the run, -z: sliding sideways along a wall is not progress) (free: a snag is our fault, not yours). Counted in `rescues`; tests expect 0.
const STUCK_T := 1.5
const STUCK_MOVE := 1.0
var stuck_guard := true
var rescues := 0
var last_rescue := {}
var _stuck_t := 0.0
var _stuck_from := Vector3.ZERO
signal rescued(from: Vector3, to: Vector3)
var _forced_variant := 0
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
## gore-chaos events: the dead lamp band (world z, from >= to) and the room dimmer (power failure)
var dark_from_z := -INF
var dark_to_z := INF
var event_dim := 1.0
var events: EventDirector
var dread: Dread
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
	pursuer.gap_changed.connect(func(_d: float, r: String) -> void:
		if r == "chain" or r == "near_miss":
			voice.event(r)
		if r == "near_miss":
			score.style("near_miss")
			if player.horizontal_speed() > 18.0:
				score.highlight("a shutter missed you at %.0f m/s" % player.horizontal_speed(), 2.2)
		elif r == "chain":
			score.style("move"))
	pursuer.reach_broken.connect(func() -> void:
		voice.event("barely_escaped")
		score.style("reach_break")
		score.highlight("broke his grip with %.1f s to spare" % pursuer.gap, 3.5))
	usher = UsherFx.new()
	usher.name = "UsherFx"
	add_child(usher)
	usher.setup(player, pursuer)
	dial = DialSystem.new()
	dial.name = "Dial"
	dial.level = self
	add_child(dial)
	dread = Dread.new()
	dread.name = "Dread"
	dread.level = self
	add_child(dread)
	events = EventDirector.new()
	events.name = "Events"
	events.level = self
	add_child(events)
	voice = LineDirector.new()
	voice.name = "Voice"
	voice.level = self
	add_child(voice)
	music = RunMusic.new()
	music.name = "Music"
	music.level = self
	music.voice = voice
	add_child(music)
	dial.rewritten.connect(func(_f: bool) -> void:
		voice.on_rewrite()
		score.style("rewrite")
		score.highlight("rewrote reality at %d m" % int(-player.global_position.z + origin_shift), 2.5))
	tutorial = Tutorial.new()
	tutorial.name = "Tutorial"
	tutorial.level = self
	add_child(tutorial)
	score = RunScore.new()
	score.name = "Score"
	score.level = self
	add_child(score)
	if Game.new_art and RenderingServer.get_rendering_device() != null:
		look = SpikeLook.new()
		look.name = "SpikeLook"
		add_child(look)
		look.setup(self)
	telemetry = RunTelemetry.new()
	telemetry.name = "Telemetry"
	add_child(telemetry)
	_hook_juice_events()
	want_tutorial = Game.start_intent == "training"      # the home screen's TRAINING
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
	events.prewarm(player.camera.global_position - player.camera.global_basis.z * 3.0)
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
	c.hit_landed.connect(func(k: String, _w: bool, killed: bool) -> void:
		telemetry.juice("kill" if killed else "hit")
		if k in ["melee", "heavy"]:
			voice.run_ctx["sword_used"] = true
		if killed:
			voice.on_kill(k)
			score.style("kill")
			if k == "detonate":
				score.highlight("a detonation that took several with it", 3.0)
		elif k == "detonate":
			voice.event("detonate")
		if killed:
			# KILLS ARE FUEL: every kill adds speed (and fills the gap a little via the Pursuer)
			player.boost_speed(KILL_BOOST, 24.0)
			Juice.shake(0.12))
	c.parried.connect(func() -> void:
		telemetry.juice("parry")
		score.style("parry")
		voice.event("parry"))
	c.detonated.connect(func(_n: int, _k: int) -> void: telemetry.juice("detonate"))
	player.damaged.connect(func(_a: float) -> void:
		telemetry.juice("hurt")
		voice.on_hurt())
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

func start_run(seed := -1) -> void:
	if look:
		look.on_restart()
	_stuck_t = 0.0
	rescues = 0
	last_rescue = {}
	tutorial.active = false
	usher.visible = true
	Progress.ensure()
	var tut := want_tutorial or (not Game.is_test and not Progress.flag("tutorial_done"))
	want_tutorial = false
	if tut:
		seed = 600                          # the tutorial is always the same run
		force_sequence(Tutorial.SEQ.duplicate(true))
	elif _forced == Tutorial.SEQ:
		_forced = []                        # the run after the tutorial is a real one
	usher.set_process(true)
	run_seed = seed if seed >= 0 else randi()
	_rng.seed = run_seed
	seed(run_seed)                        # the global RNG too (enemies, effects), so a seed replays a run exactly
	if origin_shift != 0.0:
		_unshift()
	history.clear()
	violations.clear()
	nudge_skill = ""
	_threshold_done = false
	rebases = 0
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
	waiting_doors = null
	door_plan = {}
	doors_chosen.clear()
	mech_ctx.clear()
	_pending_form_chunk = {}
	forms_applied.clear()
	dark_from_z = -INF
	dark_to_z = INF
	_since_glyph = 0
	_glyph_every = _rng.randi_range(5, 7)
	pursuer.begin(player)
	telemetry.begin(player)
	_add_chunk("start", 1.0)
	while waiting_glyph == null and waiting_doors == null and next_z0 > -(AHEAD_CHUNKS * ChunkLib.LEN + START_LEN):
		_add_next()
	run_count += 1
	voice.begin_run()
	score.begin()
	if tut:
		tutorial.begin()
	music.start()
	events.begin_run()
	dread.begin_run()
	run_started.emit()


func end_run(reason: String) -> Dictionary:
	var rec := telemetry.finish(reason, {"min_gap": snappedf(pursuer.min_gap, 0.01), "run": run_count})
	return rec


func _apply_house() -> void:
	if look:
		look.house = _house
		return
	_sun.light_energy = SUN_E * _house * event_dim
	(_world_env.environment as Environment).ambient_light_energy = AMB_E * _house * lerpf(0.35, 1.0, event_dim)


## where the player can stand again: under them, or past the pit if they are over one
func _floor_under(p: Vector3) -> Vector3:
	var g := Game.gravity_dir
	var q := PhysicsRayQueryParameters3D.create(p - g * 1.0, p + g * 20.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		return hit.position
	return _ledge_target(p) + Game.gravity_dir * 0.35


func _on_seated() -> void:
	var dist := -player.global_position.z + origin_shift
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
	var hazard := _hazard_of(pursuer.last_reason)
	var rec := end_run("seated")
	var run := score.summary(dist, telemetry.t)
	run["events"] = events.survived
	run["events_big"] = events.survived_big
	run["run_no"] = Progress.count("runs")
	last_meta = Meta.close_run(run)
	voice.on_seated(dist, hazard, last_meta.pb)
	last_meta["quip"] = voice.quip({"distance": dist, "hazard": hazard})
	last_meta["tutorial"] = tutorial.active
	tutorial.finish()
	last_meta["run"] = run
	rec.merge({"stubs": last_meta.stubs, "pb": last_meta.pb, "best_chain": run.best_chain, "kills": run.kills, "fragment": last_meta.fragment.get("id", "")})
	run_ended.emit(rec)


## what got you, for the companions' memory ("That shutter again.")
func _hazard_of(reason: String) -> String:
	match reason:
		"slam_high", "slam_low": return "shutter"
		"fall": return "pit"
		"whistle": return "whistle"
		"hit": return "queue jumper"
		"passive", "": return ""
	return reason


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
	tutorial.fail(ChunkLib.META.get(current_chunk().get("id", ""), {}).get("skill", ""))
	nudge_skill = ChunkLib.META.get(current_chunk().get("id", ""), {}).get("skill", "")
	Juice.shake(0.5)
	Juice.flash(Color(1.0, 0.3, 0.2), 0.3)
	telemetry.juice("fall")
	voice.event("fall")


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
		var s: Array = (_forced[_seq_i % _forced.size()] as Array).duplicate()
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
	var id := _director_pick()
	_seq_i += 1
	return [id, 1.0 if _rng.randf() < 0.5 else -1.0]


## HEAT CURVE: waves of rising heat with a breather after each wave; waves get hotter as the run goes on.
##   wave n: [1, 2, 2+, 3] (capped by how far in you are), then a heat-0 breather.
func target_heat() -> int:
	if int(door_plan.get("left", 0)) > 0:          # variety-4: the door you chose decides the next chunks
		return 1 if door_plan.who == "azrael" else mini(3, _wave_heat() + 1)
	return _wave_heat()


func _wave_heat() -> int:
	var i := history.size()
	var pos := i % 5
	if pos == 4:
		return 0
	var wave := clampi(i / 5, 0, 2)                   # first wave gentle, second normal, later ones hot
	return [[1, 1, 2, 2], [1, 2, 2, 3], [1, 2, 3, 3]][wave][pos]


func _director_pick() -> String:
	if _seq_i == 0:
		return ["vault_row", "pew_maze"][_rng.randi() % 2]      # an easy opener
	var dist := -player.global_position.z + origin_shift
	if not _threshold_done and dist > THRESHOLD_AT - AHEAD_CHUNKS * ChunkLib.LEN:
		_threshold_done = true
		return "records_threshold"
	var pool: Array = ChunkLib.FLIP_OK.duplicate() if planned_flip else ChunkLib.IDS.duplicate()
	var want := target_heat()
	var last2: Array = history.slice(-2).map(func(h: Dictionary) -> String: return h.skill)
	var best := ""
	var best_score := -1e9
	for id: String in pool:
		var m: Dictionary = ChunkLib.META[id]
		if not Mechanics.allowed(id, dist, planned_flip, want, mech_ctx):
			continue                                          # variety: teach, then twist (Mechanics)
		if m.has("mechanic") and history.slice(-4).any(func(h: Dictionary) -> bool: return ChunkLib.META.get(h.id, {}).get("mechanic", "") == m.mechanic):
			continue                                          # variety: the same mechanic at most once in five chunks
		var score := -absf(float(m.heat) - want) * 2.2 + _rng.randf() * 2.4
		if id == _last_id:
			score -= 10.0                                     # never the same chunk twice in a row
		if last2.size() == 2 and last2[0] == m.skill and last2[1] == m.skill:
			score -= 100.0                                    # NO SKILL TRIPLE
		if nudge_skill != "" and m.skill == nudge_skill and m.heat <= 1:
			score += 2.5                                      # SKILL NUDGE: another, gentler go at what just beat you
		if want == 0 and m.heat == 0:
			score += 5.0
		for h in history.slice(-6):
			if h.id == id:
				score -= 1.2                                  # repetition fatigue
		if score > best_score:
			best_score = score
			best = id
	if nudge_skill != "" and ChunkLib.META[best].skill == nudge_skill:
		nudge_skill = ""
	return best


func _add_next() -> void:
	var p := _pick()
	_forced_variant = int(p[3]) if p.size() > 3 else 0
	if p.size() > 2 and p[2] != null:
		planned_flip = p[2]                       # tests / validator: build this one for an explicit state (null: keep)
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
	var meta: Dictionary = ChunkLib.META.get(id, {"heat": 0, "skill": "rest", "variants": 1})
	var variant := _rng.randi() % int(meta.variants) if history.size() >= 5 and _forced.is_empty() else _forced_variant      # enemy variants only after the first wave (tests: explicit)
	if Mechanics.mechanic_of(id) != "":
		variant = Mechanics.pick_variant(id, -next_z0 + origin_shift, flip, _rng, _forced_variant if not _forced.is_empty() else -1, mech_ctx)
	var b := ChunkLib.build(id, holder, mirror, variant, {"rng": _rng, "memory_number": String(mech_ctx.get("memory_number", ""))})
	_variety_after_build(id, b, holder, variant)
	var t1 := Time.get_ticks_usec()
	var len := b.length
	for th in b.threats:
		telemetry.register_threat(next_z0 + th.z, th.kind, th.w)
	for e in b.enemies:
		holder.add_child(e)
		tutorial.soften(e)                 # after _ready, which sets the normal tuning
		var lp: Vector3 = e.get_meta("local_pos")
		if flip and e is TrainingDummy:
			e.surface_gravity = Vector3.UP                        # it lives on the ceiling of this chunk, whatever you are doing
			(e as Node3D).basis = holder.basis
		(e as Node3D).global_position = holder.global_transform * lp
	for sh in holder.find_children("*", "Shutter", true, false):
		sh.slammed.connect(func(high: bool, feet: float, spd: float) -> void:
			pursuer.change(Pursuer.D_SLAM, "slam_high" if high else "slam_low")
			nudge_skill = "slide" if high else "vault"
			tutorial.fail("slide" if high else "vault")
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
	var t2 := Time.get_ticks_usec()
	if look:
		look.dress(b, holder, next_z0)
	var t3 := Time.get_ticks_usec()
	dread.dress(b, holder, id)
	if OS.get_environment("RUN_TRACE") != "":
		print("   dress %s: look %.1f ms, dread %.1f ms, whole add %.1f ms" % [id, (t3 - t2) / 1000.0, (Time.get_ticks_usec() - t3) / 1000.0, (Time.get_ticks_usec() - t0) / 1000.0])
	if id != "start":
		var prev: Array = history.slice(-2).map(func(h: Dictionary) -> String: return h.skill)
		if prev.size() == 2 and prev[0] == meta.skill and prev[1] == meta.skill and _forced.is_empty() and meta.skill != "rest":
			violations.append("skill triple %s at chunk %d" % [meta.skill, history.size()])
		history.append({"id": id, "heat": meta.heat, "skill": meta.skill, "variant": variant, "flip": flip, "z0": next_z0 - origin_shift})
	chunks.append({"id": id, "mirror": mirror, "z0": next_z0, "len": len, "node": holder, "builder": b, "flip": flip})
	if not _pending_form_chunk.is_empty() and _pending_form_chunk.builder == b:
		_apply_form_to(String(_pending_form_chunk.rule), chunks[-1])
		_pending_form_chunk = {}
	_last_id = id
	next_z0 -= len


var _built_frame := -1                 ## the rendered frame the last chunk was added in (one per frame)

## variety (doc 19): state the Director carries between chunks
var mech_ctx := {}
var _pending_form_chunk := {}
var forms_applied: Array = []          ## (tests) [rule, chunk id] in order


## STAMP THE FORM (doc 19 2.4): the rule holds for the next `chunks` chunks after the one with the lectern, then lapses
func apply_form(rule: String, holder: Node3D) -> void:
	var n := int(Mechanics.data("forms").get("chunks", 2))
	var at := -1
	for i in chunks.size():
		if chunks[i].node == holder:
			at = i
	var left := n
	for i in range(at + 1, chunks.size()):
		if left <= 0:
			break
		_apply_form_to(rule, chunks[i])
		left -= 1
	mech_ctx["form"] = {"rule": rule, "left": left}
	voice.event("form_" + rule)
	telemetry.juice("form_" + rule)
	score.highlight("stamped FORM: %s" % String(FormLectern.FORMS[rule].word), 2.0)


func _apply_form_to(rule: String, ch: Dictionary) -> void:
	var holder: Node3D = ch.node
	var b: ChunkBuilder = ch.builder
	ch["form"] = rule
	forms_applied.append([rule, ch.id])
	match rule:
		"shutters":
			for s: Shutter in holder.find_children("*", "Shutter", true, false):
				s.jam(600.0)
		"queue":
			for e in holder.get_children():
				if e is Rusher and (e as Rusher).dormant:
					(e as Rusher).trigger_dist = 0.0
		"lights":
			for bp in b.beams:
				bp.set_enabled(false)
			var z0 := holder.global_position.z
			dark_from_z = z0 if not is_finite(dark_from_z) or dark_from_z == INF else maxf(dark_from_z, z0)
			dark_to_z = z0 - float(ch.len) if not is_finite(dark_to_z) or dark_to_z == -INF else minf(dark_to_z, z0 - float(ch.len))
		"wet":
			if not ch.get("flip", false):
				for f in b.floors:
					b.wet(f.x, f.y, -ChunkBuilder.HALF_W, ChunkBuilder.HALF_W)

## TWO DOORS: the fork the Director is waiting on, and what was chosen for the chunks after it
var waiting_doors: DoorFork
var door_plan := {}
var doors_chosen: Array = []           ## (tests) [who, ...]


func _on_door(who: String) -> void:
	waiting_doors = null
	var cfg := Mechanics.data("doors")
	door_plan = {"who": who, "left": int(cfg.get("chunks", 2))}
	doors_chosen.append(who)
	Progress.inc("affinity_" + who)
	Progress.set_flag("seen_doors")
	if who == "azrael":
		pursuer.change(float(cfg.get("gap_azrael", 0.3)), "door_azrael")
	else:
		events.guarantee = true
		score.doors_malice += 1
	voice.event("doors_" + who)
	telemetry.juice("door_" + who)


func _variety_after_build(id: String, b: ChunkBuilder, holder: Node3D, variant: int) -> void:
	if b.doors:
		waiting_doors = b.doors
		b.doors.chosen.connect(_on_door)
	elif int(door_plan.get("left", 0)) > 0 and id != "start":
		door_plan.left = int(door_plan.left) - 1
	# STAMP THE FORM: a stamped form's rule covers the next chunks; ones not built yet get it here
	for lec in b.lecterns:
		lec.stamped.connect(func(rule: String) -> void: apply_form(rule, holder))
	var pend: Dictionary = mech_ctx.get("form", {})
	if int(pend.get("left", 0)) > 0 and id != "form_hall":
		pend.left = int(pend.left) - 1                               # applied once its chunk entry exists (_add_chunk)
		_pending_form_chunk = {"rule": pend.rule, "builder": b, "holder": holder}
	# NOW SERVING LANES, memory twist: a breather shows YOUR NUMBER on a PA board; the next memory fork calls it
	if id == "number_fork" and b.lanes and b.lanes.memory:
		mech_ctx.erase("memory_number")
	var heat := int(ChunkLib.META.get(id, {"heat": 1}).heat)
	var dist := -next_z0 + origin_shift
	if heat == 0 and id == "quiet_hall" and Progress.flag("seen_lanes") and not mech_ctx.has("memory_number") \
			and dist >= float(NumberLanes.load_cfg().memory_pa_after_m):
		var n := NumberLanes.make_number(_rng)
		while n == NumberLanes.YOURS:
			n = NumberLanes.make_number(_rng)
		mech_ctx["memory_number"] = n
		var pa := NumberLanes.PA.new()
		pa.number = n
		b.root.add_child(pa)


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
	if waiting_doors and not is_instance_valid(waiting_doors):
		waiting_doors = null
	# ONE chunk per rendered frame. After a glyph or a door the Director owes 3-5 chunks at once; built together they were a
	# 100-240 ms hitch (RC soak). Spread out, each frame pays for one (10-30 ms) and you are still ~150 m from the far end.
	if waiting_glyph == null and waiting_doors == null and next_z0 > pz - AHEAD_CHUNKS * ChunkLib.LEN and Engine.get_process_frames() != _built_frame:
		_built_frame = Engine.get_process_frames()
		_add_next()
	if stuck_guard:
		_stuck_check(_dt)
	if pz < -REBASE_AT and _can_rebase():
		_rebase()
		pz = player.global_position.z
	while chunks.size() > 2 and chunks[0].z0 - chunks[0].len > pz + KEEP_BEHIND:
		var ch: Dictionary = chunks.pop_front()
		(ch.node as Node).queue_free()


## ORIGIN REBASE (doc 10 #9): a root translate, done only in a quiet moment: you are in a breather (or low-heat chunk), on the
## ground, and nothing nearby is awake. Every node under the level moves +dz; z bookkeeping moves with it.
func _can_rebase() -> bool:
	var ch := current_chunk()
	if ch.is_empty() or int(ChunkLib.META.get(ch.id, {"heat": 3}).heat) > 1 or not player.is_on_floor() or player._blend_t >= 0.0:
		return false
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is Rusher and not e.dormant and absf((e as Node3D).global_position.z - player.global_position.z) < 60.0:
			return false
	return true


func _rebase() -> void:
	var dz := -player.global_position.z
	_shift(dz)
	origin_shift += dz
	rebases += 1
	rebased.emit(dz)


func _unshift() -> void:
	_shift(-origin_shift)
	origin_shift = 0.0


func _shift(dz: float) -> void:
	for c in get_children():
		if c is Node3D and not (c is DirectionalLight3D) and not (c is WorldEnvironment):
			(c as Node3D).global_position.z += dz
	for ch in chunks:
		ch.z0 += dz
	next_z0 += dz
	telemetry.shift(dz)
	if is_finite(dark_from_z):
		dark_from_z += dz
		dark_to_z += dz
	_stuck_from.z += dz                     # the stuck guard measures progress in the same frame as the player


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


# ------------------------------------------------------------------ stuck guard

func _stuck_check(dt: float) -> void:
	var p := player.global_position
	var trying := InputRouter.held("move_forward") or player.velocity.length() > 4.0
	if absf(p.z - _stuck_from.z) > 50.0:                  # a teleport (new run, ledge catch, rebase): start measuring again
		_stuck_from = p
		_stuck_t = 0.0
		return
	if not trying or not player.is_physics_processing() or player._blend_t >= 0.0 or _stuck_from.z - p.z > STUCK_MOVE:
		_stuck_from = p
		_stuck_t = 0.0
		return
	_stuck_t += dt
	if _stuck_t >= STUCK_T:
		rescue()


## what the player is touching (forensics for every rescue: the soak found BLOCKERS #3 this way)
func touching() -> Array:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = PlayerController.RADIUS + 0.12
	cap.height = PlayerController.STAND_HEIGHT + 0.2
	q.shape = cap
	q.transform = Transform3D(player.global_basis, player.global_position + player.up * PlayerController.STAND_HEIGHT * 0.5)
	q.exclude = [player.get_rid()]
	var out := []
	for h in get_world_3d().direct_space_state.intersect_shape(q, 8):
		var n := h.collider as Node
		out.append("%s(%s)" % [n.name if n else "?", n.get_parent().name if n and n.get_parent() else "?"])
	return out


## Put the player on the nearest clear, floored spot 2.5-9 m ahead (route line first, then the centre, then the sides).
func rescue() -> bool:
	var p := player.global_position
	var touch := touching()
	var up := player.up
	var flip := up.y < 0.0
	var surf := ChunkLib.FLIP_F if flip else 0.0
	var st := next_step(p.z - 1.0)
	var xs := [0.0, 3.0, -3.0, 4.5, -4.5]
	if not st.is_empty():
		xs.push_front(clampf(float(st.x), -4.5, 4.5))
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = PlayerController.RADIUS + 0.05
	cap.height = PlayerController.STAND_HEIGHT
	q.shape = cap
	q.collision_mask = 1
	q.exclude = [player.get_rid()]
	for dz in [2.5, 4.0, 6.0, 9.0]:
		for x in xs:
			var feet := Vector3(float(x), surf, p.z - float(dz)) + up * 0.05
			q.transform = Transform3D(player.global_basis, feet + up * (PlayerController.STAND_HEIGHT * 0.5 + 0.02))
			if not space.intersect_shape(q, 1).is_empty():
				continue
			var ray := PhysicsRayQueryParameters3D.create(feet + up * 0.5, feet - up * 1.0, 1)
			if space.intersect_ray(ray).is_empty():
				continue                                 # no floor there (a pit)
			player.catch_at(feet, -player.global_basis.z.slide(up).normalized() * maxf(player.horizontal_speed(), 10.0))
			rescues += 1
			last_rescue = {"from": p, "to": feet, "chunk": current_chunk().get("id", "?"), "flip": flip, "touching": touch, "state": player.state}
			push_warning("STUCK GUARD: rescued from %s to %s in %s (flip %s) state %d touching %s" % [p, feet, last_rescue.chunk, flip, player.state, touch])
			telemetry.juice("rescue")
			rescued.emit(p, feet)
			_stuck_from = feet
			_stuck_t = 0.0
			return true
	_stuck_t = 0.0
	return false
