class_name UsherFx
extends Node3D
## The Usher's PRESENCE (there is no rear camera): a sweeping warm beam from behind that lights the
## corridor ahead, YOUR SHADOW thrown ahead of you (longer, darker, wobblier as he closes), and keys +
## footsteps whose tempo and loudness follow the Gap.  M1a = this; edge glare, reflections, Reach glove
## and spatial panning arrive in M1b.

var pursuer: Pursuer
var player: PlayerController
var _spot: SpotLight3D
var _shadow: MeshInstance3D
var _shadow_mat: ShaderMaterial
var _t := 0.0
var _step_t := 0.0
var _key_t := 0.0
var _step_side := false
var _floor_y := 0.0

const SHADOW_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform float alpha = 0.5;
void fragment() {
	// elongated person: head circle + body capsule, in uv (x across, y along; y=0 at the feet)
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	vec2 p = (uv - vec2(0.5, 0.0)) * vec2(2.0, 1.0);
	float body = (1.0 - smoothstep(0.28, 0.34, abs(p.x) * (1.0 + p.y * 0.8))) * smoothstep(0.0, 0.05, uv.y) * (1.0 - smoothstep(0.70, 0.80, uv.y));
	float head = 1.0 - smoothstep(0.12, 0.17, length(vec2(p.x, (uv.y - 0.88) * 2.2)));
	ALBEDO = vec3(0.0);
	ALPHA = clamp(max(body, head), 0.0, 1.0) * alpha;
}
"""


func _ready() -> void:
	_spot = SpotLight3D.new()
	_spot.light_color = Color(1.0, 0.82, 0.5)
	_spot.spot_range = 46.0
	_spot.spot_angle = 24.0
	_spot.spot_attenuation = 0.8
	_spot.shadow_enabled = false
	_spot.light_energy = 0.0
	add_child(_spot)
	_shadow = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2.2, 7.0)
	q.orientation = PlaneMesh.FACE_Y
	_shadow.mesh = q
	_shadow_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADOW_SHADER
	_shadow_mat.shader = sh
	_shadow.material_override = _shadow_mat
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadow)


func setup(p: PlayerController, pur: Pursuer) -> void:
	player = p
	pursuer = pur


func _process(dt: float) -> void:
	if player == null or pursuer == null:
		return
	_t += dt
	var c := pursuer.closeness()
	var active := pursuer.active
	var base := player.global_position
	var fwd := -player.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	# sweep: slow, widening with closeness
	var sweep := sin(_t * 0.9) * lerpf(0.12, 0.34, c)
	# --- beam: a spotlight behind the player, aimed forward and swinging
	var dist_back := clampf(pursuer.gap * 3.2, 4.0, 34.0)
	_spot.global_position = base - fwd * dist_back + Vector3(0, 2.6, 0)
	var aim := fwd.rotated(Vector3.UP, sweep)
	_spot.look_at(_spot.global_position + aim + Vector3(0, -0.18, 0), Vector3.UP)
	_spot.light_energy = (0.5 + 3.0 * c) if active else 0.0
	# --- shadow: thrown ahead of you, along the beam direction
	var len_ahead := lerpf(3.5, 9.5, c)
	var sdir := fwd.rotated(Vector3.UP, sweep * 0.8)
	var airborne := player.state == PlayerController.State.AIR or player.state == PlayerController.State.WALLRUN
	var a := (clampf(c * 0.85 + 0.08, 0.0, 0.8)) * (0.35 if airborne else 1.0) if active else 0.0
	_shadow_mat.set_shader_parameter("alpha", a)
	_shadow.global_position = Vector3(base.x, 0.03, base.z) + sdir * (len_ahead * 0.5 + 0.6)
	if not airborne:
		_floor_y = base.y
	_shadow.global_position.y = _floor_y + 0.05
	_shadow.look_at(_shadow.global_position + sdir, Vector3.UP)
	_shadow.rotate_object_local(Vector3.RIGHT, 0.0)
	var m := _shadow.mesh as QuadMesh
	m.size = Vector2(1.9 + c * 0.8, len_ahead)
	# the quad's long axis is local -Z after look_at, but QuadMesh FACE_Y has its length along local Z: fine
	# --- audio
	if not active:
		return
	var interval := lerpf(0.58, 0.27, c)
	var db := lerpf(-34.0, -8.0, pow(c, 1.1))
	_step_t -= dt
	if _step_t <= 0.0:
		_step_t = interval
		_step_side = not _step_side
		Juice.play("usher_step", db, 0.9 if _step_side else 1.0)
	_key_t -= dt
	if _key_t <= 0.0:
		_key_t = interval * randf_range(1.6, 2.2)
		Juice.play("usher_keys", db + 3.0, randf_range(0.92, 1.08))
	if pursuer.gap < 3.0:
		Juice.trauma = maxf(Juice.trauma, 0.10 * (1.0 - pursuer.gap / 3.0))
