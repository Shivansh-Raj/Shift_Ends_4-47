class_name Projectile
extends Node3D
## Slow, readable, parry-able orb. Enemy projectiles hurt the player; parrying
## reflects them (owner flips to "player") and they then hit enemies.

var velocity := Vector3.ZERO
var damage := 12.0
var owner_kind := "enemy"     ## enemy | player
var life := 7.0
var _mesh: MeshInstance3D
var _light: OmniLight3D
var _prev := Vector3.ZERO


static var _shared_mesh: SphereMesh
static var _mat_enemy: StandardMaterial3D
static var _mat_player: StandardMaterial3D


static func _make_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.emission_enabled = true
	m.albedo_color = c
	m.emission = c
	m.emission_energy_multiplier = 2.5
	return m


func _ready() -> void:
	add_to_group("projectile")
	if _shared_mesh == null:
		_shared_mesh = SphereMesh.new()
		_shared_mesh.radius = 0.24
		_shared_mesh.height = 0.48
		_shared_mesh.radial_segments = 10
		_shared_mesh.rings = 5
		_mat_enemy = _make_mat(Color(1.0, 0.25, 0.2))
		_mat_player = _make_mat(Color(0.7, 0.55, 1.0))
	_mesh = MeshInstance3D.new()
	_mesh.mesh = _shared_mesh
	add_child(_mesh)
	_light = OmniLight3D.new()
	_light.omni_range = 7.0
	add_child(_light)
	_apply_color()
	_prev = global_position


func _apply_color() -> void:
	var c := Color(1.0, 0.25, 0.2) if owner_kind == "enemy" else Color(0.7, 0.55, 1.0)
	_mesh.material_override = _mat_enemy if owner_kind == "enemy" else _mat_player
	_light.light_color = c
	_light.light_energy = 2.0


func reflect(new_dir: Vector3, speed_mult: float, dmg: float) -> void:
	owner_kind = "player"
	velocity = new_dir.normalized() * velocity.length() * speed_mult
	damage = dmg
	life = 5.0
	_apply_color()
	_mesh.scale = Vector3.ONE * 1.4


func _physics_process(dt: float) -> void:
	life -= dt
	if life <= 0.0:
		queue_free()
		return
	var from := global_position
	var to := from + velocity * dt
	var space := get_world_3d().direct_space_state
	var mask := PlayerController.LAYER_WORLD
	if owner_kind == "player":
		mask |= PlayerController.LAYER_ENEMY | PlayerController.LAYER_WEAK
	var q := PhysicsRayQueryParameters3D.create(from, to, mask)
	q.collide_with_areas = true
	var r := space.intersect_ray(q)
	if not r.is_empty():
		_impact(r)
		return
	if owner_kind == "enemy":
		var pl := get_tree().get_first_node_in_group("player") as PlayerController
		if pl:
			var c := pl.global_position + pl.up * 0.9
			var seg := to - from
			var tt := clampf((c - from).dot(seg) / maxf(seg.length_squared(), 0.0001), 0.0, 1.0)
			if (from + seg * tt).distance_to(c) < 0.8:
				if pl.take_damage(damage, from):
					Fx.burst(get_parent(), global_position, Color(1.0, 0.3, 0.2), 10, 5.0)
					queue_free()
				else:
					pl.dodged.emit()   # passed through a dashing player
					Juice.play("dash_ready", -10.0, 1.6)
					global_position = to
				return
	global_position = to


func _impact(r: Dictionary) -> void:
	var col: Object = r.collider
	var pos: Vector3 = r.position
	if owner_kind == "player":
		var target: Object = col
		var weak := false
		if col is Area3D and (col as Area3D).has_meta("owner_enemy"):
			target = (col as Area3D).get_meta("owner_enemy")
			weak = true
		if target != null and target.has_method("take_hit"):
			var info := DamageInfo.new()
			info.amount = damage * (2.0 if weak else 1.0)
			info.kind = "reflect"
			info.weak = weak
			info.source_pos = global_position
			info.direction = velocity.normalized()
			info.knockback = 6.0
			var killed: bool = target.take_hit(info)
			Juice.hitstop(0.09 if killed else 0.06)
			Juice.shake(0.35)
			Juice.flash(Color(0.8, 0.7, 1.0), 0.3)
			Juice.play("hit_heavy", -4.0, 1.2)
			var pl := get_tree().get_first_node_in_group("player") as PlayerController
			if pl and pl.combat:
				pl.combat.hit_landed.emit("reflect", weak, killed)
	Fx.burst(get_parent(), pos, Color(0.8, 0.6, 1.0) if owner_kind == "player" else Color(1.0, 0.4, 0.2), 14, 6.0)
	Fx.light_flash(get_parent(), pos, _light.light_color, 3.0, 7.0, 0.1)
	queue_free()
