class_name OfficeCameraRig
extends Node3D
## First-person camera for THE SHIFT. Pure presentation: it reads the player and never affects movement.
## Kept from the runner's CameraRig: head-bob, trauma shake through Juice (noise driven), the `sit_drop` eye sink (the chair),
## FOV smoothing. Dropped: wall-run roll, speed and dash FOV kicks, stagger.
## `focus` (0..1) narrows the FOV a little: the WORK TUNNEL presentation hook (set by the awareness model in Phase 9).
## Phase 5: `lean` (the working pose at the computer, eased), and EXHAUSTION from the shift clock: the bob gets a little
## heavier and slower and the seated posture sinks a few centimetres as the night goes on. Never the mouse: exhaustion
## must not make looking or aiming unreliable.

var player: OfficePlayer
var camera: Camera3D
var focus := 0.0                ## 0..1, WORK TUNNEL
var sit_drop := 0.0             ## metres the eye sinks (seats, the chair)
var _bob_phase := 0.0
var _bob := Vector2.ZERO
var _fov := 75.0
var _noise := FastNoiseLite.new()
var _noise_t := 0.0
var sip := 0.0                    ## 0..1 the head tips back a little while drinking (OfficeHands)
var lean := Vector3.ZERO          ## current working-pose offset (eased toward _lean_target)
var _lean_target := Vector3.ZERO


func set_lean(v: Vector3) -> void:
	_lean_target = v


## 0 at 23:00 .. 1 at the 04:44 stall (the shift clock), 0 without a shift.
static func fatigue() -> float:
	if not Shift.active or Shift.ws == null:
		return 0.0
	var a := Content.shift_start_s()
	var b := Content.time(String(Content.clock.get("stall_at", "04:44")))
	return clampf(float(Shift.ws.t() - a) / maxf(float(b - a), 1.0), 0.0, 1.0)


func _init() -> void:
	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.near = 0.04
	camera.far = 200.0
	add_child(camera)
	_noise.frequency = 1.0
	_noise.seed = 7


func _ready() -> void:
	camera.make_current()
	_fov = player.cfg.base_fov
	camera.fov = _fov


func _process(dt: float) -> void:
	if player == null:
		return
	var cfg := player.cfg
	var f := fatigue()
	var slump := 0.035 * f if player.state == OfficePlayer.State.SEATED else 0.0
	player.head.position.y = player.eye_height() - sit_drop - slump
	lean = lean.lerp(_lean_target, 1.0 - exp(-6.0 * dt))

	var speed := player.horizontal_speed()
	if speed > 0.4 and player.is_on_floor():
		_bob_phase += speed * cfg.bob_rate * PI * dt * (1.0 - 0.12 * f)
		var target := Vector2(sin(_bob_phase) * 0.5, absf(sin(_bob_phase))) * cfg.bob_amount * (1.0 + 0.3 * f)
		_bob = _bob.lerp(target, 1.0 - exp(-14.0 * dt))
	else:
		_bob = _bob.lerp(Vector2.ZERO, 1.0 - exp(-8.0 * dt))

	var fov_target := cfg.base_fov - cfg.focus_fov_narrow * clampf(focus, 0.0, 1.0)
	_fov = lerpf(_fov, fov_target, 1.0 - exp(-4.0 * dt))
	camera.fov = _fov

	var shake := Juice.trauma * Juice.trauma * Game.shake_scale
	_noise_t += dt * 30.0
	var sx := _noise.get_noise_2d(_noise_t, 0.0) * shake
	var sy := _noise.get_noise_2d(0.0, _noise_t) * shake
	camera.position = Vector3(_bob.x + sx * 0.05, _bob.y + sy * 0.05, 0.0) + lean
	camera.rotation = Vector3(sy * 0.03 + deg_to_rad(10.0) * sip, sx * 0.03, 0.0)
