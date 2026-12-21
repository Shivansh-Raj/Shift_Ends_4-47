extends Node
## Screenshots of every death recipe and of the wound states, in the real corridor with the real look.
## usage: ... res://spike/gore_shots.tscn -- out=build/gore_shots gore=1 [only=sword,fin_slide] [grade=1]
## For each recipe: a Queue Jumper runs at you, takes two hits (wounds), then dies by the recipe. Two frames: +0.12 s, +0.6 s.
var A := {"out": "build/gore_shots", "gore": "1", "only": "", "grade": "1", "kind": "jumper"}
var level: RunLevel

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		A[kv[0]] = kv[1] if kv.size() > 1 else ""
	Game.is_test = true
	Game.grade = int(A.grade)
	Game.set_brutality(int(A.gore))
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_window().size = Vector2i(1920, 1080)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	while not main.get("ready_to_play"): await get_tree().process_frame
	level = main.get("view").level
	InputRouter.sim = true
	level.pursuer.dev_pin = 6.0
	level.player.set_physics_process(false)
	level.player.combat.viewmodel.visible = A.get("hands", "0") == "1"
	if A.get("hands", "0") != "1":
		level.player.camera.fov = float(A.get("fov", "34"))       # a closer look for judging; in play the FOV is unchanged
	for e in get_tree().get_nodes_in_group("enemy"):
		(e as Node).queue_free()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + A.out))
	var list: Array = Deaths.all() if A.only == "" else ([] if A.only == "-" else Array(A.only.split(",")))
	var tier: String = ["off", "stylised", "extreme"][int(A.gore)]
	await _wounds_sheet(tier)
	for r: String in list:
		await _one(r, tier)
	print("GORE SHOTS done: %d recipes, tier %s" % [list.size(), tier])
	get_tree().quit()


func _cam() -> Camera3D:
	return level.player.camera


func _fresh_body(dist: float, x := 0.0) -> JumperBody:
	var b := JumperBody.new()
	b.kind = A.kind
	level.add_child(b)
	var cam := _cam()
	var f := -cam.global_basis.z
	f.y = 0.0
	b.global_position = level.player.global_position + f.normalized() * dist + cam.global_basis.x * x
	b.look_at(level.player.global_position, Vector3.UP, true)
	b.play("run", 0.0)
	return b


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://%s/%s.png" % [A.out, name])


func _wounds_sheet(tier: String) -> void:
	# four bodies with 0..3 extra hits each, the last with a cracked mask: wound states that persist
	var bs: Array[JumperBody] = []
	for i in 4:
		bs.append(_fresh_body(3.0, -1.35 + i * 0.9))
	await get_tree().create_timer(0.4).timeout
	var cam := _cam()
	for i in 4:
		var b := bs[i]
		for k in i:
			var info := DamageInfo.new()
			info.kind = ["melee", "gun", "heavy"][k % 3]
			info.heavy = k == 2
			Gore.hit(b.global_position + Vector3.UP * (1.0 + 0.2 * k), (b.global_position - cam.global_position).normalized(), info.heavy, b, info)
		if i == 3:
			var info2 := DamageInfo.new()
			info2.kind = "gun"
			info2.weak = true
			Gore.hit(b.global_position + Vector3.UP * 1.8, (b.global_position - cam.global_position).normalized(), false, b, info2)
	await get_tree().create_timer(0.5).timeout
	for b in bs:
		b.anim.pause()
	await _shot("wounds_%s" % tier)
	for b in bs:
		b.queue_free()


func _one(r: String, tier: String) -> void:
	Gore.reset_peak()
	var b := _fresh_body(2.7)
	await get_tree().create_timer(0.35).timeout
	var cam := _cam()
	var d := (b.global_position - cam.global_position)
	d.y = 0.0
	d = d.normalized()
	for k in 2:
		var info := DamageInfo.new()
		info.kind = "melee"
		Gore.hit(b.global_position + Vector3.UP * (0.9 + 0.3 * k), d, false, b, info)
	await get_tree().create_timer(0.1).timeout
	var carry := Vector3(0, 0, -6.0)
	Gore.die(b, r, d, carry, level)
	await get_tree().create_timer(0.12).timeout
	await _shot("%s_%s_a" % [tier, r])
	await get_tree().create_timer(0.48).timeout
	await _shot("%s_%s_b" % [tier, r])
	print("GORE %s %s peak %s" % [tier, r, Gore.peak])
	await get_tree().create_timer(1.2).timeout
