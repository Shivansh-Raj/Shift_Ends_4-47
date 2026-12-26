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
const LURE_AFTER := 3.0              ## seconds of you watching the empty seats before a sound behind you (a chair, a cough)
const LURE_EVERY := 6.0              ## ...and again, while you still watch them
const SEE_RANGE := 20.0              ## farther than this, a seat is not "seen" (frustum and line of sight within it)
var lures := 0                       ## how many times it has made a sound behind you (tests read it)
var _seen_wait := 0.0                ## playtest F5 / 2026-12-26: they are placed only while you cannot see any seat; never in view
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
		if _seen_wait >= LURE_AFTER:                # playtest 2026-12-26: no light dip (they appeared while you looked);
			_seen_wait -= LURE_EVERY                # a sound behind you instead, so you turn, and they are there
			_lure()
		return
	elif not on:
		_seen_wait = 0.0
	if on != _shown:
		_seen_wait = 0.0
		_shown = on
		_report()
		visible = on
		for a in attendees:
			for c in a.get_children():
				if c is AttendeeInfo:
					(c as AttendeeInfo).enabled = on


## A chair creaks and paper moves behind you (positional, from behind your shoulder): people arriving. You turn to look.
func _lure() -> void:
	lures += 1
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var back := -cam.global_basis.z
	back.y = 0.0
	var at := cam.global_position - back.normalized() * 2.2
	for k in [["pr_chairroll", -6.0, 0.8], ["pr_paper", -10.0, 0.0]]:
		var sp := AudioStreamPlayer3D.new()
		sp.stream = SfxSynth.get_sfx(String(k[0]))
		sp.volume_db = float(k[1])
		sp.unit_size = 3.0
		get_tree().root.add_child(sp)
		sp.global_position = at
		sp.finished.connect(sp.queue_free)
		if float(k[2]) > 0.0:
			sp.play()
		else:
			get_tree().create_timer(0.5).timeout.connect(sp.play)


## Can the player see any of the seats right now? On screen, within range, and not behind a wall (from the corridor,
## through the doorway, counts; through a wall does not). Out of sight, they are simply there, as if seated a while.
func _seats_seen() -> bool:
	if not Shift.active:
		return false
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	var space := get_world_3d().direct_space_state
	for st: Vector3 in seats:                     # seen = actually on screen (the head or the chest of the seat's person)
		for h in [0.75, 1.15]:
			var pt := global_transform * (st + Vector3(0, h, 0))
			if cam.global_position.distance_to(pt) > SEE_RANGE or not cam.is_position_in_frustum(pt):
				continue
			var q := PhysicsRayQueryParameters3D.create(cam.global_position, pt)
			var hit := space.intersect_ray(q)
			if hit.is_empty() or (hit.position as Vector3).distance_to(pt) < 0.7:   # (its own chair or the table: still seen)
				return true
	return false


## Tell Shift whether this room's people are there (a played meeting holds its lines until they are). Only rooms whose
## people appear unseen report; elsewhere they are simply present.
func _report() -> void:
	if appear_unseen and room_id != &"":
		Shift.present[String(room_id)] = _shown


func shown() -> bool:
	return _shown
