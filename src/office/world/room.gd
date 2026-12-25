@tool
class_name Room
extends Node3D
## One room of the office (docs/office/PLAN.md 3.5). The root of a room's subtree; its RoomShell child gives the geometry.
## At runtime it:
##   * builds its RoomVolume (an Area3D over the interior) whose enter/exit tell OfficeWorld where the employee is: policies
##     judge ENTERING a room, never mere proximity
##   * stamps its room_id on every Interactable inside it and registers itself with OfficeWorld
##   * lights itself (greybox: shadowless omnis along the long axis; Phase 7 replaces this with the room's real lights)
## Rooms differ by tags, receptacles, notices and scope in content, not by code. Bespoke behaviour goes in a child script.

@export var room_id: StringName
@export var display_name := ""
@export var tags: PackedStringArray = []
@export var light_energy := 1.1
@export var floor_no := 1                  ## which floor of the building (expansion: two floors in one scene)
@export var light_color := Color(0.9, 1.0, 0.93)   ## cold fluorescent by default; Floor 2 is warmer

var shell: RoomShell
var volume: Area3D
var _fx := ""
var lights: Array[OmniLight3D] = []        ## T2: switched by the room's Switch (room.<id>.lights)


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	for c in get_children():
		if c is RoomShell:
			shell = c
			break
	if shell == null:
		push_error("Room %s has no RoomShell" % room_id)
		return
	_build_volume()
	_build_lights()
	Shift.state_changed.connect(func(_p: String) -> void: _sync_lights())
	Shift.state_restored.connect(_sync_lights)
	Shift.shift_started.connect(_sync_lights)
	for n in find_children("*", "Interactable", true, false):
		var it := n as Interactable
		if it.room_id == &"":
			it.room_id = room_id
	var w := OfficeWorld.of(self)
	if w:
		w.register_room(self)
	Shift.register_place(String(room_id), {"kind": "room", "label": display_name if display_name != "" else String(room_id), "tags": Array(tags),
		"floor": floor_no})


func _build_volume() -> void:
	volume = Area3D.new()
	volume.name = "RoomVolume"
	volume.collision_layer = 0
	volume.collision_mask = OfficePlayer.LAYER_PLAYER
	volume.monitoring = true
	volume.monitorable = false
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(shell.size.x - 0.1, shell.size.y, shell.size.z - 0.1)
	cs.shape = bs
	cs.position = shell.position + Vector3(0, shell.size.y * 0.5, 0)
	volume.add_child(cs)
	add_child(volume)
	volume.body_entered.connect(func(b: Node3D) -> void:
		if b is OfficePlayer:
			var w := OfficeWorld.of(self)
			if w:
				w.on_room_entered(room_id))
	volume.body_exited.connect(func(b: Node3D) -> void:
		if b is OfficePlayer:
			var w := OfficeWorld.of(self)
			if w:
				w.on_room_exited(room_id))


## Is a world point inside this room's interior?
func contains(p: Vector3) -> bool:
	var local := to_local(p) - shell.position
	return absf(local.x) <= shell.size.x * 0.5 and absf(local.z) <= shell.size.z * 0.5 and local.y >= -0.2 and local.y <= shell.size.y


func _build_lights() -> void:
	var long_x := shell.size.x >= shell.size.z
	var length := shell.size.x if long_x else shell.size.z
	var n := maxi(1, int(round(length / 8.0)))
	for i in n:
		var t := (float(i) + 0.5) / n - 0.5
		var l := OmniLight3D.new()
		l.light_color = light_color
		l.light_energy = light_energy
		l.shadow_enabled = false
		l.omni_range = maxf(minf(shell.size.x, shell.size.z), length / n) * 1.1 + 2.0
		l.position = shell.position + (Vector3(t * length, shell.size.y - 0.35, 0) if long_x else Vector3(0, shell.size.y - 0.35, t * length))
		add_child(l)
		lights.append(l)


## The room's lights follow its switch (a world fact; unset = on).
## H5 (Lights Out prototype): on motion sensors, the lights follow the sensor, not the switch.
var sensor_mode := false
var sensor_lit := false


func set_sensor(mode: bool, lit := false) -> void:
	sensor_mode = mode
	sensor_lit = lit
	_sync_lights()


func _sync_lights() -> void:
	var off: bool = Shift.active and Shift.fact("%s.lights" % room_id) == false
	if sensor_mode:
		off = not sensor_lit
	for l in lights:
		l.visible = not off
	_fx = String(Shift.fact("%s.lightfx" % room_id)) if Shift.active and Shift.fact("%s.lightfx" % room_id) != null else ""
	set_process(_fx != "" and not off)
	if _fx == "":
		for l in lights:
			l.light_energy = light_energy


## H1: the lights' effect (content light_fx): "dim" eases to 35 %, "flicker" wavers slowly. Both are smooth and shallow
## (never a strobe: under 2 Hz, no full-dark frames), and come back by themselves when WorldState drops the effect.
static func fx_scale(fx: String, t: float) -> float:
	match fx:
		"dim":
			return 0.35
		"flicker":
			return 0.62 + 0.28 * sin(t * 7.3) * sin(t * 2.9) * 0.5 + 0.1
	return 1.0


func _process(_dt: float) -> void:
	if _fx == "":
		return
	var k := Room.fx_scale(_fx, Time.get_ticks_msec() / 1000.0)
	for l in lights:
		l.light_energy = lerpf(l.light_energy, light_energy * k, 0.12)
