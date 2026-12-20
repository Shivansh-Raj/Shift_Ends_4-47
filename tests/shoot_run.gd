extends Node
## Screenshots of Run Mode chunks (windowed). usage: Godot --path . res://tests/shoot_run.tscn -- <out_dir>
## Each shot: [name, chunk id, local z to stand at, gap pin, speed assist]

const SHOTS := [
	["01_start", "start", -3.0, 0.0],
	["02_vault_row", "vault_row", -2.0, 9.0],
	["03_shutter_row_far", "shutter_row", -1.0, 9.0],
	["04_shutter_row_mid", "shutter_row", -14.0, 5.0],
	["05_wallrun_pit", "wallrun_pit", -4.0, 5.0],
	["06_double_gap", "double_gap", -3.0, 2.5],
	["07_ambush_lane", "ambush_lane", -2.0, 5.0],
	["08_wet_shutters", "wet_shutters", -2.0, 2.5],
	["09_usher_close", "vault_row", -2.0, 1.0],
	["10_window_far", "vault_row", -14.0, 9.0],
	["11_window_close", "vault_row", -14.0, 2.0],
	["12_reach", "vault_row", -2.0, 1.0],
	["13_wet_sheen_close", "wet_shutters", -3.0, 1.8],
	["15_crawler_drop", "crawler_drop", -2.0, 9.0],
	["16_whistle_line", "whistle_line", -4.0, 9.0],
	["17_bell_lane", "bell_lane", -2.0, 9.0],
	["18_mattress_gap", "mattress_gap", -2.0, 9.0],
]

func _ready() -> void:
	Game.is_test = true
	Game.dev = true
	var out := "/tmp"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	var level: RunLevel = main.get("view").level
	var player := level.player
	InputRouter.sim = true
	for s in SHOTS:
		var seq := [[s[1], 1.0]] if s[1] != "start" else [["vault_row", 1.0]]
		level.force_sequence([[s[1], 1.0]] if s[1] != "start" else [["vault_row", 1.0]])
		level.start_run()
		await get_tree().physics_frame
		await get_tree().physics_frame
		# chunk index: start chunk is first, then the forced one at z0=-30
		var z0 := 0.0 if s[1] == "start" else -30.0
		player.teleport(Vector3(0, 0.05, z0 + s[2]), 0.0, 0.0)
		level.pursuer.dev_pin = s[3]
		for i in (50 if s[3] >= 5.0 or s[3] == 0.0 else 200):
			await get_tree().physics_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, s[0]])
		var raw: Image = main.get("view").viewport.get_texture().get_image()
		raw.save_png("%s/%s_raw.png" % [out, s[0]])
		print("saved ", s[0], " glare=%.2f gap=%.2f active=%s" % [Juice.glare, level.pursuer.gap, level.pursuer.active])
	# SEATED scene
	level.force_sequence([["vault_row", 1.0]])
	level.start_run()
	await get_tree().physics_frame
	player.teleport(Vector3(0, 0.05, -33.0), 0.0, 0.0)
	level.pursuer.dev_pin = 0.0
	level.pursuer.change(-30.0, "test")
	for i in 240:
		await get_tree().physics_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/14_seated.png" % out)
	print("saved 14_seated")
	get_tree().quit()
