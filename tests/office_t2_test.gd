extends Node
## THE SHIFT T2 (approved first batch), through the real OfficeMain: five assignments that are not "print, carry, drop".
##   ATT-2330 verify attendance   inspect five workstations, a desk report checked against them, the correction loop
##   LEG-2345 current version     compare versions in Files (Details), send the APPROVED one to Legal (the newest is a trap)
##   CAL-0130 calendar conflict   accept the mandatory meeting, decline the clashes (one arrives accepted in your name)
##   FAC-0200 prepare 307         print seven agendas, ONE per place (checked per place), the projector on
##   SEC-0230 security walk       four rooms dark, the fire panel checked, reported; what is still wrong is returned
## Each: the right way, a wrong way and its feedback, and (where it applies) the correction loop; saves mid-task.
## Run with tools/test.sh office_t2.

const SAVE := "user://shift_t2test.json"
var failed := 0
var results: Array[String] = []
var om: OfficeMain
var world: OfficeWorld
var heard: Array = []


func check(name: String, ok: bool, detail: Variant = "") -> void:
	results.append(("PASS  " if ok else "FAIL  ") + name + ("  " + str(detail) if str(detail) != "" else ""))
	if not ok:
		failed += 1


func _ready() -> void:
	Game.is_test = true
	InputRouter.sim = true
	Content.load_all()
	check("the five assignments validate", Content.errors.is_empty() and ["task.att_2330", "task.leg_2345", "task.cal_0130", "task.fac_0200", "task.sec_0230"].all(func(t: String) -> bool: return Content.tasks.has(t)), str(Content.errors))
	om = OfficeMain.new()
	add_child(om)
	Shift.auto_clock = false
	for i in 6:
		await get_tree().physics_frame
	world = om.world()
	Shift.task_feedback.connect(func(t: String, _tone: String, _id: String) -> void: heard.append(t))
	await _attendance()
	await _version()
	await _calendar()
	_room_setup()
	await _security_walk()
	Shift.end()
	Shift.auto_clock = true
	print("\n=== OFFICE T2 TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func run(lines: Array) -> void:
	for l: String in lines:
		ActionScript.execute(l, Shift)


func code(id: String) -> String:
	return String(Shift.task_status(id).code)


func ctx() -> Dictionary:
	return world.player.interactor.ctx()


func desk() -> DeskStation:
	return world.find_child("YourDesk", true, false) as DeskStation


func _attendance() -> void:
	run(["begin 1 23:29", "advance 23:31"])
	check("ATT-2330 arrives at 23:30 (part 1 has work now), NEW until its mail is read", code("task.att_2330") == "new")
	Shift.perform({"verb": "read_mail", "args": {"mail": "mail.att_2330"}})
	var ws2 := world.node(&"obj.ws_desk2") as Inspectable
	var ws3 := world.node(&"obj.ws_desk3b") as Inspectable
	check("the workstations show who is logged in (Okonjo yes, Hale locked)", ws2.present() and not ws3.present() and ws2._screen_label.text.contains("M. Okonjo") and ws3._screen_label.text == "")
	ws2.primary(ctx())
	check("checking a workstation is an action, and says what you see", (Shift.ws.d.inspected as Dictionary).has("obj.ws_desk2") and String(ws2.prompt(ctx()).info).contains("logged in tonight"), ws2.prompt(ctx()))
	run(["do submit task=task.att_2330 desk2=Present desk3b=Absent desk4=Present desk5=Absent desk6=Present"])
	check("submitted after checking only one desk: RETURNED for correction, naming the unchecked desks", code("task.att_2330") == "requires_correction"
		and String(Shift.task_status("task.att_2330").next).contains("R. Hale's workstation checked: not checked"), Shift.task_status("task.att_2330").next)
	for d in ["desk3b", "desk4", "desk5", "desk6"]:
		(world.node(StringName("obj.ws_" + d)) as Inspectable).primary(ctx())
	run(["do submit task=task.att_2330 desk2=Present desk3b=Absent desk4=Absent desk5=Absent desk6=Present"])
	check("all checked but S. Pell recorded wrongly: returned again, naming her", code("task.att_2330") == "requires_correction"
		and String(Shift.task_status("task.att_2330").next).contains("S. Pell: answered Absent"), Shift.task_status("task.att_2330").next)
	om.save_shift(SAVE)
	run(["begin 2 23:00"])
	Shift.load_from(SAVE)
	check("saved and loaded mid-correction: still returned, the checks kept", code("task.att_2330") == "requires_correction" and (Shift.ws.d.inspected as Dictionary).size() == 5)
	desk().ui.open_app("assignments")
	desk().ui._rebuild()
	await get_tree().process_frame
	var pickers := desk().ui.body.find_children("*", "OptionButton", true, false)
	check("the desk report is a form: five choices (Present / Absent)", pickers.size() == 5 and (pickers[0] as OptionButton).get_item_text(0) == "Present")
	run(["do submit task=task.att_2330 desk2=Present desk3b=Absent desk4=Present desk5=Absent desk6=Present"])
	check("corrected: ACCEPTED (completed)", code("task.att_2330") == "completed")


func _version() -> void:
	heard.clear()
	run(["begin 1 23:44", "advance 23:46"])
	check("LEG-2345 arrives; the newest contract (v4) is already on the drive", Shift.ws.d.tasks.has("task.leg_2345") and Shift.docs.available("doc.contract_hollis", "4", Shift.ws.t()))
	desk().ui.open_app("files")
	desk().ui.expanded["doc.contract_hollis|4"] = true
	desk().ui._rebuild()
	await get_tree().process_frame
	var texts := " ".join(desk().ui.body.find_children("*", "RichTextLabel", true, false).map(func(r: RichTextLabel) -> String: return r.text))
	check("Files: Details shows v4 is NOT APPROVED (and who made it)", texts.contains("NOT APPROVED"), texts.substr(0, 160))
	var send_btns := desk().ui.body.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == "Send to Legal")
	check("each version has 'Send to Legal' while the assignment wants it", send_btns.size() == 3, send_btns.size())
	run(["do send_file doc=doc.contract_hollis version=4 to=dept.legal"])
	check("sending the newest (unapproved) file: not accepted, and the card says which version is needed", code("task.leg_2345") == "in_progress"
		and String(Shift.ws.d.tasks["task.leg_2345"].objectives.send.detail).contains("needs v3"))
	run(["do send_file doc=doc.contract_hollis version=3 to=dept.legal"])
	check("sending the approved v3: Legal holds it -> COMPLETED (said as received by email)", code("task.leg_2345") == "completed"
		and heard.any(func(t: String) -> bool: return t.contains("RECEIVED BY EMAIL")), heard)


func _calendar() -> void:
	run(["begin 1 01:29", "advance 01:31"])
	check("CAL-0130: three invitations at 3:00 AM, one already 'accepted by you · 02:58'", Shift.ws.d.calendar.has("mtg.review_0300")
		and String(Shift.ws.d.calendar["mtg.wellbeing_0300"].accepted_by) == "you · 02:58")
	desk().ui.open_app("calendar")
	desk().ui._rebuild()
	await get_tree().process_frame
	check("the Calendar offers Decline", desk().ui.body.find_children("*", "Button", true, false).any(func(b: Button) -> bool: return b.text == "Decline"))
	run(["do accept_invite meeting=mtg.review_0300", "do decline_invite meeting=mtg.training_0300"])
	check("two of three done: in progress", code("task.cal_0130") == "in_progress")
	run(["do decline_invite meeting=mtg.wellbeing_0300"])
	check("the pre-accepted one declined too: COMPLETED", code("task.cal_0130") == "completed")
	run(["advance 03:03"])
	check("scheduling-only meetings never count as missed", not (Shift.ws.d.ledgers.performance as Array).any(func(e: Dictionary) -> bool: return String(e.text).contains("Missed")))


func _room_setup() -> void:
	run(["begin 1 01:59", "advance 02:01", "do queue_print doc=doc.agenda_review version=1", "do enter room=room.corridor_a", "do enter room=room.copy",
		"do print printer=obj.printer_02 doc=doc.agenda_review version=1 copies=7 job_ref=FAC-0200", "advance +3", "do take from=rcpt.printer_02_out",
		"do enter room=room.corridor_a", "do enter room=room.conf_307", "do place to=rcpt.307_seat_1 n=2"])
	for i in range(2, 7):
		run(["do place to=rcpt.307_seat_%d n=1" % i])
	var st := Shift.task_status("task.fac_0200")
	check("FAC-0200: two agendas on place 1 and none on place 7: the places line is not met", not (st.lines as Array)[1].ok and code("task.fac_0200") == "in_progress")
	run(["do take from=rcpt.307_seat_1", "do place to=rcpt.307_seat_1 n=1", "do place to=rcpt.307_seat_7 n=1"])
	check("...re-laid one per place: met, but the projector is still off", (Shift.task_status("task.fac_0200").lines as Array)[1].ok and code("task.fac_0200") == "in_progress")
	var sw := world.node(&"obj.sw_conf_307_projector") as Switch
	check("the projector starts off (its switch offers 'on')", not sw.is_on() and String(sw.prompt(ctx()).primary).ends_with("on"))
	sw.primary(ctx())
	check("the projector switch (an action): on -> COMPLETED", Shift.fact("room.conf_307.projector") == true and code("task.fac_0200") == "completed", [Shift.fact("room.conf_307.projector"), Shift.task_status("task.fac_0200"), Shift.ws.d.get("last_refusal", "")])


func _security_walk() -> void:
	run(["begin 1 02:29", "advance 02:31"])
	for r in ["copy", "archive", "kitchenette"]:
		(world.node(StringName("obj.sw_%s_lights" % r)) as Switch).primary(ctx())
	var room := world.node(&"room.copy") as Room
	await get_tree().process_frame
	check("SEC-0230: a switched-off room is really dark (its lights out)", room.lights.all(func(l: OmniLight3D) -> bool: return not l.visible))
	run(["do submit task=task.sec_0230"])
	var nx := String(Shift.task_status("task.sec_0230").next)
	check("reported with 204 still lit and the panel unchecked: RETURNED, naming both", code("task.sec_0230") == "requires_correction"
		and nx.contains("Conference Room 204 lights off: not yet") and nx.contains("Fire panel checked: not checked"), nx)
	(world.node(&"obj.sw_conf_204_lights") as Switch).primary(ctx())
	var panel := world.node(&"obj.fire_panel") as Inspectable
	panel.primary(ctx())
	check("the fire panel reads NORMAL when checked", String(panel.prompt(ctx()).info).contains("NORMAL"))
	run(["do submit task=task.sec_0230"])
	check("corrected and reported again: ACCEPTED", code("task.sec_0230") == "completed")
	run(["begin 1 02:29", "advance 03:01"])
	check("never reported: FAILED at its audit (not reported at the desk)", code("task.sec_0230") == "failed")
