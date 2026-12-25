class_name ReplayView
extends Node3D
## R1: the Replay's presentation (ReplayEngine is the memory and the timing; this decides WHERE it can be seen).
##   * reports where the player walks (the engine keeps sparse breadcrumbs: the route a sighting can echo)
##   * distant: stands the figure (you, in your grey jacket, head down) on one of your own breadcrumbs from 15–120
##     minutes ago, facing the way you went, at 7–22 m, ONLY where you are not looking (no pop-in) but could see it if
##     you turned. Once you have seen it for a moment, or come within 6 m, it steps on along your own route and is gone
##     when out of sight. It never comes toward you.
##   * desk: seated at your desk in your posture, typing, while you are at least 9 m away and not looking; seen for a
##     moment (or approached), the pod's lights flicker and the chair is empty.
## The printer and lift imitations are drawn by Printer and Elevator from WorldState.replay.
## Nothing here changes the work; the end of a sighting is reported back (Shift.replay_report).

const DIST_MIN := 7.0
const DIST_MAX := 22.0
const PREFER_DIST := 12.0
const OUT_OF_VIEW_DEG := 62.0      ## a spawn point must be at least this far off the view direction
const IN_VIEW_DEG := 40.0          ## counted as seen inside this cone (with a clear line of sight)
const SEEN_SECS := 1.8
const NEAR := 6.0
const LEAVE_SPEED := 1.3
const LEAVE_CAP := 8.0

var world: OfficeWorld
var figure: Attendee
var stage := ""
var phase := ""                    ## "" | waiting | shown | leaving
var seen_t := 0.0
var leave_t := 0.0
var hidden_t := 0.0
var path: Array[Vector3] = []
var ref := ""
var _look_t := 0.0


func _ready() -> void:
	Shift.cue.connect(_on_cue)
	Shift.state_restored.connect(_clear)
	Shift.shift_started.connect(_clear)


func _on_cue(kind: String, args: Dictionary) -> void:
	if kind == "replay" and String(args.get("stage", "")) in ["distant", "desk"]:
		_clear()
		stage = String(args.stage)
		phase = "waiting"
	elif kind == "replay_end" and String(args.get("stage", "")) == stage:
		_clear()


func _clear() -> void:
	if figure:
		figure.queue_free()
	figure = null
	stage = ""
	phase = ""
	seen_t = 0.0
	leave_t = 0.0
	hidden_t = 0.0
	path.clear()


func _physics_process(dt: float) -> void:
	if not Shift.active or world == null or world.player == null:
		return
	var p := world.player
	Shift.replay.note_position(p.global_position, p.global_rotation.y, String(Shift.ws.d.player.room))
	match phase:
		"waiting":
			_look_t -= dt
			if _look_t <= 0.0:
				_look_t = 0.25
				_try_place()
		"shown":
			if _visible(_figure_head()):
				seen_t += dt
			if seen_t >= SEEN_SECS or _hdist(figure.global_position, p.global_position) < NEAR:
				_begin_leave()
		"leaving":
			_leave(dt)


# ------------------------------------------------------------------------------------------------------------ placing

func _try_place() -> void:
	if stage == "desk":
		_place_desk()
	else:
		_place_distant()


func _place_distant() -> void:
	var p := world.player
	var pts: Array = Shift.replay.echo_points()
	var best: Array = []
	var best_score := INF
	for i in range(pts.size() - 1, -1, -1):          # the most recent echo first ("a little later each time")
		var e: Array = pts[i]
		var at := Vector3(float(e[1]), float(e[2]), float(e[3]))
		if absf(at.y - p.global_position.y) > 1.0:
			continue
		var d := _hdist(at, p.global_position)
		if d < DIST_MIN or d > DIST_MAX:
			continue
		var head := at + Vector3(0, 1.55, 0)
		if _angle_off_view(head) < OUT_OF_VIEW_DEG or not _clear_line(head):
			continue
		var score := absf(d - PREFER_DIST) + float(pts.size() - 1 - i) * 0.02     # about 12 m reads as a person, not a speck
		if score < best_score:
			best_score = score
			best = e
	if best.is_empty():
		return
	_place_on(best)


func _place_on(e: Array) -> void:
	var at := Vector3(float(e[1]), float(e[2]), float(e[3]))
	var head := at + Vector3(0, 1.55, 0)
	var all: Array = Shift.replay.st().track
	var k := all.find(e)
	var yaw := float(e[4]) + PI                       # facing the way you were walking (from the breadcrumb before)
	if k > 0:
		var prev := Vector3(float(all[k - 1][1]), 0.0, float(all[k - 1][3]))
		if Vector2(at.x - prev.x, at.z - prev.z).length() > 0.2:
			yaw = atan2(at.x - prev.x, at.z - prev.z)
	_spawn(true, at, yaw)
	ref = "your route at %s" % ShiftTime.format_12h(int(e[0]))
	path.clear()
	for j in range(k + 1, mini(k + 8, all.size())):        # where you went next, then
		path.append(Vector3(float(all[j][1]), float(all[j][2]), float(all[j][3])))
	figure.focus = head + figure.global_basis * Vector3(0, -0.4, 4.0)


func _place_desk() -> void:
	var desk := world.find_child("YourDesk", true, false) as DeskStation
	if desk == null or desk.seat == null:
		return
	var p := world.player
	var at := desk.seat.global_position
	if p.seat == desk.seat or _hdist(at, p.global_position) < 9.0 or absf(at.y - p.global_position.y) > 1.0:
		return
	if _angle_off_view(at + Vector3(0, 1.1, 0)) < OUT_OF_VIEW_DEG:
		return
	_spawn(false, at, desk.global_rotation.y + PI)
	figure.focus = desk.global_transform * Vector3(0, 1.05, -0.1)        # the monitor
	ref = "your desk"


func _spawn(standing: bool, at: Vector3, yaw: float) -> void:
	figure = Attendee.new()
	figure.who = "self"
	figure.standing = standing
	figure.name = "Replay"
	add_child(figure)
	figure.global_position = at
	figure.global_rotation = Vector3(0, yaw, 0)
	phase = "shown"
	seen_t = 0.0


# ------------------------------------------------------------------------------------------------------------ leaving

func _begin_leave() -> void:
	phase = "leaving"
	leave_t = 0.0
	hidden_t = 0.0
	Shift.replay_report(stage, seen_t >= SEEN_SECS * 0.5, ref)
	if stage == "desk":
		_cover(Shift.desk_room())


func _leave(dt: float) -> void:
	leave_t += dt
	if stage == "desk":
		if leave_t > 0.25:                               # gone in the dark of the flicker
			_clear()
		return
	if not path.is_empty() and figure:
		var to := path[0]
		var step := to - figure.global_position
		step.y = 0.0
		if step.length() < 0.1:
			path.pop_front()
		else:
			var away := _hdist(to, world.player.global_position) >= _hdist(figure.global_position, world.player.global_position) - 0.05
			if away:                                     # it never comes toward you: it waits instead
				figure.global_position += step.normalized() * minf(LEAVE_SPEED * dt, step.length())
				figure.global_rotation.y = atan2(step.x, step.z)
	if _visible(_figure_head()):
		hidden_t = 0.0
	else:
		hidden_t += dt
	if hidden_t > 0.3:
		_clear()
	elif leave_t > LEAVE_CAP and figure:
		_cover(_room_at(figure.global_position))
		stage = "desk"                                   # reuse the flicker exit
		leave_t = 0.0


func _cover(room: String) -> void:
	if room != "":
		Shift.horror_cover(room)


# ------------------------------------------------------------------------------------------------------------ seeing

func _cam() -> Camera3D:
	return get_viewport().get_camera_3d()


func _angle_off_view(at: Vector3) -> float:
	var c := _cam()
	if c == null:
		return 180.0
	var fwd := -c.global_basis.z
	return rad_to_deg(fwd.angle_to((at - c.global_position).normalized()))


func _clear_line(at: Vector3) -> bool:
	var c := _cam()
	if c == null:
		return false
	var q := PhysicsRayQueryParameters3D.create(c.global_position, at, OfficePlayer.LAYER_WORLD)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _visible(at: Vector3) -> bool:
	return _angle_off_view(at) < IN_VIEW_DEG and _clear_line(at)


func _figure_head() -> Vector3:
	return figure.global_position + Vector3(0, 1.5 if figure.standing else 1.15, 0) if figure else Vector3.INF


func _hdist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _room_at(pos: Vector3) -> String:
	for r: Room in world.find_children("*", "Room", true, false):
		if r.contains(pos):
			return String(r.room_id)
	return ""
