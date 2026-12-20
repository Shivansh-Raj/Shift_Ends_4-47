class_name Rusher
extends TrainingDummy
## Fast melee rusher.
##   TELL     : stops, crouches, pulses red, "!" + rising tone (0.55 s) - then locks its direction
##   ATTACK   : straight lunge. Parry it, dash through it (i-frames), or sidestep.
##   WEAKNESS : after a lunge it is EXPOSED (blue, takes +75%) - punish it. A parry stuns it (x2).
##              Head shots always do double.
## Only `max_attackers` rushers may telegraph/attack at once; the rest circle.

enum St { CHASE, CIRCLE, TELEGRAPH, LUNGE, RECOVER, FLINCH, STUN }

static var cfg: EnemyConfig
static var _attackers := 0

var st := St.CHASE
var st_t := 0.0
var _has_token := false
var _lock_dir := Vector3.FORWARD
var _hit_done := false
var _circle_sign := 1.0
var _bang: Label3D
var _player: PlayerController

## Run Mode ambush variant (Queue Jumper): waits behind cover, bursts out when the player is near, leads its lunge.
var dormant := false
var trigger_dist := 18.0
var speed_mult := 1.0
var range_mult := 1.0
var tele_mult := 1.0
var lead := 0.0            ## seconds of player velocity to lead the lunge by
var despawn_behind := 30.0


func _ready() -> void:
	if cfg == null:
		cfg = load("res://config/enemies.tres")
	max_hp = cfg.rusher_hp
	respawns = false
	body_color = Color(0.55, 0.22, 0.22)
	launch_gravity_scale = 0.5
	super._ready()
	_circle_sign = 1.0 if randf() < 0.5 else -1.0
	_bang = Label3D.new()
	_bang.text = "!"
	_bang.font_size = 96
	_bang.pixel_size = 0.012
	_bang.modulate = Color(1.0, 0.2, 0.2)
	_bang.outline_size = 12
	_bang.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bang.no_depth_test = true
	_bang.shaded = false
	_bang.position = Vector3(0, 2.7, 0)
	_bang.visible = false
	add_child(_bang)
	_hp_label.position.y = 2.2


func _exit_tree() -> void:
	_release_token()


func _release_token() -> void:
	if _has_token:
		_has_token = false
		_attackers = maxi(0, _attackers - 1)


func _go(s: St) -> void:
	st = s
	st_t = 0.0


func _hit_mult(_info: DamageInfo) -> float:
	match st:
		St.RECOVER: return cfg.rusher_exposed_mult
		St.STUN: return cfg.rusher_stun_mult
	return 1.0


func take_hit(info: DamageInfo) -> bool:
	var killed := super.take_hit(info)
	if killed or dead:
		_release_token()
		return killed
	if info.launch > 0.0 or info.heavy:
		_release_token()
		_bang.visible = false
		_go(St.FLINCH)
		st_t = -0.25                    # extra stagger on heavy hits
	elif st in [St.CHASE, St.CIRCLE, St.TELEGRAPH, St.RECOVER] and cfg.rusher_flinch > 0.0:
		if st == St.TELEGRAPH:
			_release_token()
			_bang.visible = false
		if st != St.RECOVER:
			_go(St.FLINCH)
	return false


func _on_frozen() -> void:
	_release_token()
	_bang.visible = false
	scale = Vector3.ONE
	_go(St.CHASE)


func stun() -> void:
	_release_token()
	_bang.visible = false
	_go(St.STUN)
	Juice.play("hit_weak", -6.0, 0.7)


func _flash_tick(dt: float) -> void:
	super._flash_tick(dt)
	if _flash > 0.0 or frozen_t > 0.0 or burn_t > 0.0:
		return
	match st:
		St.TELEGRAPH:
			var pulse := 0.5 + 0.5 * sin(st_t * 30.0)
			_body_mat.emission = Color(1.0, 0.1, 0.1)
			_body_mat.emission_energy_multiplier = 1.0 + 2.5 * pulse
		St.LUNGE:
			_body_mat.emission = Color(1.0, 0.5, 0.2)
			_body_mat.emission_energy_multiplier = 2.0
		St.RECOVER, St.STUN:
			_body_mat.emission = Color(0.3, 0.6, 1.0)
			_body_mat.emission_energy_multiplier = 1.2 + 0.4 * sin(st_t * 12.0)


func _move_tick(dt: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as PlayerController
	var up := -Game.gravity_dir
	up_direction = up
	st_t += dt
	var airborne := launched or not is_on_floor()

	var to := Vector3.ZERO
	var dist := 99.0
	var dir := Vector3.FORWARD
	if _player:
		to = _player.global_position - global_position
		to -= up * to.dot(up)
		dist = to.length()
		dir = to / dist if dist > 0.001 else Vector3.FORWARD

	if dormant and _player:
		if dist < trigger_dist:
			dormant = false
			Juice.play("telegraph", -10.0, 1.6)
		else:
			velocity = Vector3.ZERO if is_on_floor() else velocity + Game.gravity_dir * 30.0 * dt
			move_and_slide()
			return
	if _player and not dormant and despawn_behind > 0.0 and to.dot(-_player.basis.z) < -despawn_behind:
		queue_free()
		return
	var want := Vector3.ZERO     # desired horizontal velocity
	var steer := true
	if not airborne and _player:
		match st:
			St.CHASE, St.CIRCLE:
				_face(dir, up, dt)
				if dist > maxf(cfg.circle_distance, _tell_distance() if _early_tell() else 0.0):
					st = St.CHASE
					want = dir * cfg.rusher_speed * speed_mult * Rules.mod("enemy_speed")
				elif _try_token():
					want = dir * cfg.rusher_speed * speed_mult * Rules.mod("enemy_speed")
					if dist <= _tell_distance():
						_begin_telegraph()
					else:
						want = dir * cfg.rusher_speed * speed_mult * Rules.mod("enemy_speed")
				else:
					st = St.CIRCLE
					var tang := up.cross(dir) * _circle_sign
					want = (tang * 0.9 + dir * (0.25 if dist > cfg.circle_distance * 0.75 else -0.3)).normalized() * cfg.rusher_speed * speed_mult * Rules.mod("enemy_speed") * 0.7
				want += _separation(up) * 4.0
			St.TELEGRAPH:
				Juice.telegraph_at(global_position)
				_face(dir, up, dt)
				want = Vector3.ZERO
				_bang.visible = true
				if st_t >= telegraph_time():
					_lock_dir = dir
					if lead > 0.0 and _player:
						var pv := _player.velocity - up * _player.velocity.dot(up)
						var pred := to + pv * lead
						pred -= up * pred.dot(up)
						if pred.length() > 0.1:
							_lock_dir = pred.normalized()
					_hit_done = false
					_bang.visible = false
					_go(St.LUNGE)
					Juice.play("swing", -5.0, 0.6)
			St.LUNGE:
				want = _lock_dir * cfg.rusher_lunge_speed * Rules.mod("enemy_speed")
				steer = false
				_lunge_check(dist, up)
				if st_t >= cfg.rusher_lunge_time:
					_release_token()
					_go(St.RECOVER)
			St.RECOVER:
				if st_t >= cfg.rusher_recover:
					_go(St.CHASE)
			St.FLINCH:
				if st_t >= cfg.rusher_flinch:
					_go(St.CHASE)
			St.STUN:
				if st_t >= cfg.rusher_stun:
					_go(St.CHASE)

	# physics: gravity + (AI velocity blended with knockback velocity)
	var g := 30.0 * Rules.mod("gravity_scale") * (launch_gravity_scale if launched else 1.0)
	velocity += Game.gravity_dir * g * dt
	var v_up := velocity.dot(up)
	var h := velocity - up * v_up
	if airborne:
		h *= exp(-1.0 * dt)
	elif st == St.LUNGE:
		h = want
	else:
		h = h.move_toward(want, 60.0 * dt)
	velocity = h + up * v_up
	move_and_slide()
	if is_on_floor() and velocity.dot(up) <= 0.1:
		launched = false


func _try_token() -> bool:
	if _has_token:
		return true
	if _attackers < cfg.max_attackers:
		_attackers += 1
		_has_token = true
		return true
	return false


## true = may begin its tell from beyond the circling distance
func _early_tell() -> bool:
	return false


func _tell_distance() -> float:
	return cfg.rusher_attack_range * range_mult


func telegraph_time() -> float:
	return cfg.rusher_telegraph * tele_mult


func _begin_telegraph() -> void:
	_go(St.TELEGRAPH)
	Juice.play("telegraph", -7.0, 1.25)
	_crouch()


## placeholder body language (a modelled body plays a clip instead)
func _crouch() -> void:
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3(1.1, 0.8, 1.1), telegraph_time() * 0.8)   # crouch: reads as "about to spring"
	tw.tween_property(self, "scale", Vector3.ONE, 0.1)


func _lunge_check(dist: float, up: Vector3) -> void:
	if _hit_done or _player == null:
		return
	var dy := absf((_player.global_position - global_position).dot(up))
	if dist < 1.25 and dy < 1.8:
		_hit_done = true
		if _player.combat and _player.combat.intercept(global_position + up):
			stun()
			return
		if not _player.take_damage(cfg.rusher_damage, global_position):
			_player.dodged.emit()
			Juice.play("dash_ready", -8.0, 1.6)


func _face(dir: Vector3, up: Vector3, dt: float) -> void:
	if dir.length() < 0.01:
		return
	var target := Basis.looking_at(-dir, up)   # model faces +Z toward the player
	var sc := basis.get_scale()
	basis = basis.orthonormalized().slerp(target, clampf(12.0 * dt, 0.0, 1.0)).scaled(sc)


func _separation(up: Vector3) -> Vector3:
	var push := Vector3.ZERO
	for e in get_tree().get_nodes_in_group("enemy"):
		if e == self or not (e is Rusher):
			continue
		var d: Vector3 = global_position - (e as Node3D).global_position
		d -= up * d.dot(up)
		var l := d.length()
		if l < 2.2 and l > 0.01:
			push += d / l * (2.2 - l)
	return push
