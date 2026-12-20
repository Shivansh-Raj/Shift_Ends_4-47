extends Node
## Screenshots of combat/viewmodel states. usage: Godot --path . res://tests/shoot_combat.tscn -- <out_dir>

var out := "/tmp"
var player: PlayerController


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("saved ", name)


func _ready() -> void:
	Game.is_test = true
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	player = get_tree().get_first_node_in_group("player")
	InputRouter.sim = true
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is DummyShooter:
			(e as DummyShooter).enabled = false
	player.teleport(Vector3(0, 0.05, 8), 0.0, -3.0)
	await frames(60)
	await shot("c01_idle")

	var d := get_tree().get_nodes_in_group("enemy")[0] as TrainingDummy
	d.global_position = Vector3(0, 0, 6.0)
	d.max_hp = 1000.0
	d.hp = 1000.0
	await frames(20)
	for i in 3:
		InputRouter.sim_press("attack")
		InputRouter.sim_release("attack")
		await frames(9)
		await shot("c0%d_swing%d" % [2 + i, i + 1])
		await frames(25)
	await frames(60)
	InputRouter.sim_press("parry")
	await frames(10)
	await shot("c05_parry")
	await frames(80)
	InputRouter.sim_press("shoot")
	await frames(2)
	await shot("c06_shot")
	await frames(80)
	d.global_position = Vector3(0, 0, 6.0)
	InputRouter.sim_hold("attack", true)
	await frames(int(0.38 * 120) + 22)
	await shot("c07_launcher")
	InputRouter.sim_hold("attack", false)
	await frames(60)
	get_tree().quit()
