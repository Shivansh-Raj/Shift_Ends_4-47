extends Node
## Captures screenshots of the running (windowed) game for visual review.
## usage: Godot --path . res://tests/shoot.tscn -- <out_dir>
const SHOTS := [
	["01_start", Vector3(0, 0.05, 8), 0.0, 0.0],
	["02_ramp_platforms", Vector3(0, 0.05, 4), -25.0, 8.0],
	["03_jump_course", Vector3(0, 0.05, -12), 15.0, 12.0],
	["04_gaps", Vector3(0, 0.05, -41), 0.0, -4.0],
	["05_tunnel_mouth", Vector3(0, -2.45, -100), 0.0, -2.0],
	["06_tunnel_inside", Vector3(0, -2.45, -106), 0.0, 0.0],
	["07_wallrun_corridor", Vector3(0, 0.05, -130), 0.0, 6.0],
	["08_goal", Vector3(0, 0.05, -150.5), 180.0, 0.0],
]

func _ready() -> void:
	Game.is_test = true
	var out := "/tmp"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	print("main added")
	await get_tree().create_timer(1.0).timeout
	print("timer done")
	var player: PlayerController = get_tree().get_first_node_in_group("player")
	InputRouter.sim = true
	for s in SHOTS:
		player.teleport(s[1], s[2], s[3])
		for i in 45:
			await get_tree().physics_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/%s.png" % [out, s[0]])
		var raw: Image = main.get("view").viewport.get_texture().get_image()
		raw.save_png("%s/%s_raw.png" % [out, s[0]])
		print("saved ", s[0], " ", img.get_size(), " raw ", raw.get_size(), " cam=", player.camera.current, " pos=", player.camera.global_position)
	# action shot: mid wall-run
	InputRouter.sim_reset()
	player.teleport(Vector3(0, 0.05, -129), 0.0, 0.0)
	for i in 40:
		await get_tree().physics_frame
	InputRouter.sim_hold("move_forward", true)
	for i in 25:
		await get_tree().physics_frame
	InputRouter.sim_press("jump")
	InputRouter.sim_hold("move_left", true)
	for i in 60:
		await get_tree().physics_frame
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/09_wallrun_action.png" % out)
	print("wallrun state: ", player.state)
	InputRouter.sim_reset()
	# action shot: slide
	player.teleport(Vector3(0, 0.05, 8), 0.0, 0.0)
	for i in 40:
		await get_tree().physics_frame
	InputRouter.sim_hold("move_forward", true)
	for i in 90:
		await get_tree().physics_frame
	InputRouter.sim_press("slide")
	for i in 20:
		await get_tree().physics_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/10_slide_action.png" % out)
	get_tree().quit()
