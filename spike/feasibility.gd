extends Node
## Art spike, checkpoint 1: can Forward+ hold 60 fps at 1080p on this machine? ONE corridor (real chunks), in a real window.
## Interactive:  Godot --path . res://spike/feasibility.tscn      (keys printed on screen)
## Automated:    ... -- bench=<label> on=sun,spot,fog,ssao,glow,decals,chars,parts,lights [res=1080] [secs=12] [vsync=1] [out=file]

const SPEED := 16.0
const LOOP := 88.0
const FEATURES := ["sun", "spot", "fog", "ssao", "glow", "decals", "chars", "parts", "lights"]

var on := {}
var res := 1080
var secs := 12.0
var bench := ""
var out := ""
var shot := ""
var vsync := false
var running := true
var clock := 0.0

var sv: SubViewport
var rect: TextureRect
var mat: ShaderMaterial
var cam: Camera3D
var env: Environment
var sun: DirectionalLight3D
var spot: SpotLight3D
var lights: Array[OmniLight3D] = []
var decals: Array[Decal] = []
var chars: Array[Node3D] = []
var skels: Array[Skeleton3D] = []
var parts: GPUParticles3D
var perf: SpikePerf
var help: Label
var _char_nrm: NoiseTexture2D


func _ready() -> void:
	Game.is_test = true
	for f in FEATURES: on[f] = true
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		match kv[0]:
			"on":
				for f in FEATURES: on[f] = f in kv[1].split(",")
			"res": res = int(kv[1])
			"secs": secs = float(kv[1])
			"bench": bench = kv[1]
			"out": out = kv[1]
			"shot": shot = kv[1]
			"vsync": vsync = kv[1] == "1"
	if bench == "": vsync = true
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_window().size = Vector2i(1920, 1080)
	get_window().move_to_center()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	_build()
	_apply()
	perf = SpikePerf.new()
	add_child(perf)
	if bench != "":
		_bench()
	else:
		help = Label.new()
		help.position = Vector2(12, 250)
		help.add_theme_color_override("font_outline_color", Color.BLACK)
		help.add_theme_constant_override("outline_size", 5)
		perf.add_child(help)
		_help()


func _build() -> void:
	sv = SubViewport.new()
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(sv)
	rect = TextureRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.texture = sv.get_texture()
	mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/post_pixel.gdshader")
	mat.set_shader_parameter("screen_tex", sv.get_texture())
	rect.material = mat
	add_child(rect)
	# SSAO: default quality caused GPU timeouts under MoltenVK (doc 12); only very-low at half res is allowed
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_VERY_LOW, true, 0.5, 2, 50, 300)
	RenderingServer.environment_set_volumetric_fog_volume_size(96, 64)
	RenderingServer.environment_set_volumetric_fog_filter_active(true)
	RenderingServer.directional_shadow_atlas_set_size(2048, true)
	sv.positional_shadow_atlas_size = 2048

	var world := Node3D.new()
	sv.add_child(world)
	var z := 0.0
	for id in ["vault_row", "crawler_drop", "vault_row", "crawler_drop"]:
		var b: Variant = ChunkLib.build(id, world, 1.0)
		b.root.position = Vector3(0, 0, z)
		z -= b.length
	for e in get_tree().get_nodes_in_group("enemy"):
		e.process_mode = Node.PROCESS_MODE_DISABLED
		(e as Node3D).visible = false          # the old placeholder enemies are not part of this test
	_dress(world)
	cam = Camera3D.new()
	cam.fov = 95.0
	cam.far = 160.0
	world.add_child(cam)
	cam.current = true
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.03, 0.025)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.30, 0.42, 0.38)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.volumetric_fog_density = 0.03
	env.volumetric_fog_albedo = Color(0.8, 0.88, 0.82)
	env.volumetric_fog_length = 64.0
	env.volumetric_fog_ambient_inject = 0.2
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_color = Color(0.7, 0.9, 0.8)
	sun.light_energy = 0.35
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 60.0
	sun.rotation_degrees = Vector3(-62, 18, 0)
	world.add_child(sun)
	spot = SpotLight3D.new()
	spot.light_color = Color(1.0, 0.80, 0.48)
	spot.spot_range = 50.0
	spot.spot_angle = 22.0
	spot.light_volumetric_fog_energy = 4.0
	world.add_child(spot)
	for i in 20:
		var l := OmniLight3D.new()
		l.light_color = Color(0.72, 0.95, 0.78)
		l.omni_range = 9.0
		l.position = Vector3(0, 6.2, -4.0 - i * 9.0)
		world.add_child(l)
		lights.append(l)
	for i in 12:
		var c := _char()
		c.position = Vector3(-4.2 + (i % 4) * 2.8, 0, -16.0 - (i / 4) * 5.0)
		world.add_child(c)
		chars.append(c)
	_particles(world)
	_decals(world)


func _noise_tex(nrm: bool) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.frequency = 0.012
	n.fractal_octaves = 5
	var t := NoiseTexture2D.new()
	t.width = 1024
	t.height = 1024
	t.seamless = true
	t.generate_mipmaps = true
	t.as_normal_map = nrm
	t.bump_strength = 6.0
	t.noise = n
	return t


func _dress(world: Node) -> void:
	## every world surface gets textured, triplanar, normal-mapped, lit PBR: dearer than the final kit (which has UVs)
	var alb := _noise_tex(false)
	var nrm := _noise_tex(true)
	for m: MeshInstance3D in world.find_children("*", "MeshInstance3D", true, false):
		var src := m.material_override as StandardMaterial3D
		if src == null and m.mesh and m.mesh.get_surface_count() > 0:
			src = m.mesh.surface_get_material(0) as StandardMaterial3D
		if src == null or src.emission_enabled or src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		var s := src.duplicate() as StandardMaterial3D
		s.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		s.detail_enabled = true
		s.detail_albedo = alb
		s.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
		s.normal_enabled = true
		s.normal_texture = nrm
		s.normal_scale = 0.7
		s.uv1_triplanar = true
		s.uv1_world_triplanar = true
		s.uv1_scale = Vector3.ONE * 0.35
		s.roughness = 0.55
		m.material_override = s


func _char() -> Node3D:
	var cap := CapsuleMesh.new()
	cap.radius = 0.34
	cap.height = 1.8
	cap.radial_segments = 64
	cap.rings = 32
	var arr := cap.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	const NB := 40
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	bones.resize(verts.size() * 4)
	weights.resize(verts.size() * 4)
	for i in verts.size():
		var t := clampf((verts[i].y + 0.9) / 1.8, 0.0, 0.9999) * (NB - 1)
		var b0 := int(t)
		bones[i * 4] = b0
		bones[i * 4 + 1] = mini(b0 + 1, NB - 1)
		weights[i * 4] = 1.0 - (t - b0)
		weights[i * 4 + 1] = t - b0
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = weights
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var sk := Skeleton3D.new()
	var skin := Skin.new()
	for i in NB:
		sk.add_bone("b%d" % i)
		if i > 0: sk.set_bone_parent(i, i - 1)
		sk.set_bone_rest(i, Transform3D(Basis.IDENTITY, Vector3(0, 1.8 / (NB - 1) if i > 0 else -0.9, 0)))
	sk.reset_bone_poses()
	for i in NB:
		skin.add_bind(i, sk.get_bone_global_rest(i).affine_inverse())
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.skin = skin
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.75, 0.68, 0.55)
	m.normal_enabled = true
	if _char_nrm == null: _char_nrm = _noise_tex(true)
	m.normal_texture = _char_nrm
	mi.material_override = m
	var root := Node3D.new()
	sk.position.y = 0.9
	root.add_child(sk)
	sk.add_child(mi)
	mi.skeleton = NodePath("..")
	skels.append(sk)
	return root


func _particles(world: Node) -> void:
	parts = GPUParticles3D.new()
	parts.amount = 4000
	parts.lifetime = 2.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(5, 3, 10)
	pm.gravity = Vector3(0, -1.5, 0)
	pm.initial_velocity_max = 3.0
	pm.spread = 180.0
	parts.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.07, 0.07)
	var qm := StandardMaterial3D.new()
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.albedo_color = Color(0.9, 0.85, 0.7, 0.8)
	q.material = qm
	parts.draw_pass_1 = q
	parts.local_coords = true
	parts.visibility_aabb = AABB(Vector3(-10, -6, -14), Vector3(20, 14, 28))
	world.add_child(parts)


func _decals(world: Node) -> void:
	var g := Gradient.new()
	g.set_color(0, Color(0.02, 0.0, 0.03, 1))
	g.set_color(1, Color(0, 0, 0, 0))
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.gradient = g
	tex.width = 256
	tex.height = 256
	seed(7)
	for i in 96:
		var d := Decal.new()
		d.size = Vector3(1.6, 1.0, 1.6)
		d.texture_albedo = tex
		var side := -1.0 if i % 2 == 0 else 1.0
		d.position = Vector3(randf_range(-4, 4), 0.1, -randf_range(2, 120))
		if i % 3 == 0:
			d.position = Vector3(side * 5.9, randf_range(1, 5), d.position.z)
			d.rotation_degrees.z = 90.0 * -side
		world.add_child(d)
		decals.append(d)


func _apply() -> void:
	sv.size = Vector2i(res * 16 / 9, res)
	mat.set_shader_parameter("src_size", Vector2(sv.size))
	mat.set_shader_parameter("scale", 1080.0 / res)
	mat.set_shader_parameter("outline", 0.45 if res <= 540 else 0.0)
	mat.set_shader_parameter("posterize", 28.0 if res <= 540 else 255.0)
	sun.shadow_enabled = on.sun
	spot.visible = on.spot
	spot.shadow_enabled = on.spot
	spot.light_energy = 9.0
	env.volumetric_fog_enabled = on.fog
	env.ssao_enabled = on.ssao
	env.glow_enabled = on.glow
	for d in decals: d.visible = on.decals
	for c in chars: c.visible = on.chars
	parts.visible = on.parts
	for l in lights: l.visible = on.lights


func _process(dt: float) -> void:
	if running: clock += dt
	var z := -fposmod(clock * SPEED, LOOP)
	cam.position = Vector3(sin(clock * 0.7) * 1.2, 1.62 + absf(sin(clock * 9.0)) * 0.05, z)
	spot.position = Vector3(0.5, 2.6, z + 12.0)          # the Usher, behind you, lighting the hall ahead
	spot.look_at(Vector3(sin(clock * 0.5) * 2.0, 1.0, z - 14.0), Vector3.UP)
	parts.position = Vector3(0, 3, z - 10.0)
	for i in chars.size():
		chars[i].position.z = z - 7.0 - (i / 4) * 5.0     # all 12 always in view: worst case
	if on.chars:
		for sk in skels:
			for i in range(0, sk.get_bone_count(), 2):
				sk.set_bone_pose_rotation(i, Quaternion(Vector3.FORWARD, sin(clock * 3.0 + i * 0.3) * 0.05))
	for i in lights.size():
		lights[i].light_energy = 1.1 + 0.5 * sin(clock * TAU / 8.0 + i * 0.35)


func _help() -> void:
	var t := ""
	for i in FEATURES.size():
		t += "%d %s %s   " % [i + 1, FEATURES[i], "ON" if on[FEATURES[i]] else "off"]
	help.text = t + "\nR = 1080p / 540p (%dp)   V = vsync %s   P = overlay   SPACE = pause   ESC = quit" % [res, "on" if vsync else "off"]


func _unhandled_key_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if bench != "" or k == null or not k.pressed or k.echo: return
	if k.keycode >= KEY_1 and k.keycode <= KEY_9:
		var f: String = FEATURES[k.keycode - KEY_1]
		on[f] = not on[f]
	match k.keycode:
		KEY_R: res = 540 if res == 1080 else 1080
		KEY_V:
			vsync = not vsync
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
		KEY_P: perf.visible = not perf.visible
		KEY_SPACE: running = not running
		KEY_ESCAPE: get_tree().quit()
	_apply()
	_help()


static func _pc(a: Array, q: float) -> float:
	return a[mini(a.size() - 1, int(a.size() * q))] if a.size() else 0.0


func _bench() -> void:
	var t0 := Time.get_ticks_usec()
	var last := t0
	var first := 0.0
	var stalls := 0
	var worst := 0.0
	var n := 0
	var w: Array = []
	var gpu: Array = []
	var acc := {}
	var cnt := 0
	var dc := 0
	var over := 0
	while true:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		n += 1
		var el := (now - t0) / 1e6
		if n == 2: first = ms
		if el < 6.0:
			if ms > 100.0:
				stalls += 1
				print("STALL frame %d: %.0f ms" % [n, ms])
			worst = maxf(worst, ms)
			continue
		w.append(ms)
		if ms > 30.0: print("SPIKE t=%.1f %.0f ms" % [el, ms])
		if ms > 17.5: over += 1
		gpu.append(perf.gpu_total)
		for k in perf.raw: acc[k] = acc.get(k, 0.0) + perf.raw[k]
		cnt += 1
		dc = maxi(dc, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
		if el > 6.0 + secs: break
	w.sort()
	gpu.sort()
	var sum := 0.0
	for x in w: sum += x
	var gs := 0.0
	for x in gpu: gs += x
	var sl := ""
	for k in acc: sl += "%s %.2f  " % [k, acc[k] / cnt]
	var line := "%s | res %s win %s vsync %s | fps %.0f | wall avg %.2f p99 %.2f max %.1f | >17.5ms %d/%d | gpu avg %.2f p99 %.2f max %.2f | %s| draws %d | vram %.0f MB | startup: worst %.0f ms, stalls>100ms %d" % [bench, sv.size, get_window().size, vsync, 1000.0 * w.size() / sum, sum / w.size(), _pc(w, 0.99), w[-1], over, w.size(), gs / gpu.size(), _pc(gpu, 0.99), gpu[-1], sl, dc, SpikePerf.vram_mb(), worst, stalls]
	print("PASSES ", perf.passes)
	print("ROW ", line)
	if out != "":
		var f := FileAccess.open(out, FileAccess.READ_WRITE) if FileAccess.file_exists(out) else FileAccess.open(out, FileAccess.WRITE)
		f.seek_end()
		f.store_line(line)
		f.close()
	if shot != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shot)
	get_tree().quit()
