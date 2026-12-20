extends Node3D
## Look at the Queue Jumper. Keys: F face, Left/Right clip, Space pause, drag mouse to orbit, wheel zoom.
## Automated sheets: -- shot=<faces|clips|path prefix> out=<dir>

const CLIPS := ["dormant", "run", "telegraph", "lunge", "recover", "flinch_front", "flinch_back", "flinch_left", "flinch_right", "launch", "stun", "death"]
var bodies: Array[JumperBody] = []
var cam := Camera3D.new()
var yaw := 0.35
var pitch := 0.05
var dist := 2.9
var ci := 1
var label := Label.new()


func _ready() -> void:
	Game.is_test = true
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_window().size = Vector2i(1920, 1080)
	get_window().move_to_center()
	get_viewport().msaa_3d = Viewport.MSAA_4X
	add_child(cam)
	cam.fov = 40
	stage()
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	if args.has("shot"):
		await _auto(args)
		get_tree().quit()
		return
	_spawn(1)
	add_child(label)
	label.position = Vector2(16, 12)
	_play()


func stage() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.05, 0.045)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.62, 0.55)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var key := SpotLight3D.new()
	key.light_color = Color(0.85, 1.0, 0.9)
	key.light_energy = 5.0
	key.shadow_bias = 0.06
	key.shadow_normal_bias = 2.0
	key.spot_range = 12
	key.spot_angle = 40
	key.shadow_enabled = true
	add_child(key)
	key.look_at_from_position(Vector3(1.6, 4.2, 3.0), Vector3(0, 1, 0))
	var back := SpotLight3D.new()
	back.light_color = Color(1.0, 0.72, 0.4)
	back.light_energy = 7.0
	back.spot_range = 12
	back.spot_angle = 45
	add_child(back)
	back.look_at_from_position(Vector3(-2.5, 2.8, -3.5), Vector3(0, 1.2, 0))
	var f := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	f.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.16, 0.22, 0.19)
	m.roughness = 0.7
	f.material_override = m
	add_child(f)


func _spawn(n: int, gap := 1.1) -> void:
	for b in bodies:
		b.queue_free()
	bodies.clear()
	for i in n:
		var b := JumperBody.new()
		add_child(b)
		b.position.x = (i - (n - 1) * 0.5) * gap
		bodies.append(b)


func _aim(target: Vector3) -> void:
	cam.look_at_from_position(target + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist, target)


func _process(_dt: float) -> void:
	if label.is_inside_tree():
		_aim(Vector3(0, 1.0, 0))


func _play() -> void:
	bodies[0].play(CLIPS[ci], 0.1, 0.0, true)
	bodies[0].bib = 1.0 if CLIPS[ci] in ["telegraph", "lunge"] else 0.0
	label.text = "Queue Jumper   face: %s (F)   clip: %s (Left/Right)   Space pause   drag to orbit, wheel to zoom" % [ArtLib.FACES[Game.jumper_face], CLIPS[ci]]


func _unhandled_input(e: InputEvent) -> void:
	if bodies.is_empty():
		return
	if e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
		yaw -= e.relative.x * 0.006
		pitch = clampf(pitch + e.relative.y * 0.005, -0.4, 1.2)
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: dist = maxf(0.6, dist * 0.92)
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN: dist = minf(8.0, dist * 1.08)
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_F:
				Game.jumper_face = (Game.jumper_face + 1) % 3
				bodies[0].set_face(Game.jumper_face)
			KEY_RIGHT: ci = (ci + 1) % CLIPS.size()
			KEY_LEFT: ci = (ci - 1 + CLIPS.size()) % CLIPS.size()
			KEY_SPACE:
				bodies[0].freeze_speed = 1.0 - bodies[0].freeze_speed
				return
			KEY_ESCAPE: get_tree().quit()
		_play()


func _snap(path: String) -> Image:
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	if path != "":
		im.save_png(path)
	return im


func _pose(b: JumperBody, c: String, frame: float) -> void:
	b.play(c, 0.0, 0.0, true)
	b.freeze_speed = 0.0
	b.anim.seek(frame / 30.0, true)


func _auto(args: Dictionary) -> void:
	var out: String = args.get("out", "/tmp")
	if args.shot == "faces":
		_spawn(3, 0.62)
		for i in 3:
			bodies[i].set_face(i)
			_pose(bodies[i], "dormant", 0)
		yaw = 0.0; pitch = 0.0; dist = 1.9
		_aim(Vector3(0, 1.68, 0))
		await _snap(out + "/faces_closed.png")
		for i in 3:
			_pose(bodies[i], "telegraph", 5)
		await _snap(out + "/faces_open.png")
		dist = 4.2
		_aim(Vector3(0, 1.0, 0))
		for i in 3:
			bodies[i].position.x = (i - 1) * 1.3
			_pose(bodies[i], ["dormant", "telegraph", "run"][i], [0, 16, 3][i])
			bodies[i].bib = 1.0 if i == 1 else 0.0
		await _snap(out + "/faces_body.png")
	else:
		# contact sheet: one row per clip, sampled along its length
		_spawn(1)
		get_window().size = Vector2i(300, 360)
		dist = 4.4; yaw = float(args.get("yaw", "0.6")); pitch = 0.06
		_aim(Vector3(0, 1.0, 0))
		var want: PackedStringArray = args.shot.split(",")
		if args.shot == "clips": want = PackedStringArray(CLIPS)
		var n := 8
		var sheet := Image.create(300 * n, 360 * want.size(), false, Image.FORMAT_RGB8)
		for r in want.size():
			var L := bodies[0].anim.get_animation(want[r]).length * 30.0
			for k in n:
				_pose(bodies[0], want[r], L * k / (n - 1.0) * 0.999)
				var im := await _snap("")
				im.convert(Image.FORMAT_RGB8)
				im.resize(300, 360)
				sheet.blit_rect(im, Rect2i(0, 0, 300, 360), Vector2i(k * 300, r * 360))
		sheet.save_png(out + "/clips.png")
