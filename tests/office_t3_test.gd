extends Node
## THE SHIFT T3 (second batch), through the real OfficeMain:
##   PRN-0305 printer out of order   the code on the display, the manual, the steps IN ORDER (refused otherwise), a test page
##   MSG-0320 take a message         the desk phone rings; answered (transcript) or missed (voicemail); a memo, correctable
##   SGN-0310 sign-off round         HR then Management initials (the order enforced), the form to Desk 3B's tray
##   HND-0345 handover report        pre-filled from the records, stale by the time you submit: correct it; an exit requirement
##   lift overload                   the car counts people who are not there; it will not move until you step out
## Each: the right way, the wrong way and its feedback, failure, save/load mid-task.
## Run with tools/test.sh office_t3.

const SAVE := "user://shift_t3test.json"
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
	check("the second batch validates", Content.errors.is_empty() and ["task.prn_0305", "task.msg_0320", "task.sgn_0335", "task.hnd_0345"].all(
		func(t: String) -> bool: return Content.tasks.has(t)) and Content.calls.has("call.msg_0320"), str(Content.errors))
	om = OfficeMain.new()
	add_child(om)
	Shift.auto_clock = false
	for i in 6:
		await get_tree().physics_frame
	world = om.world()
	p = world.player
	await _printer()
	await _message()
	await _voicemail()
	await _signoff()
	await _handover()
	await _overload()
	Shift.end()
	Shift.auto_clock = true
	print("\n=== OFFICE T3 TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func run(lines: Array) -> void:
	for l: String in lines:
		ActionScript.execute(l, Shift)


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func code(id: String) -> String:
	return String(Shift.task_status(id).code)


func ctx() -> Dictionary:
	return p.interactor.ctx()


func last_refusal() -> String:
	var acts := Shift.trace.filter(func(e: Dictionary) -> bool: return e.kind == "action")
	return String(acts.back().refused) if not acts.is_empty() else ""


func printer01() -> Printer:
	return world.find_children("*", "Printer", true, false).filter(func(n: Printer) -> bool: return n.object_id == &"obj.printer_01").front()


func desk() -> DeskStation:
	return world.find_child("YourDesk", true, false) as DeskStation


# ------------------------------------------------------------------------------------------------------------ PRN-0305

func _printer() -> void:
	run(["begin 1 03:04", "advance 03:06"])
	check("PRN-0305 arrives at 3:05 AM; Printer 01 stops with E-23", Shift.ws.d.tasks.has("task.prn_0305") and Shift.fact("printer.obj.printer_01.state") == "error"
		and Shift.fact("printer.obj.printer_01.code") == "E-23")
	var pr := printer01()
	await frames(2)
	check("its display shows the code", pr.display.text.contains("ERROR E-23"), pr.display.text)
	var manual := world.node(&"obj.printer_manual") as Notice
	check("the printer manual (a binder you read) gives E-23's steps in order", manual != null and manual.reader_text().contains("E-23") and manual.reader_text().contains("1. Open cover A"))
	run(["do queue_print doc=doc.q4_report version=3", "do enter room=room.corridor_a", "do enter room=room.copy",
		"do print printer=obj.printer_01 doc=doc.q4_report version=3 copies=1 job_ref=OPS-1215"])
	check("a printer in error refuses print jobs (and says why)", last_refusal() == "printer_error")
	pr.panel.primary(ctx())
	check("RESET first: refused, still jammed", last_refusal() == "still_jammed" and Shift.fact("printer.obj.printer_01.state") == "error")
	run(["do service printer=obj.printer_01 step=clear_jam"])
	check("pulling the sheet with the cover closed: refused (open it first)", last_refusal() == "cover_closed")
	check("the cover offers itself while the printer is in error", String(pr.cover.prompt(ctx()).get("primary", "")) == "Open cover A")
	pr.cover.primary(ctx())
	check("cover A opens (the jammed sheet is visible)", Shift.fact("printer.obj.printer_01.cover") == "open" and pr.cover.sheet.visible)
	check("...and offers the sheet", String(pr.cover.prompt(ctx()).get("primary", "")) == "Pull out the jammed sheet")
	pr.cover.primary(ctx())
	check("the sheet is out", Shift.fact("printer.obj.printer_01.jam") == false and not pr.cover.sheet.visible)
	om.save_shift(SAVE)
	pr.panel.primary(ctx())
	check("RESET with the cover open: refused (close it first)", last_refusal() == "cover_open")
	run(["begin 2 23:00"])
	Shift.load_from(SAVE)
	check("saved and loaded mid-repair: cover open, jam cleared, still in error", Shift.fact("printer.obj.printer_01.cover") == "open"
		and Shift.fact("printer.obj.printer_01.jam") == false and Shift.fact("printer.obj.printer_01.state") == "error")
	pr.cover.primary(ctx())
	pr.panel.primary(ctx())
	await frames(2)
	check("cover closed, RESET: READY", Shift.fact("printer.obj.printer_01.state") == "ready" and pr.display.text == "READY", pr.display.text)
	check("not complete yet: the test page is still needed", code("task.prn_0305") == "in_progress")
	check("the panel offers a test page after the repair", String(pr.panel.prompt(ctx()).get("primary", "")) == "Print a test page")
	pr.panel.primary(ctx())
	run(["advance +1"])
	check("the test page prints (real paper in the tray) -> COMPLETED", Shift.fact("printer.obj.printer_01.tested") == true and code("task.prn_0305") == "completed"
		and Shift.items.at_place("rcpt.printer_01_out").any(func(s: Dictionary) -> bool: return s.doc == "doc.test_page"))
	check("...and no more test pages are offered (the queued report is next)", String(pr.panel.prompt(ctx()).get("primary", "")).begins_with("Release"), pr.panel.prompt(ctx()))
	run(["begin 1 03:04", "advance 03:41"])
	check("left alone: FAILED at 3:40 AM (still out of order)", code("task.prn_0305") == "failed")


# ------------------------------------------------------------------------------------------------------------ MSG-0320

func _message() -> void:
	run(["begin 1 03:19", "advance 03:21"])
	check("MSG-0320: at 3:20 the desk phone rings (a routine notification says so)", Shift.calls.ringing() == "call.msg_0320"
		and (Shift.ws.d.notifications as Array).any(func(n: Dictionary) -> bool: return String(n.title) == "DESK PHONE"))
	var ph := desk().phone
	await frames(2)
	check("the phone offers 'Answer the phone' and trills", String(ph.prompt(ctx()).get("primary", "")) == "Answer the phone" and ph.ring.playing)
	ph.primary(ctx())
	await frames(2)
	check("answered: the reader shows what the caller says, word for word", om.hud.reader.visible and om.hud.reader_text.text.contains("Conference 307") and om.hud.reader_text.text.contains("Not 204"))
	om.hud.close_reader()
	check("...the assignment is yours, and a note of the call is in Mail", Shift.ws.d.tasks.has("task.msg_0320") and String(Shift.ws.d.calls["call.msg_0320"].state) == "answered"
		and Shift.mail.inbox().any(func(id: String) -> bool: return String(Shift.mail.current(id).get("subject", "")).begins_with("Call note")))
	Shift.perform({"verb": "submit", "args": {"task": "task.msg_0320", "to": "P. Pell · Human Resources", "message": "The 7 AM review moves to Room 204."}})
	var nx := String(Shift.task_status("task.msg_0320").next)
	check("the wrong person and the wrong room: RETURNED, naming both", code("task.msg_0320") == "requires_correction" and nx.contains("To: answered P. Pell") and nx.contains("Message: answered"), nx)
	desk().ui.open_app("assignments")
	desk().ui._rebuild()
	await frames(1)
	var pickers := desk().ui.body.find_children("*", "OptionButton", true, false)
	check("the memo form keeps your last answers (a correction is a quick fix)", pickers.size() == 2 and (pickers[0] as OptionButton).get_item_text((pickers[0] as OptionButton).selected).begins_with("P. Pell"))
	Shift.perform({"verb": "submit", "args": {"task": "task.msg_0320", "to": "R. Varga · Operations", "message": "The 7 AM review moves from the Boardroom to Conference 307."}})
	check("corrected: ACCEPTED", code("task.msg_0320") == "completed")


func _voicemail() -> void:
	run(["begin 1 03:19", "advance 03:25"])
	check("a call nobody answers goes to VOICEMAIL: the words in Mail, the work still yours", String(Shift.ws.d.calls["call.msg_0320"].state) == "voicemail"
		and Shift.ws.d.tasks.has("task.msg_0320") and Shift.mail.inbox().any(func(id: String) -> bool: return String(Shift.mail.current(id).get("subject", "")).begins_with("Voicemail"))
		and (Shift.ws.d.notifications as Array).any(func(n: Dictionary) -> bool: return String(n.title) == "MISSED CALL"))
	check("the phone has stopped ringing", Shift.calls.ringing() == "" and not desk().phone.prompt(ctx()).has("primary"))
	run(["advance 04:01"])
	check("never passed on: FAILED at its audit", code("task.msg_0320") == "failed")


# ------------------------------------------------------------------------------------------------------------ SGN-0310

func _signoff() -> void:
	run(["begin 1 03:09", "advance 03:11"])
	check("SGN-0310 (at 3:10): the overtime form is in your desk tray", Shift.items.at_place("rcpt.desk_tray").any(func(s: Dictionary) -> bool: return s.doc == "doc.overtime_form"))
	check("two duty stamps exist on Floor 2 (HR desk, Management desk)", world.node(&"obj.stamp_hr") is StampPad and world.node(&"obj.stamp_mgmt") is StampPad
		and world.rooms[&"room.hr"].contains((world.node(&"obj.stamp_hr") as Node3D).global_position) and world.rooms[&"room.mgmt"].contains((world.node(&"obj.stamp_mgmt") as Node3D).global_position))
	run(["do take from=rcpt.desk_tray"])
	run(["do stamp office=mgmt office_name=Management"])
	check("Management before HR: refused (the procedure's order)", last_refusal() == "stamp_order" and not Shift.ws.flag("stamp.overtime_form.mgmt"))
	(world.node(&"obj.stamp_hr") as StampPad).primary(ctx())
	check("HR initials it (the duty stamp, an action)", Shift.ws.flag("stamp.overtime_form.hr") and code("task.sgn_0335") == "in_progress")
	run(["do stamp office=hr office_name=HR"])
	check("twice: refused (already initialled)", last_refusal() == "already_stamped")
	om.save_shift(SAVE)
	run(["begin 2 23:00"])
	Shift.load_from(SAVE)
	check("saved and loaded: the initials are on the paper in your hands", (Shift.items.get_stack(Shift.items.held()).content.stamps as Array).size() == 1)
	(world.node(&"obj.stamp_mgmt") as StampPad).primary(ctx())
	var sheet := String(p._Sheet.new(Shift.items.get_stack(Shift.items.held()), p).reader_text())
	check("Management initials it; reading the form shows both, in order", Shift.ws.flag("stamp.overtime_form.mgmt") and sheet.contains("Initialled: HR (") and sheet.contains("Management ("), sheet)
	run(["do place to=rcpt.tray_desk_3b n=1"])
	check("left in Desk 3B's tray: COMPLETED", code("task.sgn_0335") == "completed")


# ------------------------------------------------------------------------------------------------------------ HND-0345

func _handover() -> void:
	run(["begin 1 03:44", "advance 03:46"])
	var inst: Dictionary = Shift.ws.d.tasks.get("task.hnd_0345", {})
	check("HND-0345 arrives; the form is pre-filled from the records as they stood", not inst.is_empty() and inst.prefill.completed == str(Shift.fact("shift.completed"))
		and inst.prefill.records == "0" and inst.prefill.incoming == "0447")
	desk().ui.open_app("assignments")
	desk().ui._rebuild()
	await frames(1)
	var edits := desk().ui.body.find_children("*", "LineEdit", true, false).map(func(l: LineEdit) -> String: return l.text)
	check("the desk form shows the pre-filled values (incoming: 0447)", edits.has("0447") and edits.has("0"), edits)
	Shift.apply_effects([{"type": "compliance_notice", "text": "Test record."}])
	run(["do submit task=task.hnd_0345 completed=%s open=%s records=0 incoming=0447" % [inst.prefill.completed, inst.prefill.open]])
	var nx := String(Shift.task_status("task.hnd_0345").next)
	check("submitted as pre-filled after a record was issued: RETURNED, naming the stale line", code("task.hnd_0345") == "requires_correction" and nx.contains("Compliance records tonight: answered 0"), nx)
	check("the door still wants the handover", not Shift.ws.flag("hnd.filed"))
	run(["do submit task=task.hnd_0345 completed=%s open=%s records=%s incoming=9999" % [str(Shift.fact("shift.completed")), str(Shift.fact("shift.open")), str(Shift.fact("shift.records"))]])
	check("corrected (and the incoming ID changed: accepted either way): FILED", code("task.hnd_0345") == "completed" and Shift.ws.flag("hnd.filed"))
	check("...the exit checklist's handover line is met", Shift.exit.met((Content.exit_cfg.requirements as Array).filter(func(r: Dictionary) -> bool: return r.id == "req.handover").front()))
	run(["begin 1 00:29", "advance 00:31", "do request_departure desk=obj.security_desk"])
	check("asking to leave early hands you the handover at once (a departure needs one on file)", Shift.ws.d.tasks.has("task.hnd_0345")
		and String(Shift.ws.d.tasks["task.hnd_0345"].status) == "active")


# ------------------------------------------------------------------------------------------------------------ lift overload

func _overload() -> void:
	run(["begin 1 02:10"])
	var ok := true
	for s in 40:                                     # a ride never draws the boarding anomaly
		Shift.ws.d.seed = s
		Shift.lift("obj.lift_a").rides = 3
		Shift.lift("obj.lift_a").anomalies = []
		if String(Shift.lift_anomaly("obj.lift_a").get("kind", "")) == "overload":
			ok = false
	check("the overload is a boarding anomaly only (never mid-ride)", ok)
	var lift: Elevator = world.find_children("*", "Elevator", true, false).filter(func(n: Elevator) -> bool: return n.object_id == &"obj.lift_a").front()
	lift._place_car(0)
	lift.floor_i = 0
	lift.state = "open"
	p.teleport(lift.car.global_position + Vector3(0, 0.1, 0), 0.0)
	await get_tree().physics_frame
	lift.overload = 0.001                            # as if drawn on boarding
	var said := []
	var conn := func(t: String) -> void: said.append(t)
	Shift.announced.connect(conn)
	for i in 600:
		await get_tree().physics_frame
		if lift.occupancy.text == "OVERLOAD":
			break
	check("stepping in: the display counts people who are not there, then OVERLOAD and 'Please, someone step out.'", lift.occupancy.text == "OVERLOAD"
		and said.any(func(t: String) -> bool: return t.contains("step out")), [lift.occupancy.text, said])
	var rides := Shift.trace.filter(func(e: Dictionary) -> bool: return e.kind == "action" and e.verb == "ride").size()
	lift.selected = 1
	lift._panel_press(ctx())
	check("it will not move (no ride is even attempted) and the doors stay open", Shift.trace.filter(func(e: Dictionary) -> bool: return e.kind == "action" and e.verb == "ride").size() == rides
		and lift.state in ["open", "opening"] and String(lift._panel_prompt(ctx()).get("info", "")).begins_with("OVERLOAD"))
	p.teleport(lift.car.global_position + Vector3(0, 0.1, 2.5), 0.0)
	for i in 4:
		await get_tree().physics_frame
	check("you step out: it was you. The car closes on the rest of them and leaves without you (OCCUPANCY 6)", lift.overload <= 0.0 and lift.occupancy.text == "OCCUPANCY 6")
	Shift.announced.disconnect(conn)
