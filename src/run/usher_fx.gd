class_name UsherFx
extends Node3D
## The Usher's PRESENCE (there is no rear camera): a sweeping warm beam from behind that lights the
## corridor ahead, YOUR SHADOW thrown ahead of you (longer, darker, wobblier as he closes), and keys +
## footsteps whose tempo and loudness follow the Gap. M1b adds: edge glare (post shader), reflections in
## windows / wet floors (UsherMirror), and SPATIAL audio: steps, keys, a half-step-flat hum and an occasional
## cough are 3D sources BEHIND you that drift left/right with his beam, so you can hear which side he is on.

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
var _hum: AudioStreamPlayer3D
var _steps: Array[AudioStreamPlayer3D] = []
var _keys: AudioStreamPlayer3D
var _cough: AudioStreamPlayer3D
var _cough_t := 6.0
var _glare := 0.0
var seated_mode := false      ## SEATED scene: the beam becomes a single warm spot on the chair
var side := 0.0            ## -1..1: which side the Usher is on right now (left/right of your back), for tests/tools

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
	get_viewport().audio_listener_enable_3d = true
	_hum = _mk3d("usher_hum")
	for i in 2:
		_steps.append(_mk3d("usher_step"))
	_keys = _mk3d("usher_keys")
	_cough = _mk3d("usher_cough")
	UsherMirror.materials()


func _exit_tree() -> void:
	Juice.glare = 0.0


func _mk3d(id: String) -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	a.stream = SfxSynth.get_sfx(id)
	a.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED   ## loudness is driven by the Gap; 3D gives direction only
	a.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	a.max_polyphony = 2
	a.volume_db = -60.0
	add_child(a)
	return a


## doc 11: the beam sweeps like a person scanning a row of seats, and now and then STOPS on you for exactly half a second
var _aim_a := 0.0
var _hold := 0.0
var _next_hold := 5.0

func _check_ticket(dt: float, _fwd: Vector3) -> void:
	_next_hold -= dt
	if _next_hold <= 0.0:
		_hold = 0.5
		_next_hold = randf_range(5.0, 9.0)
	_hold -= dt
	var c := pursuer.closeness()
	var want := 0.0 if _hold > 0.0 else sin(_t * 0.9) * lerpf(0.12, 0.34, c)
	_aim_a = lerpf(_aim_a, want, 1.0 - exp(-(16.0 if _hold > 0.0 else 4.0) * dt))


func setup(p: PlayerController, pur: Pursuer) -> void:
	player = p
	pursuer = pur


func _process(dt: float) -> void:
	if player == null or pursuer == null:
		return
	_t += dt
	if seated_mode:
		_spot.global_position = player.global_position + Vector3(0.0, 5.5, 0.4)
		_spot.look_at(player.global_position + Vector3(0, 0.4, 0), Vector3.FORWARD)
		_spot.spot_angle = 30.0
		_spot.light_energy = lerpf(_spot.light_energy, 3.2, 1.0 - exp(-3.0 * dt))
		_shadow_mat.set_shader_parameter("alpha", 0.0)
		Juice.glare = lerpf(Juice.glare, 0.0, 1.0 - exp(-5.0 * dt))
		for mm in UsherMirror.materials():
			mm.set_shader_parameter("presence", 0.0)
		if _hum.playing:
			_hum.stop()
		return
	_spot.spot_angle = 24.0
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
	if Game.new_art:
		_check_ticket(dt, fwd)
		aim = fwd.rotated(Vector3.UP, _aim_a)
		sweep = _aim_a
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
	# --- reflections: every window / wet floor shows him, sharper as he closes
	var presence := clampf((c - 0.12) / 0.88, 0.0, 1.0) if active else 0.0
	for mm in UsherMirror.materials():
		mm.set_shader_parameter("presence", presence)
		mm.set_shader_parameter("figx", 0.0 if Game.new_art else sin(_t * 0.9) * 0.6)   # new look: in the glass he is perfectly still, while you hear him walking
	# --- edge glare: warm light from the borders once the Gap is under 4 s
	var gt := clampf((4.0 - pursuer.gap) / 4.0, 0.0, 1.0) if active else 0.0
	_glare = lerpf(_glare, gt, 1.0 - exp(-4.0 * dt))
	Juice.glare = _glare * 0.9
	# --- audio (3D sources behind the listener; side follows the beam sweep)
	var sweep_n := sin(_t * 0.9)
	side = sweep_n
	var back := 3.0 + pursuer.gap * 1.5
	var lateral := lerpf(1.5, 4.0, c)
	var bp := base - fwd * back + fwd.cross(Vector3.UP) * sweep_n * lateral + Vector3(0, 1.0, 0)
	for src in [_hum, _keys, _cough]:
		(src as Node3D).global_position = bp
	var db := lerpf(-34.0, -8.0, pow(c, 1.1))
	if not active:
		if _hum.playing:
			_hum.stop()
		return
	if not _hum.playing:
		_hum.play()
	_hum.volume_db = db - 10.0
	_hum.pitch_scale = lerpf(0.9, 1.1, c)
	var interval := lerpf(0.58, 0.27, c)
	_step_t -= dt
	if _step_t <= 0.0:
		_step_t = interval
		_step_side = not _step_side
		var sp := _steps[1 if _step_side else 0]
		sp.global_position = bp + fwd.cross(Vector3.UP) * (0.5 if _step_side else -0.5)
		sp.volume_db = db
		sp.pitch_scale = (0.9 if _step_side else 1.0) * randf_range(0.95, 1.05)
		sp.play()
	_key_t -= dt
	if _key_t <= 0.0:
		_key_t = interval * randf_range(1.6, 2.2)
		_keys.volume_db = db + 3.0
		_keys.pitch_scale = randf_range(0.92, 1.08)
		_keys.play()
	_cough_t -= dt
	if _cough_t <= 0.0:
		_cough_t = randf_range(7.0, 13.0) * lerpf(1.4, 0.6, c)
		_cough.volume_db = db - 2.0
		_cough.pitch_scale = randf_range(0.9, 1.05)
		_cough.play()
	if pursuer.gap < 3.0:
		Juice.trauma = maxf(Juice.trauma, 0.10 * (1.0 - pursuer.gap / 3.0))
