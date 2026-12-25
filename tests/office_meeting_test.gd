extends Node
## THE SHIFT meeting attendees (people/attendee.gd, world/occupancy.gd), through the real OfficeMain:
## six distinct attendees appear with the 204 meeting, seated at the table (natural heights, hands on it, not in it),
## each facing it; procedural life (breathing, blinks, gaze that follows a target, eyes aimed exactly); the group moments
## (coordinated head-turn, freeze, observed stillness); what you can see by looking at them; nothing touches game state.
## Run with tools/test.sh office_meeting.

var failed := 0
var results: Array[String] = []
var om: OfficeMain
var occ: Occupancy


func check(name: String, ok: bool, detail: Variant = "") -> void:
	results.append(("PASS  " if ok else "FAIL  ") + name + ("  " + str(detail) if str(detail) != "" else ""))
	if not ok:
		failed += 1


func _ready() -> void:
	Game.is_test = true
	InputRouter.sim = true
	Content.load_all()
	om = OfficeMain.new()
	add_child(om)
	Shift.auto_clock = false
	await _frames(6)
	occ = om.world().find_child("Occupants204", true, false) as Occupancy
	await _presence()
	await _life()
	await _group()
	_looking()
	Shift.end()
	Shift.auto_clock = true
	print("\n=== OFFICE MEETING TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _bone_global(a: Attendee, bone: String) -> Vector3:
	return a.skel.global_transform * a.skel.get_bone_global_pose(a.skel.find_bone(bone)).origin


func _presence() -> void:
	ActionScript.execute("begin 1 00:12", Shift)
	ActionScript.execute("advance 00:19", Shift)
	occ._sync()
	check("no meeting before 00:20: nobody there", not occ.visible)
	ActionScript.execute("advance 00:21", Shift)
	occ._sync()
	await _frames(3)
	check("00:20: six attendees at the table", occ.visible and occ.attendees.size() == 6)
	var whos := occ.attendees.map(func(a: Attendee) -> String: return a.who)
	check("...six DIFFERENT people (no duplicates)", whos.duplicate().filter(func(w: String) -> bool: return whos.count(w) == 1).size() == 6, whos)
	check("...each a modelled, rigged character (skeleton with eyes and lids)", occ.attendees.all(func(a: Attendee) -> bool:
		return a.skel != null and a.skel.find_bone("eye.L") >= 0 and a.skel.find_bone("lid.R") >= 0 and a.skel.find_bone("hand.R") >= 0))
	var table_top := 0.74
	var heads := occ.attendees.map(func(a: Attendee) -> float: return _bone_global(a, "head").y)
	check("seated: heads at a seated height (1.1-1.3 m)", heads.all(func(y: float) -> bool: return y > 1.05 and y < 1.32), heads)
	var hands_ok := occ.attendees.all(func(a: Attendee) -> bool:
		var h := _bone_global(a, "hand.R")
		return h.y >= table_top - 0.005 and h.y < table_top + 0.07)
	check("...hands resting ON the table (not in it, not floating)", hands_ok, occ.attendees.map(func(a: Attendee) -> float: return snappedf(_bone_global(a, "hand.R").y, 0.001)))
	var table := Vector3(14, 0, -3.2)
	var facing := occ.attendees.all(func(a: Attendee) -> bool:
		var to := (table - a.global_position) * Vector3(1, 0, 1)
		return a.global_basis.z.dot(to.normalized()) > 0.5)
	check("...each facing the table", facing)


func _life() -> void:
	var a: Attendee = occ.attendees.filter(func(x: Attendee) -> bool: return x.who == "tired")[0]
	var lids := []
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 6000 and not (lids.size() > 0 and lids.max() > 0.9 and lids.back() < 0.5):   # real time: a blink comes every 2.5-4.5 s
		await get_tree().process_frame
		lids.append(a.lid_amount())
	check("blinks happen (the tired one: lids close fully and reopen)", lids.max() > 0.9 and lids.min() < 0.5, [lids.min(), lids.max()])
	var m: Attendee = occ.attendees.filter(func(x: Attendee) -> bool: return x.who == "manager")[0]
	var c0 := m.skel.get_bone_pose_rotation(m.skel.find_bone("chest"))
	await _frames(40)
	check("breathing: the chest moves", not m.skel.get_bone_pose_rotation(m.skel.find_bone("chest")).is_equal_approx(c0))
	var u: Attendee = occ.attendees.filter(func(x: Attendee) -> bool: return x.who == "unidentified")[0]
	check("the unidentified one never blinks", u.lid_amount() == 0.0)


func _group() -> void:
	var cam: Camera3D = om.world().player.camera
	occ.coordinated_turn(5.0)
	await _frames(90)
	check("COORDINATED TURN: every attendee is locked on the same point (you)", occ.attendees.all(func(a: Attendee) -> bool: return a.override_target.is_equal_approx(cam.global_position)))
	var toward := occ.attendees.filter(func(a: Attendee) -> bool:
		var to := cam.global_position - _bone_global(a, "head")
		var local_to := (a.skel.global_transform.basis.inverse() * to).normalized()
		var fwd := Basis(a.head_turn()) * Vector3.BACK
		var want_yaw := clampf(atan2(local_to.x, local_to.z), -1.25, 1.25)
		return absf(atan2(fwd.x, fwd.z) - want_yaw) < 0.12)
	check("...and every head has turned to you (as far as a neck turns), all at once", toward.size() == 6, toward.size())
	occ.release()
	occ.freeze_all(2.0)
	var poses := occ.attendees.map(func(a: Attendee) -> Quaternion: return a.skel.get_bone_pose_rotation(a.skel.find_bone("head")))
	await _frames(30)
	var same := true
	for i in occ.attendees.size():
		same = same and occ.attendees[i].skel.get_bone_pose_rotation(occ.attendees[i].skel.find_bone("head")).is_equal_approx(poses[i])
	check("FREEZE: everyone stops at the same instant (no bone moves)", same and occ.attendees.all(func(a: Attendee) -> bool: return a.frozen))
	occ._freeze_hold = 0.01
	await _frames(3)
	check("...and carries on afterwards", occ.attendees.filter(func(a: Attendee) -> bool: return a.who != "unidentified").all(func(a: Attendee) -> bool: return not a.frozen))


func _looking() -> void:
	var u: Attendee = occ.attendees.filter(func(x: Attendee) -> bool: return x.who == "unidentified")[0]
	var info: AttendeeInfo = null
	for c in u.get_children():
		if c is AttendeeInfo:
			info = c
	check("LOOKING at an attendee: what you notice (the badge is turned face-down)", info != null and String(info.prompt({}).get("info", "")) == "The badge is turned face-down.")
	var m: Attendee = occ.attendees.filter(func(x: Attendee) -> bool: return x.who == "manager")[0]
	var mi: AttendeeInfo = null
	for c in m.get_children():
		if c is AttendeeInfo:
			mi = c
	check("...a badge reads like a badge", mi != null and String(mi.prompt({}).get("info", "")).begins_with("VARGA · 0118"))
	check("looking changes nothing in the game's state (no action, no record)", (Shift.ws.d.ledgers.compliance as Array).is_empty())
