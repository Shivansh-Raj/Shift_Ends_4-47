class_name Powers
extends Node
## Freeze (Q) and Ignite (E).  FREEZE stops a target (and its neighbours) cold and makes it brittle.
## IGNITE sets a target burning - but igniting a FROZEN target DETONATES it: a big blast that
## launches and damages everything around it and chain-detonates other frozen enemies.
## Freeze -> Ignite is the showpiece combo.  Ignite then Freeze just puts the fire out.

signal power_used(kind: String)

var combat: PlayerCombat
var freeze_cd := 0.0
var ignite_cd := 0.0


func tick(dt: float) -> void:
	freeze_cd = maxf(0.0, freeze_cd - dt)
	ignite_cd = maxf(0.0, ignite_cd - dt)
	var cfg := combat.cfg
	if Rules.mod("powers_on") < 0.5:
		return
	if freeze_cd <= 0.0 and InputRouter.buffered("freeze", cfg.power_buffer) and combat.can_shoot():
		InputRouter.consume("freeze")
		_cast("freeze")
	elif ignite_cd <= 0.0 and InputRouter.buffered("ignite", cfg.power_buffer) and combat.can_shoot():
		InputRouter.consume("ignite")
		_cast("ignite")


func freeze_frac() -> float:
	return 1.0 - freeze_cd / maxf(0.01, combat.cfg.freeze_cooldown)


func ignite_frac() -> float:
	return 1.0 - ignite_cd / maxf(0.01, combat.cfg.ignite_cooldown)


## Best target: nearest to the crosshair inside the assist cone with clear line of sight,
## falling back to whatever the ray hits.
func cfg_cd(kind: String) -> float:
	var cfg := combat.cfg
	return cfg.freeze_cooldown * Rules.mod("freeze_cd_mult") if kind == "freeze" else cfg.ignite_cooldown * Rules.mod("ignite_cd_mult")


func _pick_target() -> Dictionary:
	var cfg := combat.cfg
	var cam := combat.player.camera
	var eye := cam.global_position
	var look := -cam.global_basis.z
	var space := combat.player.get_world_3d().direct_space_state
	var best: TrainingDummy = null
	var assist := cfg.power_assist + 0.04
	if Game.run_mode:
		assist = deg_to_rad(cfg.run_assist_cone)
	var best_dot := cos(assist)
	for g in get_tree().get_nodes_in_group("glyph"):
		if (g as RuleGlyph).resolved:
			continue
		var gp := (g as Node3D).global_position
		if (gp - eye).length() < cfg.power_range and look.dot((gp - eye).normalized()) > best_dot:
			return {"glyph": g, "target": null, "point": gp}
	for e in get_tree().get_nodes_in_group("enemy"):
		if not (e is TrainingDummy) or e.dead:
			continue
		var p: Vector3 = e.aim_point()
		var to := p - eye
		if to.length() > cfg.power_range:
			continue
		var d := look.dot(to.normalized())
		if d < best_dot:
			continue
		var q := PhysicsRayQueryParameters3D.create(eye, p, PlayerController.LAYER_WORLD)
		q.exclude = [combat.player.get_rid()]
		if not space.intersect_ray(q).is_empty():
			continue
		best_dot = d
		best = e
	var end := eye + look * cfg.power_range
	if best:
		return {"target": best, "point": best.aim_point()}
	var q2 := PhysicsRayQueryParameters3D.create(eye, end, PlayerController.LAYER_WORLD | PlayerController.LAYER_ENEMY)
	q2.exclude = [combat.player.get_rid()]
	var r := space.intersect_ray(q2)
	if not r.is_empty():
		end = r.position
		if r.collider is TrainingDummy:
			return {"target": r.collider, "point": end}
	return {"target": null, "point": end}


func _cast(kind: String) -> void:
	var cfg := combat.cfg
	var player := combat.player
	var pick := _pick_target()
	if pick.has("glyph"):
		var gl: RuleGlyph = pick.glyph
		combat.viewmodel.play_shot()
		Fx.tracer(combat.viewmodel.muzzle_position(), gl.global_position)
		Juice.play(kind, -4.0)
		if kind == "freeze":
			freeze_cd = cfg_cd("freeze")
		else:
			ignite_cd = cfg_cd("ignite")
		power_used.emit(kind)
		gl.strike()
		return
	var target: TrainingDummy = pick.target
	var point: Vector3 = pick.point
	var level := player.get_parent()
	var muzzle := combat.viewmodel.muzzle_position()
	var col := Color(0.4, 0.9, 1.0) if kind == "freeze" else Color(1.0, 0.5, 0.15)

	if kind == "freeze":
		freeze_cd = cfg.freeze_cooldown * Rules.mod("freeze_cd_mult")
	else:
		ignite_cd = cfg.ignite_cooldown * Rules.mod("ignite_cd_mult")
	combat.viewmodel.play_power(kind)
	player.camera_rig.kick(deg_to_rad(1.0))
	Juice.play(kind, -4.0)
	Fx.tracer(muzzle, point)
	Fx.light_flash(level, muzzle, col, 3.0, 7.0, 0.08)
	power_used.emit(kind)

	if target == null:
		Fx.burst(level, point, col, 8, 4.0, 0.3, 0.07)
		return
	if kind == "freeze":
		_freeze_at(target, point)
	elif target.is_frozen():
		detonate(target, player.global_position)
	else:
		target.apply_ignite(cfg.burn_time, cfg.burn_dps)
		Fx.burst(level, point, col, 14, 4.0, 0.4, 0.09)
		combat.hit_landed.emit("ignite", false, false)
		Juice.shake(0.1)


func _freeze_at(target: TrainingDummy, point: Vector3) -> void:
	var cfg := combat.cfg
	var level := combat.player.get_parent()
	var n := 0
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is TrainingDummy and not e.dead and (e == target or (e as Node3D).global_position.distance_to(target.global_position) <= cfg.freeze_radius):
			e.apply_freeze(cfg.freeze_time)
			Fx.burst(level, e.aim_point(), Color(0.6, 0.95, 1.0), 14, 3.0, 0.5, 0.09)
			n += 1
	Fx.light_flash(level, point, Color(0.5, 0.9, 1.0), 3.0, 6.0, 0.1)
	Juice.flash(Color(0.5, 0.9, 1.0), 0.14)
	Juice.shake(0.12)
	combat.hit_landed.emit("freeze", false, false)


## Blast centred on a frozen target. Chains into other frozen enemies in range.
func detonate(origin_target: TrainingDummy, from_pos: Vector3) -> void:
	var cfg := combat.cfg
	var level := combat.player.get_parent()
	var center := origin_target.aim_point()
	var queue: Array[TrainingDummy] = [origin_target]
	var done: Array[TrainingDummy] = []
	var kills := 0
	var hits := 0
	while not queue.is_empty():
		var src: TrainingDummy = queue.pop_front()
		if done.has(src):
			continue
		done.append(src)
		var c := src.aim_point()
		src.clear_frozen()
		Fx.burst(level, c, Color(1.0, 0.6, 0.2), 28, 9.0, 0.6, 0.16)
		Fx.light_flash(level, c, Color(1.0, 0.6, 0.2), 6.0, cfg.detonate_radius * 2.0, 0.18)
		for e in get_tree().get_nodes_in_group("enemy"):
			if not (e is TrainingDummy) or e.dead:
				continue
			if e == src:
				continue
			var d := (e as TrainingDummy).aim_point().distance_to(c)
			if d > cfg.detonate_radius:
				continue
			if e.is_frozen() and not done.has(e) and not queue.has(e):
				queue.append(e)
				continue    # it will blast on its own turn (chain)
			if done.has(e):
				continue
			var info := DamageInfo.new()
			var fall := lerpf(1.0, 0.4, clampf(d / cfg.detonate_radius, 0.0, 1.0))
			info.amount = cfg.detonate_damage * fall
			info.kind = "blast"
			info.source_pos = c
			info.direction = ((e as Node3D).global_position - c) * Vector3(1, 0, 1)
			info.knockback = cfg.detonate_knockback * fall
			info.launch = cfg.detonate_launch * fall
			info.heavy = true
			hits += 1
			if e.take_hit(info):
				kills += 1
		# the frozen source itself takes the centre of the blast too
		var si := DamageInfo.new()
		si.amount = cfg.detonate_damage
		si.kind = "blast"
		si.source_pos = c
		si.direction = (src.global_position - from_pos) * Vector3(1, 0, 1)
		si.knockback = cfg.detonate_knockback
		si.launch = cfg.detonate_launch
		si.heavy = true
		hits += 1
		if src.take_hit(si):
			kills += 1
	Juice.play("detonate", -1.0)
	Juice.shake(0.7)
	Juice.hitstop(cfg.detonate_hitstop)
	Juice.flash(Color(1.0, 0.7, 0.3), 0.4)
	Juice.pulse(0.6, 0.02)
	combat.hit_landed.emit("detonate", false, kills > 0)
	combat.detonated.emit(done.size(), kills)
