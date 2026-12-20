class_name BootLoader
extends CanvasLayer
## Staged shader/pipeline warm-up behind a loading screen (Forward+). On a machine that has never run the game,
## drawing everything for the first time in ONE frame froze for ~19 s (macOS compiles each shader on first use).
## Here every renderer feature and every material family is switched on ONE AT A TIME in a tiny off-screen world,
## one per frame, so the bar moves and no single frame carries the whole cost. `report` keeps the timing per step.

signal finished

const DARK := Color(0.027, 0.03, 0.035)
const CREAM := Color(0.93, 0.89, 0.76)
const LINES := [
	"PLEASE TAKE A SEAT.", "YOUR NUMBER WILL BE CALLED.", "THE LIGHTS ARE BEING WOKEN.",
	"DO NOT LOOK AT THE PERSON BEHIND YOU.", "THANK YOU FOR YOUR PATIENCE.", "THE USHER IS ON HIS WAY.",
]

var report: Array[Dictionary] = []     ## {name, ms (total), worst (longest single frame)}
var world: Node3D                      ## warm-up world root
var env: Environment
var _vp: SubViewport
var _bar: ColorRect
var _label: Label
var _sub: Label
var _steps: Array = []


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	var bg := ColorRect.new()
	bg.color = DARK
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 18)
	add_child(box)
	_label = Label.new()
	_label.text = LINES[0]
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 30)
	_label.add_theme_color_override("font_color", CREAM)
	box.add_child(_label)
	var track := ColorRect.new()
	track.color = Color(CREAM, 0.15)
	track.custom_minimum_size = Vector2(520, 6)
	box.add_child(track)
	_bar = ColorRect.new()
	_bar.color = CREAM
	_bar.size = Vector2(0, 6)
	track.add_child(_bar)
	_sub = Label.new()
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.add_theme_font_size_override("font_size", 15)
	_sub.add_theme_color_override("font_color", Color(CREAM, 0.5))
	_sub.text = "The first launch prepares the lights and takes longer (up to about a minute)."
	box.add_child(_sub)


func add_step(name: String, fn: Callable) -> void:
	_steps.append([name, fn])


## Runs every step, then frees the warm-up world. Callers await this.
func run() -> void:
	_make_world()
	_renderer_steps()
	var prepared := _steps
	for i in 2:
		await get_tree().process_frame          # the loading screen itself is on screen before anything heavy starts
	for i in prepared.size():
		_label.text = LINES[mini(LINES.size() - 1, i * LINES.size() / prepared.size())]
		await _do(prepared[i][0], prepared[i][1])
		_bar.size.x = 520.0 * (i + 1) / prepared.size()
	_vp.queue_free()
	finished.emit()


func _do(name: String, fn: Callable) -> void:
	var t0 := Time.get_ticks_usec()
	var worst := 0.0
	await fn.call()
	var last := t0
	var calm := 0
	for i in 12:                                # pipelines finish over the next frames: wait until two in a row are quick
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		worst = maxf(worst, ms)
		calm = calm + 1 if ms < 40.0 else 0
		if calm >= 2: break
	report.append({"name": name, "ms": (last - t0) / 1000.0, "worst": worst})


func print_report() -> void:
	var tot := 0.0
	var worst := {"worst": 0.0, "name": ""}
	for r in report:
		tot += r.ms
		if r.worst > worst.worst: worst = r
		if r.worst > 60.0:
			print("   BOOT %-26s %6.0f ms (longest frame %.0f)" % [r.name, r.ms, r.worst])
	print("BOOT total %.1f s, %d steps, longest single frame %.0f ms (%s)" % [tot / 1000.0, report.size(), worst.worst, worst.name])


# ------------------------------------------------------------------ the warm-up world

func _make_world() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(160, 90)
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	world = Node3D.new()
	_vp.add_child(world)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1, 4)
	world.add_child(cam)
	cam.current = true
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)


## Put any node in front of the warm-up camera (kept until the end: later light/shadow steps then cover it too).
func show_node(n: Node3D, scale_to := 1.0) -> void:
	world.add_child(n)
	n.position = Vector3(randf_range(-1.5, 1.5), 0.3, randf_range(-2.0, 0.5))
	n.scale = Vector3.ONE * scale_to


func show_material(m: Material, mesh: Mesh = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh if mesh else BoxMesh.new()
	mi.material_override = m
	show_node(mi, 0.6)
	return mi


func _std(setup: Callable) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	setup.call(m)
	return m


func _renderer_steps() -> void:
	## Order matters: cheapest renderer state first, then one feature per step.
	var pre: Array = []
	var s := func(n: String, f: Callable) -> void: pre.append([n, f])
	s.call("first 3D frame", func() -> void: show_material(_std(func(m: StandardMaterial3D) -> void: m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED)))
	s.call("lit surface", func() -> void: show_material(_std(func(_m: StandardMaterial3D) -> void: pass)))
	var sun := DirectionalLight3D.new()
	s.call("sun", func() -> void: world.add_child(sun))
	s.call("sun shadow", func() -> void:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.shadow_enabled = true)
	s.call("lamps", func() -> void:
		for i in 3:
			var l := OmniLight3D.new()
			l.position = Vector3(i - 1, 2, 0)
			world.add_child(l))
	var sp := SpotLight3D.new()
	s.call("usher lamp", func() -> void:
		sp.position = Vector3(0, 2, 4)
		sp.rotation_degrees.x = -15
		world.add_child(sp))
	s.call("usher lamp shadow", func() -> void: sp.shadow_enabled = true)
	s.call("emissive", func() -> void: show_material(_std(func(m: StandardMaterial3D) -> void: m.emission_enabled = true)))
	s.call("transparent", func() -> void: show_material(_std(func(m: StandardMaterial3D) -> void: m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA)))
	s.call("glow", func() -> void: env.glow_enabled = true)
	s.call("ambient occlusion", func() -> void:
		RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_VERY_LOW, true, 0.5, 2, 50, 300)
		env.ssao_enabled = true)
	s.call("volumetric fog", func() -> void:
		RenderingServer.environment_set_volumetric_fog_volume_size(96, 64)
		RenderingServer.environment_set_volumetric_fog_filter_active(true)
		env.volumetric_fog_enabled = true)
	s.call("decals", func() -> void:
		var g := GradientTexture2D.new()
		g.gradient = Gradient.new()
		var d := Decal.new()
		d.texture_albedo = g
		world.add_child(d))
	s.call("particles", func() -> void:
		var p := GPUParticles3D.new()
		p.amount = 8
		p.process_material = ParticleProcessMaterial.new()
		p.draw_pass_1 = QuadMesh.new()
		show_node(p))
	s.call("labels", func() -> void:
		var l := Label3D.new()
		l.text = "0123456789"
		show_node(l))
	_steps = pre + _steps
