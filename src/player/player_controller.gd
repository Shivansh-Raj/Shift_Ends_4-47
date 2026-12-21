class_name PlayerController
extends CharacterBody3D
## First-person movement: sprint, slide, dash, double jump, wall-run, wall-jump,
## coyote time and input buffering.
##
## GRAVITY-DIRECTION AGNOSTIC: nothing here uses Vector3.UP/DOWN. `up` is the
## (smoothly rotating) inverse of Game.gravity_dir; the body's local Y axis is
## kept aligned to it, so yaw/strafing/camera all just work when gravity flips.
## All tuning comes from `cfg` (MovementConfig resource).

signal landed(impact_speed: float)
signal jumped(kind: String)
signal dashed
signal state_changed(old_state: int, new_state: int)
signal respawned
signal damaged(amount: float)
signal dodged
signal fell   ## Run Mode: dropped below kill_plane_y (the level catches you instead of respawning)

enum State { GROUND, AIR, SLIDE, DASH, WALLRUN }

const LAYER_WORLD := 1
const LAYER_WALLRUN := 2   # surfaces you may wall-run / wall-jump on
# (layer 4 = player, 8 = enemy bodies, 16 = enemy weak spots)
const LAYER_ENEMY := 8
const LAYER_WEAK := 16
const STAND_HEIGHT := 1.8
const SLIDE_HEIGHT := 0.9
const RADIUS := 0.4
const WALL_MIN_SLIDE_DEG := 3.0   # see _ready: below this you stop on a wall, above it you slide along
const EYE_BELOW_TOP := 0.18
const GRAV_ALIGN_RATE := 9.0   # exp smoothing of "up" when gravity flips
const GRAV_ALIGN_MIN := 3.0    # rad/s minimum so flips always finish
## RUN MODE rewrite blend ("horizon roll"): a smoothstep roll about the FORWARD axis (not a loop-the-loop), so
## you keep running the same way. SAFE-FRAME RULE: duration >= 0.4 s, so the peak roll rate is 1.5*pi/0.4 = 675 deg/s,
## and the player is immune to hazards/damage during the blend + a short grace (`safe_t`).
const BLEND_T := 0.4
const BLEND_T_COMFORT := 0.9      ## comfort option: slower and gentler
const SAFE_GRACE := 0.5
const MAX_ROLL_RATE_DEG := 700.0   ## the rule the test asserts

class Inp:
	var move := Vector2.ZERO        # x = right, y = forward (clamped length 1)
	var wish := Vector3.ZERO        # world-space horizontal wish vector (len<=1)
	var sprinting := true
	var jump_held := false
	var slide_held := false

@export var cfg: MovementConfig

var state := State.AIR
var up := Vector3.UP
var t := 0.0

var head: Node3D
var camera_rig: CameraRig
var camera: Camera3D
var combat: PlayerCombat
var max_health := 100.0
var health := 100.0

var respawn_xform := Transform3D.IDENTITY
var safe_t := 0.0                # > 0: just rewrote reality: no damage, no shutter slams
var last_roll_rate_deg := 0.0   # deg/s of the last gravity blend step (tests, tuning)
var _blend_t := -1.0            # >= 0 while a Run-Mode blend is running
var _blend_dur := BLEND_T
var _blend_axis := Vector3.FORWARD
var _blend_total := 0.0
var _blend_done := 0.0
var kill_plane_y := -60.0       # world-space Y below which we respawn (set by the level)
var kill_plane_up := 67.0       # ...and ABOVE which we have fallen off the world while gravity points up

var _shape: CapsuleShape3D
var _col: CollisionShape3D

# timers / counters
var _last_ground_t := -10.0
var _jumped_since_ground := false
var _jump_cut_ok := false
var _air_jumps_left := 0
var _pre_move_vvel := 0.0
var _dash_charges := 2.0
var _dash_timer := 0.0
var _dash_dir := Vector3.ZERO
var _dash_cd_until := 0.0
var _slide_cd_until := 0.0
var _slide_time := 0.0
var _slide_vel := Vector3.ZERO   # slide velocity along the floor plane (kept separately: move_and_slide flattens `velocity`)
var _wall_normal := Vector3.ZERO
var _wall_side := 0.0           # +1 wall on the right, -1 on the left (for camera tilt)
var _wallrun_time := 0.0
var _wallrun_dir := Vector3.ZERO
var _wallrun_speed := 0.0
var _wallrun_vy := 0.0
var _wallrun_block_until := 0.0
var _last_wall_t := -10.0
var _last_wall_normal := Vector3.ZERO
var _last_walljump_t := -10.0
var _last_walljump_normal := Vector3.ZERO
var _steer_lock_until := 0.0
var _dash_ready_prev := true

var _sfx := {}
var _loops := {}


func _ready() -> void:
	if cfg == null:
		cfg = load("res://config/movement.tres")
	collision_layer = 4   # player layer (checkpoint areas listen for it)
	add_to_group("player")
	collision_mask = LAYER_WORLD
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(47.0)
	floor_stop_on_slope = true
	floor_block_on_wall = true
	# BLOCKERS #3 (upside-down vault_row soft-lock): Godot's grounded default (15 deg) CANCELS all motion when you run into
	# a wall less than 15 deg off head-on, instead of sliding along it. Running at a bench corner ~15 deg off its face stopped
	# you dead; with steady input you stayed stopped forever. A runner should slide off anything but a true head-on hit.
	wall_min_slide_angle = deg_to_rad(WALL_MIN_SLIDE_DEG)
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	_dash_charges = float(cfg.dash_charges)
	_air_jumps_left = cfg.air_jumps

	_shape = CapsuleShape3D.new()
	_shape.radius = RADIUS
	_shape.height = STAND_HEIGHT
	_col = CollisionShape3D.new()
	_col.shape = _shape
	_col.position = Vector3(0, STAND_HEIGHT * 0.5, 0)
	add_child(_col)

	head = Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, STAND_HEIGHT - EYE_BELOW_TOP, 0)
	add_child(head)
	camera_rig = CameraRig.new()
	camera_rig.name = "CameraRig"
	camera_rig.player = self
	head.add_child(camera_rig)
	camera = camera_rig.camera

	combat = PlayerCombat.new()
	combat.name = "Combat"
	combat.player = self
	add_child(combat)

	_setup_audio()
	respawn_xform = global_transform if is_inside_tree() else Transform3D.IDENTITY


# ---------------------------------------------------------------- public API

func horizontal_speed() -> float:
	return _hvel().length()


func dash_charges_float() -> float:
	return _dash_charges


func wall_side() -> float:
	return _wall_side if state == State.WALLRUN else 0.0


func eye_height() -> float:
	return _shape.height - EYE_BELOW_TOP


func is_dash_invulnerable() -> bool:
	return state == State.DASH


func set_respawn_here() -> void:
	respawn_xform = global_transform


func teleport(pos: Vector3, yaw_deg := 0.0, pitch_deg := 0.0) -> void:
	global_position = pos
	basis = Basis(Vector3.UP, deg_to_rad(yaw_deg))
	up = Vector3.UP
	head.rotation = Vector3(deg_to_rad(pitch_deg), 0, 0)
	velocity = Vector3.ZERO
	_set_height(STAND_HEIGHT)
	_set_state(State.AIR)


## Apply damage. Returns false if the hit was avoided (dash i-frames).
var last_hurt_from := Vector3.ZERO   ## where the last hit came from (hurt feedback: which edge the spatter lands on)


func take_damage(amount: float, from_pos: Vector3) -> bool:
	if is_dash_invulnerable() or safe_t > 0.0:
		return false
	if not Game.run_mode:
		health -= amount * Rules.mod("dmg_to_player")   # Run Mode has no HP: the Pursuer listens to `damaged` and the Gap pays
	last_hurt_from = from_pos
	damaged.emit(amount * Rules.mod("dmg_to_player"))
	Juice.flash(Color(1.0, 0.1, 0.1), 0.35)
	Juice.shake(0.4)
	Juice.play("hurt", -4.0)
	var away := (global_position - from_pos)
	away -= up * away.dot(up)
	if away.length() > 0.01:
		add_impulse(away.normalized() * 4.0)
	if health <= 0.0 and not Game.run_mode:
		respawn()
	return true


## External push (melee lunge, launcher hop, knockback). Upward pushes lift us out of GROUND.
func add_impulse(v: Vector3) -> void:
	velocity += v
	if v.dot(up) > 1.0:
		_jumped_since_ground = true
		_set_state(State.AIR)


func refund_dash() -> void:
	_dash_charges = minf(float(cfg.dash_charges), _dash_charges + 1.0)


## DEV TOOL (off by default, Game.assist_speed): raises forward speed to a target so
## readability can be tested at a controlled 12-22 m/s. Never active in normal play.
func _apply_assist(dt: float) -> void:
	var target := Game.assist_speed
	if target <= 0.0 or not Game.dev or state == State.DASH or state == State.WALLRUN:
		return
	var fwd := _flat(-basis.z).normalized()
	if state == State.SLIDE:
		var f := _slide_vel.dot(fwd)
		if f < target:
			_slide_vel += fwd * (target - f) * minf(1.0, 6.0 * dt)
		return
	var h := _hvel()
	var f2 := h.dot(fwd)
	if f2 < target:
		velocity += fwd * (target - f2) * minf(1.0, 6.0 * dt)


## Wet floor etc.: add speed along the current heading (slide keeps its own velocity).
func boost_speed(dv: float, cap: float) -> void:
	if state == State.SLIDE:
		var l := _slide_vel.length()
		if l > 0.1 and l < cap:
			_slide_vel = _slide_vel.normalized() * minf(l + dv, cap)
	elif state == State.GROUND or state == State.AIR:
		var h := _hvel()
		var l2 := h.length()
		if l2 > 0.1 and l2 < cap:
			velocity += h.normalized() * minf(dv, cap - l2)


## Run Mode ledge-catch: place the player past a pit with some forward speed.
func catch_at(pos: Vector3, vel: Vector3) -> void:
	global_position = pos
	velocity = vel
	_slide_vel = Vector3.ZERO
	_set_height(STAND_HEIGHT)
	_set_state(State.AIR)


func respawn() -> void:
	health = max_health
	Game.reset_gravity()
	global_transform = respawn_xform
	up = Vector3.UP
	velocity = Vector3.ZERO
	_set_height(STAND_HEIGHT)
	_dash_charges = float(cfg.dash_charges)
	_set_state(State.AIR)
	respawned.emit()


func debug_text() -> String:
	return "state %s | speed %.1f (v %.1f)\nfloor %s | air jumps %d | dash %.1f/%d\nup %s" % [
		State.keys()[state], horizontal_speed(), velocity.dot(up), str(is_on_floor()),
		_air_jumps_left, _dash_charges, cfg.dash_charges, str(up.snapped(Vector3.ONE * 0.01)),
	]


# ------------------------------------------------------------------- frame

const MAX_LOOK_PX_PER_FRAME := 220.0
var last_look_px := 0.0


func _grav() -> float:
	return cfg.gravity * Rules.mod("gravity_scale")


func _process(_dt: float) -> void:
	# Mouse-look runs per rendered frame (not per physics tick) for snappy aim.
	var look := InputRouter.take_look()
	last_look_px = look.length()
	if look == Vector2.ZERO:
		return
	look = look.limit_length(MAX_LOOK_PX_PER_FRAME)   # a hitch must never dump a pile of mouse movement into one frame
	var s := InputRouter.look_sensitivity * Game.mouse_sens
	rotate_object_local(Vector3.UP, -look.x * s)
	head.rotation.x = clampf(head.rotation.x - look.y * s, deg_to_rad(-89.0), deg_to_rad(89.0))


func _physics_process(dt: float) -> void:
	t += dt
	_align_up(dt)
	up_direction = up
	_recharge_dash(dt)

	var inp := _read_input()
	var on_floor := is_on_floor()
	if on_floor:
		_last_ground_t = t
		if velocity.dot(up) <= 0.5:
			_jumped_since_ground = false
			_air_jumps_left = cfg.air_jumps

	_resolve_ground_air(on_floor)
	_try_dash(inp, on_floor)

	match state:
		State.GROUND: _tick_ground(dt, inp)
		State.AIR: _tick_air(dt, inp, on_floor)
		State.SLIDE: _tick_slide(dt, inp, on_floor)
		State.DASH: _tick_dash(dt, inp, on_floor)
		State.WALLRUN: _tick_wallrun(dt, inp, on_floor)

	_apply_assist(dt)
	_update_height()
	_update_loops()
	_pre_move_vvel = velocity.dot(up)
	move_and_slide()

	var below := global_position.y < kill_plane_y if Game.gravity_dir.y <= 0.5 else global_position.y > kill_plane_up
	if below:
		if Game.run_mode:
			fell.emit()
		else:
			respawn()


# --------------------------------------------------------------------- input

func _read_input() -> Inp:
	var i := Inp.new()
	i.move = Vector2(InputRouter.axis("move_left", "move_right"), InputRouter.axis("move_back", "move_forward"))
	if i.move.length() > 1.0:
		i.move = i.move.normalized()
	i.wish = basis.x * i.move.x - basis.z * i.move.y
	i.sprinting = cfg.auto_sprint != InputRouter.held("sprint")
	i.jump_held = InputRouter.held("jump")
	i.slide_held = InputRouter.held("slide")
	return i


# ------------------------------------------------------------------- helpers

func _hvel() -> Vector3:
	return velocity - up * velocity.dot(up)


func _flat(v: Vector3) -> Vector3:
	return v - up * v.dot(up)


func _steer(h: Vector3, target_dir: Vector3, max_angle: float) -> Vector3:
	## Rotate horizontal vector `h` toward `target_dir` without changing its length.
	var speed := h.length()
	if speed < 0.001 or max_angle <= 0.0:
		return h
	var cur := h / speed
	var ang := cur.angle_to(target_dir)
	if ang < 0.0001:
		return h
	var axis := cur.cross(target_dir)
	axis = up if axis.length() < 1e-4 else axis.normalized()
	return h.rotated(axis, minf(ang, max_angle))


func _begin_blend(target: Vector3) -> void:
	_blend_total = up.angle_to(target)
	var axis := up.cross(target)
	if axis.length() < 1e-4:
		axis = -basis.z          # 180 deg flip: roll about the run direction so the horizon rolls and you keep going the same way
	_blend_axis = axis.normalized()
	_blend_dur = BLEND_T_COMFORT if Game.comfort_roll else BLEND_T
	_blend_t = 0.0
	_blend_done = 0.0
	safe_t = _blend_dur + SAFE_GRACE


func _blend_step(dt: float) -> bool:
	## returns true while a Run-Mode blend is in charge of `up`
	if _blend_t < 0.0:
		return false
	var t0 := _blend_t
	_blend_t = minf(_blend_dur, _blend_t + dt)
	var s0 := smoothstep(0.0, 1.0, t0 / _blend_dur)
	var s1 := smoothstep(0.0, 1.0, _blend_t / _blend_dur)
	var step := _blend_total * (s1 - s0)
	last_roll_rate_deg = rad_to_deg(step) / maxf(dt, 1e-6)
	# roll about the BODY CENTRE, not the feet: pivoting on the feet would swing the body through the floor
	var half := _shape.height * 0.5
	var centre := global_position + up * half
	basis = (Basis(Quaternion(_blend_axis, step)) * basis).orthonormalized()
	up = basis.y.normalized()
	if _blend_t >= _blend_dur:
		_blend_t = -1.0
		up = -Game.gravity_dir          # land exactly on the target
		basis = Basis.looking_at(-basis.z - up * (-basis.z).dot(up), up).orthonormalized()
	global_position = centre - up * half
	# mid-roll the body lies sideways across the corridor: keep it clear of the side walls (Run Mode corridors are 12 m wide)
	global_position.x = clampf(global_position.x, -(ChunkBuilder.HALF_W - half - RADIUS - 0.05), ChunkBuilder.HALF_W - half - RADIUS - 0.05)
	return true


func _align_up(dt: float) -> void:
	safe_t = maxf(0.0, safe_t - dt)
	if Game.run_mode:
		if _blend_t < 0.0 and not up.is_equal_approx(-Game.gravity_dir) and up.angle_to(-Game.gravity_dir) > 0.002:
			_begin_blend(-Game.gravity_dir)
		if _blend_step(dt):
			return
	var target := -Game.gravity_dir
	var ang := up.angle_to(target)
	if ang < 0.0002:
		return
	var step := minf(ang, maxf(ang * (1.0 - exp(-GRAV_ALIGN_RATE * dt)), GRAV_ALIGN_MIN * dt))
	var axis := up.cross(target)
	if axis.length() < 1e-4:
		axis = basis.x
	var q := Quaternion(axis.normalized(), step)
	basis = (Basis(q) * basis).orthonormalized()
	up = basis.y.normalized()


func _set_state(s: State) -> void:
	if s == state:
		return
	var old := state
	if old == State.WALLRUN:
		_wallrun_block_until = t + cfg.wallrun_cooldown
	state = s
	state_changed.emit(old, s)


func _set_height(h: float) -> void:
	_shape.height = h
	_col.position = Vector3(0, h * 0.5, 0)


func _ceiling_clear() -> bool:
	var extra := STAND_HEIGHT - _shape.height
	if extra <= 0.001:
		return true
	return not test_move(global_transform, up * (extra + 0.02))


func _update_height() -> void:
	var target := SLIDE_HEIGHT if state == State.SLIDE else STAND_HEIGHT
	if target < _shape.height:
		_set_height(target)
	elif target > _shape.height + 0.001 and _ceiling_clear():
		_set_height(target)


func _recharge_dash(dt: float) -> void:
	var maxc := float(cfg.dash_charges)
	if _dash_charges < maxc:
		_dash_charges = minf(maxc, _dash_charges + dt / cfg.dash_recharge)
	var ready := _dash_charges >= 1.0
	if ready and not _dash_ready_prev:
		_play("dash_ready", -14.0)
	_dash_ready_prev = ready


func _resolve_ground_air(on_floor: bool) -> void:
	if state == State.AIR and on_floor and velocity.dot(up) <= 1.0:
		var impact := maxf(0.0, -_pre_move_vvel)
		_set_state(State.GROUND)
		landed.emit(impact)
		if impact > 6.0:
			_play("land", clampf(-18.0 + impact * 0.5, -18.0, -2.0))
	elif state == State.GROUND and not on_floor:
		_set_state(State.AIR)


# -------------------------------------------------------------------- jumping

func _can_ground_jump(on_floor: bool) -> bool:
	return on_floor or (t - _last_ground_t <= cfg.coyote_time and not _jumped_since_ground)


func _do_jump(h: Vector3) -> void:
	velocity = h + up * cfg.jump_velocity
	_jumped_since_ground = true
	_jump_cut_ok = true
	InputRouter.consume("jump")
	_set_state(State.AIR)
	_play("jump", -10.0)
	jumped.emit("jump")


func _do_double_jump(inp: Inp) -> void:
	_air_jumps_left -= 1
	var h := _hvel()
	if inp.wish.length() > 0.1:
		var redirected := inp.wish.normalized() * maxf(h.length(), cfg.walk_speed)
		h = h.lerp(redirected, cfg.double_jump_redirect)
	velocity = h + up * cfg.double_jump_velocity
	_jump_cut_ok = false
	InputRouter.consume("jump")
	_play("double_jump", -10.0)
	jumped.emit("double")


func _do_wall_jump(n: Vector3) -> void:
	var h := _hvel()
	var along := h - n * h.dot(n)
	velocity = along + n * cfg.walljump_away_speed + up * cfg.walljump_up_speed
	_air_jumps_left = cfg.air_jumps
	_jump_cut_ok = false
	_jumped_since_ground = true
	_last_walljump_t = t
	_steer_lock_until = t + cfg.walljump_steer_lock
	_last_walljump_normal = n
	_wallrun_block_until = t + cfg.wallrun_cooldown
	InputRouter.consume("jump")
	_set_state(State.AIR)
	_play("walljump", -8.0)
	jumped.emit("wall")


# --------------------------------------------------------------------- ground

func _tick_ground(dt: float, inp: Inp) -> void:
	var h := _hvel()

	if InputRouter.buffered("jump", cfg.jump_buffer):
		_do_jump(h)   # jump BEFORE friction: chained bunny-hops keep momentum
		return

	if t >= _slide_cd_until and InputRouter.buffered("slide", cfg.slide_buffer):
		if _start_slide(h, inp):
			return

	var speed := h.length()
	var top := cfg.sprint_speed if inp.sprinting else cfg.walk_speed
	if inp.wish.length() < 0.05:
		if speed > 0.0:
			var drop := maxf(speed, 4.0) * cfg.ground_friction * dt
			h *= maxf(speed - drop, 0.0) / speed
	else:
		var wdir := inp.wish.normalized()
		var target := top * inp.wish.length()
		if speed <= target + 0.1:
			h = h.move_toward(wdir * target, cfg.ground_accel * dt)
		else:
			# above run speed (slide/dash momentum): steer, and bleed the excess
			h = _steer(h, wdir, 12.0 * dt)
			var excess := speed - target
			var new_speed := target + excess * exp(-cfg.ground_friction * 0.35 * dt)
			h = h.normalized() * new_speed
	velocity = h


# ------------------------------------------------------------------------ air

func _tick_air(dt: float, inp: Inp, on_floor: bool) -> void:
	var h := _hvel()
	var v := velocity.dot(up)

	var wall := _probe_wall(h)
	if not wall.is_empty():
		_last_wall_t = t
		_last_wall_normal = wall.normal

	if InputRouter.buffered("jump", cfg.jump_buffer):
		if _can_ground_jump(on_floor):
			_do_jump(h)
			return
		elif t - _last_wall_t <= cfg.wall_coyote:
			_do_wall_jump(_last_wall_normal)
			return
		elif _air_jumps_left > 0 and not (v < 0.0 and _ground_near(-v * cfg.jump_buffer + 0.3)):
			# (if we're about to land, keep the press buffered for a real ground jump
			# instead of wasting the double jump)
			_do_double_jump(inp)
			return

	# (a slide pressed shortly before landing is picked up by _tick_ground's buffer check)
	if _jump_cut_ok and v > 0.0 and not inp.jump_held:
		v *= cfg.jump_cut
		_jump_cut_ok = false
	if v <= 0.0:
		_jump_cut_ok = false

	var g := _grav() * (cfg.fall_gravity_mult if v < 0.0 else 1.0)
	v = maxf(v - g * dt, -cfg.terminal_velocity)

	if inp.wish.length() > 0.1:
		var wdir := inp.wish.normalized()
		if t >= _steer_lock_until and h.length() > 0.5 and h.normalized().angle_to(wdir) < deg_to_rad(100.0):
			h = _steer(h, wdir, cfg.air_turn_rate * dt * inp.wish.length())
		var cur := h.dot(wdir)
		var add := clampf(cfg.air_speed * inp.wish.length() - cur, 0.0, cfg.air_accel * dt)
		h += wdir * add

	if not wall.is_empty() and _can_start_wallrun(wall, h, v, inp):
		_start_wallrun(wall, h, v)
		return

	velocity = h + up * v


func _ground_near(dist: float) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + up * 0.1, global_position - up * dist, LAYER_WORLD)
	q.exclude = [get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# ----------------------------------------------------------------------- wall

func _probe_wall(h: Vector3) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var origin := global_position + up * 0.9
	var hd := h.normalized() if h.length() > 1.0 else _flat(-basis.z).normalized()
	var side := up.cross(hd).normalized()
	var dirs: Array[Vector3] = [
		side, -side,
		(side + hd).normalized(), (-side + hd).normalized(),
		basis.x, -basis.x,
	]
	var best := {}
	var best_d := INF
	for d in dirs:
		var q := PhysicsRayQueryParameters3D.create(origin, origin + d * cfg.wall_probe_dist, LAYER_WALLRUN)
		q.exclude = [get_rid()]
		var r := space.intersect_ray(q)
		if r.is_empty():
			continue
		var n: Vector3 = r.normal
		if absf(n.dot(up)) > 0.3:
			continue
		var dist := origin.distance_to(r.position)
		if dist < best_d:
			best_d = dist
			best = {"normal": n, "point": r.position}
	return best


func _can_start_wallrun(wall: Dictionary, h: Vector3, v: float, inp: Inp) -> bool:
	if t < _wallrun_block_until or v < -20.0:
		return false
	var n: Vector3 = wall.normal
	if t - _last_walljump_t < cfg.walljump_same_wall_lock and n.dot(_last_walljump_normal) > 0.9:
		return false
	var along := h - n * h.dot(n)
	if along.length() < cfg.wallrun_min_speed * 0.8:
		return false
	return inp.move.y > 0.1 or inp.wish.dot(-n) > 0.2


func _start_wallrun(wall: Dictionary, h: Vector3, v: float) -> void:
	var n: Vector3 = wall.normal
	_wall_normal = n
	var along := h - n * h.dot(n)
	_wallrun_dir = along.normalized()
	_wallrun_speed = maxf(along.length(), cfg.wallrun_speed)
	_wallrun_vy = clampf(v, 0.0, cfg.wallrun_enter_lift)   # grab = stick; never enter sinking
	_wallrun_time = 0.0
	_air_jumps_left = cfg.air_jumps
	_wall_side = signf(basis.x.dot(-n))   # wall on the right when its normal points left
	velocity = _wallrun_dir * _wallrun_speed + up * _wallrun_vy
	_set_state(State.WALLRUN)


func _tick_wallrun(dt: float, inp: Inp, on_floor: bool) -> void:
	_wallrun_time += dt
	if on_floor:
		_set_state(State.GROUND)
		return
	if InputRouter.buffered("jump", cfg.jump_buffer):
		_do_wall_jump(_wall_normal)
		return

	var probe_h := _wallrun_dir * _wallrun_speed
	var wall := _probe_wall(probe_h)
	var lost := wall.is_empty() or (wall.normal as Vector3).dot(_wall_normal) < 0.7
	var detach_input := inp.move.length() < 0.1 or inp.move.y < -0.2 \
		or (_wallrun_time > 0.2 and inp.wish.dot(_wall_normal) > 0.6) \
		or InputRouter.buffered("slide", 0.1)
	if lost or detach_input or _wallrun_time > cfg.wallrun_max_time:
		if InputRouter.buffered("slide", 0.1):
			InputRouter.consume("slide")
		velocity = _wallrun_dir * _wallrun_speed + _wall_normal * 2.0 + up * _wallrun_vy
		_set_state(State.AIR)
		return

	_last_wall_t = t
	_last_wall_normal = wall.normal
	_wall_normal = wall.normal
	_wallrun_dir = (_wallrun_dir - _wall_normal * _wallrun_dir.dot(_wall_normal)).normalized()
	_wallrun_speed = move_toward(_wallrun_speed, cfg.wallrun_speed, 18.0 * dt)
	if _wallrun_time < cfg.wallrun_hold_time:
		_wallrun_vy = move_toward(_wallrun_vy, 0.0, 14.0 * dt)
	else:
		_wallrun_vy = maxf(_wallrun_vy - _grav() * cfg.wallrun_gravity_scale * dt, -cfg.terminal_velocity)
	velocity = _wallrun_dir * _wallrun_speed + up * _wallrun_vy - _wall_normal * 2.5


# ---------------------------------------------------------------------- slide

func _start_slide(h: Vector3, inp: Inp) -> bool:
	var speed := h.length()
	InputRouter.consume("slide")
	if speed < cfg.walk_speed * 0.6:
		return false
	var dir := h / speed
	var new_speed := speed if speed >= cfg.slide_start_speed else minf(speed + 3.0, cfg.slide_start_speed)
	velocity = dir * new_speed
	_slide_vel = velocity
	_slide_time = 0.0
	_set_height(SLIDE_HEIGHT)
	_set_state(State.SLIDE)
	return true


func _tick_slide(dt: float, inp: Inp, on_floor: bool) -> void:
	_slide_time += dt
	if not on_floor:
		_set_state(State.AIR)
		return
	if InputRouter.buffered("jump", cfg.jump_buffer):
		var jh := _hvel_from(_slide_vel) * cfg.slide_jump_boost
		jh = jh.limit_length(cfg.slide_start_speed * 1.6)
		_do_jump(jh)
		_slide_cd_until = t + cfg.slide_cooldown
		return

	var n := get_floor_normal()
	var len0 := _slide_vel.length()
	var v := _slide_vel.slide(n)
	if v.length() > 0.001:
		v = v.normalized() * len0
	v += (-up * _grav() * cfg.slope_gravity_mult).slide(n) * dt
	v *= exp(-cfg.slide_friction * dt)
	if inp.wish.length() > 0.1:
		var w := inp.wish.slide(n).normalized()
		if v.length() > 0.1 and w.length() > 0.1:
			var cur := v.normalized()
			var ang := cur.angle_to(w)
			if ang > 0.0001 and ang < deg_to_rad(120.0):
				var axis := cur.cross(w)
				axis = n if axis.length() < 1e-4 else axis.normalized()
				v = v.rotated(axis, minf(ang, cfg.slide_turn_rate * dt))

	var speed := v.length()
	var clear := _ceiling_clear_stand()
	if not clear and speed < cfg.slide_end_speed and speed > 0.01:
		v = v / speed * cfg.slide_end_speed   # keep creeping through low tunnels
		speed = cfg.slide_end_speed
	_slide_vel = v
	velocity = v

	if clear and (not inp.slide_held or speed < cfg.slide_end_speed):
		_slide_cd_until = t + cfg.slide_cooldown
		velocity = _hvel_from(v)
		_set_state(State.GROUND)


func _hvel_from(v: Vector3) -> Vector3:
	return v - up * v.dot(up)


func _ceiling_clear_stand() -> bool:
	return not test_move(global_transform, up * (STAND_HEIGHT - _shape.height + 0.02))


# ----------------------------------------------------------------------- dash

func _try_dash(inp: Inp, on_floor: bool) -> void:
	if state == State.DASH or not InputRouter.buffered("dash", 0.12):
		return
	if _dash_charges < 1.0 or t < _dash_cd_until:
		return
	InputRouter.consume("dash")
	var dir := inp.wish.normalized() if inp.wish.length() > 0.1 else _flat(-basis.z).normalized()
	_dash_dir = dir
	_dash_timer = cfg.dash_time
	_dash_charges -= 1.0
	_dash_ready_prev = _dash_charges >= 1.0
	_set_state(State.DASH)
	velocity = dir * cfg.dash_speed
	_play("dash", -8.0)
	dashed.emit()


func _tick_dash(dt: float, inp: Inp, on_floor: bool) -> void:
	_dash_timer -= dt
	velocity = _dash_dir * cfg.dash_speed
	var finished := _dash_timer <= 0.0
	if InputRouter.buffered("jump", cfg.jump_buffer):
		var h := _dash_dir * cfg.dash_exit_speed
		if _can_ground_jump(on_floor):
			_dash_cd_until = t + cfg.dash_cooldown
			_do_jump(h)
			return
		elif _air_jumps_left > 0:
			_dash_cd_until = t + cfg.dash_cooldown
			velocity = h
			_do_double_jump(inp)
			_set_state(State.AIR)
			return
	if finished:
		_dash_cd_until = t + cfg.dash_cooldown
		velocity = _dash_dir * cfg.dash_exit_speed
		if on_floor:
			_set_state(State.GROUND)
			if InputRouter.buffered("slide", cfg.slide_buffer):
				_start_slide(_hvel(), inp)
		else:
			_set_state(State.AIR)


# ---------------------------------------------------------------------- audio

func _setup_audio() -> void:
	for id: String in ["jump", "double_jump", "walljump", "land", "dash", "dash_ready"]:
		_sfx[id] = _make_player(SfxSynth.get_sfx(id))
	for id: String in ["slide", "wallrun"]:
		_loops[id] = _make_player(SfxSynth.get_sfx(id))
	for p: AudioStreamPlayer in _loops.values():
		p.volume_db = -80.0
		p.play()
		p.stop()


func _make_player(stream: AudioStream) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = -10.0
	if "playback_type" in p:
		p.set("playback_type", 1)  # AudioServer.PLAYBACK_TYPE_STREAM: generated audio, not samples
	add_child(p)
	return p


func _play(id: String, db := -10.0) -> void:
	var p: AudioStreamPlayer = _sfx.get(id)
	if p:
		p.volume_db = db
		p.play()


func _update_loops() -> void:
	_set_loop("slide", state == State.SLIDE, -16.0)
	_set_loop("wallrun", state == State.WALLRUN, -15.0)


func _set_loop(id: String, on: bool, db: float) -> void:
	var p: AudioStreamPlayer = _loops.get(id)
	if p == null:
		return
	if on and not p.playing:
		p.volume_db = db
		p.play()
	elif not on and p.playing:
		p.stop()
