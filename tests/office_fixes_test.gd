extends Node
## THE SHIFT: the combined playtest's findings (docs/office/playtest_combined.md F1-F10), each checked in the real game.
##   F1 invites answer themselves in the mail (Accept / Decline, the attendance rule)  F2 the phone shows your response
##   F3 no dead E prompt on the phone  F4 shredding the extras corrects an overprint  F5 307's meetings have people (unseen)
##   F6 the printer shows the queue count  F7 no lift shaft inside Room 204  F8 every door can be walked through
##   F9 never trapped in a lift  F10 the double in the lift (edge of view, gone when looked at)
## Run with tools/test.sh office_fixes.

var failed := 0
var results: Array[String] = []
var om: OfficeMain
var world: OfficeWorld
var p: OfficePlayer


func check(name: String, ok: bool, detail: Variant = "") -> void:
	results.append(("PASS  " if ok else "FAIL  ") + name + ("  " + str(detail) if str(detail) != "" else ""))
	if not ok:
		failed += 1


func _ready() -> void:
	Game.is_test = true
	InputRouter.sim = true
	Content.load_all()
	check("content validates", Content.errors.is_empty(), str(Content.errors))
	om = OfficeMain.new()
	add_child(om)
	Shift.auto_clock = false
	for i in 6:
		await get_tree().physics_frame
	world = om.world()
	p = world.player
	p.stand_up(true)
	await _f8_doors()
	_f7_shaft()
	await _f9_lift()
	await _f10_double()
	await _f3_phone()
	await _f1_f2_invites()
	_f4_overprint()
	_f6_queue()
	await _f5_meeting()
	Shift.end()
	Shift.auto_clock = true
	print("\n=== OFFICE FIXES TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func run(lines: Array) -> void:
	for l: String in lines:
		ActionScript.execute(l, Shift)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func lift(id: StringName) -> Elevator:
	return world.find_children("*", "Elevator", true, false).filter(func(n: Elevator) -> bool: return n.object_id == id).front()


## Can the player's capsule stand at `at` (feet) without touching the world?
func clear_at(at: Vector3) -> bool:
	var cap := CapsuleShape3D.new()
	cap.radius = OfficePlayer.RADIUS
	cap.height = OfficePlayer.STAND_HEIGHT
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = OfficePlayer.LAYER_WORLD
	q.transform = Transform3D(Basis(), at + Vector3(0, OfficePlayer.STAND_HEIGHT * 0.5 + 0.06, 0))
	return world.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _f8_doors() -> void:
	var bad := []
	var doors := world.find_children("*", "Door", true, false)
	for d: Door in doors:
		d.locked = false
		d.open()
	for i in 120:
		await get_tree().physics_frame             # let the leaves swing open
	for d: Door in doors:
		for k in range(-6, 7):                     # a straight walk through the middle of the doorway, 1.2 m each side
			var at := d.global_transform * Vector3(0, 0, float(k) * 0.2)
			if not clear_at(at):
				bad.append("%s at %.1f m" % [d.object_id, float(k) * 0.2])
				break
	check("F8: every door can be walked through (the player's capsule, both sides)", bad.is_empty() and doors.size() >= 8, bad)


func _f7_shaft() -> void:
	var r204: Room = world.rooms[&"room.conf_204"]
	var hr: Room = world.rooms[&"room.hr"]
	var inside := []
	for id in [&"obj.lift_a", &"obj.lift_s"]:
		var l := lift(id)
		for sx in [-0.84, 0.84]:
			for z in [-0.85, 0.0, 0.85]:
				for y in [1.0, 5.0]:
					var pt := l.global_transform * Vector3(sx, y, z)
					if r204.contains(pt) or hr.contains(pt):
						inside.append("%s %s" % [id, pt])
	check("F7: no lift shaft reaches into Room 204 (or HR above it)", inside.is_empty(), inside)


func _f9_lift() -> void:
	run(["begin 1 03:04", "do enter room=room.lobby_1", "do take_item item=item.access_card"])
	var l := lift(&"obj.lift_a")
	l._place_car(0)
	l.floor_i = 0
	l.state = "open"
	l.doors = 1.0
	p.teleport(l.car.global_position + Vector3(0, 0.1, 0), 0.0)
	await frames(4)
	l.selected = 1
	l._panel_press(p.interactor.ctx())
	await frames(2)
	check("F9: after 3:00 AM the ride is refused (ELV-002) and the doors OPEN", l.state in ["opening", "open"] and int(Shift.lift("obj.lift_a").floor) == 1)
	check("...and the panel says why", String(l._panel_prompt({}).get("info", "")).begins_with("Refused:") and String(l._panel_prompt({}).get("info", "")).contains("3:00"), l._panel_prompt({}))
	check("...the panel always offers 'Open the doors'", String(l._panel_prompt({}).get("secondary", "")) == "Open the doors")
	l.state = "idle"
	l.doors = 0.0
	l.door_goal = 0.0
	for i in 500:
		await get_tree().physics_frame
		if l.state in ["opening", "open"]:
			break
	check("...a shut, still car with you in it opens by itself", l.state in ["opening", "open"])
	l.state = "idle"
	l.doors = 0.0
	l.panel.secondary(p.interactor.ctx())
	check("...and the door-open button opens it at once", l.state == "opening")


func _f10_double() -> void:
	run(["begin 1 02:00", "do enter room=room.lobby_1"])
	var l := lift(&"obj.lift_a")
	l._place_car(0)
	l.state = "open"
	p.teleport(l.car.global_position + Vector3(0.2, 0.1, 0.35), 0.0)       # facing the doors
	await frames(3)
	l._double_begin()
	var head := l.double.global_position + Vector3(0, 1.5, 0)
	p.look_at_point(l.car.global_position + Vector3(0, 1.5, 3.0))           # out of the doors
	await frames(4)
	check("F10: the double stands behind you, not in view", l.double != null and not l.double.visible)
	p.look_at_point(p.camera.global_position + (head - p.camera.global_position).rotated(Vector3.UP, deg_to_rad(65.0)))
	await frames(4)
	check("...turning, it is at the edge of your view", l.double != null and l.double.visible)
	p.look_at_point(head)
	await frames(30)
	check("...looked at straight: gone", l.double == null)
	check("the double and the overload are boarding anomalies (once a shift, one per boarding)", (Content.lifts.anomalies as Array).filter(func(a: Dictionary) -> bool: return String(a.get("phase", "")) == "board").size() == 2)


func _f3_phone() -> void:
	run(["begin 1 00:30", "do enter room=room.corridor_a"])
	p.teleport(Vector3(16.0, 0.05, 1.5), 0.0)
	p.look_at_point(Vector3(16.0, 0.3, 6.0))
	InputRouter.sim_hold("phone", true)
	await frames(40)
	var txt := om.hud.prompt_label.text
	check("F3: phone up, nothing to check: no E prompt (only what E really does)", p.hands.phone_up and not txt.contains("[E]") and txt.contains("Next tab"), txt)
	InputRouter.sim_hold("phone", false)
	await frames(30)


func _f1_f2_invites() -> void:
	run(["begin 1 00:44", "advance 00:46"])
	var d := world.find_child("YourDesk", true, false) as DeskStation
	d.ui.open_app("mail")
	d.ui.open_mail = "mail.invite_sync_0100"
	d.ui._rebuild()
	await get_tree().process_frame
	var btns := d.ui.body.find_children("*", "Button", true, false)
	var acc := btns.filter(func(b: Button) -> bool: return b.text == "Accept")
	check("F1: the invite mail itself offers Accept and Decline", acc.size() == 1 and btns.any(func(b: Button) -> bool: return b.text == "Decline"))
	var labels := " ".join(d.ui.body.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))
	check("...and says how attendance works (being in the room, not accepting)", labels.contains("Accepting does not mark you present") and labels.contains("not answered"), labels.substr(0, 200))
	(acc[0] as Button).pressed.emit()
	check("...Accept is the same action as the Calendar's", String(Shift.fact("mtg.sync_0100.response")) == "accepted")
	var ph := p.phone
	ph.tab = OfficePhone.TABS.find("CALENDAR")
	var cal := ph.compose()
	check("F2: the phone's calendar shows your response and where to respond", cal.contains("ACCEPTED") and cal.contains("Respond at your desk"), cal)
	run(["begin 1 01:29", "advance 01:31"])
	ph.tab = OfficePhone.TABS.find("CALENDAR")
	cal = ph.compose()
	check("...including the one accepted in your name, and the unanswered ones", cal.contains("ACCEPTED (you · 02:58)") and cal.contains("NOT ANSWERED"), cal)


func _f4_overprint() -> void:
	run(["begin 1 01:59", "advance 02:01", "do queue_print doc=doc.agenda_review version=1", "do enter room=room.corridor_a", "do enter room=room.copy",
		"do print printer=obj.printer_02 doc=doc.agenda_review version=1 copies=9 job_ref=FAC-0200", "advance +3", "do take from=rcpt.printer_02_out"])
	var line := String((Shift.task_status("task.fac_0200").lines as Array)[0].text)
	check("F4: nine printed for seven: the card says how to put it right", line.contains("9/7") and line.contains("shred the extras"), line)
	run(["do place to=rcpt.shredder n=2"])
	line = String((Shift.task_status("task.fac_0200").lines as Array)[0].text)
	check("...shredding the two extras brings it back to 7/7 (met)", line.contains("7/7") and (Shift.task_status("task.fac_0200").lines as Array)[0].ok, line)
	check("...paper is still conserved", Shift.items.check_conservation().ok)


func _f6_queue() -> void:
	run(["begin 1 00:12", "do queue_print doc=doc.q4_report version=3", "do queue_print doc=doc.agenda_review version=1", "do enter room=room.corridor_a", "do enter room=room.copy"])
	var pr: Printer = world.find_children("*", "Printer", true, false).filter(func(n: Printer) -> bool: return n.object_id == &"obj.printer_02").front()
	check("F6: the printer panel shows the queue count", String(pr.panel.prompt({}).get("info", "")).contains("Queue: 2 waiting"), pr.panel.prompt({}))
	pr.panel.primary({})
	check("...and it goes down as you release", String(pr.panel.prompt({}).get("info", "")).contains("queue: 1 waiting"), pr.panel.prompt({}))


func _f5_meeting() -> void:
	run(["begin 1 00:58", "do enter room=room.corridor_a"])
	var occ: Occupancy = world.find_children("*", "Occupancy", true, false).filter(func(n: Occupancy) -> bool: return n.room_id == &"room.conf_307").front()
	p.teleport(Vector3(31.0, 0.05, 1.5), -90.0)                 # outside 307's door, looking in through the doorway
	p.look_at_point(Vector3(37.0, 1.1, 1.5))
	await frames(6)
	run(["advance 01:01"])
	await frames(40)
	check("F5: watching 307 through its doorway at 1:00, they do not pop in where you can see (playtest 2026-12-26)", not occ.shown())
	p.look_at_point(Vector3(25.0, 1.1, 1.5))                    # back to the corridor
	await frames(40)
	check("F5: turn away and there are people in 307 (already seated)", occ.shown() and occ.attendees.size() == 6)
	run(["advance 01:16"])
	await frames(40)
	check("...and the room empties when the meeting ends", not occ.shown())
	run(["advance 02:58", "do enter room=room.conf_307"])
	var room: Room = world.rooms[&"room.conf_307"]
	p.teleport(room.global_position + Vector3(-3.0, 0.05, 0.0), 0.0)
	p.look_at_point(room.global_position + Vector3(0.5, 1.1, 0.0))   # looking at the table
	await frames(6)
	run(["advance 03:01"])
	await frames(40)
	check("...inside and looking at the seats: they do not appear in front of you", Shift.fact("room.conf_307.occupied") == true and not occ.shown())
	p.look_at_point(room.global_position + Vector3(-6.0, 1.1, 0.0))  # look away (back to the door)
	await frames(40)
	check("...look away (no seat on screen) and they are there at once", occ.shown())
	check("...six of the seven places: one chair is left for you", occ.seats.size() == 6)
	run(["begin 1 02:58", "do enter room=room.corridor_a", "do enter room=room.conf_307"])
	p.teleport(room.global_position + Vector3(0.5, 0.05, 2.35), 0.0)            # in the free chair's place, looking down the table
	p.look_at_point(room.global_position + Vector3(0.5, 1.1, 0.0))
	await frames(6)
	occ.visible = false
	occ.set("_shown", false)
	run(["advance 03:01"])
	var lures0 := occ.lures
	var t0 := Time.get_ticks_msec()
	while occ.lures == lures0 and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	check("...keep staring at the empty seats: they never appear in view, but a chair creaks behind you (playtest 2026-12-26: no light dip)",
		not occ.shown() and occ.lures > lures0)
	p.look_at_point(room.global_position + Vector3(0.5, 1.1, 6.0))   # turn round toward the sound
	t0 = Time.get_ticks_msec()
	while not occ.shown() and Time.get_ticks_msec() - t0 < 3000:
		await get_tree().process_frame
	check("...turn to look, and when you turn back they are seated", occ.shown())
