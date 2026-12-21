class_name TrainingDummy
extends CharacterBody3D
## Hit-reaction test target (also the base for early enemies). Implements the
## shared target interface used by all attacks:
##   take_hit(info: DamageInfo) -> bool   (true if this hit killed it)
##   aim_point() -> Vector3
## Has a clearly marked WEAK SPOT (red head). Respawns so you can keep practicing.

signal died

@export var max_hp := 100.0
@export var respawn_time := 1.6
@export var immobile := false           ## turrets etc.: no gravity/knockback
@export var launch_gravity_scale := 0.5 ## floaty hang time while launched (air-combo window)
@export var juggle_pop := 3.5           ## each hit while airborne re-pops the target up to this speed
@export var body_color := Color(0.42, 0.36, 0.55)
@export var respawns := true            ## training dummies respawn; real enemies are freed on death

var hp := 100.0
var dead := false
var launched := false
var frozen_t := 0.0
var burn_t := 0.0
var _burn_acc := 0.0
var _burn_dps := 9.0
var _status_vis := false
var _home := Vector3.ZERO
var _flash := 0.0
var surface_gravity := Vector3.ZERO   ## Run Mode: the gravity of the CHUNK this enemy lives in (a ceiling chunk pulls it up even while the player is still on the floor)
var _hit_freeze := 0.0         ## enemy-local hit-stop: this enemy alone holds still for a beat
var _body_mat: StandardMaterial3D
var _head_mat: StandardMaterial3D
var _hp_label: Label3D
var _head_area: Area3D
var _col: CollisionShape3D


func _ready() -> void:
	collision_layer = PlayerController.LAYER_ENEMY
	collision_mask = PlayerController.LAYER_WORLD
	add_to_group("enemy")
	_home = global_position
	hp = max_hp

	_col = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.5          # head (weak spot) sits ABOVE the body shape so shots can reach it
	_col.shape = cap
	_col.position = Vector3(0, 0.75, 0)
	add_child(_col)

	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = body_color
	_body_mat.emission_enabled = true
	_body_mat.emission = Color.BLACK
	var body := MeshInstance3D.new()
	var bm := CapsuleMesh.new()
	bm.radius = 0.4
	bm.height = 1.5
	body.mesh = bm
	body.material_override = _body_mat
	body.position = Vector3(0, 0.8, 0)
	add_child(body)

	# weak spot: glowing red head, separate hit area (layer WEAK)
	_head_mat = StandardMaterial3D.new()
	_head_mat.albedo_color = Color(1.0, 0.2, 0.25)
	_head_mat.emission_enabled = true
	_head_mat.emission = Color(1.0, 0.15, 0.2)
	_head_mat.emission_energy_multiplier = 1.5
	var head := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.22
	hm.height = 0.44
	head.mesh = hm
	head.material_override = _head_mat
	head.position = Vector3(0, 1.82, 0)
	add_child(head)
	_head_area = Area3D.new()
	_head_area.collision_layer = PlayerController.LAYER_WEAK
	_head_area.collision_mask = 0
	_head_area.set_meta("owner_enemy", self)
	var hs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 0.32
	hs.shape = sp
	_head_area.add_child(hs)
	_head_area.position = Vector3(0, 1.82, 0)
	add_child(_head_area)

	_hp_label = Label3D.new()
	_hp_label.font_size = 48
	_hp_label.pixel_size = 0.006
	_hp_label.position = Vector3(0, 2.35, 0)
	_hp_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hp_label.no_depth_test = true
	_hp_label.shaded = false
	_hp_label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	add_child(_hp_label)
	_update_label()


func grav_dir() -> Vector3:
	return surface_gravity if surface_gravity != Vector3.ZERO else Game.gravity_dir


func aim_point() -> Vector3:
	return global_position - grav_dir() * 1.0


func weak_point() -> Vector3:
	return _head_area.global_position if _head_area else aim_point()


func local_hitstop(d: float) -> void:
	_hit_freeze = maxf(_hit_freeze, minf(d, 0.2))


func take_hit(info: DamageInfo) -> bool:
	if dead:
		return false
	last_info = info
	info.amount *= _hit_mult(info) * Rules.mod("dmg_to_enemy")
	if frozen_t > 0.0:
		info.amount *= 1.25
	hp -= info.amount
	_flash = 0.09
	_popup(info)
	if not immobile:
		var up := -grav_dir()
		var push := info.direction - up * info.direction.dot(up)
		velocity += push.normalized() * info.knockback if push.length() > 0.01 else Vector3.ZERO
		var vu := velocity.dot(up)
		if info.launch > 0.0:
			velocity += up * (maxf(vu, info.launch) - vu)
			launched = true
		elif launched or not is_on_floor():
			velocity += up * (maxf(vu, juggle_pop) - vu)   # juggle: keep them airborne on follow-up hits
	_update_label()
	if hp <= 0.0:
		_die()
		return true
	return false


## true = this enemy draws its own death (no placeholder burst/ring)
func _own_death() -> bool:
	return false


## gore-chaos: the killing hit, and the death it was drawn with (Deaths.classify; looks only, never gameplay)
var last_info: DamageInfo
var death_cause := ""


func cause() -> String:
	if death_cause == "":
		death_cause = Deaths.classify(self, last_info)
	return death_cause


## a death by the WORLD: "crush" (shutter), "fall" (pit), "gravity" (a flip dropped it), "slam"
func env_kill(why: String, dir := Vector3.ZERO) -> void:
	if dead:
		return
	var info := DamageInfo.new()
	info.kind = why
	info.direction = dir
	info.amount = hp + 1.0
	last_info = info
	hp = 0.0
	_die()


func _die() -> void:
	cause()
	dead = true
	died.emit()
	Juice.play("enemy_die", -6.0)
	if not _own_death():
		Fx.burst(get_parent(), aim_point(), Color(0.8, 0.5, 1.0), 24, 7.0, 0.5, 0.12)
	if Game.run_mode and not _own_death():
		Fx.shockwave(aim_point(), Color(0.9, 0.7, 1.0), 4.5, 0.3)
	visible = false
	_col.set_deferred("disabled", true)
	_head_area.set_deferred("monitorable", false)
	_head_area.collision_layer = 0
	if not respawns:
		await get_tree().create_timer(0.1).timeout
		queue_free()
		return
	await get_tree().create_timer(respawn_time).timeout
	_respawn()


func _respawn() -> void:
	frozen_t = 0.0
	burn_t = 0.0
	global_position = _home
	velocity = Vector3.ZERO
	launched = false
	hp = max_hp
	dead = false
	visible = true
	_col.disabled = false
	_head_area.collision_layer = PlayerController.LAYER_WEAK
	_update_label()


func _update_label() -> void:
	_hp_label.text = "%d" % maxi(0, ceili(hp))


func _popup(info: DamageInfo) -> void:
	var c := Color(1.0, 0.3, 0.3) if info.weak else (Color(1.0, 0.85, 0.3) if info.heavy else Color.WHITE)
	Fx.popup("%d" % roundi(info.amount), global_position + Vector3(randf_range(-0.3, 0.3), 2.0 + randf() * 0.3, randf_range(-0.3, 0.3)), c, info.weak or info.heavy)


## Override: damage multiplier for the current state (weaknesses).
func _hit_mult(_info: DamageInfo) -> float:
	return 1.0


func is_frozen() -> bool:
	return frozen_t > 0.0


func is_burning() -> bool:
	return burn_t > 0.0


## Freeze: stops all behaviour. Putting out fire.
func apply_freeze(dur: float) -> void:
	if dead:
		return
	frozen_t = dur
	burn_t = 0.0
	velocity.x = 0.0
	velocity.z = 0.0
	_on_frozen()


func apply_ignite(dur: float, dps: float) -> void:
	if dead or frozen_t > 0.0:
		return
	burn_t = dur
	_burn_dps = dps * Rules.mod("burn_mult")


func _on_frozen() -> void:
	pass   # hook for AI (cancel telegraphs etc.)


## Remove status without damage (detonation consumes the freeze).
func clear_frozen() -> void:
	frozen_t = 0.0


func _status_tick(dt: float) -> void:
	if frozen_t > 0.0:
		frozen_t = maxf(0.0, frozen_t - dt)
		if frozen_t == 0.0:
			Juice.play("shatter", -12.0, 1.4)
	if burn_t > 0.0:
		burn_t = maxf(0.0, burn_t - dt)
		_burn_acc += dt
		if _burn_acc >= 0.25:
			_burn_acc = 0.0
			take_status_damage(_burn_dps * 0.25, "burn")
			if Rules.mod("spread_fire") > 0.5 and not dead:
				_spread_fire()


func _spread_fire() -> void:
	for e in get_tree().get_nodes_in_group("enemy"):
		if e != self and e is TrainingDummy and not e.dead and not e.is_burning() and not e.is_frozen() \
				and (e as Node3D).global_position.distance_to(global_position) < 3.0:
			e.apply_ignite(burn_t, _burn_dps / Rules.mod("burn_mult"))
			Fx.burst(get_parent(), e.aim_point(), Color(1.0, 0.5, 0.15), 8, 3.0, 0.4, 0.08)


## Damage that doesn't flinch / knock back (burn, blast falloff handled elsewhere).
func take_status_damage(amount: float, _kind := "burn") -> bool:
	if dead:
		return false
	hp -= amount
	_update_label()
	if hp <= 0.0:
		_die()
		return true
	return false


func _status_visual() -> bool:
	if frozen_t > 0.0:
		_body_mat.albedo_color = Color(0.65, 0.88, 1.0)
		_body_mat.emission = Color(0.3, 0.8, 1.0)
		_body_mat.emission_energy_multiplier = 1.4
		_status_vis = true
		return true
	if burn_t > 0.0:
		_body_mat.emission = Color(1.0, 0.45, 0.1)
		_body_mat.emission_energy_multiplier = 1.5 + 1.2 * sin(Time.get_ticks_msec() * 0.03)
		_status_vis = true
		return true
	if _status_vis:
		_status_vis = false
		_body_mat.albedo_color = body_color
		_body_mat.emission_energy_multiplier = 0.0
	return false


func _physics_process(dt: float) -> void:
	_status_tick(dt)
	_flash_tick(dt)
	if dead:
		return
	if _hit_freeze > 0.0:
		_hit_freeze -= dt
		return
	if frozen_t > 0.0 and not immobile:
		_frozen_tick(dt)
		return
	if immobile:
		return
	_move_tick(dt)
	_fall_check()


## knocked into a pit: once it is falling fast with nothing under it, it is gone (a world death)
func _fall_check() -> void:
	if not Game.run_mode or velocity.dot(grav_dir()) < 14.0:      # Run Mode pits only (the gym arena has no ceiling)
		return
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + grav_dir() * 12.0, PlayerController.LAYER_WORLD)
	if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		if OS.is_debug_build():
			print_verbose("world death: fall at %s v %s" % [global_position, velocity])
		env_kill("fall", grav_dir())


func _frozen_tick(dt: float) -> void:
	var up := -grav_dir()
	up_direction = up
	velocity += grav_dir() * 30.0 * Rules.mod("gravity_scale") * dt
	var v_up := velocity.dot(up)
	velocity = up * v_up
	move_and_slide()
	if is_on_floor():
		launched = false


func _flash_tick(dt: float) -> void:
	if _flash > 0.0:
		_flash -= dt
		var e := 3.0 if _flash > 0.0 else 0.0
		_body_mat.emission = Color.WHITE
		_body_mat.emission_energy_multiplier = e
		_head_mat.emission_energy_multiplier = 1.5 + e
	elif _status_visual():
		pass
	elif _body_mat.emission_energy_multiplier > 0.0:
		_body_mat.emission_energy_multiplier = 0.0
		_head_mat.emission_energy_multiplier = 1.5


func _move_tick(dt: float) -> void:
	var up := -grav_dir()
	up_direction = up
	var g := 30.0 * Rules.mod("gravity_scale") * (launch_gravity_scale if launched else 1.0)
	velocity += grav_dir() * g * dt
	var v_up := velocity.dot(up)
	var h := velocity - up * v_up
	h *= exp(-(8.0 if is_on_floor() else 1.0) * dt)
	velocity = h + up * v_up
	move_and_slide()
	if is_on_floor():
		launched = false
