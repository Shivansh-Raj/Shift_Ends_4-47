class_name Gore
extends RefCounted
## Brutality layer (doc 11 section 7, gore-chaos section 2). Pooled and hard-capped, so it can never eat the frame.
## LOOKS ONLY: nothing here touches gameplay; gibs do not collide with the player; Off draws no gore at all.
##   Game.brutality 0 off (bodies fold and fade, paper only) | 1 stylised (default: ink, paper, stuffing, brass)
##                  2 extreme (wet dark ichor, bright red only for an instant on the hit, more pieces, stains stay longer)
## Every death is a RECIPE (Deaths.classify): per weapon, per world cause, and seven running finishers.
## Governor: if the 120-frame average passes 15 ms it drops one step (EXTREME DEGRADES FIRST), recovers when comfortable.
## CAPS (all hard): gibs 40, decals 128 (ordered fade: the oldest go first), corpses 4, halves 3, movers 10, emitters per kind.

const MAX_GIBS := 40
const MAX_DECALS := 128
const MAX_CORPSES := 4
const MAX_HALVES := 3
const MAX_MOVERS := 10
const FADE_AHEAD := 10                    ## placing stain i starts fading stain i+10: the oldest fade first, in order
const EMITTERS := {"paper": [4, 44], "straw": [4, 36], "ink": [5, 40], "ice": [3, 64], "ash": [2, 40], "spurt": [3, 24]}
const FRAME := {"paper": 0.0, "straw": 0.25, "ink": 0.5, "ice": 0.75, "ash": 0.0, "spurt": 0.5}
## stain life (s) by tier: a long run visibly becomes a massacre, within the cap
const STAIN_LIFE := [0.0, 45.0, 90.0]
## a burnt corpse CHARS (dark, a few embers): a full burn glows threat-orange for seconds, which breaks readability
const DEATH_EMBER := 0.25

static var root: Node3D
static var gibs: Array[RigidBody3D] = []
static var decals: Array[Decal] = []
static var halves: Array[JumperBody] = []
static var pools := {}
static var next := {}
static var corpses := []
static var movers := []                   ## [{n, v, spin, g, t, life, land}]
static var governor := 0                  ## 0 full, 1 reduced, 2 minimal
static var avg_ms := 8.0
static var test_mode := false             ## headless tests: run the logic without a GPU
static var governor_in_tests := false     ## perf tools: keep the governor working although Game.is_test is set
static var peak := {"gibs": 0, "decals": 0, "corpses": 0, "halves": 0, "movers": 0, "particles": 0}
static var _born := {}
static var _good := 0.0
static var _decal_i := 0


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


## the tier actually drawn: Extreme steps down to Stylised first when the governor is under load
static func tier() -> int:
	if Game.brutality == 2 and governor > 0:
		return 1
	return Game.brutality


static func amount() -> float:
	return [1.0, 0.6, 0.35][governor] * (1.35 if tier() == 2 else 1.0)


static func attach(level: Node3D) -> void:
	root = null
	if RenderingServer.get_rendering_device() == null and not test_mode:
		return                                # headless / Compatibility: gore is presentation only
	root = Node3D.new()
	root.name = "Gore"
	level.add_child(root)
	root.add_child(_Tick.new())
	gibs.clear(); decals.clear(); halves.clear(); pools = {}; next = {}; corpses.clear(); movers.clear(); _born = {}; governor = 0
	_decal_i = 0
	ArtLib.set_gore_tier(Game.brutality)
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
	for i in MAX_HALVES:
		var h := JumperBody.new()
		h.frozen_pose = true
		h.visible = false
		h.process_mode = Node.PROCESS_MODE_DISABLED
		root.add_child(h)
		halves.append(h)


static func _emitter(kind: String, n: int) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = n
	p.one_shot = true
	p.explosiveness = 0.96 if kind != "spurt" else 0.3
	p.lifetime = {"paper": 1.5, "straw": 0.9, "ink": 0.7, "ice": 1.0, "ash": 2.2, "spurt": 0.6}[kind]
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-12, -6, -12), Vector3(24, 14, 24))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.22, 0.45, 0.16) if kind != "spurt" else Vector3(0.04, 0.04, 0.04)
	pm.spread = 60.0 if kind != "spurt" else 12.0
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
		"ash": pm.gravity = Vector3(0, 0.6, 0); pm.damping_min = 1.0; pm.damping_max = 2.0; pm.scale_min = 0.2; pm.scale_max = 0.7
		"spurt": pm.gravity = Vector3(0, -14, 0); pm.scale_min = 0.3; pm.scale_max = 0.8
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


## READABILITY: threats are warm, the world is cool. Stains are dark and DESATURATED (ink; in Extreme a dark old-blood
## brown-red), never a telegraph colour. Bright red exists only in the instant of a hit (hit_color), on particles.
static func ink_color() -> Color:
	return Color(0.17, 0.035, 0.04) if tier() == 2 else Color(0.035, 0.035, 0.075)


static func hit_color() -> Color:
	return Color(0.78, 0.04, 0.05) if tier() == 2 else Color(0.05, 0.05, 0.11)


static func spray(kind: String, pos: Vector3, vel: Vector3, speed := 5.0, col := Color.WHITE, frac := 1.0) -> void:
	if not active():
		return
	var arr: Array = pools[kind]
	var i: int = next.get(kind, 0)
	next[kind] = (i + 1) % arr.size()
	var p: GPUParticles3D = arr[i]
	var pm := p.process_material as ParticleProcessMaterial
	var v := vel - Game.gravity_dir * speed * 0.35
	pm.direction = v.normalized() if v.length() > 0.1 else -Game.gravity_dir
	pm.initial_velocity_min = maxf(v.length() * 0.6, speed * 0.4)
	pm.initial_velocity_max = v.length() + speed
	if kind != "ash":
		pm.gravity = Game.gravity_dir * absf(pm.gravity.y if pm.gravity.y != 0.0 else 9.0)
	pm.color = col
	p.amount_ratio = clampf(frac * amount(), 0.1, 1.0)
	p.global_position = pos
	p.restart()


static func stain(from: Vector3, dir: Vector3, size := 1.6, col := Color(-1, 0, 0)) -> Decal:
	if not active() or tier() == 0:
		return null
	var q := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * 5.0, PlayerController.LAYER_WORLD)
	var r := root.get_world_3d().direct_space_state.intersect_ray(q)
	if r.is_empty():
		return null
	return stain_at(r.position, r.normal, size, col)


static func stain_at(pos: Vector3, n: Vector3, size := 1.6, col := Color(-1, 0, 0)) -> Decal:
	if not active() or tier() == 0:
		return null
	var cap := int(MAX_DECALS * [1.0, 0.6, 0.35][governor])
	var i := _decal_i % cap
	_decal_i = (i + 1) % cap
	var d := decals[i]
	# ORDERED FADE: the stain a little ahead in the ring (the oldest still showing) starts to go now
	var ahead := decals[(i + FADE_AHEAD) % cap]
	if ahead.visible and _born.has(ahead):
		var a: Array = _born[ahead]
		a[1] = minf(a[1], a[0] + 1.5)
	var side := n.cross(Vector3.FORWARD if absf(n.z) < 0.9 else Vector3.RIGHT).normalized()
	d.global_transform = Transform3D(Basis(side, n, side.cross(n)).rotated(n, randf() * TAU), pos)
	d.size = Vector3(size, 0.7, size)
	d.modulate = ink_color() if col.r < 0.0 else col
	d.albedo_mix = 1.0
	d.visible = true
	_born[d] = [0.0, STAIN_LIFE[tier()]]
	return d


## a line of stains along a surface (wall-run finisher smear, a body dragged by a shutter)
static func smear(from: Vector3, along: Vector3, into: Vector3, n := 5, step := 0.7, size := 1.0) -> void:
	for k in n:
		stain(from + along.normalized() * step * k, into, size * (1.0 - 0.1 * k))


static func gib(mesh: Mesh, mat: Material, xf: Transform3D, vel: Vector3, spin := 9.0, frost := 0.0, life := 1.5, scale := 1.0) -> RigidBody3D:
	if not active() or mesh == null:
		return null
	var cap := int(MAX_GIBS * [1.0, 0.7, 0.4][governor])
	var i: int = int(next.get("gib", 0)) % cap
	next["gib"] = (i + 1) % cap
	var b := gibs[i]
	var bb := mesh.get_aabb()
	var c := bb.get_center()
	var mi := b.get_child(1) as MeshInstance3D
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = -c * scale
	mi.scale = Vector3.ONE * scale
	mi.set_instance_shader_parameter("frost", frost)
	mi.set_instance_shader_parameter("dissolve", 0.0)
	mi.set_instance_shader_parameter("impact", 0.0)
	mi.set_instance_shader_parameter("burn", 0.0)
	mi.set_instance_shader_parameter("crumple", 0.0)
	mi.set_instance_shader_parameter("cut", Vector4.ZERO)
	for k in JumperBody.MAX_WOUNDS:
		mi.set_instance_shader_parameter("wound%d" % k, Vector4.ZERO)
	((b.get_child(0) as CollisionShape3D).shape as BoxShape3D).size = (bb.size * 0.7 * scale).max(Vector3.ONE * 0.05)
	b.freeze = false
	b.global_transform = Transform3D(xf.basis.orthonormalized(), xf * c)
	b.gravity_scale = -1.0 if Game.gravity_dir.y > 0.5 else 1.0
	b.linear_velocity = vel
	b.angular_velocity = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * spin
	b.visible = true
	_born[b] = [0.0, life * (1.6 if tier() == 2 else 1.0)]
	return b


static func live_gibs() -> int:
	return gibs.filter(func(b: RigidBody3D) -> bool: return b.visible).size()


static func live_decals() -> int:
	return decals.filter(func(d: Decal) -> bool: return d.visible).size()


static func live_halves() -> int:
	return halves.filter(func(h: JumperBody) -> bool: return h.visible).size()


static func live_particles() -> int:
	var n := 0
	for k: String in pools:
		for p: GPUParticles3D in pools[k]:
			if p.emitting:
				n += int(p.amount * p.amount_ratio)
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
		elif k is JumperBody:
			if left < 0.5:
				(k as JumperBody)._param("dissolve", clampf(1.0 - left / 0.5, 0.0, 1.0))
		if left <= 0.0:
			_born.erase(k)
			if k is RigidBody3D:
				k.visible = false
				(k as RigidBody3D).freeze = true
			elif k is Decal:
				k.visible = false
			elif k in halves:
				_retire_half(k)
			else:
				corpses.erase(k)
				k.queue_free()
	_move(dt)
	_track_peak()
	if avg_ms > 15.0 and governor < 2 and (not Game.is_test or governor_in_tests) and Engine.get_frames_per_second() < 59:
		set_governor(governor + 1)
	elif governor > 0:
		_good = _good + dt if avg_ms < 13.0 or Engine.get_frames_per_second() >= 59 else 0.0
		if _good > 6.0:
			set_governor(governor - 1)


static func set_governor(g: int) -> void:
	governor = clampi(g, 0, 2)
	avg_ms = 12.0
	_good = 0.0
	ArtLib.set_gore_tier(tier())


static func _track_peak() -> void:
	peak.gibs = maxi(peak.gibs, live_gibs())
	peak.decals = maxi(peak.decals, live_decals())
	peak.corpses = maxi(peak.corpses, corpses.size())
	peak.halves = maxi(peak.halves, live_halves())
	peak.movers = maxi(peak.movers, movers.size())
	peak.particles = maxi(peak.particles, live_particles())


static func reset_peak() -> void:
	for k: String in peak:
		peak[k] = 0


# ------------------------------------------------------------------ movers: cheap ballistic flight (no physics bodies)

static func fling(n: Node3D, v: Vector3, spin := Vector3.ZERO, life := 1.2, land := "", g := 1.0) -> void:
	if movers.size() >= MAX_MOVERS:
		var old: Dictionary = movers.pop_front()
		var on = old.n
		if is_instance_valid(on):
			_landed(old)
	movers.append({"n": n, "v": v, "spin": spin, "g": g, "t": 0.0, "life": life, "land": land})


static func _move(dt: float) -> void:
	var space := root.get_world_3d().direct_space_state if active() else null
	for m: Dictionary in movers.duplicate():
		var nv = m.n                       # untyped: it may have been freed with its chunk
		if not is_instance_valid(nv):
			movers.erase(m)
			continue
		var n := nv as Node3D
		m.t += dt
		m.v += Game.gravity_dir * 18.0 * m.g * dt
		var step: Vector3 = m.v * dt
		var hit := {}
		if space:
			var q := PhysicsRayQueryParameters3D.create(n.global_position, n.global_position + step + step.normalized() * 0.3, PlayerController.LAYER_WORLD)
			hit = space.intersect_ray(q)
		if not hit.is_empty() and m.t > 0.05:
			n.global_position = hit.position - step.normalized() * 0.25
			m["normal"] = hit.normal
			movers.erase(m)
			_landed(m)
			continue
		n.global_position += step
		var sp: Vector3 = m.spin
		if sp.length() > 0.001:
			n.global_basis = Basis(sp.normalized(), sp.length() * dt) * n.global_basis
		if m.t > m.life:
			movers.erase(m)
			_landed(m)


static func _landed(m: Dictionary) -> void:
	var nv = m.n
	if not is_instance_valid(nv):
		return
	var n := nv as Node3D
	match String(m.land):
		"splat":                                         # slam / gravity: it hits the surface and stays there a moment
			var nn: Vector3 = m.get("normal", -Game.gravity_dir)
			stain_at(n.global_position - nn * 0.2, nn, 2.4)
			spray("ink", n.global_position, nn * 3.0, 4.0, hit_color(), 0.7)
			if n is JumperBody:
				(n as JumperBody).set_crumple(0.7)
			Juice.play("g_wet%d" % (randi() % 3), -6.0)
			Juice.play("g_thud", -7.0)
		"paper":                                         # the parried ball lands: bursts into paper
			spray("paper", n.global_position, Vector3.ZERO, 5.0, Color(0.92, 0.84, 0.66))
			Juice.play("g_paper%d" % (randi() % 3), -6.0)
			if n is JumperBody:
				(n as JumperBody)._param("dissolve", 1.0)
		"head":                                          # the head that rolled after you
			stain(n.global_position, Game.gravity_dir, 0.7)
		_:
			stain(n.global_position, Game.gravity_dir, 1.2)


# ------------------------------------------------------------------ halves (the far side of a cut)

static func _take_half(src: JumperBody) -> JumperBody:
	for h: JumperBody in halves:
		if not h.visible:
			h.process_mode = Node.PROCESS_MODE_INHERIT
			h.visible = true
			h.mirror_from(src)
			h._param("dissolve", 0.0)
			h.set_crumple(0.0)
			_born[h] = [0.0, 2.4 * (1.4 if tier() == 2 else 1.0)]
			return h
	return null


static func _retire_half(h: JumperBody) -> void:
	h.visible = false
	h.process_mode = Node.PROCESS_MODE_DISABLED
	h.set_rest_cut(Vector4.ZERO)
	for m: Dictionary in movers.duplicate():
		if is_same(m.n, h):
			movers.erase(m)


## cut `body` by a plane through `at` with normal `n`: `body` keeps the -n side, a half takes the +n side and flies off
static func _cut(body: JumperBody, at: Vector3, n: Vector3, fly: Vector3, spin: Vector3, bone := "chest") -> JumperBody:
	var h := _take_half(body)
	body.set_cut(at, n, bone)
	var c := body.cut
	if h:
		h.set_rest_cut(-c)
		fling(h, fly, spin, 1.4, "")
	spray("ink", at, fly * 0.5, 5.0, hit_color(), 0.9)
	spray("straw", at, fly * 0.3, 3.0, Color(0.86, 0.66, 0.32), 0.6)
	if tier() == 2:
		spray("spurt", at, -Game.gravity_dir * 5.0 + fly * 0.2, 3.0, hit_color(), 1.0)
	return h


# ------------------------------------------------------------------ hits and deaths

## a non-lethal hit: brief bright spray (Extreme), a wound that STAYS on the body, a stain if heavy
static func hit(pos: Vector3, dir: Vector3, heavy: bool, body: JumperBody = null, info: DamageInfo = null) -> void:
	if not active():
		return
	spray("paper", pos, dir * 3.0, 4.0, Color(0.92, 0.84, 0.66), 0.7 if heavy else 0.35)
	if tier() > 0:
		spray("ink", pos, dir * 5.0, 4.0, hit_color(), 0.8 if heavy else 0.4)
		if heavy:
			stain(pos, dir + Game.gravity_dir * 0.7, 1.1)
		Juice.play("g_tear%d" % (randi() % 3), -10.0 if heavy else -13.0)
		if tier() == 2:
			Juice.play("g_wet%d" % (randi() % 3), -12.0)
	if body and tier() > 0:
		var kind := info.kind if info else "melee"
		var r := 0.19 if heavy else (0.11 if kind == "gun" else 0.14)
		r *= 1.25 if tier() == 2 else 1.0
		var at := pos - dir.normalized() * 0.18 + Vector3(randf_range(-0.12, 0.12), randf_range(-0.25, 0.25), randf_range(-0.12, 0.12))
		if info and info.weak:
			at = body.skel.global_transform * body.skel.get_bone_global_pose(body._b_head).origin - dir.normalized() * 0.1
		body.add_wound(at, r)
		if kind == "gun":
			body.add_wound(at + dir.normalized() * 0.3, -r * 1.6)        # the exit soaks wider


## old entry point (spike tools): map the old kinds onto recipes
static func kill(body: JumperBody, dir: Vector3, kind: String, frozen: bool, carry: Vector3, holder: Node) -> void:
	var r: String = "shatter" if frozen else {"blast": "blast", "shot": "headshot", "heavy": "sword_heavy"}.get(kind, "sword")
	die(body, r, dir, carry, holder)


## THE DEATH. `recipe` from Deaths.classify. `carry` = the player's velocity: pieces travel WITH a running player for a
## moment, otherwise a kill at 16 m/s is never seen.
static func die(body: JumperBody, recipe: String, dir: Vector3, carry: Vector3, holder: Node) -> void:
	if not active():
		body.queue_free()
		return
	var d := dir.normalized() if dir.length() > 0.01 else Vector3(0, 0, -1)
	var g := Game.gravity_dir
	var up := -g
	var c := body.global_position + up * 1.2
	var base := carry * 0.8 + d * 3.0
	var t := tier()
	body.host = null
	if t == 0:
		_off(body, recipe, c, base, holder)
		_last_hit_check(c)
		return
	var keep := true                          # does the (possibly cut) body stay as a corpse?
	var clip := "death"
	var side := d.cross(up).normalized()
	match recipe:
		"sword":
			# a diagonal cut through the chest: the top slides off along the blade
			var n := (up * 0.75 + side * (0.65 if randf() < 0.5 else -0.65)).normalized()
			_cut(body, c + up * 0.15, n, base * 0.5 + n * 2.5 + up * 1.5, side * 5.0)
			Juice.play("g_slice", -5.0)
			Juice.play("g_tear%d" % (randi() % 3), -8.0)
			_stains(c, d, 2)
		"sword_heavy":
			_tear(body, "head", base + up * 2.0, 0.0)
			_fountain(body, c + up * 0.45)
			_stains(c, d, 3)
			Juice.play("g_snap%d" % (randi() % 3), -4.0)
			Juice.play("g_wet%d" % (randi() % 3), -6.0)
		"headshot":
			# the head goes; the body keeps RUNNING for half a second, then trips
			_burst_head(body, d, carry)
			clip = "run"
			fling(body, carry * 0.55 + d * 2.0, Vector3.ZERO, 0.5, "", 1.0)
			_after(body, 0.5, func() -> void:
				if is_instance_valid(body):
					body.play("death", 0.05, 0.75, true))
			Juice.play("g_glass%d" % (randi() % 3), -4.0)
		"bodyshot":
			var at := c + up * 0.05
			body.add_wound(at - d * 0.15, 0.14 * (1.3 if t == 2 else 1.0))
			body.add_wound(at + d * 0.2, 0.2 * (1.3 if t == 2 else 1.0))
			spray("ink", at + d * 0.3, d * 9.0 + carry * 0.5, 6.0, hit_color())
			stain(at, d + g * 0.3, 2.2)
			fling(body, d * 4.0 + carry * 0.3, Vector3.ZERO, 0.3, "")
			Juice.play("g_wet%d" % (randi() % 3), -5.0)
		"parry", "fin_parried":
			# crushed like a paper bag; a parried one folds backward in half and is batted down the corridor
			_crumple(body, 0.22)
			Juice.play("g_crumple", -3.0)
			Juice.play("g_snap%d" % (randi() % 3), -6.0)
			if recipe == "fin_parried":
				var fwd := carry.normalized() if carry.length() > 1.0 else d
				_after(body, 0.18, func() -> void:
					if is_instance_valid(body):
						body.scale = Vector3.ONE * 0.5
						fling(body, fwd * (carry.length() * 1.3 + 6.0) - g * 4.0, side * 14.0, 1.6, "paper"))
				keep = true
			else:
				_after(body, 0.3, func() -> void:
					if is_instance_valid(body):
						spray("paper", c, base, 6.0, Color(0.92, 0.84, 0.66))
						body._param("dissolve", 0.85))
			_stains(c, d, 1)
		"blast":
			for nm: String in ["head", "arm_L", "arm_R", "leg_L", "leg_R"]:
				_tear(body, nm, base + up * 3.0, 0.0, DEATH_EMBER)
			spray("ink", c, base, 8.0, hit_color())
			spray("ash", c, base * 0.3, 2.0, Color(0.2, 0.19, 0.18))
			stain(c, g, 3.0, Color(0.03, 0.025, 0.02))
			_stains(c, d, 2)
			body._param("burn", DEATH_EMBER)
			_crumple(body, 0.1)
			Juice.play("g_wet%d" % (randi() % 3), -3.0)
			Juice.play("g_snap%d" % (randi() % 3), -5.0)
		"burn":
			body._param("burn", DEATH_EMBER)
			spray("ash", c, up * 1.5, 1.5, Color(0.25, 0.23, 0.2))
			spray("ash", c + up * 0.5, up, 1.0, Color(0.4, 0.36, 0.3))
			Juice.play("g_paper%d" % (randi() % 3), -5.0)
		"crush":
			body.scale = Vector3(1.25, 0.22, 1.25)
			body.set_crumple(1.0)
			spray("ink", c - up * 1.0, side * 7.0, 5.0, hit_color())
			spray("ink", c - up * 1.0, -side * 7.0, 5.0, hit_color())
			stain(c, g, 2.8)
			smear(c - up * 0.9, side, g, 3, 0.8, 1.2)
			Juice.play("g_crumple", -2.0)
			Juice.play("g_wet%d" % (randi() % 3), -4.0)
		"fall":
			keep = false
			fling(body, carry * 0.3 + g * 6.0, Vector3(randf(), 0, randf()) * 3.0, 1.5, "")
			_born[body] = [0.0, 1.5]
			spray("paper", c, up * 2.0, 2.0, Color(0.92, 0.84, 0.66), 0.4)
			Juice.play("g_paper%d" % (randi() % 3), -10.0)
		"slam", "gravity":
			# killed in the air (or dropped by a flip): it flies into the nearest surface and SPLATS there
			var fly := (d * 9.0 + carry * 0.4) if recipe == "slam" else g * 12.0
			fling(body, fly, side * 6.0, 1.2, "splat", 0.6)
			spray("ink", c, fly * 0.2, 3.0, hit_color(), 0.5)
		"shatter":
			_shatter(body, c, base, false)
			keep = false
		"fin_slide":
			# low sweep: the legs STAND for a beat; everything above the hips goes up and back over your head
			var h := _cut(body, body.global_position + up * 0.98, up, up * 7.5 - carry.normalized() * 3.0 + carry * 0.15, side * 7.0, "hips")
			body.freeze_speed = 0.0
			clip = ""
			_after(body, 0.55, func() -> void:
				if is_instance_valid(body):
					body.freeze_speed = 1.0
					body.play("death", 0.05, 0.6, true))
			if h:
				h.scale = Vector3.ONE
			_fountain(body, body.global_position + up * 1.0)
			Juice.play("g_slice", -3.0)
			Juice.play("g_snap%d" % (randi() % 3), -5.0)
		"fin_air":
			# from above: split down the middle; the halves fall apart
			var n2 := side
			_cut(body, c, n2, n2 * 3.0 + carry * 0.3, d * 4.0)
			fling(body, -n2 * 2.0 + carry * 0.2, -d * 3.0, 0.6, "")
			Juice.play("g_slice", -2.0)
			Juice.play("g_wet%d" % (randi() % 3), -6.0)
			_stains(c, d, 3)
		"fin_wall":
			# the head is driven along the wall you are running on: a long smear
			var wall := _nearest_wall(c)
			_tear(body, "head", carry * 0.9 + wall * 2.0, 0.0)
			smear(c + up * 0.4, carry if carry.length() > 1.0 else d, wall, 6, 0.8, 1.0)
			_fountain(body, c + up * 0.45)
			Juice.play("g_glass%d" % (randi() % 3), -6.0)
			Juice.play("g_wet%d" % (randi() % 3), -5.0)
		"fin_back":
			# through the back and out of the bib; it is lifted on the blade, then slides off behind you
			body.add_wound(c + up * 0.1 + d * 0.15, 0.16)
			body.add_wound(c + up * 0.1 - d * 0.15, 0.12)
			spray("ink", c + d * 0.4, d * 8.0 + carry * 0.6, 5.0, hit_color())
			spray("paper", c + d * 0.4, d * 6.0 + carry * 0.6, 4.0, Color(0.92, 0.84, 0.66), 0.6)
			fling(body, up * 2.5 - carry * 0.25, d.cross(up) * 2.0, 0.5, "")
			stain(c, d + g * 0.4, 2.0)
			Juice.play("g_slice", -4.0)
			Juice.play("g_wet%d" % (randi() % 3), -6.0)
		"fin_frozen":
			_shatter(body, c, base, true)
			keep = false
		"fin_dash":
			# you went THROUGH it: riddled with tears, then it comes apart in ribbons of paper
			for k in 4:
				body.add_wound(c + up * (0.5 - k * 0.35) + side * randf_range(-0.12, 0.12), 0.17)
			spray("paper", c, carry * 0.9, 6.0, Color(0.92, 0.84, 0.66))
			spray("straw", c, carry * 0.7, 5.0, Color(0.86, 0.66, 0.32))
			spray("ink", c, carry * 0.8, 5.0, hit_color())
			_born[body] = [0.0, 0.7]
			Juice.play("g_tear%d" % (randi() % 3), -3.0)
			Juice.play("g_tear%d" % ((randi() + 1) % 3), -6.0)
		_:
			_stains(c, d, 1)
	if keep:
		_corpse(body, holder, clip)
	else:
		body.reparent(holder)
		if not _born.has(body):
			_born[body] = [0.0, 0.05]
	_last_hit_check(c)


## Off: no gore at all. The body folds politely and fades in a puff of paper; world deaths still read (crush, fall).
static func _off(body: JumperBody, recipe: String, c: Vector3, base: Vector3, holder: Node) -> void:
	spray("paper", c, base, 4.0, Color(0.92, 0.84, 0.66), 0.6)
	Juice.play("g_paper%d" % (randi() % 3), -8.0)
	match recipe:
		"fall":
			fling(body, Game.gravity_dir * 6.0, Vector3.ZERO, 1.5, "")
		"crush":
			body.scale = Vector3(1.2, 0.3, 1.2)
		"shatter", "fin_frozen":
			spray("ice", c, base, 7.0, Color(0.72, 0.93, 1.0))
			Juice.play("g_glass%d" % (randi() % 3), -6.0)
			body.reparent(holder)
			_born[body] = [0.0, 0.05]
			return
	_corpse(body, holder, "death")


static func _corpse(body: JumperBody, holder: Node, clip: String) -> void:
	body.process_mode = Node.PROCESS_MODE_INHERIT
	if body.get_parent() != holder:
		body.reparent(holder)
	body.bib = 0.0
	if clip != "":
		body.play(clip, 0.02, 0.75 if clip == "death" else 0.0, true)
	corpses.append(body)
	if not _born.has(body):
		_born[body] = [0.0, 2.4 * (1.3 if tier() == 2 else 1.0)]
	while corpses.size() > MAX_CORPSES:
		var old = corpses.pop_front()
		_born.erase(old)
		if is_instance_valid(old):
			old.queue_free()


static func _stains(c: Vector3, d: Vector3, n: int) -> void:
	var g := Game.gravity_dir
	stain(c, d * 0.3 + g, 2.2)
	if n > 1:
		stain(c, Vector3(signf(c.x + 0.01), 0, d.z * 0.6) + g * 0.05, 2.0)
	if n > 2 or tier() == 2:
		stain(c, d - g.cross(d) * 0.5 + g * 0.8, 2.6)


## ink pumping out of a neck or a cut, three beats (Extreme: a dark red that settles to old-blood brown)
static func _fountain(body: JumperBody, at: Vector3) -> void:
	var up := -Game.gravity_dir
	for k in 3:
		_after(body, 0.12 + k * 0.22, func() -> void:
			if is_instance_valid(body):
				spray("spurt", at, up * (5.0 - k), 2.0, hit_color() if k == 0 else ink_color(), 1.0 - k * 0.25))


## run `f` after `sec`, on a tween OWNED by `n`: if n is freed first (its chunk went), it simply never runs
static func _after(n: Node, sec: float, f: Callable) -> void:
	var tw := n.create_tween()
	tw.tween_interval(sec)
	tw.tween_callback(f)


static func _crumple(body: JumperBody, dur: float) -> void:
	var tw := body.create_tween()
	tw.tween_method(func(k: float) -> void:
		if is_instance_valid(body):
			body.set_crumple(k), 0.0, 1.0, dur)


static func _burst_head(body: JumperBody, d: Vector3, carry: Vector3) -> void:
	var mi := body.head_part()
	if mi == null:
		return
	var hp := body.skel.global_transform * body.skel.get_bone_global_pose(body._b_head).origin
	mi.visible = false
	# shards of the face (pieces of the head mesh, small)
	for k in 5:
		var xf := Transform3D(Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU), hp)
		gib(mi.mesh, mi.material_override, xf, carry * 0.7 + d * 6.0 + Vector3(randf_range(-3, 3), randf_range(1, 4), randf_range(-3, 3)), 16.0, 0.0, 1.2, 0.28)
	spray("paper", hp, d * 7.0 + carry * 0.6, 5.0, Color(0.92, 0.84, 0.66))
	spray("ink", hp, d * 9.0 + carry * 0.6, 6.0, hit_color())
	stain(hp, d + Game.gravity_dir * 0.2, 2.4)
	_fountain(body, hp - Game.gravity_dir * -0.05)


static func _nearest_wall(p: Vector3) -> Vector3:
	return Vector3(signf(p.x) if absf(p.x) > 0.01 else 1.0, 0, 0)


## THE LAST HIT: when the last awake enemy near you dies. LOCAL ONLY: the world never slows down. The corpse's own clip
## holds for a beat, its pieces float, the room's sound is sucked in and dropped (audio), and the screen edges ink in.
static func _last_hit_check(at: Vector3) -> void:
	if not active():
		return
	var tree := root.get_tree()
	for e in tree.get_nodes_in_group("enemy"):
		if e is TrainingDummy and not e.dead and e.get("dormant") != true and (e as Node3D).global_position.distance_to(at) < 25.0:
			return
	last_hit(at)


static var last_hits := 0

static func last_hit(at: Vector3) -> void:
	last_hits += 1
	Juice.play("g_last", -5.0)
	Juice.aberration = maxf(Juice.aberration, 0.012)          # faint: the post uniform tops out at 0.05
	if Juice.has_method("ink_vignette"):
		Juice.ink_vignette(0.45)
	for b: RigidBody3D in gibs:
		if b.visible and b.global_position.distance_to(at) < 6.0:
			b.gravity_scale *= 0.25                        # its own pieces hang in the air: not the world
			b.linear_velocity *= 0.4
	for c in corpses:
		if is_instance_valid(c) and (c as Node3D).global_position.distance_to(at) < 6.0:
			(c as JumperBody).freeze_speed = 0.0
			_after(c, 0.18, func() -> void:
				if is_instance_valid(c):
					(c as JumperBody).freeze_speed = 1.0)


const BONE := {"head": "head", "arm_L": "uarm.L", "arm_R": "uarm.R", "leg_L": "thigh.L", "leg_R": "thigh.R", "torso": "chest"}

static func _tear(body: JumperBody, nm: String, base: Vector3, frost: float, burn := 0.0) -> void:
	var mi: MeshInstance3D = body.head_part() if nm == "head" else body.parts[nm]
	if mi == null or not mi.visible:
		return
	var b := body._bone(BONE[nm])
	var xf := body.skel.global_transform * body.skel.get_bone_global_pose(b) * body.skel.get_bone_global_rest(b).affine_inverse()
	var gu := -Game.gravity_dir
	var up := {"head": 5.5, "arm_L": 3.5, "arm_R": 3.5, "leg_L": 2.0, "leg_R": 2.0, "torso": 2.5}[nm] as float
	var sidev := body.global_basis.x.normalized() * (2.5 if nm.ends_with("_L") else (-2.5 if nm.ends_with("_R") else randf_range(-0.8, 0.8)))
	var gb := gib(mi.mesh, mi.material_override, xf, base + sidev + gu * (up + randf() * 1.5), 11.0, frost)
	if gb and burn > 0.0:
		(gb.get_child(1) as MeshInstance3D).set_instance_shader_parameter("burn", burn)
	mi.visible = false
	if nm == "arm_R":
		(body.parts["ticket"] as MeshInstance3D).visible = false
	if nm != "head":
		Juice.play("g_snap%d" % (randi() % 3), -9.0)


## frozen: it breaks like a dropped mask. `keep_head`: the face stays whole and rolls after you.
static func _shatter(body: JumperBody, c: Vector3, base: Vector3, keep_head: bool) -> void:
	var ice := Color(0.72, 0.93, 1.0)
	spray("ice", c, base, 7.0, ice)
	spray("ice", c + Game.gravity_dir * 0.5, base * 0.6, 5.0, Color(0.9, 0.98, 1.0))
	Juice.play("g_glass%d" % (randi() % 3), -3.0)
	for nm: String in ["torso", "arm_L", "arm_R", "leg_L", "leg_R"]:
		_tear(body, nm, base + Vector3(randf_range(-3, 3), randf_range(0, 3), randf_range(-3, 3)), 1.0)
	if keep_head:
		var mi := body.head_part()
		if mi:
			var b := body._b_head
			var xf := body.skel.global_transform * body.skel.get_bone_global_pose(b) * body.skel.get_bone_global_rest(b).affine_inverse()
			var gb := gib(mi.mesh, mi.material_override, xf, base * 1.1 - Game.gravity_dir * 2.0, 4.0, 0.6, 2.6)
			mi.visible = false
			if gb:
				gb.angular_velocity = base.cross(Game.gravity_dir).normalized() * 9.0
	else:
		_tear(body, "head", base + Vector3(randf_range(-3, 3), randf_range(0, 3), randf_range(-3, 3)), 1.0)
	spray("ink", c, base, 5.0, ink_color(), 0.6)
	stain(c, Vector3(0, 0, -0.3) + Game.gravity_dir, 2.4)


## draw one of everything (behind the loading screen): every emitter, a stain, a gib, a cut half, a wounded/crumpled body
static func prewarm(at: Vector3) -> void:
	if not active():
		return
	for k: String in EMITTERS:
		spray(k, at, Vector3.UP, 1.0)
	stain(at, Vector3.DOWN, 0.5)
	gib(BoxMesh.new(), ArtLib.mat("jumper_body"), Transform3D(Basis.IDENTITY, at), Vector3.ZERO, 0.0, 0.0, 0.2)
	for h: JumperBody in halves:
		h.process_mode = Node.PROCESS_MODE_INHERIT
		h.visible = true
		h.global_position = at
		h.set_rest_cut(Vector4(0, 1, 0, 1.2))
		h.add_rest_wound(Vector3(0, 1.3, 0.1), 0.15)
		h.set_crumple(0.3)
		_born[h] = [0.0, 0.25]
