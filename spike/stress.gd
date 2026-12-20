extends Node
## Tries to make the GPU hang: rebuilds the run, kills things and fires every effect, over and over.
## usage: ... res://spike/stress.tscn -- secs=120 [off=ssao,fog,spotshadow,sunshadow,glow,gore,decals,motes,hands,ceiling,lamps] [grade=1] [period=1.2]
var off := []
var secs := 120.0
var period := 1.2

func _ready() -> void:
	Game.is_test = true
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		match kv[0]:
			"secs": secs = float(kv[1])
			"off": off = Array(kv[1].split(","))
			"grade": Game.grade = int(kv[1])
			"gore": Game.brutality = int(kv[1])
			"period": period = float(kv[1])
	if "art" in off: Game.new_art = false
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_window().size = Vector2i(1920, 1080)
	SpikeLook.debug_off = off
	if "kit" in off: PlaceholderArt.debug_old = true
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	while not main.get("ready_to_play"): await get_tree().process_frame
	var level: RunLevel = main.get("view").level
	InputRouter.sim = true
	var L := level.look
	if L == null: off = ["art", "rebuild"] if "rebuild" in off else ["art"]
	var vp: SubViewport = main.get("view").viewport
	if "atlas1k" in off: vp.positional_shadow_atlas_size = 1024
	if "atlas16" in off: vp.positional_shadow_atlas_16_bits = not vp.positional_shadow_atlas_16_bits
	if "quad1" in off: vp.set_positional_shadow_atlas_quadrant_subdiv(0, Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1)
	if "hardshadow" in off: RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
	if "harddir" in off: RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
	if "range" in off: level.usher._spot.spot_range = 30.0
	if "hold" in off: level.usher.set_process(false)
	if "ssao" in off: L.env.ssao_enabled = false
	if "fog" in off: L.env.volumetric_fog_enabled = false
	if "glow" in off: L.env.glow_enabled = false
	if "spotshadow" in off: level.usher._spot.shadow_enabled = false
	if "sunshadow" in off: level._sun.shadow_enabled = false
	if "motes" in off: L._motes.queue_free(); L.set_process(false)
	if "lamps" in off:
		L.set_process(false)
		for o in L.lamps: o.visible = false
	if "hands" in off: level.player.combat.viewmodel.visible = false
	if "reach" in off and L: L.arm.queue_free()
	if "gore" in off and Gore.active(): Gore.root.queue_free(); Gore.root = null
	var ids := ChunkLib.IDS
	var t0 := Time.get_ticks_msec()
	var n := 0
	var worst := 0.0
	var last := Time.get_ticks_usec()
	var next := 0.0
	var frames := 0
	while Time.get_ticks_msec() - t0 < secs * 1000.0:
		await get_tree().process_frame
		frames += 1
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
		var t := (Time.get_ticks_msec() - t0) / 1000.0
		if t > next:
			next = t + period
			n += 1
			if not "rebuild" in off: level.force_sequence([["rewrite_hall", 1.0], [ids[n % 5], 1.0]] if n % 3 == 0 else [[ids[n % ids.size()], 1.0 if n % 2 else -1.0]])
			if not "rebuild" in off: level.start_run()
			level.pursuer.dev_pin = [9.0, 5.0, 2.0, 0.6][n % 4]
			level.player.teleport(Vector3(0, 0.05, -40.0), 0.0, 0.0)
			if n % 3 == 0:
				_flip(level)
			for i in (0 if "enemies" in off else 3):
				var e := QueueJumper.new()
				level.add_child(e)
				e.global_position = Vector3(i * 1.5 - 1.5, 0.05, -44.0)
				_kill(e, ["melee", "heavy", "blast"][(n + i) % 3], n % 3 == 0)
			print("STRESS iter %d t=%.1f" % [n, t])
	print("STRESS OK iterations %d frames %d worst %.0f ms off=%s vram %.0f" % [n, frames, worst, off, SpikePerf.vram_mb()])
	get_tree().quit()

func _flip(level: RunLevel) -> void:
	await get_tree().create_timer(0.1).timeout
	for g in get_tree().get_nodes_in_group("glyph"):
		g.armed = true
		g.strike()


func _kill(e: QueueJumper, kind: String, ice: bool) -> void:
	await get_tree().create_timer(0.35).timeout
	if not is_instance_valid(e) or e.dead: return
	if ice:
		e.apply_freeze(3.0)
		await get_tree().create_timer(0.3).timeout
		if not is_instance_valid(e) or e.dead: return
		e.clear_frozen()
	var info := DamageInfo.new()
	info.amount = 500.0; info.kind = kind; info.heavy = true; info.direction = Vector3(0, 0, -1)
	e.take_hit(info)
