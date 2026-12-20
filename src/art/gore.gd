class_name Gore
extends RefCounted
## Brutality layer (doc 11 section 7): torn pieces, paper, stuffing, ink. Pooled and hard-capped, so it can never
## eat the frame. Looks only: nothing here touches gameplay, and gibs do not collide with the player.
##   Game.brutality 0 off (paper confetti only) | 1 stylised (default: paper, ink, straw) | 2 extreme (red ichor, more pieces, longer stains)
## Governor: if the 120-frame average passes 15 ms it drops one step (extreme first), and recovers when comfortable.

const MAX_GIBS := 40
const MAX_DECALS := 96
const MAX_CORPSES := 4
const EMITTERS := {"paper": [4, 44], "straw": [4, 36], "ink": [4, 40], "ice": [3, 64]}     # kind -> [pool size, particles each]
const FRAME := {"paper": 0.0, "straw": 0.25, "ink": 0.5, "ice": 0.75}

static var root: Node3D
static var gibs: Array[RigidBody3D] = []
static var decals: Array[Decal] = []
static var pools := {}
static var next := {}
static var corpses := []
static var governor := 0                 ## 0 full, 1 reduced, 2 minimal
static var avg_ms := 8.0
static var _born := {}
static var _good := 0.0


class _Tick extends Node:
	var last := 0
	func _process(dt: float) -> void:
		var now := Time.get_ticks_usec()
		if last > 0:
			Gore.avg_ms = lerpf(Gore.avg_ms, minf((now - last) / 1000.0, 60.0), 1.0 / 120.0)
		last = now
		Gore.tick(dt)


static func active() -> bool:
	return root != null and is_instance_valid(root)


static func tier() -> int:
	return maxi(0, Game.brutality - (1 if governor > 0 else 0)) if Game.brutality == 2 else Game.brutality


static func amount() -> float:
	return [1.0, 0.6, 0.35][governor] * (1.35 if tier() == 2 else 1.0)


static func attach(level: Node3D) -> void:
	root = null
	if RenderingServer.get_rendering_device() == null:
		return                                # headless / Compatibility: gore is presentation only
	root = Node3D.new()
	root.name = "Gore"
	level.add_child(root)
	root.add_child(_Tick.new())
	gibs.clear(); decals.clear(); pools = {}; next = {}; corpses.clear(); _born = {}; governor = 0
	for i in MAX_GIBS:
		var b := RigidBody3D.new()
		b.collision_layer = 0
		b.collision_mask = PlayerController.LAYER_WORLD
		b.freeze = true
		b.visible = false
		b.continuous_cd = false
		b.angular_damp = 1.5
		var cs := CollisionShape3D.new()
		cs.shape = BoxShape3D.new()
		b.add_child(cs)
		var mi := MeshInstance3D.new()
		b.add_child(mi)
		root.add_child(b)
		gibs.append(b)
	for i in MAX_DECALS:
		var d := Decal.new()
		d.texture_albedo = load("res://assets/textures/splat_%d.png" % (i % 4))
		d.size = Vector3(1.6, 0.6, 1.6)
		d.upper_fade = 0.3
		d.lower_fade = 0.3
		d.normal_fade = 0.35
		d.visible = false
		root.add_child(d)
		decals.append(d)
	for k: String in EMITTERS:
		var arr: Array[GPUParticles3D] = []
		for i in EMITTERS[k][0]:
			arr.append(_emitter(k, EMITTERS[k][1]))
		pools[k] = arr


static func _emitter(kind: String, n: int) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = n
	p.one_shot = true
	p.explosiveness = 0.96
	p.lifetime = {"paper": 1.5, "straw": 0.9, "ink": 0.7, "ice": 1.0}[kind]
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-12, -6, -12), Vector3(24, 14, 24))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.22, 0.45, 0.16)
	pm.spread = 60.0
	pm.anim_offset_min = FRAME[kind]
	pm.anim_offset_max = FRAME[kind]
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -420.0
	pm.angular_velocity_max = 420.0
	match kind:
		"paper": pm.gravity = Vector3(0, -3.2, 0); pm.damping_min = 2.0; pm.damping_max = 5.0; pm.scale_min = 0.5; pm.scale_max = 1.5
		"straw": pm.gravity = Vector3(0, -9, 0); pm.scale_min = 0.5; pm.scale_max = 1.1
		"ink": pm.gravity = Vector3(0, -16, 0); pm.scale_min = 0.25; pm.scale_max = 1.0
		"ice": pm.gravity = Vector3(0, -13, 0); pm.scale_min = 0.5; pm.scale_max = 2.4
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.11, 0.11)
	q.material = _particle_mat()
	p.draw_pass_1 = q
	root.add_child(p)
	return p


static var _pmat: StandardMaterial3D
static func _particle_mat() -> StandardMaterial3D:
	if _pmat == null:
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/textures/scraps.png")
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.particles_anim_h_frames = 2
		m.particles_anim_v_frames = 2
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 0.8
		_pmat = m
	return _pmat


static func ink_color() -> Color:
	return Color(0.42, 0.015, 0.02) if tier() == 2 else Color(0.035, 0.035, 0.075)


static func spray(kind: String, pos: Vector3, vel: Vector3, speed := 5.0, col := Color.WHITE, frac := 1.0) -> void:
	if not active():
		return
	var arr: Array = pools[kind]
	var i: int = next.get(kind, 0)
	next[kind] = (i + 1) % arr.size()
	var p: GPUParticles3D = arr[i]
	var pm := p.process_material as ParticleProcessMaterial
	var v := vel + Vector3(0, speed * 0.35, 0)
	pm.direction = v.normalized() if v.length() > 0.1 else Vector3.UP
	pm.initial_velocity_min = maxf(v.length() * 0.6, speed * 0.4)
	pm.initial_velocity_max = v.length() + speed
	pm.color = col
	p.amount_ratio = clampf(frac * amount(), 0.1, 1.0)
	p.global_position = pos
	p.restart()


static func stain(from: Vector3, dir: Vector3, size := 1.6) -> void:
	if not active() or tier() == 0:
		return
	var q := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * 5.0, PlayerController.LAYER_WORLD)
	var r := root.get_world_3d().direct_space_state.intersect_ray(q)
	if r.is_empty():
		return
	var i: int = next.get("decal", 0)
	var cap := int(MAX_DECALS * [1.0, 0.6, 0.35][governor])
	next["decal"] = (i + 1) % cap
	var d := decals[i % cap]
	var n: Vector3 = r.normal
	var side := n.cross(Vector3.FORWARD if absf(n.z) < 0.9 else Vector3.RIGHT).normalized()
	d.global_transform = Transform3D(Basis(side, n, side.cross(n)).rotated(n, randf() * TAU), r.position)
	d.size = Vector3(size, 0.7, size)
	d.modulate = ink_color()
	d.visible = true
	_born[d] = [0.0, 14.0 if tier() == 2 else 6.0]


static func gib(mesh: Mesh, mat: Material, xf: Transform3D, vel: Vector3, spin := 9.0, frost := 0.0, life := 1.5) -> void:
	if not active() or mesh == null:
		return
	var i: int = next.get("gib", 0)
	next["gib"] = (i + 1) % MAX_GIBS
	var b := gibs[i]
	var bb := mesh.get_aabb()
	var c := bb.get_center()
	var mi := b.get_child(1) as MeshInstance3D
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = -c
	mi.set_instance_shader_parameter("frost", frost)
	mi.set_instance_shader_parameter("dissolve", 0.0)
	mi.set_instance_shader_parameter("impact", 0.0)
	((b.get_child(0) as CollisionShape3D).shape as BoxShape3D).size = (bb.size * 0.7).max(Vector3.ONE * 0.05)
	b.freeze = false
	b.global_transform = Transform3D(xf.basis.orthonormalized(), xf * c)
	b.gravity_scale = -1.0 if Game.gravity_dir.y > 0.5 else 1.0
	b.linear_velocity = vel
	b.angular_velocity = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * spin
	b.visible = true
	_born[b] = [0.0, life * (1.6 if tier() == 2 else 1.0)]


static func live_gibs() -> int:
	var n := 0
	for b in gibs:
		if b.visible: n += 1
	return n


static func live_decals() -> int:
	var n := 0
	for d in decals:
		if d.visible: n += 1
	return n


static func tick(dt: float) -> void:
	for k in _born.keys():               # untyped on purpose: a corpse may have been freed with its chunk
		if not is_instance_valid(k):
			_born.erase(k)
			continue
		var b: Array = _born[k]
		b[0] += dt
		var left: float = b[1] - b[0]
		if k is Decal:
			(k as Decal).albedo_mix = clampf(left / 1.5, 0.0, 1.0)
		elif k is RigidBody3D:
			if left < 0.4:
				(k.get_child(1) as MeshInstance3D).set_instance_shader_parameter("dissolve", clampf(1.0 - left / 0.4, 0.0, 1.0))
		else:
			if left < 0.5:
				(k as JumperBody)._param("dissolve", clampf(1.0 - left / 0.5, 0.0, 1.0))
		if left <= 0.0:
			_born.erase(k)
			if k is RigidBody3D:
				k.visible = false
				(k as RigidBody3D).freeze = true
			elif k is Decal:
				k.visible = false
			else:
				corpses.erase(k)
				k.queue_free()
	if avg_ms > 15.0 and governor < 2 and not Game.is_test and Engine.get_frames_per_second() < 59:
		governor += 1
		avg_ms = 12.0
		_good = 0.0
	elif governor > 0:
		_good = _good + dt if avg_ms < 13.0 or Engine.get_frames_per_second() >= 59 else 0.0
		if _good > 6.0:
			governor -= 1
			_good = 0.0


# ------------------------------------------------------------------ hits and deaths

static func hit(pos: Vector3, dir: Vector3, heavy: bool) -> void:
	if not active():
		return
	spray("paper", pos, dir * 3.0, 4.0, Color(0.92, 0.84, 0.66), 0.7 if heavy else 0.35)
	if tier() > 0:
		spray("ink", pos, dir * 5.0, 4.0, ink_color(), 0.8 if heavy else 0.4)
		if heavy:
			stain(pos, dir + Vector3(0, -0.7, 0), 1.1)


## `carry` = the killer's velocity: pieces travel WITH a running player for a moment, otherwise a kill at 16 m/s is never seen
static func kill(body: JumperBody, dir: Vector3, kind: String, frozen: bool, carry: Vector3, holder: Node) -> void:
	if not active():
		body.queue_free()
		return
	var d := dir.normalized() if dir.length() > 0.01 else Vector3(0, 0, -1)
	var g := Game.gravity_dir                       # M3: "down" may be the ceiling
	var c := body.global_position - g * 1.2
	var t := tier()
	var base := carry * 0.8 + d * 3.0
	if frozen:
		_shatter(body, c, base)
		body.queue_free()
		return
	spray("paper", c, base, 5.0, Color(0.92, 0.84, 0.66))
	if t > 0:
		spray("straw", c, base, 4.0, Color(0.86, 0.66, 0.32))
		spray("ink", c, base * 1.1, 6.0, ink_color())
		stain(c, Vector3(d.x * 0.3, 0, d.z * 0.3 - 0.4) + g, 2.2)
		stain(c, Vector3(signf(body.global_position.x + 0.01), 0, d.z * 0.6) + g * 0.05, 2.0)
		if t == 2:
			spray("ink", c + Vector3(0, 0.4, 0), base, 8.0, ink_color())
			stain(c, Vector3(d.x - 0.5, 0, -0.9) + g * 0.8, 2.6)
			stain(c, Vector3(d.x + 0.5, 0, -0.4) + g * 0.8, 1.8)
		var off := []
		match kind:
			"blast": off = ["head", "arm_L", "arm_R", "leg_L", "leg_R", "torso"]
			"shot": off = ["head"]
			"heavy": off = ["head", "arm_L", "arm_R"]
			_: off = ["head", "arm_R"] if randf() < 0.5 else ["head", "arm_L"]
		if t == 2 and kind != "shot" and off.size() < 4:
			off = ["head", "arm_L", "arm_R", "leg_L"] if randf() < 0.5 else ["head", "arm_L", "arm_R", "leg_R"]
		for nm: String in off:
			_tear(body, nm, base, 0.0)
		if "torso" in off:
			body.queue_free()
			return
	# what is left folds up by itself
	body.process_mode = Node.PROCESS_MODE_INHERIT
	body.reparent(holder)
	body.host = null
	body.bib = 0.0
	body.play("death", 0.02, 0.75, true)
	corpses.append(body)
	_born[body] = [0.0, 2.4]
	while corpses.size() > MAX_CORPSES:
		var old = corpses.pop_front()
		_born.erase(old)
		if is_instance_valid(old):
			old.queue_free()


const BONE := {"head": "head", "arm_L": "uarm.L", "arm_R": "uarm.R", "leg_L": "thigh.L", "leg_R": "thigh.R", "torso": "chest"}

static func _tear(body: JumperBody, nm: String, base: Vector3, frost: float) -> void:
	var mi: MeshInstance3D = body.head_part() if nm == "head" else body.parts[nm]
	if mi == null or not mi.visible:
		return
	var b := body.skel.find_bone(BONE[nm])
	if b < 0:
		b = body.skel.find_bone(String(BONE[nm]).replace(".", "_"))
	var xf := body.skel.global_transform * body.skel.get_bone_global_pose(b) * body.skel.get_bone_global_rest(b).affine_inverse()
	var gu := -Game.gravity_dir
	var up := {"head": 5.5, "arm_L": 3.5, "arm_R": 3.5, "leg_L": 2.0, "leg_R": 2.0, "torso": 2.5}[nm] as float
	var sidev := body.global_basis.x.normalized() * (2.5 if nm.ends_with("_L") else (-2.5 if nm.ends_with("_R") else randf_range(-0.8, 0.8)))
	gib(mi.mesh, mi.material_override, xf, base + sidev + gu * (up + randf() * 1.5), 11.0, frost)
	mi.visible = false
	if nm == "arm_R":
		(body.parts["ticket"] as MeshInstance3D).visible = false


static func _shatter(body: JumperBody, c: Vector3, base: Vector3) -> void:
	var ice := Color(0.72, 0.93, 1.0)
	spray("ice", c, base, 7.0, ice)
	spray("ice", c + Vector3(0, -0.5, 0), base * 0.6, 5.0, Color(0.9, 0.98, 1.0))
	if tier() > 0:
		for nm: String in ["head", "torso", "arm_L", "arm_R", "leg_L", "leg_R"]:
			_tear(body, nm, base + Vector3(randf_range(-3, 3), randf_range(0, 3), randf_range(-3, 3)), 1.0)
		spray("ink", c, base, 5.0, ink_color(), 0.6)
		stain(c, Vector3(0, 0, -0.3) + Game.gravity_dir, 2.4)


## draw one of everything (behind the loading screen)
static func prewarm(at: Vector3) -> void:
	if not active():
		return
	for k: String in EMITTERS:
		spray(k, at, Vector3.UP, 1.0)
	stain(at, Vector3.DOWN, 0.5)
	gib(BoxMesh.new(), ArtLib.mat("jumper_body"), Transform3D(Basis.IDENTITY, at), Vector3.ZERO, 0.0, 0.0, 0.2)
