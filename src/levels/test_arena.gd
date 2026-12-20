class_name TestArena
extends Node3D
## "Movement Gym" - a Waiting-Room-flavoured hall built from greybox pieces to
## prove movement and readability (milestones M0/M1). Everything is generated
## in code, so tuning geometry = editing numbers here.
##
## Sections along -Z: start plaza (ramp + platforms) -> jump course -> gap jumps
## -> slide tunnel -> wall-run corridor -> goal. Falling respawns you at the
## last checkpoint.

const HALL_W := 20.0       # half width
const HALL_Z0 := 12.0
const HALL_Z1 := -172.0
const CEIL_Y := 16.0
const SHADOWED_LIGHTS := 2  # how many ceiling lights cast shadows (perf knob for web)

var player: PlayerController
var _world_env: WorldEnvironment
var _shadow_lights: Array[OmniLight3D] = []


func _ready() -> void:
	_build_environment()
	_build_shell()
	_build_start_plaza()
	_build_jump_course()
	_build_gap_jumps()
	_build_slide_tunnel()
	_build_wallrun_corridor()
	_build_lighting()
	_build_markers()
	_build_training()
	_spawn_player()
	Fx.attach(self)
	Game.settings_changed.connect(_apply_settings)
	_prewarm.call_deferred()


# ------------------------------------------------------------------ environment

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.02, 0.06)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.58, 0.62)
	env.ambient_light_energy = 0.8
	env.fog_enabled = true
	env.fog_light_color = Color(0.10, 0.07, 0.18)
	env.fog_density = 0.010
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_world_env = WorldEnvironment.new()
	_world_env.environment = env
	add_child(_world_env)


func _build_shell() -> void:
	var len := absf(HALL_Z1 - HALL_Z0) + 2.0
	var cz := (HALL_Z0 + HALL_Z1) * 0.5
	# side walls, end walls, ceiling (solid, NOT wall-runnable)
	LevelBuilder.box(self, Vector3(-HALL_W - 0.5, 4, cz), Vector3(1, 24, len), "wall")
	LevelBuilder.box(self, Vector3(HALL_W + 0.5, 4, cz), Vector3(1, 24, len), "wall")
	LevelBuilder.box(self, Vector3(0, 4, HALL_Z0 + 0.5), Vector3(HALL_W * 2 + 2, 24, 1), "wall")
	LevelBuilder.box(self, Vector3(0, 4, HALL_Z1 - 0.5), Vector3(HALL_W * 2 + 2, 24, 1), "wall")
	LevelBuilder.box(self, Vector3(0, CEIL_Y + 0.5, cz), Vector3(HALL_W * 2 + 2, 1, len), "ceiling")
	# ceiling light panels
	var z := 0.0
	while z > HALL_Z1 + 6.0:
		LevelBuilder.box(self, Vector3(0, CEIL_Y - 0.05, z), Vector3(7, 0.1, 2.6), "light", false, Basis.IDENTITY, false)
		z -= 18.0
	# void glow far below the pits (visual only)
	LevelBuilder.box(self, Vector3(0, -22, cz), Vector3(HALL_W * 2, 0.5, len), "void", false, Basis.IDENTITY, false)


# --------------------------------------------------------------------- sections

func _build_start_plaza() -> void:
	# main floor: start plaza + jump course
	LevelBuilder.slab(self, -HALL_W, HALL_W, HALL_Z0, -40.0, 0.0, "carpet", 1.0, false)
	# ramp up to a high ledge (left)
	LevelBuilder.ramp(self, Vector3(-14, 0, -2), Vector3(-14, 3, -12), 6.0)
	LevelBuilder.slab(self, -17, -11, -12, -20, 3.0)
	# stepped platforms (right): needs jump, double jump
	LevelBuilder.slab(self, 6, 10, -2, -6, 1.0)
	LevelBuilder.slab(self, 11, 15, -7, -11, 2.0)
	LevelBuilder.slab(self, 16, 19.5, -12, -16, 3.2)


func _build_jump_course() -> void:
	LevelBuilder.slab(self, -10, -6, -20, -24, 1.2)
	LevelBuilder.slab(self, -3, 1, -26, -30, 2.4)
	LevelBuilder.slab(self, 4, 8, -32, -36, 3.6)
	LevelBuilder.slab(self, 10, 14, -26, -30, 2.2)


func _build_gap_jumps() -> void:
	# gaps: 5 m (jump), 9 m (sprint-jump + double jump), 13 m (needs dash too)
	LevelBuilder.slab(self, -7, 7, -40, -46, 0.0, "concrete")
	LevelBuilder.slab(self, -7, 7, -51, -56, 0.0, "concrete")
	LevelBuilder.slab(self, -7, 7, -65, -70, 0.0, "concrete")
	LevelBuilder.slab(self, -7, 7, -83, -90, 0.0, "concrete")


func _build_slide_tunnel() -> void:
	LevelBuilder.ramp(self, Vector3(0, 0, -90), Vector3(0, -2.5, -102), 14.0)
	LevelBuilder.slab(self, -7, 7, -102, -118, -2.5, "carpet", 1.0, false)
	LevelBuilder.ramp(self, Vector3(0, -2.5, -118), Vector3(0, 0, -128), 14.0)
	# tunnel: 1.35 m of clearance - you must slide
	var low := -2.5 + 1.35
	LevelBuilder.box(self, Vector3(0, (low + 1.0) * 0.5, -110), Vector3(7, 1.0 - low, 14), "concrete")
	LevelBuilder.box(self, Vector3(-3.75, -1.0, -110), Vector3(1, 4.0, 14), "concrete")
	LevelBuilder.box(self, Vector3(3.75, -1.0, -110), Vector3(1, 4.0, 14), "concrete")
	# orange hazard frame around the mouth so the low opening reads from afar
	var z0 := -103.06
	LevelBuilder.box(self, Vector3(0, low + 0.07, z0), Vector3(6.5, 0.14, 0.14), "hazard", false, Basis.IDENTITY, false)
	for sx2 in [-3.2, 3.2]:
		LevelBuilder.box(self, Vector3(sx2, -2.5 + 0.675, z0), Vector3(0.14, 1.35, 0.14), "hazard", false, Basis.IDENTITY, false)
	LevelBuilder.sign3d(self, "SLIDE", Vector3(0, 0.15, -102.9), 0.0, 0.012, Color(1.0, 0.55, 0.15))
	# side walls of the ramps so you can't fall off into the void
	for sx in [-7.5, 7.5]:
		LevelBuilder.box(self, Vector3(sx, -2.0, -96), Vector3(1, 6.0, 12), "concrete")
		LevelBuilder.box(self, Vector3(sx, -2.0, -123), Vector3(1, 6.0, 10), "concrete")


func _build_wallrun_corridor() -> void:
	LevelBuilder.slab(self, -4, 4, -128, -136, 0.0, "concrete")
	# the ONLY wall-runnable surfaces in the gym: violet + cyan stripes
	var cz := -149.0
	LevelBuilder.box(self, Vector3(-4.5, 8, cz), Vector3(1, 16, 26), "wallrun", true)
	LevelBuilder.box(self, Vector3(4.5, 8, cz), Vector3(1, 16, 26), "wallrun", true)
	LevelBuilder.slab(self, -4, 4, -162, -172, 0.0, "concrete")
	# goal pad
	LevelBuilder.box(self, Vector3(0, 0.03, -167), Vector3(5, 0.06, 5), "marker", false, Basis.IDENTITY, false)


# ------------------------------------------------------------------- training

func _build_training() -> void:
	for p in [Vector3(-7, 0, 3), Vector3(-3, 0, -3), Vector3(3, 0, 2), Vector3(8, 1.0, -4), Vector3(13, 2.0, -9)]:
		var d := TrainingDummy.new()
		d.name = "Dummy"
		add_child(d)
		d.global_position = p
	var t := DummyShooter.new()
	t.name = "Turret"
	add_child(t)
	t.global_position = Vector3(0, 0, -16)
	LevelBuilder.sign3d(self, "TRAINING  LMB sword (hold = launcher)  RMB revolver  V parry the orbs", Vector3(-HALL_W + 0.1, 3.2, 10), 90.0, 0.012, Color(1.0, 0.7, 0.5))


# ------------------------------------------------------------------- lighting

func _build_lighting() -> void:
	var z := 0.0
	var i := 0
	while z > HALL_Z1 + 6.0:
		var ol := LevelBuilder.omni(self, Vector3(0, CEIL_Y - 1.2, z), Color(1.0, 0.95, 0.78), 2.2, 38.0, i < SHADOWED_LIGHTS and Game.shadows_on)
		if i < SHADOWED_LIGHTS:
			_shadow_lights.append(ol)
		z -= 18.0
		i += 1
	# tunnel (sickly orange)
	LevelBuilder.omni(self, Vector3(0, -1.9, -110), Color(1.0, 0.55, 0.2), 2.0, 14.0)
	# wall-run corridor (violet + cyan wash)
	for zz in [-140.0, -150.0, -160.0]:
		LevelBuilder.omni(self, Vector3(-2.5, 6, zz), Color(0.7, 0.35, 1.0), 2.0, 18.0)
		LevelBuilder.omni(self, Vector3(2.5, 10, zz), Color(0.3, 0.9, 1.0), 1.6, 18.0)
	# pit glow so gaps read as gaps
	for zz in [-48.5, -60.0, -76.0, -149.0]:
		LevelBuilder.omni(self, Vector3(0, -8, zz), Color(1.0, 0.15, 0.2), 3.0, 22.0)


func _build_markers() -> void:
	LevelBuilder.sign3d(self, "NOW SERVING\n    0001", Vector3(0, 6, HALL_Z0 - 0.1), 180.0, 0.03)
	LevelBuilder.sign3d(self, "MOVEMENT GYM", Vector3(-HALL_W + 0.1, 5, -4), 90.0, 0.025)
	LevelBuilder.sign3d(self, "JUMP COURSE  > > >", Vector3(HALL_W - 0.1, 5, -24), -90.0, 0.02)
	LevelBuilder.sign3d(self, "GAPS: JUMP / DOUBLE / DASH", Vector3(-HALL_W + 0.1, 5, -50), 90.0, 0.02)
	LevelBuilder.sign3d(self, "SLIDE", Vector3(-HALL_W + 0.1, 5, -100), 90.0, 0.03)
	LevelBuilder.sign3d(self, "WALL-RUN  (violet walls only)", Vector3(-HALL_W + 0.1, 5, -132), 90.0, 0.02, Color(0.7, 0.5, 1.0))
	LevelBuilder.sign3d(self, "NOW SERVING\n    0042", Vector3(0, 6, HALL_Z1 + 0.1), 0.0, 0.03)
	# checkpoints
	for z_cp in [-43.0, -92.0, -131.0, -166.0]:
		_checkpoint(Vector3(0, 0.05, z_cp))


func _checkpoint(spawn: Vector3) -> void:
	var a := Area3D.new()
	a.collision_layer = 0
	a.collision_mask = 4
	a.position = spawn + Vector3(0, 2.5, 0)
	var cs := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = Vector3(12, 8, 2)
	cs.shape = s
	a.add_child(cs)
	a.body_entered.connect(func(b: Node3D) -> void:
		if b is PlayerController:
			(b as PlayerController).respawn_xform = Transform3D(Basis.IDENTITY, spawn))
	add_child(a)


## Debug (T key): ring of rushers around the player.
func debug_spawn_wave(n := 4) -> void:
	var c := player.global_position
	for i in n:
		var a := TAU * (float(i) / n) + randf() * 0.5
		var pos := c + Vector3(sin(a), 0, cos(a)) * 13.0
		pos.x = clampf(pos.x, -18.0, 18.0)
		pos.z = clampf(pos.z, -38.0, 10.0)
		pos.y = 0.1
		var r := Rusher.new()
		r.name = "Rusher"
		add_child(r)
		r.global_position = pos


## Debug (Y key): one Echo 14 m ahead of where the player is looking.
func debug_spawn_echo() -> void:
	var fwd := -player.camera.global_basis.z
	fwd.y = 0.0
	var pos := player.global_position + fwd.normalized() * 14.0
	pos.x = clampf(pos.x, -18.0, 18.0)
	pos.z = clampf(pos.z, -38.0, 10.0)
	pos.y = 0.1
	var e := Echo.new()
	e.name = "Echo"
	add_child(e)
	e.global_position = pos


func _apply_settings() -> void:
	for l in _shadow_lights:
		l.shadow_enabled = Game.shadows_on


func _prewarm() -> void:
	await get_tree().process_frame
	Fx.prewarm(player.camera)
	Juice.prewarm_audio()
	player.combat.viewmodel.play_shot()   # compile muzzle-flash material too
	# compile enemy / orb shaders + lights now (in view for 3 frames), not on first use mid-fight
	var cam := player.camera.global_transform
	var fwd := -cam.basis.z
	var r := Rusher.new()
	r.respawns = false
	add_child(r)
	r.global_position = cam.origin + fwd * 4.0 - Vector3(0, 1.4, 0)
	r.immobile = true
	var orb := Projectile.new()
	orb.damage = 0.0
	orb.velocity = Vector3.ZERO
	add_child(orb)
	orb.global_position = cam.origin + fwd * 3.0
	var ec := Echo.new()
	ec.immobile = true
	add_child(ec)
	ec.global_position = cam.origin + fwd * 5.0 - Vector3(0, 1.4, 0)
	for i in 3:
		await get_tree().process_frame
	ec.queue_free()
	r.queue_free()
	orb.queue_free()


func _spawn_player() -> void:
	player = PlayerController.new()
	player.name = "Player"
	player.kill_plane_y = -20.0
	add_child(player)
	player.global_position = Vector3(0, 0.05, 8)
	player.set_respawn_here()
