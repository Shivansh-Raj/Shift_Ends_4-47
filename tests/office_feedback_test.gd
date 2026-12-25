extends Node
## THE SHIFT: task completion feedback (the brief "Task completion feedback", 2026-12-24). Through the real OfficeMain, so
## rooms and trays have the names the player sees. Every work line the HUD would show is captured with the AUTHORITATIVE
## status at that moment, and checked against it: the feedback never runs ahead of the state.
##   1 complete (world)  2 partial  3 wrong quantity  4 wrong room  5 world-settled timing  6 desk-settled  7 early-settled
##   8 missed deadline  9 the phone card  10 the desk card  11 the review mail  12 feedback == state, silent after a load
## Run with tools/test.sh office_feedback.

const TASKS := "res://tests/fixtures/content_tasks"
const SAVE := "user://shift_feedbacktest.json"

var failed := 0
var results: Array[String] = []
var om: OfficeMain
var heard: Array = []              ## [text, tone, task, status code at that moment]

const START := ["begin 1 00:12", "advance 00:16", "do queue_print doc=doc.q4_report version=3", "do enter room=room.corridor_a",
	"do enter room=room.copy"]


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
	for i in 6:
		await get_tree().physics_frame
	Shift.task_feedback.connect(_heard)
	_complete()
	_partial_and_wrong()
	_late()
	_early()
	await _phone_and_desk()
	_review_mail()
	_silent_after_load()
	await _gate_fixes()
	_desk_settled()
	Shift.end()
	Shift.auto_clock = true
	Content.load_all()
	print("\n=== OFFICE FEEDBACK TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func _heard(text: String, tone: String, task: String) -> void:
	heard.append([text, tone, task, String(Shift.task_status(task).get("code", ""))])


func run(lines: Array) -> void:
	for l: String in lines:
		ActionScript.execute(l, Shift)


func said(fragment: String) -> bool:
	return heard.any(func(h: Array) -> bool: return String(h[0]).contains(fragment))


func texts() -> Array:
	return heard.map(func(h: Array) -> String: return String(h[0]))


func status(id := "task.ops_1215") -> String:
	return String(Shift.task_status(id).code)


func print5(copies := 5, printer := "obj.printer_02") -> Array:
	return ["do print printer=%s doc=doc.q4_report version=3 copies=%d job_ref=OPS-1215" % [printer, copies], "advance +2",
		"do take from=rcpt.%s_out" % printer.trim_prefix("obj.")]


func _complete() -> void:
	heard.clear()
	run(START)
	check("1 COMPLETE (T1): at assignment the status is NEW (its mail unread)", status() == "new")
	Shift.perform({"verb": "read_mail", "args": {"mail": "mail.ops_1215"}})
	check("...opening the mail: NOT STARTED", status() == "not_started")
	run(print5())
	check("...the printed job is acknowledged: PRINTED UNDER OPS-1215: 5/5", said("PRINTED UNDER OPS-1215: 5/5"), texts())
	check("...one thing done: IN PROGRESS", status() == "in_progress")
	run(["advance 00:36", "do enter room=room.corridor_a", "do place to=rcpt.tray_204_ext n=4"])
	check("...the 204 delivery: CONFERENCE ROOM 204 — DELIVERY RECEIVED: 4/4", said("CONFERENCE ROOM 204 — DELIVERY RECEIVED: 4/4"), texts())
	run(["do enter room=room.archive", "do place to=rcpt.archive_tray_b n=1"])
	check("...the archive copy: ARCHIVE · TRAY B — DOCUMENT RECEIVED: 1/1", said("ARCHIVE · TRAY B — DOCUMENT RECEIVED: 1/1"), texts())
	check("...REQUIREMENTS MET, AWAITING FINAL AUDIT AT 1:15 AM (not 'completed': it is world-settled)",
		said("OPS-1215 — REQUIREMENTS MET. AWAITING FINAL AUDIT AT 1:15 AM.") and status() == "requirements_met" and not said("COMPLETED"))
	run(["advance 01:14"])
	check("5 WORLD-SETTLED: still awaiting the audit at 1:14, never shown as completed early", status() == "requirements_met" and not said("COMPLETED"))
	run(["advance 01:16"])
	check("...at the audit: OPS-1215 — ASSIGNMENT COMPLETED.", said("OPS-1215 — ASSIGNMENT COMPLETED.") and status() == "completed")
	check("12 every line agreed with the state when it was said (COMPLETED only when settled complete)",
		heard.all(func(h: Array) -> bool: return not String(h[0]).contains("COMPLETED") or h[3] in ["completed", "completed_late"]))


func _partial_and_wrong() -> void:
	heard.clear()
	run(START + print5() + ["advance 00:36", "do enter room=room.corridor_a", "do place to=rcpt.tray_204_ext n=4"])
	check("2 PARTIAL: 4 delivered, the archive copy still in hand -> IN PROGRESS, '2 of 3 requirements met'",
		status() == "in_progress" and String(Shift.task_status("task.ops_1215").next).begins_with("2 of 3"), Shift.task_status("task.ops_1215").next)
	run(["do enter room=room.archive", "do place to=rcpt.archive_tray_c n=1"])
	check("4 WRONG ROOM: Tray C is not part of it, and the line says where it does count",
		said("ARCHIVE · TRAY C — NOT PART OF OPS-1215. IT COUNTS: CONFERENCE ROOM 204, ARCHIVE · TRAY B"), texts())
	run(["advance 01:16"])
	check("...at the audit: INCORRECT, naming exactly what is missing", said("OPS-1215 — INCORRECT: Archive · Tray B: 0/1.") and status() == "incorrect", texts())
	heard.clear()
	run(START + print5() + ["advance 00:36", "do enter room=room.corridor_a", "do place to=rcpt.tray_204_ext n=4", "do place to=rcpt.tray_204_ext n=1"])
	check("3 WRONG QUANTITY: the fifth copy -> 'DELIVERY RECEIVED: 5/4 — 1 TOO MANY' (a warning tone)",
		heard.any(func(h: Array) -> bool: return String(h[0]) == "CONFERENCE ROOM 204 — DELIVERY RECEIVED: 5/4 — 1 TOO MANY" and h[1] == "wrong"), texts())
	run(["do take from=rcpt.tray_204_ext"])
	check("...taking copies back is acknowledged too (NOW 0/4)", said("CONFERENCE ROOM 204 — NOW 0/4"), texts())
	heard.clear()
	run(["begin 1 00:12", "advance 00:16", "do queue_print doc=doc.q4_report version=2", "do enter room=room.corridor_a", "do enter room=room.copy",
		"do print printer=obj.printer_02 doc=doc.q4_report version=2 copies=5 job_ref=OPS-1215", "advance +2"])
	check("WRONG VERSION: printed v2 under OPS-1215 -> '5 COPIES NOT COUNTED: WRONG VERSION OR JOB REFERENCE'",
		said("PRINTED UNDER OPS-1215 — 5 COPIES NOT COUNTED: WRONG VERSION OR JOB REFERENCE"), texts())


func _late() -> void:
	heard.clear()
	run(START + print5() + ["advance 01:03", "do enter room=room.corridor_a", "do place to=rcpt.tray_204_ext n=4", "do enter room=room.archive",
		"do place to=rcpt.archive_tray_b n=1"])
	var card := TaskStatus.card(Shift.task_status("task.ops_1215"))
	check("8 MISSED DEADLINE: the card says when it was done and that the deadline was missed", card.contains("Deadline 1:00 AM — missed (done 1:03 AM)"), card)
	run(["advance 01:16"])
	check("...settled: COMPLETED LATE (done 1:03 AM, deadline 1:00 AM)", said("OPS-1215 — COMPLETED LATE (done 1:03 AM, deadline 1:00 AM).") and status() == "completed_late", texts())


func _early() -> void:
	heard.clear()
	run(["begin 1 23:00", "advance 23:02", "do queue_print doc=doc.timesheet version=1", "do enter room=room.corridor_a", "do enter room=room.copy",
		"do print printer=obj.printer_02 doc=doc.timesheet version=1 copies=1 job_ref=TS-2300", "advance +2", "do take from=rcpt.printer_02_out"])
	var held := Shift.items.held()
	if held != "" and String(Shift.items.get_stack(held).doc) != "doc.timesheet":
		run(["do place to=rcpt.printer_02_out n=1"])
	run(["do enter room=room.corridor_a", "do enter room=room.desk_pod", "do place to=rcpt.tray_desk_3b n=1"])
	check("7 EARLY-SETTLED: the tray acknowledges it and the assignment completes AT ONCE (TS-2300 — ASSIGNMENT COMPLETED.)",
		said("DESK 3B · MANAGER — DOCUMENT RECEIVED: 1/1") and said("TS-2300 — ASSIGNMENT COMPLETED.") and status("task.timesheet") == "completed", texts())
	check("...with no 'awaiting audit' step in between (it settles the moment it is right)", not said("TS-2300 — REQUIREMENTS MET"))


func _phone_and_desk() -> void:
	run(START + print5() + ["advance 00:36", "do enter room=room.corridor_a", "do place to=rcpt.tray_204_ext n=4", "do enter room=room.archive",
		"do place to=rcpt.archive_tray_b n=1"])
	Shift.perform({"verb": "pin", "args": {"kind": "task", "id": "task.ops_1215"}})
	var p := om.world().player
	p.phone.tab = OfficePhone.TABS.find("PINNED")
	var card := p.phone.compose()
	check("9 PHONE: printed, both destinations, the deadline, violations and the status, from the authoritative state",
		card.contains("✓ Printed under OPS-1215: 5/5") and card.contains("✓ Conference Room 204: 4/4") and card.contains("✓ Archive · Tray B: 1/1")
		and card.contains("Deadline 1:00 AM — met (done 12:36 AM)") and card.contains("Policy violations: 0")
		and card.contains("STATUS: REQUIREMENTS MET") and card.contains("Final audit at 1:15 AM"), card)
	var desk := om.world().find_child("YourDesk", true, false) as DeskStation
	desk.ui.open_app("assignments")
	desk.ui._rebuild()
	await get_tree().process_frame
	var shown := " ".join(desk.ui.body.find_children("*", "RichTextLabel", true, false).map(func(r: RichTextLabel) -> String: return r.text))
	check("10 DESK: back at the desk, Assignments shows the same card", shown.contains(TaskStatus.card(Shift.task_status("task.ops_1215"))), shown)


func _review_mail() -> void:
	run(["advance 01:16"])
	var body := _mail_body("PERFORMANCE REVIEW — OPS-1215")
	check("11 REVIEW MAIL: 'PERFORMANCE REVIEW — OPS-1215' arrives at the audit with what was asked, recorded, the deadline, policy, outcome",
		body.contains("REQUESTED\n· Print exactly five copies") and body.contains("RECORDED AT 1:15 AM\n✓ Printed under OPS-1215: 5/5")
		and body.contains("DEADLINE\n1:00 AM: met (done 12:36 AM)") and body.contains("No violations recorded during this assignment.")
		and body.contains("OUTCOME: COMPLETED"), body)
	run(START + print5() + ["advance 00:36", "do enter room=room.corridor_a", "do enter room=room.conf_204", "do enter room=room.corridor_a",
		"do place to=rcpt.tray_204_ext n=4", "do enter room=room.archive", "do place to=rcpt.archive_tray_b n=1"])
	var card := TaskStatus.card(Shift.task_status("task.ops_1215"))
	check("...a violation during the assignment is on its card (linked when it happened)", card.contains("Policy violations: 1 (POL-0117 §a)"), card)
	run(["advance 01:16"])
	body = _mail_body("PERFORMANCE REVIEW — OPS-1215")
	check("...and in its review, while the outcome stays COMPLETED (policy findings never change the work outcome)",
		body.contains("Entered Conference Room 204. POL-0117 §a") and body.contains("OUTCOME: COMPLETED") and body.contains("recorded separately"), body)


func _silent_after_load() -> void:
	run(START + print5())
	om.save_shift(SAVE)
	heard.clear()
	Shift.load_from(SAVE)
	run(["advance 00:20"])
	check("12 a LOAD is silent: restoring state says nothing new", heard.is_empty(), texts())
	run(["advance 00:36", "do enter room=room.corridor_a", "do place to=rcpt.tray_204_ext n=4"])
	check("...and the next real delivery is acknowledged as usual", said("CONFERENCE ROOM 204 — DELIVERY RECEIVED: 4/4"), texts())


## The fix list from gate plays 2-3 (docs/office/gate_report.md).
func _gate_fixes() -> void:
	heard.clear()
	run(START + ["do print printer=obj.printer_02 doc=doc.q4_report version=3 copies=5 job_ref=", "advance +2", "do take from=rcpt.printer_02_out"])
	check("FIX 2: printing the assignment's document WITHOUT its reference is said at once, with what it needs",
		said("5 COPIES RELEASED WITHOUT A JOB REFERENCE — NOT COUNTED FOR OPS-1215 (IT NEEDS JOB REF OPS-1215)"), texts())
	var hint := om.hud.carry_text()
	check("FIX 3a: holding the assignment's paper says what it is for and where it still has to go",
		hint == "OPS-1215 · 5 in hand · still to deliver: Conference Room 204 0/4 · Archive · Tray B 0/1", hint)
	heard.clear()
	run(["advance 00:50"])
	check("FIX 3b: 10 minutes before the deadline, a warning with what is still missing", said("OPS-1215 — 10 MINUTES TO THE DEADLINE. STILL NEEDED: Printed under OPS-1215: 0/5"), texts())
	run(["advance 00:58"])
	check("...and again at 2 minutes", said("OPS-1215 — 2 MINUTES TO THE DEADLINE"), texts())
	run(["advance 00:59"])
	check("...each warning once", texts().filter(func(t: String) -> bool: return t.contains("MINUTES TO THE DEADLINE")).size() == 2)
	check("FIX 4a: POL-0098 is posted at the 204 delivery point", om.world().node(&"obj.notice_pol_0098") != null)
	run(["begin 1 00:40", "effect room_state room=room.conf_204 key=occupied value=true", "effect issue_policy policy=pol.0117",
		"do enter room=room.corridor_a", "do enter room=room.conf_204"])
	await get_tree().process_frame
	check("FIX 4b: a violation also appears in the work lines, where you are already looking", om.hud.last_work_line.begins_with("POLICY VIOLATION RECORDED — POL-0117 §a"), om.hud.last_work_line)
	var rec := ""
	for id: String in Shift.ws.d.mail_gen:
		if String(Shift.ws.d.mail_gen[id].subject) == Shift.COMPLIANCE_SUBJECT:
			rec = String(Shift.ws.d.mail_gen[id].body)
	check("FIX 8: a compliance mail says plainly it is a record: no action needed", rec.contains("POL-0117") and rec.contains("No action is needed"), rec)
	check("FIX 9: it no longer promises an inspection that does not exist yet", rec != "" and not rec.to_lower().contains("inspection"), rec)
	var desk := om.world().find_child("YourDesk", true, false) as DeskStation
	run(["begin 1 00:12"])
	Shift.perform({"verb": "sit", "args": {"seat": "seat.desk_0447"}})
	Shift.perform({"verb": "stand", "args": {"seat": "seat.desk_0447"}})
	run(["advance 00:14"])
	Shift.perform({"verb": "sit", "args": {"seat": "seat.desk_0447"}})
	check("FIX 5a: coming back to the desk WITHOUT the timesheet: no 'coat on the chair' mail", not Shift.ws.d.mail.has("mail.return_note") and not desk.coat.visible)
	_early()
	Shift.perform({"verb": "sit", "args": {"seat": "seat.desk_0447"}})
	Shift.perform({"verb": "stand", "args": {"seat": "seat.desk_0447"}})
	run(["advance +1"])
	Shift.perform({"verb": "sit", "args": {"seat": "seat.desk_0447"}})
	check("FIX 5b: after the timesheet, the note arrives AND the coat is really on the chair", Shift.ws.d.mail.has("mail.return_note") and desk.coat.visible)
	check("FIX 6: the 01:00 invite asks for no materials nobody can produce", not String(Content.mail["mail.invite_sync_0100"].body).contains("MTG-0100")
		and not (Content.meetings["mtg.sync_0100"].calendar as Dictionary).has("materials_text"))
	run(["begin 1 00:11"])                      # (T2 added mails at 23:30/23:45: start after them)
	check("FIX 7: nothing assigned -> you may wait at the desk for the next mail", Shift.can_wait() and ShiftTime.format(Shift.next_mail_at()) == "00:15")
	Shift.wait_for_mail()
	check("...time passes to it, the assignment arrives, and waiting is no longer offered", ShiftTime.format(Shift.ws.t()) == "00:15" and Shift.ws.d.tasks.has("task.ops_1215") and not Shift.can_wait())


func _desk_settled() -> void:
	Content.load_all(TASKS)
	heard.clear()
	run(["begin 1 00:12", "effect assign_task task=task.desk", "effect spawn_stack doc=doc.memo version=2 copies=1 at=rcpt.desk_tray",
		"do take from=rcpt.desk_tray", "do place to=rcpt.archive_tray_d n=1"])
	check("6 DESK-SETTLED: the physical work done -> REQUIREMENTS MET, REPORT IT AT YOUR DESK (not completed)",
		said("D-1 — REQUIREMENTS MET. REPORT IT AT YOUR DESK BEFORE 12:40 AM.") and status("task.desk") == "requirements_met" and not said("COMPLETED"), texts())
	run(["do submit task=task.desk tray=D"])
	check("...reported at the desk: ASSIGNMENT COMPLETED at once", said("D-1 — ASSIGNMENT COMPLETED.") and status("task.desk") == "completed", texts())
	heard.clear()
	run(["begin 1 00:12", "effect assign_task task=task.desk", "effect spawn_stack doc=doc.memo version=2 copies=1 at=rcpt.desk_tray",
		"do take from=rcpt.desk_tray", "do place to=rcpt.archive_tray_d n=1", "advance 00:41"])
	check("...never reported: FAILED, saying why (not reported at the desk)", said("D-1 — FAILED: not reported at the desk.") and status("task.desk") == "failed", texts())


func _mail_body(subject: String) -> String:
	var ids: Array = Shift.ws.d.mail_gen.keys()
	ids.reverse()
	for id: String in ids:
		if String(Shift.ws.d.mail_gen[id].subject) == subject:
			return String(Shift.ws.d.mail_gen[id].body)
	return ""
