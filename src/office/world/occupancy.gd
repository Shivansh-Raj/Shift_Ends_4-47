class_name Occupancy
extends Node3D
## The people in a meeting room, shown while the room's `occupied` state is true (content events set it; e.g.
## ev.conf_204_meeting). Whether the room is occupied is the WORLD STATE, which the policies read; this draws it.
## Each seat holds an Attendee (modelled, procedurally animated: people/attendee.gd) facing the table, and an
## AttendeeInfo you can look at (badge and a line of what you notice). The meeting directs a few GROUP moments:
##   head-turn    you walk in: a beat later every head turns to you at once, holds, and goes back
##   freeze       now and then, everyone stops moving at the same instant, then carries on
##   blink        now and then, everyone blinks together
##   observed     the one nobody can place is perfectly still while you look at it
## Restraint: these are rare, and none of them does anything to the game's state.

@export var room_id: StringName = &""
@export var seats: PackedVector3Array = PackedVector3Array()   ## local positions (floor level), one per attendee
@export var cast: PackedStringArray = ["tired", "smiling", "silent", "familiar", "unidentified", "manager"]
@export var table_center := Vector3(0, 0, -0.2)                ## local; seats face across the table (ends face along it)
@export var facings: PackedFloat32Array = PackedFloat32Array()  ## playtest F5: per-seat yaw in degrees (overrides the table rule)
@export var id_suffix := ""                                     ## playtest F5: a second room's cast needs its own ids ("_307")
@export var appear_unseen := false
const DIP_AFTER := 8.0               ## a backup: seconds of you staring at the empty seats before the lights dip (and they are there)
var _seen_wait := 0.0
var _dipping := false                              ## playtest F5: they are placed only while you cannot see the seats
var attendees: Array[Attendee] = []
var _shown := false
var _acc := 0.0
var _was_in := false
var _turn_in := -1.0
var _turn_hold := 0.0
var _freeze_in := 40.0
var _freeze_hold := 0.0
var _blink_in := 25.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 4047
	Shift.cue.connect(func(kind: String, args: Dictionary) -> void:       # H8: a meeting's group moment (head_turn)
		if kind == "meeting" and String(args.get("what", "")) == "moment" and String(args.get("moment", "")) == "head_turn" and visible:
			coordinated_turn(3.0))
	for i in seats.size():
		var seat := seats[i]
		var a := Attendee.new()
		a.who = cast[i % cast.size()]
		a.name = "Attendee_" + a.who
		add_child(a)
		a.position = seat
		a.rotation.y = deg_to_rad(facings[i]) if i < facings.size() else _facing(seat)
		attendees.append(a)
		var info := AttendeeInfo.new()
		info.attendee = a
		info.object_id = StringName("npc.att_" + a.who + id_suffix)
		a.add_child(info)
		info.position = Vector3(0, 0.95, -0.02)
	var lead := _lead()
	for a in attendees:
		a.focus = (lead.global_position + lead.global_basis * Vector3(0, 1.28, 0.05)) if lead and a != lead else (global_transform * table_center + Vector3(0, 0.75, 0))
	visible = false
	_report()
	_sync()


## Seats across the table face it; a seat beyond the table's end faces along it (the head of the table).
func _facing(seat: Vector3) -> float:
	if absf(seat.x - table_center.x) > 1.8:
		return PI * 0.5 if seat.x < table_center.x else -PI * 0.5
	return 0.0 if seat.z < table_center.z else PI


func _lead() -> Attendee:
	for a in attendees:
		if a.who == "manager":
			return a
	return null


func _process(dt: float) -> void:
	_acc += dt
	if _acc >= 0.25:
		_acc = 0.0
		_sync()
	if not visible:
		return
	var w := OfficeWorld.of(self)
	var pl: Node3D = w.player if w else null
	var cam := get_viewport().get_camera_3d()
	for a in attendees:
		a.player = pl
		a.observed = cam != null and _looking_at(cam, a)
		if a.who == "unidentified" and _freeze_hold <= 0.0:
			a.frozen = a.observed
	# you walked in
	var inside := Shift.active and String(Shift.fact("player.room")) == String(room_id)
	if inside and not _was_in:
		_turn_in = 0.7
	_was_in = inside
	if _turn_in >= 0.0:
		_turn_in -= dt
		if _turn_in < 0.0:
			coordinated_turn()
	if _turn_hold > 0.0:
		_turn_hold -= dt
		for a in attendees:
			if cam:
				a.override_target = cam.global_position
		if _turn_hold <= 0.0:
			release()
	# rare group moments, only with someone near enough to see them
	var near := pl != null and pl.global_position.distance_to(global_transform * table_center) < 12.0
	if near:
		_freeze_in -= dt
		_blink_in -= dt
	if _freeze_in <= 0.0:
		freeze_all(2.4)
	if _freeze_hold > 0.0:
		_freeze_hold -= dt
		if _freeze_hold <= 0.0:
			for a in attendees:
				a.frozen = false
	if _blink_in <= 0.0:
		_blink_in = _rng.randf_range(20.0, 40.0)
		for a in attendees:
			if a.who != "unidentified":
				a.blink_now()


func _looking_at(cam: Camera3D, a: Attendee) -> bool:
	var to := a.face_point() - cam.global_position
	return to.length() < 14.0 and (-cam.global_basis.z).dot(to.normalized()) > cos(deg_to_rad(9.0))


## Every head turns to you at the same instant, fast; held, then back to the meeting.
func coordinated_turn(hold := 3.5) -> void:
	_turn_hold = hold
	var cam := get_viewport().get_camera_3d()
	for a in attendees:
		a.frozen = false
		a.override_target = cam.global_position if cam else global_position + Vector3(0, 1.6, 3)
		a.override_speed = 9.0


func release() -> void:
	for a in attendees:
		a.override_target = Vector3.INF
		a.override_speed = 0.0


## Everyone stops at the same instant (and carries on from there).
func freeze_all(hold: float) -> void:
	_freeze_in = _rng.randf_range(35.0, 80.0)
	_freeze_hold = hold
	for a in attendees:
		a.frozen = true


func _sync() -> void:
	var on: bool = Shift.active and Shift.fact("%s.occupied" % room_id) == true
	if on and not _shown and appear_unseen and _seats_seen():
		_seen_wait += 0.25                          # (_sync runs every 0.25 s)
		if _seen_wait < DIP_AFTER:
			return                                  # playtest F5: never arrive in front of you; after you look away...
		_seen_wait = 0.0
		await _light_dip()                          # ...or, if you keep watching the seats, in a dip of the room's lights
		if not (Shift.active and Shift.fact("%s.occupied" % room_id) == true):
			return
	elif not on:
		_seen_wait = 0.0
	if on != _shown:
		_shown = on
		_report()
		visible = on
		for a in attendees:
			for c in a.get_children():
				if c is AttendeeInfo:
					(c as AttendeeInfo).enabled = on


## The room's lights go out for a moment (a click, a breath of dark) and come back: they are there when they do.
func _light_dip() -> void:
	if _dipping:
		return
	_dipping = true
	var room := get_parent() as Room
	var ls: Array = room.lights if room else []
	for l: OmniLight3D in ls:
		l.visible = false
	Juice.play("pr_coin", -20.0, 0.4)
	await get_tree().create_timer(0.45).timeout
	_shown = true
	_report()
	visible = true
	for a in attendees:
		for c in a.get_children():
			if c is AttendeeInfo:
				(c as AttendeeInfo).enabled = true
	await get_tree().create_timer(0.15).timeout
	if room:
		room._sync_lights()
	_dipping = false


## Can the player see any of the seats right now (in the room, the seat inside the view)? Outside the room they are simply
## there already, as if they had been seated a while.
func _seats_seen() -> bool:
	if not (Shift.active and String(Shift.fact("player.room")) == String(room_id)):
		return false
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	for st: Vector3 in seats:                     # seen = actually on screen (the head or the chest of the seat's person)
		for h in [0.75, 1.15]:
			if cam.is_position_in_frustum(global_transform * (st + Vector3(0, h, 0))):
				return true
	return false


## Tell Shift whether this room's people are there (a played meeting holds its lines until they are). Only rooms whose
## people appear unseen report; elsewhere they are simply present.
func _report() -> void:
	if appear_unseen and room_id != &"":
		Shift.present[String(room_id)] = _shown


func shown() -> bool:
	return _shown
