class_name WetFloor
extends Area3D
## Slippery boost lane: SLIDE across it and you speed up (to 22 m/s). Running just skates.
## Visual: glossy blue-white sheen strip + yellow signs.

const BOOST_ACCEL := 34.0   # slide friction is ~1.6/s (24 m/s^2 at 15 m/s); this nets +10 m/s^2 and tops out near 21 m/s
const BOOST_CAP := 22.0
var size := Vector3(4.0, 3.0, 20.0)


func _ready() -> void:
	collision_layer = 0
	collision_mask = 4
	var cs := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	cs.shape = s
	cs.position = Vector3(0, 1.5, 0)
	add_child(cs)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.8, 1.0, 0.55)
	mat.emission_enabled = true
	mat.emission = Color(0.35, 0.75, 1.0)
	mat.emission_energy_multiplier = 1.6
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(size.x, 0.04, size.z)
	mi.mesh = bm
	mi.material_override = mat
	mi.position = Vector3(0, 0.03, 0)
	add_child(mi)


func _physics_process(dt: float) -> void:
	for b in get_overlapping_bodies():
		var p := b as PlayerController
		if p and p.state == PlayerController.State.SLIDE:
			p.boost_speed(BOOST_ACCEL * dt, BOOST_CAP)
