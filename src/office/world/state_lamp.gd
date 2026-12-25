class_name StateLamp
extends Node3D
## A light that is on while a world fact is true (T2: the projector's beam on the 307 screen).

@export var fact_path := ""
@export var quad_size := Vector2(1.8, 1.3)
var _light: OmniLight3D
var _quad: MeshInstance3D


func _ready() -> void:
	_light = OmniLight3D.new()
	_light.light_color = Color(0.85, 0.9, 1.0)
	_light.light_energy = 1.4
	_light.omni_range = 3.2
	_light.position = Vector3(0, 0, 0.6)
	add_child(_light)
	_quad = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = quad_size
	_quad.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.82, 0.88, 0.98)
	_quad.material_override = m
	add_child(_quad)
	Shift.state_changed.connect(func(_p: String) -> void: _sync())
	Shift.state_restored.connect(_sync)
	Shift.shift_started.connect(_sync)
	_sync()


func _sync() -> void:
	var on: bool = Shift.active and Shift.fact(fact_path) == true
	_light.visible = on
	_quad.visible = on
