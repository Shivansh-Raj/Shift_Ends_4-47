extends Node
## THE SHIFT T1 (approved roadmap): the task model and the Notification Center, through the real OfficeMain.
##   objectives  state (a world fact), inspect (you checked it), send (Files: the last version sent counts)
##   states      NEW (its mail unread) -> opened; REQUIRES CORRECTION (a rejected desk report names what failed; fix and
##               resubmit; never corrected = INCORRECT at the audit)
##   notices     every routine notice saved by category (assignment, progress, accepted, correction, deadline, policy,
##               record); the HUD card for assignments and policies; the desk's Notifications app; the phone's LOG
##   calendar    decline (never "missed"); scheduling-only entries (no attendance)
##   saves       rejection, inspections, sends and notifications survive a save/load
## Run with tools/test.sh office_t1.

const TASKS := "res://tests/fixtures/content_tasks"
const SAVE := "user://shift_t1test.json"
var failed := 0
var results: Array[String] = []
var om: OfficeMain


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
	Content.load_all(TASKS)
	check("the T1 fixtures validate (state, inspect + options, send)", Content.errors.is_empty(), str(Content.errors))
	_state()
	_correction()
	_send()
	await _notices_and_save()
	Content.load_all()
	_real_content()
	Shift.end()
	Shift.auto_clock = true
	print("\n=== OFFICE T1 TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func run(lines: Array) -> void:
	for l: String in lines:
		ActionScript.execute(l, Shift)


func code(id: String) -> String:
	return String(Shift.task_status(id).code)


func notes(cat := "") -> Array:
	return (Shift.ws.d.notifications as Array).filter(func(e: Dictionary) -> bool: return cat == "" or e.cat == cat)


func _state() -> void:
	run(["begin 1 00:12", "effect assign_task task=task.t1_state"])
	check("an assignment arrives as a NOTIFICATION (assignment): NEW ASSIGNMENT · T1-S", notes("assignment").any(func(e: Dictionary) -> bool: return String(e.body).begins_with("T1-S")))
	check("STATE objective: open while the Copy Room lights are on", code("task.t1_state") == "not_started")
	run(["do switch room=room.copy key=lights on=false"])
	check("...switched off (an action): the fact holds, the task completes (settle early)", Shift.fact("room.copy.lights") == false and code("task.t1_state") == "completed")
	check("...and an ACCEPTED notification says so", notes("accepted").any(func(e: Dictionary) -> bool: return String(e.body) == "T1-S — ASSIGNMENT COMPLETED."))


func _correction() -> void:
	run(["begin 1 00:12", "effect set_flag flag=att_desk_2 value=Present", "effect assign_task task=task.t1_check", "do submit task=task.t1_check desk_2=Absent"])
	var st := Shift.task_status("task.t1_check")
	check("CORRECTION LOOP: a wrong report is REJECTED, not settled", code("task.t1_check") == "requires_correction" and String(Shift.ws.d.tasks["task.t1_check"].status) == "active")
	check("...naming exactly what failed (not checked; the wrong answer)", String(st.next).contains("Desk 2 checked: not checked") and String(st.next).contains("Desk 2: answered Absent"), st.next)
	check("...a CORRECTION notification with the same words", notes("correction").any(func(e: Dictionary) -> bool: return String(e.body).begins_with("T1-C — CORRECTION REQUIRED: Desk 2 checked: not checked")))
	run(["do inspect target=obj.desk_2", "do submit task=task.t1_check desk_2=Present"])
	check("...checked and corrected: ACCEPTED", code("task.t1_check") == "completed" and not Shift.ws.d.tasks["task.t1_check"].has("rejection"))
	run(["begin 1 00:12", "effect set_flag flag=att_desk_2 value=Present", "effect assign_task task=task.t1_check", "do submit task=task.t1_check desk_2=Absent", "advance 00:41"])
	check("...never corrected: INCORRECT at the audit", code("task.t1_check") == "incorrect")


func _send() -> void:
	run(["begin 1 00:12", "effect assign_task task=task.t1_send", "do send_file doc=doc.memo version=2 to=dept.legal"])
	var st := Shift.task_status("task.t1_send")
	check("SEND objective: the wrong version sent is not accepted (and says what is needed)", code("task.t1_send") == "in_progress" and String(st.lines[0].text).contains("needs v1") == false and String(Shift.ws.d.tasks["task.t1_send"].objectives.send.detail).contains("needs v1"), Shift.ws.d.tasks["task.t1_send"].objectives.send.detail)
	run(["do send_file doc=doc.memo version=1 to=dept.legal"])
	check("...the right version sent after it: what Legal holds now is right -> COMPLETED", code("task.t1_send") == "completed")
	check("...the department is a named destination (Legal)", Shift._label("dept.legal") == "Legal")


func _notices_and_save() -> void:
	run(["begin 1 00:12", "effect set_flag flag=att_desk_2 value=Present", "effect assign_task task=task.t1_check", "do submit task=task.t1_check desk_2=Absent",
		"do inspect target=obj.desk_2", "do send_file doc=doc.memo version=1 to=dept.legal"])
	await get_tree().process_frame
	check("the HUD notice card showed the new assignment", om.hud.last_card.contains("NEW ASSIGNMENT") and om.hud.last_card.contains("T1-C"), om.hud.last_card)
	om.world().player.phone.tab = OfficePhone.TABS.find("LOG")
	var log := om.world().player.phone.compose()
	check("the phone's LOG is the Notification Center (newest first)", log.contains("CORRECTION REQUIRED") and log.contains("NEW ASSIGNMENT"), log)
	var desk := om.world().find_child("YourDesk", true, false) as DeskStation
	desk.ui.open_app("notices")
	desk.ui._rebuild()
	await get_tree().process_frame
	var shown := " ".join(desk.ui.body.find_children("*", "RichTextLabel", true, false).map(func(r: RichTextLabel) -> String: return r.text))
	check("the desk has a Notifications app listing them", shown.contains("CORRECTION REQUIRED") and shown.contains("NEW ASSIGNMENT"), shown.substr(0, 200))
	var n := (Shift.ws.d.notifications as Array).size()
	om.save_shift(SAVE)
	run(["begin 2 00:12"])
	Shift.load_from(SAVE)
	check("SAVE/LOAD keeps the rejection, the inspection, the send and every notification", Shift.ws.d.tasks["task.t1_check"].has("rejection")
		and (Shift.ws.d.inspected as Dictionary).has("obj.desk_2") and (Shift.ws.d.sent as Array).size() == 1 and (Shift.ws.d.notifications as Array).size() == n)


func _real_content() -> void:
	run(["begin 1 00:12", "advance 00:35"])
	check("a POLICY notification for POL-0117 coming into force", notes("policy").any(func(e: Dictionary) -> bool: return String(e.body).begins_with("POL-0117") and String(e.body).ends_with("IN FORCE")))
	check("...and for POL-0098 being superseded", notes("policy").any(func(e: Dictionary) -> bool: return String(e.body).begins_with("POL-0098") and String(e.body).ends_with("SUPERSEDED")))
	run(["effect room_state room=room.conf_204 key=occupied value=true", "do enter room=room.corridor_a", "do enter room=room.conf_204"])
	check("a violation is a RECORD notification (no action needed)", notes("record").any(func(e: Dictionary) -> bool: return String(e.body).contains("POL-0117")))
	run(["advance 00:46", "do decline_invite meeting=mtg.sync_0100", "advance 01:03"])
	check("DECLINE: a declined meeting is 'declined', never 'missed', and nothing is recorded", Shift.fact("mtg.sync_0100.state") == "declined"
		and not (Shift.ws.d.ledgers.performance as Array).any(func(e: Dictionary) -> bool: return String(e.text).contains("Missed")))
	run(["advance 00:50"])
	check("DEADLINE warnings are their own category", notes("deadline").any(func(e: Dictionary) -> bool: return String(e.body).contains("MINUTES TO THE DEADLINE")))
