class_name OfficePlayer
extends CharacterBody3D
## THE SHIFT's first-person body: walk, hurry, look, carry paper (docs/office/PLAN.md 3.1).
## Salvaged from the runner's PlayerController (verbatim in spirit): mouse look per rendered frame with the per-frame clamp,
## the capsule + floor settings, the BLOCKERS #3 wall-slide fix and teleport(). Everything parkour (slide, dash, wall-run,
## double jump, HP, combat) is gone. "Up" is kept as a vector, not Vector3.UP, as cheap insurance for a later gravity edit
## (design decision D12); nothing sets it today.
## States: WALK (normal), LOCKED (a UI, dialogue or cutscene owns the body; look is frozen too).
## SEATED and INSPECT arrive with the phases that need them (5 and 3).

signal state_changed(old_state: int, new_state: int)
signal speed_class_changed(speed_class: String)   ## "still" | "walk" | "hurry": the future `move` action (Phase 2/4)

enum State { WALK, LOCKED }

const LAYER_WORLD := 1
const LAYER_PLAYER := 4
const STAND_HEIGHT := 1.75
const RADIUS := 0.32
const EYE_BELOW_TOP := 0.13
const MAX_LOOK_PX_PER_FRAME := 220.0
const WALL_MIN_SLIDE_DEG := 3.0   ## BLOCKERS #3: slide off anything but a true head-on hit (never stop dead at a corner)

@export var cfg: OfficeMovementConfig

var state := State.WALK
var up := Vector3.UP
var speed_class := "still"
var head: Node3D
var camera_rig: OfficeCameraRig
var camera: Camera3D
var interactor: Interactor
var carry: Carry
var hands: HandsPresenter


func _ready() -> void:
	if cfg == null:
		cfg = load("res://config/office_movement.tres")
	add_to_group("office_player")
	collision_layer = LAYER_PLAYER
	collision_mask = LAYER_WORLD
	floor_snap_length = 0.3
	floor_max_angle = deg_to_rad(46.0)
	floor_stop_on_slope = true
	floor_block_on_wall = true
	wall_min_slide_angle = deg_to_rad(WALL_MIN_SLIDE_DEG)
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED

	var shape := CapsuleShape3D.new()
	shape.radius = RADIUS
	shape.height = STAND_HEIGHT
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0, STAND_HEIGHT * 0.5, 0)
	add_child(col)

	head = Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, STAND_HEIGHT - EYE_BELOW_TOP, 0)
	add_child(head)
	camera_rig = OfficeCameraRig.new()
	camera_rig.name = "CameraRig"
	camera_rig.player = self
	head.add_child(camera_rig)
	camera = camera_rig.camera

	carry = Carry.new()
	carry.name = "Carry"
	add_child(carry)
	interactor = Interactor.new()
	interactor.name = "Interactor"
	interactor.player = self
	camera.add_child(interactor)
	hands = HandsPresenter.new()
	hands.name = "Hands"
	hands.carry = carry
	camera.add_child(hands)


# ---------------------------------------------------------------- public API

func eye_height() -> float:
	return STAND_HEIGHT - EYE_BELOW_TOP


func horizontal_speed() -> float:
	return (velocity - up * velocity.dot(up)).length()


func max_speed() -> float:
	var s := cfg.hurry_speed if InputRouter.held("hurry") else cfg.walk_speed
	if carry.holding():
		s = minf(s, cfg.carry_speed)
	return s


func teleport(pos: Vector3, yaw_deg := 0.0, pitch_deg := 0.0) -> void:
	global_position = pos
	basis = Basis(Vector3.UP, deg_to_rad(yaw_deg))
	up = Vector3.UP
	head.rotation = Vector3(deg_to_rad(pitch_deg), 0, 0)
	velocity = Vector3.ZERO


## Aim the view at a world point (tests, scripted moments).
func look_at_point(p: Vector3) -> void:
	var dir := (p - camera.global_position).normalized()
	rotation.y = atan2(-dir.x, -dir.z)
	head.rotation.x = clampf(asin(clampf(dir.y, -1.0, 1.0)), deg_to_rad(-89.0), deg_to_rad(89.0))


func set_locked(on: bool) -> void:
	_set_state(State.LOCKED if on else State.WALK)


# --------------------------------------------------------------------- frame

func _process(_dt: float) -> void:
	# mouse look per rendered frame (not per physics tick) for snappy aim
	var look := InputRouter.take_look()
	if look == Vector2.ZERO or state == State.LOCKED:
		return
	look = look.limit_length(MAX_LOOK_PX_PER_FRAME)   # a hitch must never dump a pile of mouse movement into one frame
	var s := InputRouter.look_sensitivity * Game.mouse_sens
	rotate_object_local(Vector3.UP, -look.x * s)
	head.rotation.x = clampf(head.rotation.x - look.y * s, deg_to_rad(-89.0), deg_to_rad(89.0))


func _physics_process(dt: float) -> void:
	up_direction = up
	var h := velocity - up * velocity.dot(up)
	var v := velocity.dot(up)
	var wish := Vector3.ZERO
	if state == State.WALK:
		var mv := Vector2(InputRouter.axis("move_left", "move_right"), InputRouter.axis("move_back", "move_forward"))
		if mv.length() > 1.0:
			mv = mv.normalized()
		wish = basis.x * mv.x - basis.z * mv.y
	if wish.length() < 0.05:
		h = h.move_toward(Vector3.ZERO, cfg.friction * dt)
	else:
		h = h.move_toward(wish.normalized() * max_speed() * wish.length(), cfg.accel * dt)
	v = 0.0 if is_on_floor() and v < 0.0 else v - cfg.gravity * dt
	velocity = h + up * v
	move_and_slide()
	_update_speed_class()


func _update_speed_class() -> void:
	var sp := horizontal_speed()
	var c := "still" if sp < 0.4 else ("hurry" if sp > (cfg.walk_speed + cfg.hurry_speed) * 0.5 else "walk")
	if c != speed_class:
		speed_class = c
		speed_class_changed.emit(c)


func _set_state(s: State) -> void:
	if s == state:
		return
	var old := state
	state = s
	if s == State.LOCKED:
		velocity = Vector3.ZERO
	state_changed.emit(old, s)
