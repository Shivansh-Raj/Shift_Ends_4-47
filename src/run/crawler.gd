class_name Crawler
extends TrainingDummy
## DROP-CEILING CRAWLER: a pale many-fingered hand-spider that lives in a ceiling tile.
## Tell: the tile RATTLES and sheds dust for 0.8 s while a dark shadow grows on the floor where it will land
## (the spot is predicted from your running velocity). It then DROPS onto that spot.
## Answers: shoot it mid-fall, SLIDE through the landing, or just be somewhere else. Landing on you = -1 s Gap.
## After landing it skitters at you for a few seconds and bites.

enum C { CEIL, RATTLE, FALL, SKITTER }

const RATTLE_T := 0.8
const FALL_G := 38.0
const LAND_DMG := 10.0
const BITE_DMG := 6.0

var trigger_dist := 26.0
var c := C.CEIL
var c_t := 0.0
var land_spot := Vector3.ZERO
var landed_hit := false
var despawn_behind := 30.0
var _player: PlayerController
var _shadow: MeshInstance3D
var _shadow_mat: ShaderMaterial
var _bite_cd := 0.0
var _home_y := 0.0
var _dust_t := 0.0
var _skitter_t := 0.0

const SHADOW := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform float alpha = 0.0;
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	ALBEDO = vec3(0.0);
	ALPHA = (1.0 - smoothstep(0.55, 1.0, d)) * alpha;
}
"""


func _ready() -> void:
	max_hp = 30.0
	respawns = false
	body_color = Color(0.86, 0.83, 0.72)
	launch_gravity_scale = 0.4
	super._ready()
	_home_y = global_position.y
	_col.disabled = true
	_hp_label.visible = false
	if Game.new_art:
		_art_body()
	# the landing shadow (one quad per crawler; same shader everywhere, so no per-spawn compile)
	_shadow = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(3.0, 3.0)
	q.orientation = PlaneMesh.FACE_Y
	_shadow.mesh = q
	_shadow_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADOW
	_shadow_mat.shader = sh
	_shadow.material_override = _shadow_mat
	_shadow.top_level = true
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadow)
	_shadow.visible = false
	# a wide, flat body: reads as a hand-spider rather than a person
	scale = Vector3(1.0, 0.55, 1.0)


func _predict_landing() -> Vector3:
	var pv := _player.velocity
	pv.y = 0.0
	var t := RATTLE_T + sqrt(2.0 * maxf(_home_y, 1.0) / FALL_G)
	var p := _player.global_position + pv * t
	p.x = clampf(p.x, -5.0, 5.0)
	# floor under the predicted spot
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, _home_y, p.z), Vector3(p.x, -2.0, p.z), PlayerController.LAYER_WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	p.y = hit.position.y if not hit.is_empty() else 0.0
	return p


func _move_tick(dt: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as PlayerController
		if _player == null:
			return
	c_t += dt
	_bite_cd = maxf(0.0, _bite_cd - dt)
	var to := _player.global_position - global_position
	to.y = 0.0
	match c:
		C.CEIL:
			velocity = Vector3.ZERO
			# trigger when the player is `trigger_dist` away along the lane (and still approaching)
			var ahead := -_player.global_basis.z.dot(global_position - _player.global_position)
			if ahead > 0.0 and ahead < trigger_dist and absf(to.x) < 9.0:
				_start_rattle()
		C.RATTLE:
			Juice.telegraph_at(global_position)
			var k := clampf(c_t / RATTLE_T, 0.0, 1.0)
			global_position = Vector3(_rattle_base.x + sin(c_t * 90.0) * 0.07 * k, _home_y + sin(c_t * 70.0) * 0.04 * k, _rattle_base.z)
			_dust_t -= dt
			if _dust_t <= 0.0:
				_dust_t = 0.18
				Fx.burst(get_parent(), global_position + Vector3(0, 0.3, 0), Color(0.75, 0.72, 0.65), 6, 2.0, 0.5, 0.06)
			_shadow_mat.set_shader_parameter("alpha", 0.15 + 0.6 * k)
			var s := lerpf(1.2, 3.2, k)
			(_shadow.mesh as QuadMesh).size = Vector2(s, s)
			if c_t >= RATTLE_T:
				_start_fall()
		C.FALL:
			velocity += grav_dir() * FALL_G * dt
			move_and_slide()
			if is_on_floor() or global_position.y <= land_spot.y + 0.05:
				_land()
		C.SKITTER:
			_skitter_t += dt
			var dir := to.normalized() if to.length() > 0.1 else Vector3.ZERO
			velocity.x = dir.x * 7.0
			velocity.z = dir.z * 7.0
			velocity += grav_dir() * 30.0 * dt
			move_and_slide()
			if to.length() < 1.2 and _bite_cd <= 0.0:
				_bite_cd = 1.4
				if not _player.take_damage(BITE_DMG, global_position):
					_player.dodged.emit()
			if _skitter_t > 6.0 or to.dot(-_player.basis.z) < -despawn_behind:
				queue_free()


var _rattle_base := Vector3.ZERO


func _start_rattle() -> void:
	c = C.RATTLE
	c_t = 0.0
	_rattle_base = global_position
	land_spot = _predict_landing()
	_shadow.global_position = land_spot + Vector3(0, 0.06, 0)
	_shadow.visible = true
	_shadow_mat.set_shader_parameter("alpha", 0.15)
	Juice.play("crawler_rattle", -7.0)


func _start_fall() -> void:
	c = C.FALL
	c_t = 0.0
	global_position = Vector3(land_spot.x, _home_y, land_spot.z)
	velocity = Vector3.ZERO
	_col.disabled = false          # shootable on the way down
	scale = Vector3.ONE
	Juice.play("swing", -8.0, 0.5)


func _land() -> void:
	c = C.SKITTER
	c_t = 0.0
	velocity = Vector3.ZERO
	_shadow.visible = false
	scale = Vector3(1.25, 0.6, 1.25)
	Juice.play("crawler_land", -3.0)
	Fx.burst(get_parent(), global_position + Vector3(0, 0.1, 0), Color(0.8, 0.78, 0.7), 14, 4.0, 0.4, 0.09)
	get_tree().call_group("run_level", "juice_event", "crawler_land")
	_land_check()


## Landing damage: only if you are under it. SLIDING through the landing is the dodge.
func _land_check() -> void:
	if landed_hit or _player == null:
		return
	var d := _player.global_position - global_position
	d.y = 0.0
	var dy := _player.global_position.y - global_position.y
	if d.length() < 1.7 and dy > -0.5 and dy < 2.5:
		landed_hit = true
		if _player.state == PlayerController.State.SLIDE:
			_player.dodged.emit()
			Juice.play("dash_ready", -8.0, 1.6)
		elif not _player.take_damage(LAND_DMG, global_position):
			_player.dodged.emit()
		else:
			Juice.shake(0.4)


func take_hit(info: DamageInfo) -> bool:
	if c == C.CEIL:
		return false          # still inside the tile
	if body and not dead:
		body.hit(info.direction, 1.4 if info.heavy else 1.0)
		Gore.hit(aim_point(), info.direction, info.heavy, body, info)
	return super.take_hit(info)


func _on_frozen() -> void:
	pass


func _die() -> void:
	_shadow.visible = false
	if body:
		var carry := _player.velocity if _player else Vector3.ZERO
		var d := last_info.direction if last_info else Vector3(0, 0, -1)
		body.scale = Vector3.ONE
		Gore.die(body, cause(), d, carry, get_parent())
		body = null
	super._die()


# ------------------------------------------------------------------ gore-chaos: the modelled body
var body: JumperBody


func _art_body() -> void:
	for ch in get_children():
		if ch is MeshInstance3D and ch != _shadow:
			(ch as MeshInstance3D).visible = false
	body = JumperBody.new()
	body.kind = "crawler"
	body.host = self
	add_child(body)


func _own_death() -> bool:
	return body != null and Gore.active()


func _process(_dt: float) -> void:
	if body == null:
		return
	body.scale = Vector3.ONE / scale.max(Vector3.ONE * 0.05)      # the gameplay squash stays on the placeholder only
	var v := velocity - grav_dir() * velocity.dot(grav_dir())
	if v.length() > 0.5:
		var want := Basis.looking_at(-v.normalized(), -grav_dir())
		body.global_basis = body.global_basis.orthonormalized().slerp(want, 0.25).orthonormalized().scaled(body.scale)   # (slerp needs a pure rotation: the basis carries the scale)
