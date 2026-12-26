extends Node3D
## 2026-12-26: the runner's people in the office cast's faces (CastHead). Screenshot: -- out=<dir>
var out := "user://cast_bodies"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.05, 0.06, 0.05)
	env.environment.ambient_light_color = Color(0.5, 0.5, 0.45)
	env.environment.ambient_light_energy = 0.6
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	add_child(sun)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.55, 4.2)
	cam.look_at_from_position(cam.position, Vector3(0, 1.3, 0))
	add_child(cam)
	var specs := [["jumper", "run", "manager"], ["jumper", "telegraph", "tired"], ["whistle", "blow", ""], ["jumper", "lunge", "familiar"], ["jumper", "dormant", "silent"]]
	for i in specs.size():
		var b := JumperBody.new()
		b.kind = specs[i][0]
		add_child(b)
		b.position = Vector3(-2.4 + i * 1.2, 0, 0)
		b.rotation.y = 0.0
		if specs[i][2] != "":
			b.use_cast(specs[i][2])
		b.play(specs[i][1], 0.0)
		b.set("_clip_t", 0.4)
	for i in 40:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out + "/cast_bodies.png")
	cam.position = Vector3(-2.4, 1.75, 1.1)
	cam.look_at_from_position(cam.position, Vector3(-2.4, 1.72, 0))
	for i in 5:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out + "/cast_close.png")
	get_tree().quit()
