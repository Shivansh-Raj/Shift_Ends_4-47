class_name Occupancy
extends Node3D
## Greybox stand-ins for the people in a meeting room (Phase 6 gate): seated grey figures around the table, shown while the
## room's `occupied` state is true (content events set it; e.g. ev.conf_204_meeting). Visual only: whether the room is
## occupied is the WORLD STATE, which the policies read. Phase 8 replaces these with the colleagues and their animation.

@export var room_id: StringName = &""
@export var seats: PackedVector3Array = PackedVector3Array()   ## local positions (floor level) of the figures
var _shown := false
var _acc := 0.0


func _ready() -> void:
	for p in seats:
		var fig := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.22
		cap.height = 1.25
		fig.mesh = cap
		fig.position = p + Vector3(0, 0.62, 0)
		var head := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.13
		sph.height = 0.26
		head.mesh = sph
		head.position = Vector3(0, 0.78, 0)
		fig.add_child(head)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.32, 0.33, 0.36)
		fig.material_override = m
		head.material_override = m
		add_child(fig)
	visible = false
	_sync()


func _process(dt: float) -> void:
	_acc += dt
	if _acc >= 0.25:
		_acc = 0.0
		_sync()


func _sync() -> void:
	var on: bool = Shift.active and Shift.fact("%s.occupied" % room_id) == true
	if on != _shown:
		_shown = on
		visible = on


func shown() -> bool:
	return _shown
