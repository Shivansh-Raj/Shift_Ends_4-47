class_name OfficeWorld
extends Node3D
## The office floor at runtime (docs/office/PLAN.md 2.4): the registry that maps ids to nodes, the tracker of which room the
## employee is in, and the owner of the player. Not an autoload: it exists only while the office scene is loaded.
##   * every Interactable registers by object_id (duplicates are an authoring error, kept in `duplicate_ids` for the tests)
##   * every Room registers by room_id
##   * rooms report enter/exit; the CURRENT room is the most recently entered room you are still inside (in a doorway you
##     are briefly in two), so crossing a threshold changes the room exactly once
## Phase 2: room changes become `exit`/`enter` actions and pace changes become `move` actions through Shift.perform(), so
## policies (Phase 4) judge ENTERING a room and HURRYING, and events can listen for them. Only while a shift is running.

signal room_changed(from_room: StringName, to_room: StringName)
signal notice_read(notice: Object)        ## anything with reader_text(): a Notice, a desk object (the HUD shows it)

@export var spawn_path: NodePath = ^"PlayerSpawn"
## Phase 5: the shift starts with the employee SEATED at their assigned desk (narrative.json assigned_seat). Tests of
## walking set this false before adding the scene and start standing at PlayerSpawn.
@export var start_seated := true

var objects: Dictionary = {}           ## object_id -> Interactable
var rooms: Dictionary = {}             ## room_id -> Room
var duplicate_ids: Array[String] = []
var current_room: StringName = &""
var player: OfficePlayer
var _inside: Array[StringName] = []


## The OfficeWorld above a node (or null).
static func of(n: Node) -> OfficeWorld:
	var p := n
	while p != null:
		if p is OfficeWorld:
			return p
		p = p.get_parent()
	return null


func _ready() -> void:
	_environment()
	player = OfficePlayer.new()
	player.name = "Player"
	var spawn := get_node_or_null(spawn_path) as Node3D
	if spawn:
		# placed BEFORE it enters the tree: added at the origin (on the desk pod / corridor boundary) it was briefly inside
		# both rooms, which reported a false exit/enter bounce (caught by tests/office_core_test)
		player.position = spawn.global_position
		player.rotation.y = spawn.global_rotation.y
	add_child(player)
	if spawn:
		player.teleport(spawn.global_position, spawn.global_rotation_degrees.y, 0.0)
	room_changed.connect(_report_room)
	if start_seated:
		_sit_at_start.call_deferred()             # after every node has registered
	player.speed_class_changed.connect(func(c: String) -> void:
		if Shift.active:
			Shift.perform({"verb": "move", "args": {"speed_class": c, "room": String(current_room)}}))


func _sit_at_start() -> void:
	var s := objects.get(StringName(String(Content.narrative.get("assigned_seat", ""))), null) as Seat
	if s:
		player.sit_at(s, true)
		player.head.position.y = player.eye_height() - player.camera_rig.sit_drop    # aim from the seated eye, not the standing one
		var desk: Variant = s.get_meta("desk", null)
		if desk is DeskStation:
			player.look_at_point((desk as DeskStation).screen_center())


func _report_room(from_room: StringName, to_room: StringName) -> void:
	if not Shift.active:
		return
	if from_room != &"":
		Shift.perform({"verb": "exit", "args": {"room": String(from_room)}})
	Shift.perform({"verb": "enter", "args": {"room": String(to_room), "from": String(from_room)}})


func register(it: Interactable) -> void:
	if it.object_id == &"":
		duplicate_ids.append("(missing object_id) %s" % it.get_path())
		push_error("OfficeWorld: interactable without object_id at %s" % it.get_path())
		return
	if objects.has(it.object_id) and objects[it.object_id] != it:
		duplicate_ids.append(String(it.object_id))
		push_error("OfficeWorld: duplicate object_id %s" % it.object_id)
		return
	objects[it.object_id] = it


func register_room(r: Room) -> void:
	if rooms.has(r.room_id):
		duplicate_ids.append(String(r.room_id))
		push_error("OfficeWorld: duplicate room_id %s" % r.room_id)
		return
	rooms[r.room_id] = r


## Expansion: draw only the floor you are on (both stay loaded and solid; this is rendering only). Decided by HEIGHT, so
## a lift switches it mid-ride, before its doors open. Doors outside rooms follow by their own height.
var shown_floor := 0


func _process(_dt: float) -> void:
	if player == null:
		return
	var f := 2 if player.global_position.y > 2.0 else 1
	if f == shown_floor:
		return
	shown_floor = f
	for r: Room in rooms.values():
		r.visible = r.floor_no == f
	var doors := get_node_or_null("Doors")
	if doors:
		for d in doors.get_children():
			(d as Node3D).visible = (2 if (d as Node3D).global_position.y > 2.0 else 1) == f


func node(id: StringName) -> Node:
	return objects.get(id, rooms.get(id, null))


func room_name(id: StringName) -> String:
	var r: Room = rooms.get(id)
	return r.display_name if r and r.display_name != "" else String(id)


func on_room_entered(id: StringName) -> void:
	_inside.erase(id)
	_inside.append(id)
	_set_current(_inside.back())


func on_room_exited(id: StringName) -> void:
	_inside.erase(id)
	if not _inside.is_empty():
		_set_current(_inside.back())


func _set_current(id: StringName) -> void:
	if id == current_room:
		return
	var old := current_room
	current_room = id
	room_changed.emit(old, id)


func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.03, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.66, 0.62)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.name = "Environment"
	we.environment = env
	add_child(we)
