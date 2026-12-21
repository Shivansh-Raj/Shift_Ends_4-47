class_name CameraRig
extends Node3D
## First-person camera feel: eye height (slide), head-bob, landing dip, wall-run
## roll, speed/dash FOV kick, and trauma-based screen shake. Pure presentation:
## it reads player state and never affects movement.

var player: PlayerController
var camera: Camera3D

var _eye_y := 1.62
var sit_drop := 0.0          ## Run Mode SEATED scene: metres the eye sinks into the chair
var _bob_phase := 0.0
var _bob := Vector2.ZERO
var _dip := 0.0
var _roll := 0.0
var stagger := 0.0          ## gore-chaos hurt feedback: 1 = a full stagger, decays over a second (visual only: you still run straight)
var _stag_t := 0.0
var _fov := 90.0
var _dash_punch := 0.0
var _kick := 0.0
var _noise := FastNoiseLite.new()
var _noise_t := 0.0


func _init() -> void:
	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.near = 0.05
	camera.far = 300.0
	add_child(camera)
	_noise.frequency = 1.0
	_noise.seed = 3


func _ready() -> void:
	camera.make_current()
	_fov = player.cfg.base_fov
	player.landed.connect(_on_landed)
	player.dashed.connect(func() -> void: _dash_punch = 1.0; add_trauma(0.18))
	player.jumped.connect(func(kind: String) -> void: if kind == "wall": add_trauma(0.15))


func add_trauma(amount: float) -> void:
	Juice.shake(amount)


## Recoil: pitch the view up by `pitch` radians; springs back on its own.
func kick(pitch: float) -> void:
	_kick = minf(_kick + pitch, deg_to_rad(6.0))


func _on_landed(impact: float) -> void:
	_dip = -clampf(impact / 30.0, 0.0, 1.0) * player.cfg.landing_dip
	if impact > 14.0:
		add_trauma(clampf((impact - 14.0) / 40.0, 0.0, 0.5))


func _process(dt: float) -> void:
	if player == null:
		return
	var cfg := player.cfg
	var k := 1.0 - exp(-18.0 * dt)

	# eye height (smooth drop into slide)
	_eye_y = lerpf(_eye_y, player.eye_height(), k)
	player.head.position.y = _eye_y - sit_drop

	# head-bob
	var speed := player.horizontal_speed()
	var bobbing := player.state == PlayerController.State.GROUND and speed > 2.0
	if bobbing:
		_bob_phase += speed * 0.5 * dt
		var target := Vector2(sin(_bob_phase) * 0.5, absf(sin(_bob_phase))) * cfg.bob_amount
		_bob = _bob.lerp(target, k)
	else:
		_bob = _bob.lerp(Vector2.ZERO, 1.0 - exp(-8.0 * dt))

	# landing dip spring back
	_dip = lerpf(_dip, 0.0, 1.0 - exp(-9.0 * dt))

	# roll: wall tilt + slight strafe lean
	var strafe := InputRouter.axis("move_left", "move_right")
	var roll_target := deg_to_rad(cfg.wallrun_tilt_deg) * player.wall_side()  # tilt away from the wall
	roll_target += deg_to_rad(-strafe * 1.2) if player.state != PlayerController.State.WALLRUN else 0.0
	if stagger > 0.0:
		_stag_t += dt
		stagger = maxf(0.0, stagger - dt)
		roll_target += sin(_stag_t * 11.0) * deg_to_rad(3.2) * stagger
	_roll = lerpf(_roll, roll_target, 1.0 - exp(-10.0 * dt))

	# FOV: speed kick, slide, dash punch
	_dash_punch = maxf(0.0, _dash_punch - dt * 5.0)
	var speed_t := clampf((speed - cfg.walk_speed) / maxf(cfg.dash_exit_speed - cfg.walk_speed, 1.0), 0.0, 1.0)
	var fov_target := cfg.base_fov + cfg.speed_fov_kick * speed_t + cfg.dash_fov_kick * _dash_punch
	if player.state == PlayerController.State.SLIDE:
		fov_target += 4.0
	_fov = lerpf(_fov, fov_target, 1.0 - exp(-10.0 * dt))
	camera.fov = _fov

	# screen shake (trauma^2, noise driven)
	_kick = lerpf(_kick, 0.0, 1.0 - exp(-12.0 * dt))
	var shake := Juice.trauma * Juice.trauma
	_noise_t += dt * 40.0
	var sx := _noise.get_noise_2d(_noise_t, 0.0) * shake
	var sy := _noise.get_noise_2d(0.0, _noise_t) * shake
	var sr := _noise.get_noise_2d(_noise_t, 50.0) * shake

	var sway := sin(_stag_t * 5.5) * 0.05 * stagger
	camera.position = Vector3(_bob.x + sx * 0.08 + sway, _bob.y + _dip + sy * 0.08 - absf(sway) * 0.6, 0.0)
	camera.rotation = Vector3(sy * 0.04 + _kick, sx * 0.04, _roll + sr * 0.05)
