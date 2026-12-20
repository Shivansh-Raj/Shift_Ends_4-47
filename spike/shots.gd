extends Node
## Screenshots of the art spike inside the real run. usage: ... res://spike/shots.tscn -- out=<dir> [grade=0|1|2] [gore=1|2] [only=name,name]
## Uses Game.is_test so nothing is written to your settings.
const SHOTS := {"start": ["vault_row", -0.5, 9.0], "chairs": ["vault_row", -2.0, 9.0], "near": ["vault_row", -8.0, 3.0], "ambush": ["ambush_lane", -2.0, 6.0], "pit": ["wallrun_pit", -4.0, 6.0], "shutter": ["shutter_row", -8.0, 6.0], "wet": ["wet_shutters", -2.0, 2.2], "reach": ["vault_row", -3.0, 0.35]}
var out := "/tmp"
var level: RunLevel
var view: PixelView

func _ready() -> void:
	Game.is_test = true
	Game.dev = true
	var only := []
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		match kv[0]:
			"out": out = kv[1]
			"grade": Game.grade = int(kv[1])
			"gore": Game.brutality = int(kv[1])
			"face": Game.jumper_face = int(kv[1])
			"only": only = Array(kv[1].split(","))
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_window().size = Vector2i(1920, 1080)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	while not main.get("ready_to_play"): await get_tree().process_frame
	view = main.get("view")
	level = view.level
	InputRouter.sim = true
	for n: String in SHOTS:
		if not only.is_empty() and not n in only: continue
		await _at(SHOTS[n])
		await _save(n)
	if only.is_empty() or "inverted" in only: await _inverted()
	if only.is_empty() or "jumper" in only: await _jumper()
	if only.is_empty() or "gore" in only: await _gore()
	get_tree().quit()

func _at(s: Array) -> void:
	level.force_sequence([[s[0], 1.0]])
	level.start_run()
	for i in 3: await get_tree().physics_frame
	level.player.teleport(Vector3(0, 0.05, -30.0 + s[1]), 0.0, 0.0)
	level.pursuer.dev_pin = s[2]
	for i in (260 if s[2] < 1.5 else 90): await get_tree().physics_frame

func _inverted() -> void:
	level.force_sequence([["rewrite_hall", 1.0], ["ambush_lane", 1.0], ["vault_row", -1.0]])
	level.start_run()
	for i in 3: await get_tree().physics_frame
	level.pursuer.dev_pin = 5.0
	var g: RuleGlyph = get_tree().get_nodes_in_group("glyph")[0]
	level.player.teleport(Vector3(1.4, 0.05, g.global_position.z + 6.0), 0.0, 0.0)
	InputRouter.sim_hold("move_forward", true)
	for i in 30: await get_tree().physics_frame
	g.strike()
	for i in 24: await get_tree().physics_frame
	await _save("inv_roll")
	for i in 200: await get_tree().physics_frame
	await _save("inv_ceiling")
	for i in 150: await get_tree().physics_frame
	await _save("inv_next")
	InputRouter.sim_hold("move_forward", false)


func _save(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/cp_%s.png" % [out, n])
	print("saved ", n)

func _spawn(z: float, x := 0.0) -> QueueJumper:
	var e := QueueJumper.new()
	e.trigger_dist = 0.1
	level.add_child(e)
	e.global_position = Vector3(x, 0.05, level.player.global_position.z - z)
	return e

func _jumper() -> void:
	await _at(["vault_row", 27.0, 9.0])
	for q in get_tree().get_nodes_in_group("enemy"): q.queue_free()
	var e := _spawn(12.0)
	e.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().create_timer(2.0).timeout
	for d in [12.0, 6.0, 2.6]:
		e.global_position.z = level.player.global_position.z - d
		e.body.play("telegraph", 0.0, 0.0, true); e.body.anim.seek(0.5, true); e.body.bib = 1.0; e.body.freeze_speed = 0.0
		e.body.process_mode = Node.PROCESS_MODE_ALWAYS; e.body.host = null
		for i in 8: await get_tree().process_frame
		await _save("tell_%dm" % int(d))
	e.queue_free()

func _gore() -> void:
	for k in ["melee", "heavy", "blast", "ice"]:
		await _at(["vault_row", 27.0, 9.0])
		for q in get_tree().get_nodes_in_group("enemy"): q.queue_free()
		var e := _spawn(3.6)
		for i in 20: await get_tree().physics_frame
		if k == "ice": e.apply_freeze(3.0)
		for i in (40 if k == "ice" else 2): await get_tree().physics_frame
		if k == "ice": await _save("frozen"); e.clear_frozen()
		var info := DamageInfo.new()
		info.amount = 500.0; info.kind = "melee" if k == "ice" else k; info.direction = Vector3(0.3, 0, -1).normalized(); info.heavy = k != "melee"
		if k == "melee": level.player.combat.viewmodel.play_melee(0, 0.05, 0.09, 0.17)
		e.take_hit(info)
		for i in 18: await get_tree().physics_frame
		await _save("kill_" + k)
		if k == "heavy":
			for i in 60: await get_tree().physics_frame
			await _save("after")
