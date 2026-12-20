class_name Viewmodel
extends Node3D
## First-person hands + weapons (placeholder: chunky boxes, procedural animation).
##
## SWAP PIPELINE: gameplay only calls play_melee / play_heavy / play_parry /
## play_shot / muzzle_position. Replace the body of this class (or build
## AnimatedSprite3D hands inside it) with final pixel art and nothing else
## changes. Draws on top of the world (no depth test) so it never clips walls.

# --- rest poses ---
const R_POS := Vector3(0.40, -0.34, -0.60)
const R_ROT := Vector3(14.0, 6.0, 0.0)
const L_POS := Vector3(-0.34, -0.33, -0.52)
const L_ROT := Vector3(8.0, -8.0, 0.0)

# --- animation poses (offsets added to rest): [pos, euler degrees] ---
const MELEE := [
	{"wind": [Vector3(0.24, 0.02, 0.14), Vector3(10, -48, 20)], "strike": [Vector3(-0.42, 0.04, -0.22), Vector3(-8, 62, -26)]},
	{"wind": [Vector3(-0.34, 0.04, 0.12), Vector3(0, 52, -24)], "strike": [Vector3(0.44, -0.02, -0.20), Vector3(-10, -64, 28)]},
	{"wind": [Vector3(0.04, 0.32, 0.20), Vector3(62, 0, 0)], "strike": [Vector3(-0.04, -0.20, -0.40), Vector3(-58, 0, 0)]},
]
const HEAVY := {"wind": [Vector3(0.10, -0.40, 0.16), Vector3(-42, 14, 14)], "strike": [Vector3(-0.04, 0.36, -0.42), Vector3(74, -6, 0)]}
const PARRY_POSE := [Vector3(-0.30, 0.20, -0.02), Vector3(8, 30, 84)]

var player: PlayerController
var _cam: Camera3D

var _r: Node3D
var _l: Node3D
var _blade_mat: StandardMaterial3D
var _edge_mat: StandardMaterial3D
var _cyl: MeshInstance3D
var _muzzle: Node3D
var _flash_mesh: MeshInstance3D

var _keys: Array = []
var _t := 0.0
var _dur := 0.0
var _playing := false
var _hold_until := -1.0       ## parry: hold the pose until this time

var _kick := 0.0
var _cyl_angle := 0.0
var _cyl_target := 0.0
var _flash_t := 0.0
var _glow := 0.0              ## 0..1 parry-tell glow
var _bob_phase := 0.0
var _lag := Vector2.ZERO
var _prev_fwd := Vector3.FORWARD
var _clock := 0.0
var _prio := 20


func _ready() -> void:
	_cam = get_parent() as Camera3D
	_build()


func _mat(color: Color, emit := 0.0, emit_color := Color.BLACK) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.no_depth_test = true
	m.render_priority = _prio
	_prio += 1
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.emission_enabled = true
	m.emission = emit_color if emit > 0.0 else color
	m.emission_energy_multiplier = emit if emit > 0.0 else 0.35   # never fully dark in dark rooms
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: StandardMaterial3D, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	parent.add_child(mi)
	return mi


func _build() -> void:
	var skin := Color(0.85, 0.66, 0.55)
	# ---- right arm: the blade ----
	_r = Node3D.new()
	_r.name = "RightArm"
	add_child(_r)
	_box(_r, Vector3(0.15, 0.15, 0.55), Vector3(0.0, -0.04, 0.38), _mat(Color(0.30, 0.16, 0.55)))        # sleeve (Anomaly violet)
	_box(_r, Vector3(0.17, 0.17, 0.06), Vector3(0.0, -0.04, 0.12), _mat(Color(0.75, 0.55, 1.0), 1.2))   # cuff trim
	_box(_r, Vector3(0.10, 0.10, 0.12), Vector3(0.0, 0.0, 0.0), _mat(skin))                              # hand
	_box(_r, Vector3(0.04, 0.04, 0.18), Vector3(0.0, 0.0, -0.04), _mat(Color(0.12, 0.10, 0.16)))         # grip
	_box(_r, Vector3(0.22, 0.035, 0.05), Vector3(0.0, 0.0, -0.14), _mat(Color(0.8, 0.7, 0.45), 0.8))     # guard
	_blade_mat = _mat(Color(0.82, 0.85, 0.95), 0.5)
	_box(_r, Vector3(0.016, 0.07, 0.86), Vector3(0.0, 0.0, -0.60), _blade_mat)                           # blade
	_edge_mat = _mat(Color(0.7, 0.45, 1.0), 2.0, Color(0.6, 0.35, 1.0))
	_box(_r, Vector3(0.02, 0.014, 0.86), Vector3(0.0, 0.034, -0.60), _edge_mat)                          # glowing edge

	# ---- left arm: the revolver ----
	_l = Node3D.new()
	_l.name = "LeftArm"
	add_child(_l)
	_box(_l, Vector3(0.15, 0.15, 0.55), Vector3(0.0, -0.04, 0.38), _mat(Color(0.22, 0.34, 0.55)))        # sleeve (Azrael cold)
	_box(_l, Vector3(0.17, 0.17, 0.06), Vector3(0.0, -0.04, 0.12), _mat(Color(0.7, 0.9, 1.0), 1.2))
	_box(_l, Vector3(0.10, 0.10, 0.12), Vector3(0.0, 0.0, 0.0), _mat(skin))
	var gun_dark := _mat(Color(0.16, 0.16, 0.20))
	_box(_l, Vector3(0.05, 0.12, 0.07), Vector3(0.0, -0.02, 0.0), gun_dark, Vector3(-18, 0, 0))          # grip
	_box(_l, Vector3(0.055, 0.075, 0.24), Vector3(0.0, 0.07, -0.13), gun_dark)                           # frame
	_box(_l, Vector3(0.032, 0.032, 0.22), Vector3(0.0, 0.085, -0.34), _mat(Color(0.3, 0.3, 0.36)))       # barrel
	var cm := CylinderMesh.new()
	cm.top_radius = 0.048
	cm.bottom_radius = 0.048
	cm.height = 0.08
	cm.radial_segments = 6
	_cyl = MeshInstance3D.new()
	_cyl.mesh = cm
	_cyl.material_override = _mat(Color(0.45, 0.45, 0.52))
	_cyl.position = Vector3(0.0, 0.07, -0.10)
	_cyl.rotation_degrees = Vector3(90, 0, 0)
	_l.add_child(_cyl)
	_muzzle = Node3D.new()
	_muzzle.position = Vector3(0.0, 0.085, -0.46)
	_l.add_child(_muzzle)
	var fm := _mat(Color(1.0, 0.95, 0.8), 4.0, Color(1.0, 0.9, 0.6))
	_flash_mesh = _box(_muzzle, Vector3(0.09, 0.09, 0.03), Vector3.ZERO, fm)
	_flash_mesh.visible = false
	_apply(Vector3.ZERO, Vector3.ZERO, Vector2.ZERO)


# ----------------------------------------------------------------- animation API

func play_melee(index: int, windup: float, active: float, recover: float) -> void:
	var p: Dictionary = MELEE[index % 3]
	_start([
		_key(0.0, [Vector3.ZERO, Vector3.ZERO], "out"),
		_key(maxf(windup, 0.001), p.wind, "out"),
		_key(windup + active, p.strike, "out"),
		_key(windup + active + recover, [Vector3.ZERO, Vector3.ZERO], "smooth"),
	])
	_glow = 0.0


func play_heavy(windup: float, active: float, recover: float) -> void:
	_start([
		_key(0.0, [Vector3.ZERO, Vector3.ZERO], "out"),
		_key(maxf(windup, 0.001), HEAVY.wind, "smooth"),
		_key(windup + active, HEAVY.strike, "out"),
		_key(windup + active + recover, [Vector3.ZERO, Vector3.ZERO], "smooth"),
	])


func play_parry(window: float, recover: float) -> void:
	_start([
		_key(0.0, [Vector3.ZERO, Vector3.ZERO], "out"),
		_key(0.04, PARRY_POSE, "out"),
		_key(window, PARRY_POSE, "smooth"),
		_key(window + recover, [Vector3.ZERO, Vector3.ZERO], "smooth"),
	])
	_glow = 1.0
	_hold_until = window


func parry_success() -> void:
	_glow = 1.6
	if _playing and _hold_until > 0.0:
		_t = _hold_until   # skip straight to the recovery half of the animation
		_hold_until = -1.0


func play_shot() -> void:
	_kick = 1.0
	_cyl_target += TAU / 6.0
	_flash_t = 0.05
	_flash_mesh.visible = true
	_flash_mesh.rotation_degrees.z = randf() * 90.0


func play_power(_kind: String) -> void:
	play_shot()


## hooks the modelled hands use; the placeholder ignores them
func contact(_big: bool) -> void:
	pass


func finisher() -> void:
	pass


func shove() -> void:
	pass


func muzzle_position() -> Vector3:
	return _muzzle.global_position


func _key(t: float, pose: Array, ease_kind: String) -> Dictionary:
	return {"t": t, "pos": pose[0], "rot": pose[1], "ease": ease_kind}


func _start(keys: Array) -> void:
	_keys = keys
	_t = 0.0
	_dur = keys[keys.size() - 1].t
	_playing = true
	_hold_until = -1.0


func _sample() -> Array:
	if not _playing:
		return [Vector3.ZERO, Vector3.ZERO]
	for i in range(1, _keys.size()):
		var k1: Dictionary = _keys[i]
		if _t <= k1.t:
			var k0: Dictionary = _keys[i - 1]
			var span := maxf(k1.t - k0.t, 0.0001)
			var u := clampf((_t - k0.t) / span, 0.0, 1.0)
			u = (1.0 - pow(1.0 - u, 3.0)) if k1.ease == "out" else smoothstep(0.0, 1.0, u)
			return [(k0.pos as Vector3).lerp(k1.pos, u), (k0.rot as Vector3).lerp(k1.rot, u)]
	_playing = false
	return [Vector3.ZERO, Vector3.ZERO]


# ----------------------------------------------------------------------- per frame

func _process(dt: float) -> void:
	_clock += dt
	if _playing:
		_t += dt
	var pose := _sample()

	# idle sway + movement bob + camera-lag
	var sway := Vector3(sin(_clock * 1.6) * 0.004, sin(_clock * 2.1) * 0.005, 0.0)
	var rot_extra := Vector3.ZERO
	var l_extra_pos := Vector3.ZERO
	var l_extra_rot := Vector3.ZERO
	if player:
		var speed := player.horizontal_speed()
		var moving := player.state == PlayerController.State.GROUND and speed > 2.0
		if moving:
			_bob_phase += speed * 0.5 * dt
			sway += Vector3(sin(_bob_phase) * 0.012, -absf(sin(_bob_phase)) * 0.016, 0.0) * clampf(speed / 12.0, 0.0, 1.2)
		match player.state:
			PlayerController.State.SLIDE:
				sway += Vector3(0.0, -0.06, 0.04)
				rot_extra += Vector3(0, 0, 14)
				l_extra_pos += Vector3(0.0, -0.05, 0.02)
				l_extra_rot += Vector3(0, 0, -12)
			PlayerController.State.DASH:
				sway += Vector3(0.0, -0.02, 0.10)
				l_extra_pos += Vector3(0.0, -0.02, 0.10)
			PlayerController.State.WALLRUN:
				rot_extra += Vector3(0, 0, -player.wall_side() * 10.0)
				l_extra_rot += Vector3(0, 0, -player.wall_side() * 10.0)
	if _cam:
		var fwd := -_cam.global_basis.z
		var d := fwd - _prev_fwd
		_prev_fwd = fwd
		var target := Vector2(-d.dot(_cam.global_basis.x), -d.dot(_cam.global_basis.y)) * 3.0
		_lag = _lag.lerp(target.limit_length(0.08), 1.0 - exp(-14.0 * dt))
	_apply(pose[0] + sway, pose[1] + rot_extra, _lag)
	_l.position = L_POS + l_extra_pos + Vector3(_lag.x * 0.7, _lag.y * 0.7, 0.0) + Vector3(sway.x * -0.6, sway.y, 0.0)
	_kick = maxf(0.0, _kick - dt * 7.0)
	_l.position += Vector3(0.0, 0.03, 0.12) * _kick
	_l.rotation_degrees = L_ROT + l_extra_rot + Vector3(22.0 * _kick, 0, 0)
	_cyl_angle = lerpf(_cyl_angle, _cyl_target, 1.0 - exp(-24.0 * dt))
	_cyl.rotation_degrees = Vector3(90, 0, rad_to_deg(_cyl_angle))

	if _flash_t > 0.0:
		_flash_t -= dt
		if _flash_t <= 0.0:
			_flash_mesh.visible = false

	# parry tell: blade + edge glow cyan-white
	if _hold_until > 0.0 and _t >= _hold_until:
		_hold_until = -1.0
	if _hold_until < 0.0:
		_glow = maxf(0.0, _glow - dt * 3.0)
	var g := clampf(_glow, 0.0, 1.0)
	_edge_mat.emission = Color(0.6, 0.35, 1.0).lerp(Color(0.5, 1.0, 1.0), g)
	_edge_mat.emission_energy_multiplier = 2.0 + 6.0 * clampf(_glow, 0.0, 1.6)
	_blade_mat.emission = Color(0.82, 0.85, 0.95).lerp(Color(0.6, 1.0, 1.0), g)
	_blade_mat.emission_energy_multiplier = 0.5 + 3.0 * g


func _apply(pos: Vector3, rot: Vector3, lag: Vector2) -> void:
	_r.position = R_POS + pos + Vector3(lag.x, lag.y, 0.0)
	_r.rotation_degrees = R_ROT + rot
