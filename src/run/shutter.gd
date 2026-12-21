class_name Shutter
extends Node3D
## Closing Shutter (Waiting Room signature hazard).
##   HIGH: drops from the ceiling to 1.2 m above the floor  -> SLIDE under it.
##   LOW : rises from the floor to 1.0 m                    -> JUMP over it.
## Cycle: OPEN -> WARN (red strip + rising clank, 0.7 s) -> MOVE (0.22 s) -> CLOSED -> RETURN.
## Hitting it while it is down costs the Gap (-1.0 s).

signal slammed(high: bool, feet: float, speed: float)
signal near_miss

enum S { OPEN, WARN, MOVE, CLOSED, RETURN }

const OPEN_T := 1.4
const WARN_T := 0.7
const MOVE_T := 0.22
const CLOSED_T := 1.3
const RETURN_T := 0.4
const WIDTH := 12.0
const CEIL := 7.0

var high := true
var phase_offset := 0.0       ## seconds, so neighbouring shutters don't sync
## gore-chaos shutter cascade: slam ONCE after `event_delay` s, stay shut while `event_hold`, then open and stay open
var event_mode := false
var event_delay := 0.0
var event_hold := true
var state := S.OPEN
var _t := 0.0
var _body: StaticBody3D
var _strip: MeshInstance3D
var _strip_mat: StandardMaterial3D
var _penalised := false
var _jam := 0.0                ## > 0: a Parry Bell jammed this shutter open
var _was_inside := false
var _col: CollisionShape3D
var _housing: MeshInstance3D
var _ghost: MeshInstance3D
var _ghost_mat: StandardMaterial3D
var _marker: MeshInstance3D     ## LOW shutters only: an orange bar hung at head height so the class reads from far away


func _ready() -> void:
	add_to_group("shutter")
	_body = StaticBody3D.new()
	_body.collision_layer = PlayerController.LAYER_WORLD
	_body.collision_mask = 0
	_col = CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(WIDTH, 5.0, 0.6)
	_col.shape = sh
	_col.disabled = true
	_body.add_child(_col)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(WIDTH, 5.0, 0.6)
	mi.mesh = bm
	mi.material_override = PlaceholderArt.material("wall")
	_body.add_child(mi)
	# red-striped bottom bar (the tell lives here, so it is always where your eyes are)
	_strip_mat = StandardMaterial3D.new()
	_strip_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_strip_mat.albedo_color = Color(0.5, 0.05, 0.05)
	_strip = MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(WIDTH, 0.5, 0.7)
	_strip.mesh = sm
	_strip.material_override = _strip_mat
	_body.add_child(_strip)
	add_child(_body)
	# permanent HOUSING (always visible, so you can see what's coming): a hazard-orange band with a red strip
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.albedo_color = Color(1.0, 0.5, 0.1)
	_housing = MeshInstance3D.new()
	var hb := BoxMesh.new()
	hb.size = Vector3(WIDTH, 0.7, 0.8)
	_housing.mesh = hb
	_housing.material_override = hm
	_housing.position = Vector3(0, CEIL - 0.35, 0) if high else Vector3(0, 0.2, 0)
	if not high:
		hb.size = Vector3(WIDTH, 0.4, 0.8)
		_marker = MeshInstance3D.new()
		var mb := BoxMesh.new()
		mb.size = Vector3(WIDTH, 0.5, 0.3)
		_marker.mesh = mb
		_marker.material_override = hm
		_marker.position = Vector3(0, 3.6, 0)
		add_child(_marker)
	add_child(_housing)
	# GHOST: translucent red preview of the closed position, shown during the warning
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.albedo_color = Color(1.0, 0.1, 0.05, 0.0)
	_ghost = MeshInstance3D.new()
	var gb := BoxMesh.new()
	gb.size = Vector3(WIDTH, 5.0, 0.6)
	_ghost.mesh = gb
	_ghost.material_override = _ghost_mat
	_ghost.position = Vector3(0, _y_closed(), 0)
	add_child(_ghost)
	_t = -phase_offset
	_place(0.0)


func _y_open() -> float:
	return CEIL + 2.6 if high else -2.6        # centre y, fully retracted (hidden in ceiling / floor)


func _y_closed() -> float:
	return (1.2 + 2.5) if high else (1.0 - 2.5)  # centre y when down: high bottom=1.2, low top=1.0


func _place(k: float) -> void:
	var y := lerpf(_y_open(), _y_closed(), k)
	_body.position = Vector3(0, y, 0)
	_col.disabled = k < 0.5
	_strip.position = Vector3(0, -2.5 + 0.25, 0) if high else Vector3(0, 2.5 - 0.25, 0)


## Parry Bell: hold this shutter OPEN for `dur` seconds (the warning and slam are suppressed).
func jam(dur: float) -> void:
	_jam = dur
	_go(S.OPEN)
	_ghost_mat.albedo_color.a = 0.0
	_place(0.0)


func is_jammed() -> bool:
	return _jam > 0.0


func _physics_process(dt: float) -> void:
	if _jam > 0.0:
		_jam -= dt
		_t = 0.0
		_place(0.0)
		return
	_t += dt
	var k := 0.0
	match state:
		S.OPEN:
			if _t >= (event_delay if event_mode else OPEN_T):
				_go(S.WARN)
		S.WARN:
			k = 0.0
			Juice.telegraph_at(global_position)
			if event_mode and _t >= WARN_T and _player_in_slot():
				_t = WARN_T - 0.05                # an event shutter never slams onto (or rises into) you: it waits
			var blink := 0.5 + 0.5 * sin(_t * 40.0)
			_strip_mat.albedo_color = Color(1.0, 0.1, 0.05).lerp(Color(1.0, 0.7, 0.2), blink * 0.5)
			if _t >= WARN_T:
				_go(S.MOVE)
		S.MOVE:
			k = clampf(_t / MOVE_T, 0.0, 1.0)
			if _t >= MOVE_T:
				_go(S.CLOSED)
				Juice.play("shutter_slam", -9.0 + _prox_db())
				_crush_enemies()
		S.CLOSED:
			k = 1.0
			if _t >= CLOSED_T and not (event_mode and event_hold):
				_go(S.RETURN)
		S.RETURN:
			k = 1.0 - clampf(_t / RETURN_T, 0.0, 1.0)
			if _t >= RETURN_T:
				_go(S.OPEN)
				if event_mode:
					event_delay = INF
	if state == S.WARN:
		k = 0.0
	# ghost: fades in over the last OPEN stretch, blinks hard during WARN, gone once it moves
	var ga := 0.0
	if state == S.OPEN and _t > OPEN_T - 0.35:
		ga = 0.12
	elif state == S.WARN:
		ga = 0.18 + 0.22 * (0.5 + 0.5 * sin(_t * 36.0))
	_ghost_mat.albedo_color.a = ga
	_place(k)
	_check_player(k)


func _go(s: S) -> void:
	state = s
	_t = 0.0
	if s == S.WARN:
		_penalised = false
		_strip_mat.albedo_color = Color(1.0, 0.1, 0.05)
		Juice.play("shutter_warn", -14.0 + _prox_db(), 1.0 if high else 1.25)
	elif s == S.OPEN:
		_strip_mat.albedo_color = Color(0.5, 0.05, 0.05)


func _prox_db() -> float:
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p == null:
		return -40.0
	return -clampf(absf(p.global_position.z - global_position.z) / 3.0, 0.0, 30.0)


func _check_player(k: float) -> void:
	var p := get_tree().get_first_node_in_group("player") as PlayerController
	if p == null:
		return
	var lp := to_local(p.global_position)                  # works the same in a chunk built upside down
	var dz := lp.z                                         # + = in front of the shutter (player approaches from +z)
	var inside := dz > -0.7 and dz < 0.9
	if k > 0.6 and inside and not _penalised:
		var feet := lp.y
		var head := feet + (PlayerController.SLIDE_HEIGHT if p.state == PlayerController.State.SLIDE else PlayerController.STAND_HEIGHT)
		var hit := (head > 1.2 - 0.05) if high else (feet < 1.0 - 0.05)
		if hit and absf(lp.x) < WIDTH * 0.5 and p.safe_t <= 0.0:
			_penalised = true
			slammed.emit(high, feet, p.horizontal_speed())
	# near miss: it slammed shut right behind you (you were just past it)
	if state == S.MOVE and k > 0.9 and dz < -0.7 and dz > -3.0 and not _was_inside:
		_was_inside = true
		near_miss.emit()
	if state == S.OPEN:
		_was_inside = false


## gore-chaos: anything standing in the slot when it slams is crushed (a world death; the player rule above is unchanged)
func _crush_enemies() -> void:
	for e in get_tree().get_nodes_in_group("enemy"):
		if not (e is TrainingDummy) or e.dead:
			continue
		var lp := to_local((e as Node3D).global_position)
		if absf(lp.z) < 0.8 and absf(lp.x) < WIDTH * 0.5:
			var feet := lp.y
			var hit := (feet + 1.8 > 1.2) if high else (feet < 1.0)
			if hit:
				e.env_kill("crush", global_basis.y * (-1.0 if high else 1.0))


## in the slot now, or would be before it finishes closing (predictive: you approach from +z at your speed)
func _player_in_slot() -> bool:
	var p := get_tree().get_first_node_in_group("player") as PlayerController
	if p == null:
		return false
	var lp := to_local(p.global_position)
	if absf(lp.z) < 1.1 and absf(lp.x) < WIDTH * 0.5:
		return true
	var v := maxf(p.horizontal_speed(), 1.0)
	return lp.z > 0.0 and (lp.z - 1.1) / v < MOVE_T + 0.25
