class_name ParryBell
extends StaticBody3D
## PARRY BELL: a brass service bell on a cord (a hazard that is an OPPORTUNITY). Strike it, shoot it or PARRY near
## it and it rings a golden shockwave: stuns / hurts every enemy near you and JAMS the shutters ahead open for 5 s,
## and pays +0.4 s Gap. One ring per bell. A warm gold ring around it pulses while it is ready.

signal rang(by: String)

const RADIUS := 16.0
const JAM_AHEAD := 45.0
const JAM_T := 5.0

var ready_to_ring := true
var _ring: MeshInstance3D
var _bell: MeshInstance3D
var _t := 0.0
var _mat: StandardMaterial3D


func _ready() -> void:
	add_to_group("bell")
	add_to_group("assist_target")
	collision_layer = PlayerController.LAYER_ENEMY
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 0.7
	cs.shape = sp
	add_child(cs)
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.albedo_color = Color(1.0, 0.78, 0.25)
	_bell = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.12
	cm.bottom_radius = 0.5
	cm.height = 0.7
	_bell.mesh = cm
	_bell.material_override = _mat
	add_child(_bell)
	# the cord up to the ceiling
	var cord := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.05, 4.0, 0.05)
	cord.mesh = bm
	cord.material_override = PlaceholderArt.material("trim")
	cord.position = Vector3(0, 2.2, 0)
	add_child(cord)
	# warm gold ring (the "ready" tell)
	_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.85
	tm.outer_radius = 0.98
	_ring.mesh = tm
	_ring.rotation_degrees = Vector3(90, 0, 0)
	_ring.material_override = _mat
	add_child(_ring)


func aim_point() -> Vector3:
	return global_position


func _process(dt: float) -> void:
	_t += dt
	if ready_to_ring:
		var s := 1.0 + 0.15 * sin(_t * 6.0)
		_ring.scale = Vector3(s, s, s)
	_bell.rotation.z = sin(_t * 3.0) * 0.06 * (1.0 if ready_to_ring else 0.0)


func take_hit(_info: DamageInfo) -> bool:
	ring("hit")
	return false


## True if this call actually rang it.
func ring(by: String) -> bool:
	if not ready_to_ring:
		return false
	ready_to_ring = false
	_ring.visible = false
	_mat.albedo_color = Color(0.45, 0.38, 0.2)
	Juice.play("bell", -2.0)
	Juice.shake(0.3)
	Juice.flash(Color(1.0, 0.85, 0.4), 0.3)
	Fx.shockwave(global_position, Color(1.0, 0.85, 0.35), RADIUS, 0.55)
	Fx.burst(get_parent(), global_position, Color(1.0, 0.85, 0.4), 18, 6.0, 0.5, 0.1)
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var ppos := player.global_position if player else global_position
	for e in get_tree().get_nodes_in_group("enemy"):
		if not (e is TrainingDummy) or e.dead:
			continue
		if (e as Node3D).global_position.distance_to(ppos) > RADIUS:
			continue
		if e.has_method("stun"):
			e.call("stun")
		var info := DamageInfo.new()
		info.amount = 25.0
		info.kind = "shock"
		info.direction = ((e as Node3D).global_position - global_position).normalized()
		info.knockback = 6.0
		e.take_hit(info)
	for s in get_tree().get_nodes_in_group("shutter"):
		var dz: float = ppos.z - (s as Node3D).global_position.z        # + = the shutter is ahead of the player
		if dz > 0.0 and dz < JAM_AHEAD:
			s.jam(JAM_T)
	var p := get_tree().get_first_node_in_group("pursuer") as Pursuer
	if p:
		p.change(Pursuer.D_BELL, "bell")
	get_tree().call_group("run_level", "juice_event", "bell")
	rang.emit(by)
	return true
