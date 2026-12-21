extends "res://tests/run_bot_test.gd"
## GORE (gore-chaos section 2): death recipes, wounds, finishers, caps, governor, settings. Runs headless with the
## gore logic forced on (Gore.test_mode): the drawing itself is checked by eye (spike/gore_shots.tscn).


func _ready() -> void:
	Gore.test_mode = true
	super._ready()


func run() -> void:
	player = level.player
	await step(30)
	await _rest_space_test()
	await _prewarm_retire_test()
	await _recipes_test()
	await _classify_test()
	await _caps_test()
	_governor_test()
	await _settings_test()
	await _hurt_test()
	print("\n=== GORE TESTS ===")
	for rr in results:
		print(rr)
	print("%d failed" % failed)
	Gore.test_mode = false
	get_tree().quit(1 if failed > 0 else 0)


func _body(at: Vector3, kind := "jumper") -> JumperBody:
	var b := JumperBody.new()
	b.kind = kind
	level.add_child(b)
	b.global_position = at
	b.play("run", 0.0)
	return b


func _ahead(d := 4.0) -> Vector3:
	return player.global_position + Vector3(0, 0, -d)


## wounds are pinned in REST space: a mark made on the head while it runs must land on the head in the mesh
func _rest_space_test() -> void:
	var b := _body(_ahead())
	b.rotation.y = 0.7
	await step(20)
	var head_w := b.skel.global_transform * b.skel.get_bone_global_pose(b._b_head).origin
	var r := b.to_rest(head_w)
	var head_rest := b.skel.get_bone_global_rest(b._b_head).origin
	check("a wound placed at the moving head maps onto the head's rest position (< 3 cm)", r.distance_to(head_rest) < 0.03, "rest %s vs %s" % [r, head_rest])
	# a point on the chest's surface, 0.15 m in front of the chest bone
	var b_ch := b._b_chest
	var chest_w := b.skel.global_transform * (b.skel.get_bone_global_pose(b_ch) * Vector3(0, 0.1, 0.15))
	var rc := b.to_rest(chest_w)
	var want := b.skel.get_bone_global_rest(b_ch) * Vector3(0, 0.1, 0.15)
	check("a chest wound maps to the same spot on the rest chest (< 3 cm)", rc.distance_to(want) < 0.03, "%s vs %s" % [rc, want])
	# and the rest space is the MESH's space: the torso's vertices span the chest height
	var aabb := (b.parts["torso"] as MeshInstance3D).mesh.get_aabb()
	check("rest space = mesh space (chest rest point is inside the torso mesh bounds)", aabb.grow(0.05).has_point(want), "aabb %s point %s" % [aabb, want])
	b.queue_free()


func _prewarm_retire_test() -> void:
	Gore.prewarm(_ahead(3.0))
	await step(120)
	check("prewarmed cut halves are retired after the loading screen (none left lying around)", Gore.live_halves() == 0, "%d visible" % Gore.live_halves())


func _recipes_test() -> void:
	var bad := []
	for t in [0, 1, 2]:
		Game.set_brutality(t)
		for r: String in Deaths.all():
			var b := _body(_ahead(5.0))
			await step(6)
			Gore.die(b, r, Vector3(0, 0, -1), Vector3(0, 0, -14), level)
			await step(3)
			if is_instance_valid(b) and b.host != null:
				bad.append("%s/%d kept its host" % [r, t])
		await step(540)
	Game.set_brutality(1)
	check("every recipe (%d) runs in Off, Stylised and Extreme without errors" % Deaths.all().size(), bad.is_empty(), str(bad))
	check("corpses never exceed the cap (%d)" % Gore.MAX_CORPSES, Gore.peak.corpses <= Gore.MAX_CORPSES, str(Gore.peak))
	check("cut halves never exceed the cap (%d)" % Gore.MAX_HALVES, Gore.peak.halves <= Gore.MAX_HALVES, str(Gore.peak))
	check("everything is gone 4 s later except the stains (no leaks: corpses, halves, gibs, movers)",
		Gore.corpses.is_empty() and Gore.live_halves() == 0 and Gore.live_gibs() == 0 and Gore.movers.is_empty(),
		"corpses %d halves %d gibs %d movers %d" % [Gore.corpses.size(), Gore.live_halves(), Gore.live_gibs(), Gore.movers.size()])


## the death is chosen by context: weapon, weak spot, frozen, stunned, airborne, and YOUR movement for blade kills
func _classify_test() -> void:
	var cases := [
		["melee", false, {}, "sword"], ["heavy", false, {}, "sword_heavy"], ["gun", true, {}, "headshot"], ["gun", false, {}, "bodyshot"],
		["shock", false, {}, "parry"], ["reflect", false, {}, "parry"], ["blast", false, {}, "blast"], ["crush", false, {}, "crush"],
		["fall", false, {}, "fall"], ["gravity", false, {}, "gravity"], ["gun", false, {"frozen": true}, "shatter"],
		["melee", false, {"frozen": true}, "fin_frozen"], ["melee", false, {"stun": true}, "fin_parried"],
		["melee", false, {"pstate": PlayerController.State.SLIDE}, "fin_slide"], ["melee", false, {"pstate": PlayerController.State.WALLRUN}, "fin_wall"],
		["melee", false, {"pstate": PlayerController.State.DASH}, "fin_dash"], ["melee", false, {"pstate": PlayerController.State.AIR, "above": true}, "fin_air"],
		["melee", false, {"behind": true}, "fin_back"], ["gun", false, {"launched": true}, "bodyshot"], ["melee", false, {"launched": true, "nofin": true}, "slam"],
	]
	var wrong := []
	for c: Array in cases:
		var e := QueueJumper.new()
		level.add_child(e)
		e.global_position = player.global_position + Vector3(0, 0, -3)
		await step(2)
		e.dormant = false
		var o: Dictionary = c[2]
		player.state = o.get("pstate", PlayerController.State.GROUND)
		var p0 := player.global_position
		if o.get("above", false):
			player.global_position += Vector3(0, 2.0, 0)
		if o.get("frozen", false):
			e.frozen_t = 1.0
		if o.get("stun", false):
			e.st = Rusher.St.STUN
		if o.get("launched", false):
			e.launched = true
		# faces away from you (its +Z = where it looks; you are behind it) or toward you
		e.look_at(e.global_position + (Vector3(0, 0, 1) if not o.get("behind", false) else Vector3(0, 0, -1)), Vector3.UP, true)
		var info := DamageInfo.new()
		info.kind = c[0]
		info.weak = c[1]
		var was_run := Game.run_mode
		if o.get("nofin", false):
			Game.run_mode = false
		var got := Deaths._classify(e, info)
		Game.run_mode = was_run
		if got != c[3]:
			wrong.append("%s%s %s -> %s (want %s)" % [c[0], " weak" if c[1] else "", o, got, c[3]])
		player.global_position = p0
		player.state = PlayerController.State.GROUND
		e.queue_free()
	check("deaths are classified by weapon, enemy state and (for blade kills) your movement: %d cases incl. 7 finishers" % cases.size(), wrong.is_empty(), str(wrong))


## a massacre: 40 kills in 8 s, mixed recipes, Extreme. Caps hold; the oldest stains fade first (ordered).
func _caps_test() -> void:
	Game.set_brutality(2)
	Gore.reset_peak()
	var order := []
	for k in 40:
		var b := _body(_ahead(4.0 + (k % 5)) + Vector3(randf_range(-3, 3), 0, 0))
		await step(2)
		Gore.die(b, Deaths.all()[k % Deaths.all().size()], Vector3(randf_range(-0.5, 0.5), 0, -1), Vector3(0, 0, -14), level)
		await step(22)
	var p: Dictionary = Gore.peak
	check("massacre (40 kills, Extreme): gibs <= %d, decals <= %d, corpses <= %d, halves <= %d, movers <= %d" % [Gore.MAX_GIBS, Gore.MAX_DECALS, Gore.MAX_CORPSES, Gore.MAX_HALVES, Gore.MAX_MOVERS],
		p.gibs <= Gore.MAX_GIBS and p.decals <= Gore.MAX_DECALS and p.corpses <= Gore.MAX_CORPSES and p.halves <= Gore.MAX_HALVES and p.movers <= Gore.MAX_MOVERS, str(p))
	check("a long run keeps its stains (Extreme: > 60 visible after 40 kills)", Gore.live_decals() > 60, "%d" % Gore.live_decals())
	# ordered fade: the stain FADE_AHEAD slots ahead of the write head is the one fading, never a newer one
	var head := Gore._decal_i
	var fading := []
	for i in Gore.MAX_DECALS:
		var d := Gore.decals[i]
		if d.visible and Gore._born.has(d):
			var a: Array = Gore._born[d]
			if a[1] - a[0] < 2.0:
				fading.append((i - head + Gore.MAX_DECALS) % Gore.MAX_DECALS)
	check("ordered fade: only the oldest stains (just ahead of the write head) are fading", fading.all(func(x: int) -> bool: return x <= Gore.FADE_AHEAD + 1), "fading slots (distance ahead of head): %s" % str(fading))
	Game.set_brutality(1)


func _governor_test() -> void:
	Game.set_brutality(2)
	Gore.set_governor(0)
	var t0 := Gore.tier()
	Gore.set_governor(1)
	var t1 := Gore.tier()
	var a1 := Gore.amount()
	Gore.set_governor(2)
	var a2 := Gore.amount()
	Gore.set_governor(0)
	Game.set_brutality(1)
	check("governor: under load Extreme degrades FIRST (to Stylised), then amounts shrink", t0 == 2 and t1 == 1 and a2 < a1, "tiers %d->%d amounts %.2f->%.2f" % [t0, t1, a1, a2])


func _settings_test() -> void:
	Game.set_brutality(0)
	await step(540)
	var head0 := Gore._decal_i
	var h0 := Gore.live_halves()
	var b := _body(_ahead())
	await step(4)
	Gore.die(b, "sword", Vector3(0, 0, -1), Vector3.ZERO, level)
	await step(10)
	check("Brutality OFF: a kill leaves no stain and no cut", Gore._decal_i == head0 and Gore.live_halves() == h0, "stain head %d -> %d, halves %d -> %d" % [head0, Gore._decal_i, h0, Gore.live_halves()])
	var m := ArtLib.mat("jumper_body")
	check("Brutality OFF reaches the shader (gore_tier 0: no holes, cuts or soak)", float(m.get_shader_parameter("gore_tier")) == 0.0)
	Game.set_brutality(1)
	check("Brutality back to Stylised reaches the shader", float(m.get_shader_parameter("gore_tier")) == 1.0)
	# gameplay never depends on gore: the same kill gives the same result with gore off
	var res := []
	for t in [0, 2]:
		Game.set_brutality(t)
		var e := QueueJumper.new()
		level.add_child(e)
		e.global_position = _ahead(3.0)
		await step(2)
		var info := DamageInfo.new()
		info.amount = 999.0
		info.kind = "melee"
		res.append([e.take_hit(info), e.dead])
		await step(5)
	Game.set_brutality(1)
	check("gameplay does not depend on gore: a kill is a kill in Off and Extreme", res[0] == res[1] and res[0][0] == true, str(res))


## player damage: visible, but never in the way (centre clear after 0.3 s), gloves accumulate and reset, no input touched
func _hurt_test() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var h := HurtFx.new()
	layer.add_child(h)
	h.size = Vector2(1920, 1080)
	await step(3)
	player.safe_t = 0.0
	var cr0 := player.camera_rig.stagger
	var vel0 := player.velocity
	for i in 4:
		player.take_damage(12.0, player.global_position + Vector3(2, 1.6, -1))
		await step(2)
	var visible_now := h.splats.size() > 0
	var covered_early := h.centre_covered()
	await step(int(HurtFx.VISION_CLEAR_S * 120) + 2)
	check("hurt: spatter and a cracked lens appear on a hit", visible_now and h.cracks.size() > 0, "splats %d cracks %d" % [h.splats.size(), h.cracks.size()])
	check("hurt: after %.1f s nothing covers the centre of the screen" % HurtFx.VISION_CLEAR_S, not h.centre_covered(), "early %s" % covered_early)
	check("hurt: the view staggers (camera only)", player.camera_rig.stagger > 0.0 and cr0 == 0.0)
	var hv := player.combat.viewmodel as HandsView
	if hv:
		check("hurt: glove marks accumulate (4 hits -> marks, one torn)", h.glove_marks.R.size() + h.glove_marks.L.size() >= 2 and (h.glove_marks.R + h.glove_marks.L).any(func(m: Vector4) -> bool: return m.w > 0.0), str(h.glove_marks))
		level.start_run()
		await step(3)
		check("hurt: gloves are clean again at the next run", h.glove_marks.R.is_empty() and h.glove_marks.L.is_empty())
	layer.queue_free()
