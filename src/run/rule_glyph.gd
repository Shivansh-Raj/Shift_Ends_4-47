class_name RuleGlyph
extends StaticBody3D
## The RULE GLYPH: strike it (sword, gun or power) and the Dial rewrites reality (M3: gravity flips).
## White-gold, pulsing in the colour of the state it will create, with a ghost of that state: the strip of the
## low ceiling ahead lights up in the same colour, because that is where your feet will be.
## It never blocks you (no collision with the player) and it stays readable from about 30 m.

signal struck(glyph: RuleGlyph)

var next_color := Color("7affd9")
var resolved := false              ## struck, or run past
var was_struck := false
var _ring: MeshInstance3D
var _core: MeshInstance3D
var _mat: StandardMaterial3D
var _core_mat: StandardMaterial3D
var _label: Label3D
var _t := 0.0
var _gone := 0.0
var ghosts: Array[Node3D] = []
var arm_z := 0.0                   ## local z: it ignores hits until the player is past this line (inside the low-ceiling chunk)
var armed := false


func _ready() -> void:
	collision_layer = PlayerController.LAYER_ENEMY       # sword sweeps and bullets find it; the player body does not collide with it
	collision_mask = 0
	add_to_group("assist_target")
	add_to_group("glyph")
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 0.75
	cs.shape = sp
	add_child(cs)
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.albedo_color = Color(1.0, 0.9, 0.6)
	_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.48
	tm.outer_radius = 0.60
	tm.rings = 32
	tm.ring_segments = 8
	_ring.mesh = tm
	_ring.material_override = _mat
	_ring.rotation_degrees.x = 90.0
	add_child(_ring)
	_core_mat = _mat.duplicate()
	_core = MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.5, 0.5, 0.08)
	_core.mesh = pm
	_core.material_override = _core_mat
	_core.rotation_degrees.z = 180.0                     # an arrow pointing DOWN: "down will be somewhere else"
	add_child(_core)
	_label = Label3D.new()
	_label.text = "REWRITE"
	_label.font_size = 64
	_label.pixel_size = 0.006
	_label.outline_size = 10
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position = Vector3(0, 0.95, 0)
	_label.modulate = Color(1.0, 0.92, 0.65)
	add_child(_label)


func aim_point() -> Vector3:
	return global_position


func take_hit(_info: DamageInfo) -> bool:
	strike()
	return false


func strike() -> void:
	if resolved or not armed:
		return
	resolved = true
	was_struck = true
	_gone = 0.001
	struck.emit(self)


func miss() -> void:
	if not resolved:
		resolved = true
		_gone = 0.001


func _process(dt: float) -> void:
	_t += dt
	if _gone > 0.0:
		_gone += dt
		var k := _gone / 0.35
		scale = Vector3.ONE * (1.0 + k * (2.5 if was_struck else -0.9))
		_mat.albedo_color.a = 1.0 - k
		if k >= 1.0:
			visible = false
			set_process(false)
			collision_layer = 0
		return
	if not armed:
		var p := get_tree().get_first_node_in_group("player") as Node3D
		var holder := get_parent().get_parent() as Node3D
		if p and holder and holder.to_local(p.global_position).z < arm_z:
			armed = true
	var pulse := (0.5 + 0.5 * sin(_t * 7.0)) if armed else 0.15
	_ring.rotation.y = _t * 1.6
	_core.rotation.y = sin(_t * 2.0) * 0.6
	_mat.albedo_color = Color(1.0, 0.9, 0.6).lerp(next_color, pulse * 0.55)
	_core_mat.albedo_color = next_color.lerp(Color.WHITE, 0.35 * pulse)
	for g in ghosts:
		g.visible = pulse > 0.25
