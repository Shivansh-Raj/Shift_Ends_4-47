class_name OfficePlayer
extends CharacterBody3D
## THE SHIFT's first-person body: walk, hurry, look, carry paper (docs/office/PLAN.md 3.1).
## Salvaged from the runner's PlayerController (verbatim in spirit): mouse look per rendered frame with the per-frame clamp,
## the capsule + floor settings, the BLOCKERS #3 wall-slide fix and teleport(). Everything parkour (slide, dash, wall-run,
## double jump, HP, combat) is gone. "Up" is kept as a vector, not Vector3.UP, as cheap insurance for a later gravity edit
## (design decision D12); nothing sets it today.
## States: WALK (normal), LOCKED (a UI, dialogue or cutscene owns the body; look is frozen too), SEATED (Phase 5: in a
## chair; look clamped around the chair's facing; Space stands up). Sitting and standing are ACTIONS (sit / stand) that
## register the moment you press; the 0.5 s ease into or out of the chair only follows. FOCUSED (seated, using the computer)
## leans into a working pose where the screen and the hands on the keyboard are both in view; the mouse drives the
## computer's cursor instead of the head.

signal state_changed(old_state: int, new_state: int)
signal speed_class_changed(speed_class: String)   ## "still" | "walk" | "hurry": the future `move` action (Phase 2/4)

enum State { WALK, LOCKED, SEATED }

const LAYER_WORLD := 1
const LAYER_PLAYER := 4
const STAND_HEIGHT := 1.75
const RADIUS := 0.32
const EYE_BELOW_TOP := 0.13
const MAX_LOOK_PX_PER_FRAME := 220.0
const WALL_MIN_SLIDE_DEG := 3.0   ## BLOCKERS #3: slide off anything but a true head-on hit (never stop dead at a corner)
const SIT_T := 0.5                ## sit down / stand up ease (seconds)
const SEATED_EYE := 1.16          ## eye height in a desk chair
const SEAT_YAW := 110.0           ## seated look limits (degrees around the chair's facing)
const SEAT_PITCH := Vector2(-60.0, 40.0)

@export var cfg: OfficeMovementConfig

var state := State.WALK
var up := Vector3.UP
var speed_class := "still"
var head: Node3D
var camera_rig: OfficeCameraRig
var camera: Camera3D
var interactor: Interactor
var carry: Carry
var hands: OfficeHands
var phone: OfficePhone
var seat: Seat                    ## the chair you are in (SEATED), or null
var focused := false              ## seated and using the computer
var focus_target := Vector3.ZERO  ## what the working pose looks at (the monitor)
var _move_tw: Tween
var _seat_yaw := 0.0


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
	hands = OfficeHands.new()
	hands.name = "Hands"
	hands.player = self
	camera.add_child(hands)
	phone = OfficePhone.new()
	phone.name = "Phone"
	phone.player = self
	camera.add_child(phone)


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
	if seat:                                  # dev and tests: leave the chair without the ease (and without an action)
		seat.occupied(false, true)
		seat = null
		focused = false
		camera_rig.sit_drop = 0.0
		camera_rig.set_lean(Vector3.ZERO)
		_set_state(State.WALK)
	global_position = pos
	if hands:
		hands.snap()
	basis = Basis(Vector3.UP, deg_to_rad(yaw_deg))
	up = Vector3.UP
	head.rotation = Vector3(deg_to_rad(pitch_deg), 0, 0)
	velocity = Vector3.ZERO


## Aim the view at a world point (tests, scripted moments).
func look_at_point(p: Vector3) -> void:
	var dir := (p - camera.global_position).normalized()
	rotation.y = atan2(-dir.x, -dir.z)
	head.rotation.x = clampf(asin(clampf(dir.y, -1.0, 1.0)), deg_to_rad(-89.0), deg_to_rad(89.0))


## Hold E with paper and nothing to aim at: raise the top sheet and read what is printed on it (its FROZEN content).
func inspect_paper() -> void:
	if not carry.holding():
		return
	hands.inspecting = true
	var st := Shift.items.get_stack(String(carry.stack.id))
	if (st.get("content", {}) as Dictionary).has("routing") and String((Shift.replay.st().active as Dictionary).get("stage", "")) == "paper":
		Shift.replay_report("paper", true)                # R2: reading the routing slip is the sighting
	var w := OfficeWorld.of(self)
	if w:
		w.notice_read.emit(_Sheet.new(st, self))


class _Sheet:
	extends RefCounted
	var st: Dictionary
	var p: OfficePlayer
	func _init(s: Dictionary, pl: OfficePlayer) -> void:
		st = s
		p = pl
	func reader_text() -> String:
		var c: Dictionary = st.content
		var f: Dictionary = c.get("fields", {})
		var lines := ["%s" % String(c.get("title", "")).to_upper(), "File: %s" % c.get("file", "")]
		for k in ["footer", "date", "distribution", "pages"]:
			if f.has(k):
				lines.append("%s: %s" % [String(k).capitalize(), str(f[k])])
		lines.append("Classification: %s" % String(c.get("classification", "")).to_upper())
		lines.append("Job reference stamp: %s" % (String(c.job_ref) if String(c.get("job_ref", "")) != "" else "none"))
		if c.has("routing"):                   # R2: a routing slip clipped to it
			lines.append("Routing slip: From %s · %s · %s" % [String(c.routing.from), ShiftTime.format_12h(int(c.routing.t)), String(c.routing.get("note", ""))])
		if c.has("stamps"):                    # T3: initials on the form (who, when)
			lines.append("Initialled: %s" % ", ".join((c.stamps as Array).map(func(x: Dictionary) -> String:
				return "%s (%s)" % [{"hr": "HR", "mgmt": "Management"}.get(String(x.office), String(x.office)), ShiftTime.format_12h(int(x.t))])))
		lines.append("\n%d %s in your hands." % [int(st.copies), "copy" if int(st.copies) == 1 else "copies"])
		return "\n".join(lines)
	## H3: the cover (what reader_text says) and then the pages printed on it, if the document has words.
	func pages() -> Array:
		var out := [reader_text()]
		for pg: Dictionary in (st.content as Dictionary).get("text", []):
			out.append(Paperwork.page_text(pg))
		return out
	func signature() -> bool:
		return bool((st.content as Dictionary).get("signed", false))
	func doc_id() -> String:
		return String(st.get("doc", ""))
	## H5 (the Printer Strip): its last frame is you, now: the scan runs when you reach it.
	func scan_on_page(i: int, n: int) -> bool:
		return bool((st.content as Dictionary).get("strip", false)) and i == n - 1
	func on_close() -> void:
		p.hands.inspecting = false


func set_locked(on: bool) -> void:
	if on:
		_set_state(State.LOCKED)
	else:
		_set_state(State.SEATED if seat else State.WALK)


## Sit in a chair: the action first (it may be refused), then the ease (instant = no ease: the start of the shift, loads).
## record = false: the state already says you are seated (a loaded save): just put the body there.
func sit_at(s: Seat, instant := false, record := true) -> bool:
	if seat or state == State.LOCKED:
		return false
	if record and Shift.active and not bool(Shift.perform({"verb": "sit", "args": {"seat": String(s.object_id)}}).allowed):
		return false
	seat = s
	_seat_yaw = s.global_rotation.y
	velocity = Vector3.ZERO
	_set_state(State.SEATED)
	s.occupied(true, instant)
	var to := s.sit_position()
	_ease_body(to, _seat_yaw, STAND_HEIGHT - EYE_BELOW_TOP - SEATED_EYE, instant)
	if instant and hands:
		hands.desk = s.get_meta("desk") if s.has_meta("desk") else null      # (a meeting chair has no desk)
		hands.snap()
	return true


func stand_up(instant := false) -> bool:
	if seat == null:
		return false
	set_focus(false)
	if Shift.active and String(Shift.fact("player.seat")) != "":       # (the state may already say standing: a dev restart)
		if not bool(Shift.perform({"verb": "stand", "args": {"seat": String(seat.object_id)}}).allowed):
			return false
	var s := seat
	seat = null
	s.occupied(false, instant)
	_set_state(State.WALK)
	_ease_body(s.stand_position(), rotation.y, 0.0, instant)
	return true


## Lean into the computer (seated only). The head turns toward `target` and the camera eases into the working pose.
func set_focus(on: bool, target := Vector3.ZERO) -> void:
	if on and seat == null:
		return
	focused = on
	if on:
		focus_target = target
	camera_rig.set_lean(Vector3(0, -0.02, -0.12) if on else Vector3.ZERO)


func _ease_body(to: Vector3, yaw: float, drop: float, instant: bool) -> void:
	if _move_tw:
		_move_tw.kill()
	if instant:
		global_position = to
		rotation.y = yaw
		camera_rig.sit_drop = drop
		return
	_move_tw = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_move_tw.tween_property(self, "global_position", to, SIT_T)
	_move_tw.tween_property(self, "rotation:y", _nearest_angle(rotation.y, yaw), SIT_T)
	_move_tw.tween_property(camera_rig, "sit_drop", drop, SIT_T)


static func _nearest_angle(from: float, to: float) -> float:
	return from + wrapf(to - from, -PI, PI)


# --------------------------------------------------------------------- frame

func _process(_dt: float) -> void:
	# mouse look per rendered frame (not per physics tick) for snappy aim
	if focused:
		_focus_look(_dt)
		InputRouter.take_look()                  # the mouse belongs to the computer's cursor while focused
		return
	var look := InputRouter.take_look()
	if look == Vector2.ZERO or state == State.LOCKED:
		return
	look = look.limit_length(MAX_LOOK_PX_PER_FRAME)   # a hitch must never dump a pile of mouse movement into one frame
	var s := InputRouter.look_sensitivity * Game.mouse_sens
	rotate_object_local(Vector3.UP, -look.x * s)
	head.rotation.x = clampf(head.rotation.x - look.y * s, deg_to_rad(-89.0), deg_to_rad(89.0))
	if state == State.SEATED and (_move_tw == null or not _move_tw.is_running()):
		var rel := wrapf(rotation.y - _seat_yaw, -PI, PI)
		rotation.y = _seat_yaw + clampf(rel, deg_to_rad(-SEAT_YAW), deg_to_rad(SEAT_YAW))
		head.rotation.x = clampf(head.rotation.x, deg_to_rad(SEAT_PITCH.x), deg_to_rad(SEAT_PITCH.y))


## Seated and focused: the head eases toward the monitor (no mouse look; the cursor has the mouse).
func _focus_look(dt: float) -> void:
	var to := focus_target - head.global_position
	var want_yaw := atan2(-to.x, -to.z)
	var want_pitch := asin(clampf(to.normalized().y, -1.0, 1.0)) - deg_to_rad(9.0)   # a little low: the hands stay in view
	var k := 1.0 - exp(-7.0 * dt)
	rotation.y = lerp_angle(rotation.y, want_yaw, k)
	head.rotation.x = lerpf(head.rotation.x, want_pitch, k)


func _physics_process(dt: float) -> void:
	up_direction = up
	if state == State.SEATED:
		velocity = Vector3.ZERO
		if not focused and InputRouter.buffered("jump", 0.15):
			InputRouter.consume("jump")
			stand_up()
		return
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
