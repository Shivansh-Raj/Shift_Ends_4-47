class_name SpikeLook
extends Node3D
## Art-spike presentation for Run Mode: light, fog, breathing lamps, dressed props, the ( ) eyelids, the Usher's arm, and the
## switches (F5 grade, B brutality, N face, P perf overlay). Nothing here is gameplay; delete this node and the run still works.

const LAMPS := 6
const BREATH := 8.5                 ## seconds per breath of the house lights (doc 11: 7-10 s)
const EYE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never;
instance uniform float open = 0.0;
instance uniform float look = 0.0;
void fragment() {
	vec2 p = (UV - 0.5) * vec2(2.0, 2.0);
	float w = 0.62 * sqrt(max(0.0, 1.0 - p.y * p.y * 1.25)) * (0.06 + 0.94 * open);
	float inside = smoothstep(0.02, 0.0, abs(p.x) - w) * step(abs(p.y), 0.89);
	float lid = smoothstep(0.075, 0.035, abs(abs(p.x) - w)) * smoothstep(0.93, 0.80, abs(p.y));
	vec2 q = p - vec2(look * 0.22, 0.02);
	float r = length(q);
	vec3 c = mix(vec3(0.70, 0.66, 0.50), vec3(0.42, 0.30, 0.22), smoothstep(0.2, 0.75, abs(p.y)));
	c = mix(c, vec3(0.16, 0.20, 0.13), smoothstep(0.31, 0.28, r));
	c = mix(c, vec3(0.005), smoothstep(0.15, 0.12, r));
	c = mix(c, vec3(0.95), smoothstep(0.045, 0.025, length(q - vec2(-0.07, -0.09))) * 0.8);
	ALBEDO = mix(c, vec3(0.02, 0.018, 0.02), lid);
	ALPHA = max(inside * step(0.08, open + inside * 0.0), lid) * 0.95;
}
"""

var level: RunLevel
var env: Environment
var house := 1.0
var perf: SpikePerf
var arm: ReachArm
var lamps: Array[OmniLight3D] = []
var _lamp_z: Array[float] = []
var _lamp_p: Array[Vector3] = []   ## world position of the light under each fixture (chunks may be built upside down)
var _eyes: Array[MeshInstance3D] = []
var _eye_mat: ShaderMaterial
var _t := 0.0
var _props := {}
var _toast: Label
var _toast_t := 0.0
var _motes: GPUParticles3D
var _chair_seed := 0
var _bib_light: OmniLight3D      ## one lamp, lent to whichever Queue Jumper is in its tell: the number lights the face from below


func setup(l: RunLevel) -> void:
	level = l
	env = level._world_env.environment
	env.background_color = Color(0.012, 0.022, 0.018)
	env.ambient_light_color = Color(0.40, 0.56, 0.48)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.15
	env.fog_enabled = true
	env.fog_light_color = Color(0.030, 0.055, 0.045)
	env.fog_density = 0.010
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.022
	env.volumetric_fog_albedo = Color(0.80, 0.88, 0.80)
	env.volumetric_fog_length = 60.0
	env.volumetric_fog_ambient_inject = 0.12
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 2.2
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.1
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_VERY_LOW, true, 0.5, 2, 50, 300)   # default quality hangs the GPU (doc 12)
	RenderingServer.environment_set_volumetric_fog_volume_size(96, 64)
	RenderingServer.directional_shadow_atlas_set_size(2048, true)
	var sun := level._sun
	sun.light_color = Color(0.62, 0.85, 0.74)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 50.0
	sun.light_volumetric_fog_energy = 0.1
	for i in LAMPS:
		var o := OmniLight3D.new()
		o.light_color = Color(0.80, 1.0, 0.84)
		o.omni_range = 11.0
		o.omni_attenuation = 1.1
		o.light_volumetric_fog_energy = 0.6
		add_child(o)
		lamps.append(o)
	_bib_light = OmniLight3D.new()
	_bib_light.light_color = Color(1.0, 0.34, 0.12)
	_bib_light.omni_range = 3.2
	_bib_light.light_energy = 0.0
	_bib_light.light_volumetric_fog_energy = 2.0
	add_child(_bib_light)
	var sp := level.usher._spot
	sp.shadow_enabled = true
	sp.light_volumetric_fog_energy = 3.0
	sp.light_color = Color(1.0, 0.78, 0.44)
	sp.spot_range = 60.0
	_guard()
	level.rebased.connect(_on_rebased)
	arm = ReachArm.new()
	arm.pursuer = level.pursuer
	arm.cam = level.player.camera
	level.player.camera.add_child(arm)
	level.pursuer.reach_broken.connect(func() -> void: arm.knock = 1.0)
	_eye_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = EYE_SHADER
	_eye_mat.shader = sh
	_make_motes()
	var ui := CanvasLayer.new()
	ui.layer = 40
	add_child(ui)
	_toast = Label.new()
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.offset_left = -500; _toast.offset_right = 500; _toast.offset_top = -120
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_size_override("font_size", 24)
	_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast.add_theme_constant_override("outline_size", 6)
	ui.add_child(_toast)
	perf = SpikePerf.new()
	perf.visible = false
	add_child(perf)


const GUARD := "user://gpu_guard"
var safe_mode := false

## If the last session never closed properly (a GPU hang ends the process), start this one in a plainer, safer look.
func _guard() -> void:
	if Game.is_test:
		return
	safe_mode = FileAccess.file_exists(GUARD)
	var f := FileAccess.open(GUARD, FileAccess.WRITE)
	if f:
		f.store_string("running")
		f.close()
	if safe_mode:
		env.volumetric_fog_enabled = false
		env.ssao_enabled = false
		level.usher._spot.shadow_enabled = false
		level._sun.shadow_enabled = false
		call_deferred("_safe_note")


var gpu := GpuGuard.new()
var _last_us := 0
var _spot_dark := 0.0


func _watchdog(dt: float) -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _last_us) / 1000.0 if _last_us > 0 else 0.0
	_last_us = now
	if _spot_dark > 0.0:
		_spot_dark -= dt
		if _spot_dark <= 0.0 and not safe_mode:
			level.usher._spot.shadow_enabled = true
	if gpu.feed(ms, dt, not level.prewarm_done):
		enter_safe("A FRAME TOOK %.1f s (THE GPU NEARLY STALLED): FOG AND SHADOWS OFF FOR THIS SESSION." % (ms / 1000.0))


## the level is being rebuilt (restart): the Usher's shadowed spot stays off while it happens
func on_restart() -> void:
	gpu.restart()
	if not safe_mode:
		level.usher._spot.shadow_enabled = false
		_spot_dark = GpuGuard.RESTART_DARK_S


func enter_safe(msg: String) -> void:
	safe_mode = true
	env.volumetric_fog_enabled = false
	env.ssao_enabled = false
	level.usher._spot.shadow_enabled = false
	level._sun.shadow_enabled = false
	Gore.set_governor(maxi(Gore.governor, 1))
	push_warning("GPU GUARD: " + msg)
	toast(msg)
	_toast_t = 8.0


func _safe_note() -> void:
	toast("THE LAST SESSION ENDED ABRUPTLY: STARTED WITHOUT FOG AND SHADOWS. CLOSE NORMALLY AND REOPEN TO RESTORE THEM.")
	_toast_t = 8.0


func _exit_tree() -> void:
	if not Game.is_test and FileAccess.file_exists(GUARD):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GUARD))


## first use of everything that normally appears only mid-run, one family per few frames, behind the loading screen
func prewarm() -> void:
	var cam := level.player.camera
	var front := cam.global_position - cam.global_basis.z * 3.0
	var eye := Node3D.new()
	add_child(eye)
	eye.global_position = front
	_eye(eye, Vector3.ZERO, 0.0, 1.0)
	await _frames(3)
	arm._vis = 1.0
	arm.amount = 1.0
	await _frames(3)
	var vm := level.player.combat.viewmodel
	for i in 3:
		vm.play_melee(i, 0.05, 0.09, 0.1)
		await _frames(5)
	for k in ["freeze", "ignite"]:
		vm.play_power(k)
		await _frames(3)
	vm.play_shot()
	var e := QueueJumper.new()
	e.trigger_dist = 0.0
	level.add_child(e)
	e.global_position = front + Vector3(0, -1.5, -2.0)
	await _frames(4)
	if is_instance_valid(e) and e.body:
		e.body.impact = 1.0
		e.body.frost = 1.0
		e.body.bib = 1.0
		await _frames(3)
		Gore.kill(e.body, Vector3(0, 0, -1), "heavy", false, Vector3.ZERO, level)
		e.body = null
		e.queue_free()
	await _frames(6)
	Fx.shockwave(front, Color.WHITE, 2.0, 0.2)
	await _frames(4)
	eye.queue_free()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## M4 origin rebase: the lamps follow the world
func _on_rebased(dz: float) -> void:
	for i in _lamp_z.size():
		_lamp_z[i] += dz
		_lamp_p[i].z += dz


func _make_motes() -> void:
	_motes = GPUParticles3D.new()
	_motes.amount = 220
	_motes.lifetime = 5.0
	_motes.preprocess = 3.0
	_motes.local_coords = false
	_motes.visibility_aabb = AABB(Vector3(-10, -6, -24), Vector3(20, 12, 40))
	_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(5.5, 3.0, 16)
	pm.gravity = Vector3.ZERO
	pm.direction = Vector3(0, 0.2, -1)               # they drift the way you run: against any wind there could be
	pm.spread = 25.0
	pm.initial_velocity_min = 0.3
	pm.initial_velocity_max = 1.4
	pm.anim_offset_min = 0.5
	pm.anim_offset_max = 0.5
	pm.scale_min = 0.05
	pm.scale_max = 0.13
	pm.color = Color(1.0, 0.93, 0.78)
	_motes.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.11, 0.11)
	q.material = Gore._particle_mat()
	_motes.draw_pass_1 = q
	add_child(_motes)


# ------------------------------------------------------------------ dressing a chunk

func _prop(n: String) -> Mesh:
	if _props.is_empty():
		var s: Node = (load("res://assets/models/props.glb") as PackedScene).instantiate()
		for m: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
			_props[String(m.name)] = m.mesh
		s.free()
	return _props[n]


func _put(holder: Node3D, n: String, pos: Vector3, yaw := 0.0, glow := 0.0, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _prop(n)
	mi.material_override = ArtLib.mat("props")
	mi.position = pos
	mi.rotation.y = yaw
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mi)
	mi.set_instance_shader_parameter("glow", Color(1.0, 0.55, 0.22, glow))
	mi.set_instance_shader_parameter("rim", 0.5 if n == "ChairPair" else 0.05)
	return mi


static var debug_off := []      ## stress tool: switch parts of the dressing off to find a GPU hang

func dress(b: ChunkBuilder, holder: Node3D, z0: float) -> void:
	if "dress" in debug_off:
		return
	var haz := PlaceholderArt.material("hazard")
	var ceil_m := PlaceholderArt.material("ceiling")
	var light_m := PlaceholderArt.material("light")
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(z0)) + 17
	for mi: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
		var bm := mi.mesh as BoxMesh
		if bm == null:
			continue
		var at: Vector3 = (mi.get_parent() as Node3D).position
		if mi.material_override == ceil_m:
			var nb := bm.duplicate() as BoxMesh
			nb.subdivide_width = 27
			nb.subdivide_depth = clampi(int(bm.size.z * 2.0) - 1, 1, 119)
			mi.mesh = nb
		elif mi.material_override == light_m and bm.size.x >= 3.0 and bm.size.z >= 1.3:
			_lamp_z.append(z0 + at.z)
			_lamp_p.append(holder.global_transform * (at - Vector3(0, 0.9, 0)))
			mi.visible = false
			_put(holder, "Troffer", at + Vector3(0, 0, 0), PI * 0.5, 3.2, false).add_to_group("troffer")
		elif mi.material_override == haz and is_equal_approx(bm.size.z, 1.4) and bm.size.y < 1.1:
			# a bench becomes a back-to-back row of vinyl chairs, the exact size of its collider
			mi.visible = false
			var n := maxi(1, roundi(bm.size.x / 0.6))
			var coat := rng.randi() % n
			_chair_seed += 1
			var mm := MultiMesh.new()               # the whole row is one draw call
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = _prop("ChairPair")
			mm.instance_count = n
			var row := MultiMeshInstance3D.new()
			row.multimesh = mm
			row.material_override = ArtLib.mat("props")
			holder.add_child(row)
			row.set_instance_shader_parameter("glow", Color(1.0, 0.55, 0.22, 2.6))
			row.set_instance_shader_parameter("rim", 0.5)
			for i in n:
				var x := at.x - bm.size.x * 0.5 + (i + 0.5) * bm.size.x / n
				mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(bm.size.x / n / 0.6, bm.size.y / 0.95, 1.0)), Vector3(x, at.y - bm.size.y * 0.5, at.z)))
				if i == coat and _chair_seed % 2 == 0:
					_put(holder, "Coat", Vector3(x, at.y - bm.size.y * 0.5, at.z + 0.14), 0.0)
	# wall furniture: never orange, never in the lane, always within 0.25 m of the wall
	var z := -5.0 - rng.randf() * 4.0
	while z > -b.length + 4.0:
		var s := -1.0 if rng.randf() < 0.5 else 1.0
		if not _near_window(holder, z, s) and not _is_run_wall(holder, z, s):
			var yaw := -s * PI * 0.5
			match rng.randi() % 7:
				0: _clock(holder, Vector3(s * 5.99, 3.4, z), yaw)
				1: _put(holder, "Radiator", Vector3(s * 5.99, 0.0, z), yaw)
				2: _put(holder, "Notice", Vector3(s * 5.99, 2.5, z), yaw)
				3: _office_sign(holder, Vector3(s * 5.985, 2.35, z), yaw, OFFICE_ROOMS[rng.randi() % OFFICE_ROOMS.size()])
				4: _office_cabinet(holder, Vector3(s * (6.0 - 0.32), 0.0, z), yaw, rng)
				_: _eye(holder, Vector3(s * 5.97, rng.randf_range(2.4, 4.6), z), yaw, rng.randf_range(0.8, 1.7))
		z -= rng.randf_range(4.5, 9.0)
	if b.length > 40.0 and _chair_seed % 2 == 0:
		_put(holder, "NowServing", Vector3(0, 5.9, -b.length + 0.8), 0.0, 2.0)


## 2026-12-26 (runner aligned with THE SHIFT): the corridors are the office's. Its room signs, on the office's own sign
## plates, and its filing cabinets stand along the walls (flat to the wall, out of every lane; they never collide).
const OFFICE_ROOMS := ["CONFERENCE 204", "CONFERENCE 307", "COPY ROOM", "ARCHIVE · TRAY D", "HUMAN RESOURCES", "EMPLOYEE RECORDS",
	"DESK POD", "KITCHENETTE", "SECURITY", "MANAGEMENT", "DESK 0447"]


func _office_sign(holder: Node3D, pos: Vector3, yaw: float, text: String) -> void:
	var w := 0.45 + 0.125 * text.length()
	var plate := OfficeProps.put(holder, "SignPlate", pos, yaw)
	plate.scale = Vector3(w, 1.7, 1.0)                     # readable at running speed (the plate is 1 x 0.25 m)
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var l := Label3D.new()
	l.text = text
	l.pixel_size = 0.0068
	l.font_size = 48
	l.outline_size = 0
	l.modulate = Color(0.93, 0.89, 0.76)
	holder.add_child(l)
	l.position = pos + Basis(Vector3.UP, yaw) * Vector3(0, 0, 0.012)
	l.rotation.y = yaw


func _office_cabinet(holder: Node3D, pos: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	OfficeProps.put(holder, "FilingCabinet", pos, yaw)
	if rng.randf() < 0.5:                                      # a pair, now and then
		OfficeProps.put(holder, "FilingCabinet", pos + Basis(Vector3.UP, yaw) * Vector3(0.49, 0, 0), yaw)


func _near_window(holder: Node3D, z: float, s: float) -> bool:
	for w: Node3D in holder.find_children("*", "MeshInstance3D", false, false):
		if w.is_in_group("usher_mirror") and absf(w.position.z - z) < 3.2 and signf(w.position.x) == s:
			return true
	return false


func _is_run_wall(holder: Node3D, z: float, s: float) -> bool:
	for c in holder.get_children():
		if c is StaticBody3D and c.collision_layer & PlayerController.LAYER_WALLRUN and signf(c.position.x) == s:
			var bx := ((c.get_child(0) as CollisionShape3D).shape as BoxShape3D).size
			if absf(c.position.z - z) < bx.z * 0.5 + 1.5:
				return true
	return false


func _clock(holder: Node3D, pos: Vector3, yaw: float) -> void:
	var c := _put(holder, "Clock", pos, yaw, 0.6)
	for h in [["HandHour", -TAU * (4.0 + 44.0 / 60.0) / 12.0], ["HandMin", -TAU * 44.0 / 60.0]]:     # story-3: 4:44 (doc 18)
		var m := _put(c, h[0], Vector3.ZERO)
		m.rotation.z = h[1]
		m.add_to_group("clock_hand" if h[0] == "HandMin" else "clock_hour")


func _eye(holder: Node3D, pos: Vector3, yaw: float, size: float) -> void:
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size * 0.72, size)
	m.mesh = q
	m.material_override = _eye_mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.position = pos
	m.rotation.y = yaw
	holder.add_child(m)
	m.set_meta("open", 0.0)
	m.set_meta("wrong", randf() < 0.17)
	_eyes.append(m)


# ------------------------------------------------------------------ per frame

func _process(dt: float) -> void:
	_t += dt
	_watchdog(dt)
	var pz := level.player.global_position.z
	# the lamps breathe; the nearest six fixtures ahead share six real lights
	while not _lamp_z.is_empty() and _lamp_z[0] > pz + 24.0:
		_lamp_z.pop_front()
		_lamp_p.pop_front()
	for i in LAMPS:
		var o := lamps[i]
		if i >= _lamp_z.size():
			o.light_energy = 0.0
			continue
		var z := _lamp_z[i]
		o.global_position = _lamp_p[i]
		o.light_energy = (1.5 + 0.6 * breath(z)) * house * _lit(z)
	for tr: MeshInstance3D in get_tree().get_nodes_in_group("troffer"):
		var tz := tr.global_position.z
		tr.set_instance_shader_parameter("glow", Color(0.82, 1.0, 0.86, (1.4 + 1.8 * breath(tz)) * house * _lit(tz)))
	level._sun.light_energy = 0.30 * house * level.event_dim
	env.ambient_light_energy = 0.34 * house * lerpf(0.35, 1.0, level.event_dim)
	# dread closes in: the fog thickens slightly with him
	env.volumetric_fog_density = lerpf(0.018, 0.034, level.pursuer.closeness())
	# eyelids: shut while you can see them coming, opening as you pass, so you only ever catch the end of it
	for i in range(_eyes.size() - 1, -1, -1):
		var e := _eyes[i]
		if not is_instance_valid(e):
			_eyes.remove_at(i)
			continue
		var d := pz - e.global_position.z            # + = still ahead of you
		var want := 1.0 if d < 5.0 else 0.0
		if e.get_meta("wrong", false):               # gore-chaos: now and then one is OPEN while it is far, and closes as you come
			want = 1.0 if d > 22.0 or d < 5.0 else 0.0
		var op: float = move_toward(e.get_meta("open"), want, dt * (4.5 if want > 0.5 else 2.0))
		e.set_meta("open", op)
		e.set_instance_shader_parameter("open", op)
		e.set_instance_shader_parameter("look", clampf(-d * signf(e.global_position.x) * 0.4, -1.0, 1.0))
	# story-3 (doc 18): every clock is stuck at 4:44, the minute hand twitching back a tick and returning each second.
	# When the Usher seats you, they read 4:47: the minute you went down.
	var mins := 47.0 if level.seated else 44.0 - (0.35 if int(_t) % 2 == 0 else 0.0)
	for h: Node3D in get_tree().get_nodes_in_group("clock_hand"):
		h.rotation.z = -TAU * mins / 60.0
	for h: Node3D in get_tree().get_nodes_in_group("clock_hour"):
		h.rotation.z = -TAU * (4.0 + mins / 60.0) / 12.0
	var near: QueueJumper = null
	for q in get_tree().get_nodes_in_group("enemy"):
		if q is QueueJumper and q.body and (near == null or absf(q.global_position.z - pz) < absf(near.global_position.z - pz)) and q.body.bib > 0.2:
			near = q
	_bib_light.light_energy = near.body.bib * 3.0 if near else 0.0
	if near:
		_bib_light.global_position = near.global_position + near.global_basis.z.normalized() * 0.75 + near.global_basis.y.normalized() * 1.05
	_motes.global_position = level.player.global_position + level.player.up * 1.0 + Vector3(0, 0, -13.0)
	_toast_t -= dt
	_toast.modulate.a = clampf(_toast_t, 0.0, 1.0)


## gore-chaos power failure: lamps whose z is inside the level's dead band are off (one panel at a time as it grows)
func _lit(z: float) -> float:
	return 0.0 if z <= level.dark_from_z and z >= level.dark_to_z else 1.0


func breath(z: float) -> float:
	return 0.5 + 0.5 * sin(TAU * _t / BREATH + z * 0.02)


func toast(s: String) -> void:
	_toast.text = s
	_toast_t = 2.2


func _input(e: InputEvent) -> void:
	if e.is_action_pressed("art_grade"):
		Game.grade = (Game.grade + 1) % 3
		var v := get_tree().get_first_node_in_group("pixel_view") as PixelView
		if v: v.apply_grade()
		toast("GRADE: " + ["PIXEL / DITHER (540p)", "INK / PAPER (1080p)", "PLAIN (1080p)"][Game.grade])
	elif e.is_action_pressed("art_brutality"):
		Game.set_brutality((Game.brutality + 1) % 3)
		Game.save_settings()
		toast("BRUTALITY: " + ["OFF", "STYLISED", "EXTREME"][Game.brutality])
	elif e.is_action_pressed("art_face"):
		Game.jumper_face = (Game.jumper_face + 1) % 3
		for q in get_tree().get_nodes_in_group("enemy"):
			if q is QueueJumper and q.body: q.body.set_face(Game.jumper_face)
		toast("QUEUE JUMPER FACE: " + String(ArtLib.FACES[Game.jumper_face]).to_upper())
	elif e.is_action_pressed("art_perf"):
		perf.visible = not perf.visible
		return
	else:
		return
	Game.save_settings()
