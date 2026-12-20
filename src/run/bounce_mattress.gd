class_name BounceMattress
extends Area3D
## BOUNCE MATTRESS: a striped pad that launches you up and forward (hazard-as-opportunity: speed, and it clears
## wide pits). It PULSES so it reads as "touch me". Pulse is a shader on one shared material.

signal launched

const LAUNCH_V := 17.5
const BOOST := 3.0
const CAP := 24.0

var size := Vector3(8.0, 0.5, 3.0)
var _cd := 0.0
static var _mat: ShaderMaterial

const SHADER := """
shader_type spatial;
render_mode unshaded;
void fragment() {
	float stripe = step(0.5, fract((UV.x + UV.y * 0.0) * 12.0));
	vec3 a = vec3(0.95, 0.35, 0.55);
	vec3 b = vec3(1.0, 0.92, 0.75);
	float pulse = 0.85 + 0.15 * sin(TIME * 7.0);
	ALBEDO = mix(a, b, stripe) * pulse;
}
"""


func _ready() -> void:
	collision_layer = 0
	collision_mask = 4
	monitoring = true
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(size.x, 1.2, size.z)
	cs.shape = bs
	cs.position = Vector3(0, 0.4, 0)
	add_child(cs)
	if _mat == null:
		_mat = ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = SHADER
		_mat.shader = sh
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat
	mi.position = Vector3(0, size.y * 0.5, 0)
	add_child(mi)


func _physics_process(dt: float) -> void:
	_cd = maxf(0.0, _cd - dt)
	if _cd > 0.0:
		return
	for b in get_overlapping_bodies():
		var p := b as PlayerController
		if p == null:
			continue
		if p.velocity.dot(p.up) > 6.0:
			continue          # already going up (jumping off it): don't override
		_cd = 0.5
		launch(p)
		return


func launch(p: PlayerController) -> void:
	p.velocity += p.up * (LAUNCH_V - p.velocity.dot(p.up))
	p.boost_speed(BOOST, CAP)
	p._set_height(PlayerController.STAND_HEIGHT)
	p._set_state(PlayerController.State.AIR)
	Juice.play("mattress", -3.0)
	Juice.shake(0.15)
	get_tree().call_group("run_level", "juice_event", "mattress")
	launched.emit()
