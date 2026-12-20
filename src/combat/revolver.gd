class_name Revolver
extends Node
## Hitscan revolver. Usable any time (mid-air, sliding, wall-running) except
## during a melee swing's windup/active frames; weaves into melee recovery.

var combat: PlayerCombat
var _cooldown := 0.0


func tick(dt: float) -> void:
	_cooldown = maxf(0.0, _cooldown - dt)
	if _cooldown > 0.0 or not InputRouter.buffered("shoot", combat.cfg.gun_buffer):
		return
	if not combat.can_shoot():
		return
	InputRouter.consume("shoot")
	_fire()


func _fire() -> void:
	var cfg := combat.cfg
	var player := combat.player
	_cooldown = cfg.gun_cooldown
	var cam := player.camera
	var origin := cam.global_position
	var dir := -cam.global_basis.z
	if Game.run_mode:
		var a := AimAssist.pick(player, cfg.run_assist_cone, cfg.gun_range)
		if not a.is_empty():
			dir = ((a.point as Vector3) - origin).normalized()
	var space := player.get_world_3d().direct_space_state
	var mask := PlayerController.LAYER_WORLD | PlayerController.LAYER_ENEMY | PlayerController.LAYER_WEAK
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * cfg.gun_range, mask)
	q.collide_with_areas = true
	q.exclude = [player.get_rid()]
	var r := space.intersect_ray(q)
	var end := origin + dir * cfg.gun_range
	var muzzle := combat.viewmodel.muzzle_position()
	var level := player.get_parent()

	if OS.get_environment("BOT_TRACE") != "":
		print("   SHOT hit=%s at=%s" % [r.get("collider"), r.get("position")])
	combat.viewmodel.play_shot()
	player.camera_rig.kick(deg_to_rad(cfg.gun_kick_deg))
	Juice.play("shot", -6.0)
	Juice.shake(0.12)
	Fx.light_flash(level, muzzle, Color(1.0, 0.85, 0.55), 3.5, 7.0, 0.06)

	if not r.is_empty():
		end = r.position
		var col: Object = r.collider
		var target: Object = col
		var weak := false
		if col is Area3D and (col as Area3D).has_meta("owner_enemy"):
			target = (col as Area3D).get_meta("owner_enemy")
			weak = true
		if target != null and target.has_method("take_hit"):
			var dmg := cfg.gun_damage * Rules.mod("gun_dmg")
			var weave: bool = combat.weave_active()
			if weave:
				dmg *= cfg.weave_mult
			if weak:
				dmg *= cfg.weak_mult
			var info := DamageInfo.new()
			info.amount = dmg
			info.kind = "gun"
			info.weak = weak
			info.source_pos = origin
			info.direction = dir
			info.knockback = 1.5
			var killed: bool = target.take_hit(info)
			combat.hit_landed.emit("gun", weak, killed)
			Juice.hitstop_on(target, cfg.gun_hitstop * (3.0 if killed else 1.0))
			Juice.play("hit_weak" if weak else "hit", -5.0)
			Fx.burst(level, r.position, Color(1.0, 0.3, 0.3) if weak else Color(0.8, 0.6, 1.0), 10, 5.0)
			if weak:
				Juice.shake(0.2)
				Juice.flash(Color(1.0, 0.4, 0.4), 0.12)
		else:
			Fx.burst(level, r.position, Color(1.0, 0.85, 0.5), 8, 4.0, 0.25, 0.06)
			Fx.light_flash(level, r.position + (r.normal as Vector3) * 0.2, Color(1.0, 0.8, 0.5), 1.5, 4.0, 0.05)
	Fx.tracer(muzzle, end)
