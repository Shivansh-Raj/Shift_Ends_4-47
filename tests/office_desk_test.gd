extends Node
## THE SHIFT, Phase 5 tests: the desk station (docs/office/PLAN.md Phase 5 rev 2, design_refinement 5, the animation brief).
## Run with tools/test.sh office_desk. Headless, through the real OfficeMain (world, HUD, focus view).
##   SEATED START at seat.desk_0447 · stand (Space) / sit (chair) as instant actions with a 0.5 s ease · look limits
##   the MONITOR: one UI in a SubViewport = the screen texture; the focus view shows the same texture, enlarged, and forwards
##   mouse and keys; the hands click and type with that input · wake / sleep · the opening data matches the seated framing
##   MAIL: delivery at 23:01, pre-read thread, the slide-in notification, unread, progressive apps, badges (AMENDED / EDITED +
##   earlier version), generated compliance notices · ASSIGNMENTS: verbatim requirements, pin, desk report (submit + reply)
##   CALENDAR: invite, reminders, accept, attended / missed · PHONE: pinned card, headers only, photograph + reference check
##   DRAWER, LAMP, MUG (the action is instant, the motion follows) · the RETURN BEAT · the 23:00 tutorial end to end
##   (extra page comes out first) · PRINTER animation follows the real job · EXHAUSTION never changes the mouse
##   ANIMATION RULES: routine reaches 0.15-0.35 s, key taps 0.11 s, gestures <= 1.2 s and cancelled by input
##   SAVE/LOAD at the desk (seated, pins, photos, mail state)

const SAVE := "user://shift_desktest.json"
const HZ := 120

var failed := 0
var results: Array[String] = []
var om: OfficeMain
var world: OfficeWorld
var player: OfficePlayer
var hud: OfficeHud
var desk: DeskStation


func check(name: String, ok: bool, detail: Variant = "") -> void:
	results.append(("PASS  " if ok else "FAIL  ") + name + ("  " + str(detail) if str(detail) != "" else ""))
	if not ok:
		failed += 1


func step(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func secs(t: float) -> void:
	await step(int(t * HZ))


func _ready() -> void:
	Game.is_test = true
	InputRouter.sim = true
	Content.load_all()
	om = OfficeMain.new()
	add_child(om)
	Shift.auto_clock = false
	await step(6)
	world = om.world()
	player = world.player
	hud = om.hud
	desk = player.seat.get_meta("desk") if player.seat else null
	await _seated_start()
	await _stand_and_sit()
	await _monitor_and_focus()
	await _mail_and_apps()
	await _assignments_and_desk_report()
	await _calendar()
	await _phone()
	await _desk_objects()
	await _tutorial_and_return_beat()
	await _printer_animation()
	await _animation_rules()
	_exhaustion()
	await _save_load_at_desk()
	await _acceptance_ops()
	_opening_data()
	Shift.end()
	Shift.auto_clock = true
	print("\n=== OFFICE DESK TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func _press(action: String, frames := 2) -> void:
	InputRouter.sim_press(action)
	await step(frames)
	InputRouter.sim_release(action)
	await step(2)


func _aim(p: Vector3) -> void:
	player.look_at_point(p)
	await step(3)


func _mail_ids() -> Array[String]:
	return Shift.mail.inbox()


# ----------------------------------------------------------------------------------------------------------------------

func _seated_start() -> void:
	check("SEATED START: the shift begins in the assigned chair", player.seat != null and String(player.seat.object_id) == "seat.desk_0447" and player.state == OfficePlayer.State.SEATED)
	check("the state agrees (player.seat), and the sit was an action", Shift.fact("player.seat") == "seat.desk_0447" and Shift.trace.any(func(e: Dictionary) -> bool: return e.kind == "action" and e.verb == "sit"))
	check("the eye is at seated height", absf(player.head.position.y - OfficePlayer.SEATED_EYE) < 0.03, player.head.position.y)
	var to_screen := (desk.screen_center() - player.camera.global_position).normalized()
	check("looking at the monitor", (-player.camera.global_basis.z).dot(to_screen) > 0.97)
	for i in 2:                                        # the hands pick their stance per RENDERED frame; a slow first frame can
		await get_tree().process_frame                 # pass all six physics steps before any rendered one (load-dependent)
	check("the hands rest on the desk (desk stance)", player.hands.stance() == "desk" and player.hands.R.visible and player.hands.L.visible)
	check("the pre-shift URGENT thread is already in the inbox, read", Shift.ws.d.mail.has("mail.thread_urgent") and bool(Shift.ws.d.mail["mail.thread_urgent"].read))
	check("it shows the stamp it was written at (22:51), not when the shift began", ShiftTime.format(int(Shift.mail.current("mail.thread_urgent").stamp)) == "22:51")
	check("only Mail and Files exist at 23:00 (progressive apps)", Shift.ws.d.apps == ["mail", "files"])


func _stand_and_sit() -> void:
	var seat := player.seat
	var chair_in := seat.chair.transform
	await _press("jump")
	check("STAND: Space registers the stand action at once", Shift.fact("player.seat") == "" and player.seat == null)
	await secs(0.2)
	var mid := player.global_position.distance_to(seat.stand_position())
	await secs(0.45)
	check("...and the body EASES out over ~0.5 s (moving at 0.2 s, there by 0.65 s)", mid > 0.08 and player.global_position.distance_to(seat.stand_position()) < 0.03, "%.2f" % mid)
	check("the chair rolled back", not seat.chair.transform.is_equal_approx(chair_in))
	check("standing: the hands lower (no hands in view while empty-handed)", player.hands.stance() == "lowered")
	await _aim(seat.global_position + Vector3(0, 0.5, 0))
	check("the chair offers 'Sit down'", player.interactor.target == seat and String(seat.prompt(player.interactor.ctx()).get("primary", "")) == "Sit down")
	await _press("interact")
	check("SIT: registered at once", Shift.fact("player.seat") == "seat.desk_0447")
	await secs(0.65)
	check("...eased into the chair, chair tucked in", player.global_position.distance_to(seat.sit_position()) < 0.03 and seat.chair.transform.is_equal_approx(chair_in))
	var yaw0 := player.rotation.y
	for i in 30:
		InputRouter.sim_look(Vector2(4000, 0))
		await get_tree().process_frame
	var rel := rad_to_deg(wrapf(player.rotation.y - seat.global_rotation.y, -PI, PI))
	check("seated look is limited to ±110°", absf(rel) <= OfficePlayer.SEAT_YAW + 0.5, "%.1f" % rel)
	player.rotation.y = yaw0


func _monitor_and_focus() -> void:
	check("the screen's texture IS the workstation's SubViewport", desk.screen_mat.albedo_texture == desk.vp.get_texture())
	await _aim(desk.screen_center())
	var term := player.interactor.target
	check("aiming at the screen: 'Use the computer'", term is Terminal and String(term.prompt(player.interactor.ctx()).get("primary", "")) == "Use the computer")
	await _press("interact")
	await step(30)
	check("FOCUS: leaning in, the monitor awake", player.focused and desk.wake > 0.5)
	await get_tree().process_frame
	check("the focus view shows the SAME texture (one UI, two views)", hud.focus_view.visible and hud.focus_view.texture == desk.vp.get_texture())
	var r := hud.focus_rect(desk)
	var win := hud.get_viewport().get_visible_rect().size
	check("the focus view is readable (60% of the height) and leaves the keyboard visible below", absf(r.size.y - win.y * 0.6) < 1.0 and r.end.y <= win.y * 0.74 + 1.0, str(r))
	check("the hands go to work: left on the keyboard, right on the mouse", player.hands.stance() == "work")
	# forwarded mouse: move the cursor and click the sidebar's Files button
	desk.ui._rebuild()
	await get_tree().process_frame
	var files_btn: Button = null
	for b in desk.ui.sidebar.get_children():
		if b is Button and (b as Button).text == "Files":
			files_btn = b
	check("the sidebar lists the installed apps", files_btn != null)
	var at := files_btn.get_global_rect().get_center()
	var view_pt := at / Vector2(DeskStation.UI_SIZE) * hud.focus_view.size
	var mv := InputEventMouseMotion.new()
	mv.position = view_pt
	mv.relative = Vector2(30, 10)
	var mouse_before := desk.mouse.position
	hud._focus_gui_input(mv)
	check("mouse motion moves the software cursor (shown on the physical screen too)", desk.ui.cursor.distance_to(at) < 1.0)
	await get_tree().process_frame
	check("...and the physical mouse under the hand", desk.mouse.position != mouse_before)
	for pressed in [true, false]:
		var mb := InputEventMouseButton.new()
		mb.position = view_pt
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.pressed = pressed
		hud._focus_gui_input(mb)
		await get_tree().process_frame
	check("a click reaches the UI: Files opens", desk.ui.app == "files")
	check("...and the right index finger clicked", float(player.hands._taps["R"][0]) > 0.0 or player.hands.R.extra[0] > 0.0)
	# forwarded keys: typing taps fingers
	var k := InputEventKey.new()
	k.keycode = KEY_A
	k.pressed = true
	hud._input(k)
	check("a key press taps a LEFT finger (A is on the left of the keyboard)", (player.hands._taps["L"] as Array).any(func(v: float) -> bool: return v > 0.0))
	k.keycode = KEY_P
	hud._input(k)
	check("P taps a RIGHT finger", (player.hands._taps["R"] as Array).any(func(v: float) -> bool: return v > 0.0))
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	hud._input(esc)
	await step(2)
	check("Esc: look away (focus ends, still seated)", not player.focused and player.seat != null)
	desk._idle = DeskStation.SLEEP_AFTER + 1.0
	await get_tree().process_frame
	await secs(0.7)
	check("the screen sleeps (dims) after a while unused", desk.wake < 0.1)
	desk.wake_up()
	await secs(0.6)
	check("...and wakes (eased)", desk.wake > 0.99)


func _mail_and_apps() -> void:
	var unread0 := Shift.mail.unread()
	ActionScript.execute("advance 23:01", Shift)
	await get_tree().process_frame
	check("23:01: 'Before you go :)' arrives (about 12 s after control)", Shift.ws.d.mail.has("mail.before_you_go") and not bool(Shift.ws.d.mail["mail.before_you_go"].read))
	check("the unread count went up by one", Shift.mail.unread() == unread0 + 1)
	check("Assignments installed with the first assignment mail", (Shift.ws.d.apps as Array).has("assignments"))
	await get_tree().process_frame
	check("the screen's notification slid in with the sender and subject", desk.ui.toast_label.text.contains("Before you go :)"))
	check("the inbox lists it on top", _mail_ids()[0] == "mail.before_you_go")
	Shift.perform({"verb": "read_mail", "args": {"mail": "mail.before_you_go"}})
	check("reading marks it read", bool(Shift.ws.d.mail["mail.before_you_go"].read) and Shift.mail.unread() == unread0)
	run_lines(["advance 00:34"])
	check("00:15 OPS-1215 and 00:34 POL-0117 arrived; the Policy Viewer installed with the policy", Shift.ws.d.mail.has("mail.ops_1215") and Shift.ws.d.mail.has("mail.pol_0117") and (Shift.ws.d.apps as Array).has("policies"))
	Shift.apply_effects([{"type": "amend_task", "task": "task.ops_1215", "patch": {"deadline": "00:55"}}])
	check("an older mail shows a later change: OPS-1215 'AMENDED 00:34'", Shift.mail.badges("mail.ops_1215").has("AMENDED 00:34"), Shift.mail.badges("mail.ops_1215"))
	Shift.apply_effects([{"type": "revise_mail", "mail": "mail.ops_1215", "subject": "RE: Urgent — Conference Room 204 (revised)"}])
	check("an EDITED mail is marked with the time", Shift.mail.badges("mail.ops_1215").has("EDITED 00:34"))
	check("...shows the new text, keeps the earlier version", Shift.mail.current("mail.ops_1215").subject.ends_with("(revised)") and Shift.ws.d.mail["mail.ops_1215"].revisions[0].prev_subject == "RE: Urgent — Conference Room 204")
	check("...and comes back as unread", not bool(Shift.ws.d.mail["mail.ops_1215"].read))
	desk.ui.open_mail = "mail.ops_1215"
	desk.ui.app = "mail"
	desk.ui._rebuild()
	await get_tree().process_frame
	check("the mail view offers 'Show earlier version'", _has_button(desk.ui, "Show earlier version"))
	Shift.apply_effects([{"type": "issue_policy", "policy": "pol.0117"}, {"type": "room_state", "room": "room.conf_204", "key": "occupied", "value": true}])
	Shift.perform({"verb": "enter", "args": {"room": "room.corridor_a"}})
	Shift.perform({"verb": "enter", "args": {"room": "room.conf_204"}})
	check("a compliance notice arrives AS MAIL (generated, saved)", _mail_ids().any(func(id: String) -> bool: return Shift.mail.current(id).subject == Shift.COMPLIANCE_SUBJECT and Shift.mail.current(id).body.contains("POL-0117")))
	Shift.perform({"verb": "enter", "args": {"room": "room.desk_pod"}})
	await _open_generated_notice()


## REGRESSION (playtest 2026-12-24, mail_service.gd mark_read): opening a GENERATED mail (no content file) raised a script
## error. Opened here exactly as the player does: the inbox button in the workstation UI. tools/test.sh also fails the suite on
## any SCRIPT ERROR, so "no error" is enforced twice.
func _open_generated_notice() -> void:
	var gid := ""
	for id: String in Shift.ws.d.mail_gen:
		if Shift.mail.current(id).subject == Shift.COMPLIANCE_SUBJECT:
			gid = id
	check("GENERATED: the compliance notice is received, unread, with no content file", gid != "" and not Content.mail.has(gid) and not bool(Shift.ws.d.mail[gid].read))
	desk.ui.open_mail = ""
	desk.ui.app = "mail"
	desk.ui._rebuild()
	await get_tree().process_frame
	var errs := ErrorCounter.new()
	OS.add_logger(errs)
	var btn: Button = null
	for b in desk.ui.find_children("*", "Button", true, false):
		if (b as Button).text.contains("Compliance record"):
			btn = b
	check("...listed in the inbox as a button", btn != null)
	if btn:
		btn.pressed.emit()
	OS.remove_logger(errs)
	desk.ui._rebuild()
	await get_tree().process_frame
	var shown := " ".join(desk.ui.body.find_children("*", "RichTextLabel", true, false).map(func(r: RichTextLabel) -> String: return r.text))
	check("OPENING it raises NO script error", errs.errors.is_empty(), str(errs.errors))
	check("...it is read, with the time it was read", bool(Shift.ws.d.mail[gid].read) and int(Shift.ws.d.mail[gid].read_t) == Shift.ws.t())
	check("...and the screen shows its text", desk.ui.open_mail == gid and shown.contains("Compliance record") and shown.contains("POL-0117"), shown)
	var unread0 := Shift.mail.unread()
	Shift.perform({"verb": "read_mail", "args": {"mail": "mail.ops_1215"}})
	check("AUTHORED mail still reads normally (content file, effects_on_open path)", bool(Shift.ws.d.mail["mail.ops_1215"].read) and Shift.mail.unread() <= unread0)
	desk.ui.open_mail = ""


func run_lines(lines: Array) -> void:
	for l: String in lines:
		ActionScript.execute(l, Shift)


func _has_button(root: Node, text: String) -> bool:
	for b in root.find_children("*", "Button", true, false):
		if (b as Button).text == text:
			return true
	return false


func _assignments_and_desk_report() -> void:
	desk.ui.open_app("assignments")
	desk.ui._rebuild()
	await get_tree().process_frame
	var texts: Array = desk.ui.body.find_children("*", "RichTextLabel", true, false).map(func(r: RichTextLabel) -> String: return r.text)
	check("Assignments shows the requirements WORD FOR WORD", texts.any(func(t: String) -> bool: return t.contains("Print exactly five copies of the revised Q4 report, job reference OPS-1215.")))
	check("...and the amendment with old and new", texts.any(func(t: String) -> bool: return t.contains("AMENDED 00:34") and t.contains("[s]01:00[/s] -> 00:55")))
	check("...and its STATUS card, the same words as the phone (feedback brief: status is visible at the desk)", texts.any(func(t: String) -> bool: return t.contains("STATUS: NOT STARTED") and t.contains("Conference Room 204: 0/4")))
	desk.ui.open_app("policies")
	desk.ui._rebuild()
	await get_tree().process_frame
	var ptexts := " ".join(desk.ui.body.find_children("*", "RichTextLabel", true, false).map(func(r: RichTextLabel) -> String: return r.text))
	var rule_texts: Array = []
	for pid in ["pol.0117", "pol.fac_022", "pol.0098"]:
		for ru: Dictionary in Content.policies[pid].rules:
			rule_texts.append(String(ru.text))
	check("AUTHORITATIVE RENDER: the Policy Viewer shows every rule exactly as the register holds it", rule_texts.all(func(t: String) -> bool: return ptexts.contains(t)), ptexts)
	check("...with its state and its chain (POL-0098 SUPERSEDED by POL-0117)", ptexts.contains("SUPERSEDED") and ptexts.contains("superseded by POL-0117"))
	desk.ui.open_app("assignments")
	Shift.perform({"verb": "pin", "args": {"kind": "task", "id": "task.ops_1215"}})
	check("PIN: the assignment is pinned to the phone", (Shift.ws.d.pins as Array).has({"kind": "task", "id": "task.ops_1215"}))


func _calendar() -> void:
	run_lines(["advance 00:45"])
	check("00:45 the invite: the Calendar installs, the meeting is scheduled, NOT accepted", (Shift.ws.d.apps as Array).has("calendar") and Shift.fact("mtg.sync_0100.state") == "scheduled" and Shift.fact("mtg.sync_0100.accepted_by") == "")
	var notes: Array[String] = []
	var cb := func(kind: String, mid: String, info: Dictionary) -> void: notes.append("%s %s %s" % [kind, mid, info.get("minutes", "")])
	Shift.calendar_note.connect(cb)
	run_lines(["advance 00:58"])
	check("reminders at -10 and -3 minutes", notes.has("reminder mtg.sync_0100 -10") and notes.has("reminder mtg.sync_0100 -3"), str(notes))
	Shift.perform({"verb": "accept_invite", "args": {"meeting": "mtg.sync_0100"}})
	check("accepting it records who accepted", Shift.fact("mtg.sync_0100.accepted_by") == "you")
	run_lines(["advance 01:03"])
	check("not in Conference 307 at the start: MISSED, with its consequence", Shift.fact("mtg.sync_0100.state") == "missed" and (Shift.ws.d.ledgers.performance as Array).back().text == "Missed a mandatory meeting: Mandatory quick sync.")
	Shift.calendar_note.disconnect(cb)
	run_lines(["begin 2 00:40", "effect invite meeting=mtg.sync_0100 accepted_by=system", "advance 01:00", "do enter room=room.conf_307", "advance 01:03"])
	check("in the room at the start: ATTENDED; an invite accepted by the system says so", Shift.fact("mtg.sync_0100.state") == "attended" and Shift.fact("mtg.sync_0100.accepted_by") == "system")


func _phone() -> void:
	run_lines(["begin 3 00:14", "advance 00:16"])
	Shift.perform({"verb": "pin", "args": {"kind": "task", "id": "task.ops_1215"}})
	player.teleport(Vector3(8.0, 0.05, 4.2), 180.0)
	await step(4)
	InputRouter.sim_hold("phone", true)
	await secs(0.4)
	check("PHONE: hold Tab raises it (left hand, phone stance)", player.hands.phone_up and player.phone.raised > 0.95 and player.hands.stance() == "phone")
	await get_tree().process_frame
	check("the HUD shows the phone's own screen, crisp", hud.phone_view.visible and hud.phone_view.texture == player.phone.vp.get_texture())
	var pinned := player.phone.compose()
	check("PINNED: the assignment's requirements word for word, with its deadline", pinned.contains("Deliver four copies to Conference Room 204.") and pinned.contains("by 1:00 AM"), pinned)
	player.phone.tab = OfficePhone.TABS.find("INBOX")
	var inbox := player.phone.compose()
	check("INBOX: headers only (the body stays at the desk)", inbox.contains("RE: Urgent — Conference Room 204") and not inbox.contains("Print exactly five copies"), inbox)
	var fac := world.node(&"obj.notice_fac_022") as Notice
	player.teleport(Vector3(7.75, 0.05, 7.6), 180.0)
	await step(4)
	await _aim(fac.global_position)
	check("aiming at FAC-022 with the phone up", player.interactor.target == fac)
	await _press("interact")
	check("E photographs it: a frozen record with its reference", (Shift.ws.d.photos as Array).size() == 1 and Shift.ws.d.photos[0].ref == "FAC-022" and String(Shift.ws.d.photos[0].text).contains("Printer 02"))
	await _press("interact")
	check("E again checks it against the register", player.phone.check_result == "FAC-022: Printer allocation · ACTIVE", player.phone.check_result)
	var note := world.node(&"obj.note_204") as Notice
	player.teleport(Vector3(12.55, 0.05, 0.9), 0.0)
	await step(4)
	await _aim(note.global_position)
	await _press("interact")
	await _press("interact")
	check("the handwritten note has nothing to check", player.phone.check_result == "No reference on this notice. Nothing to check it against.", player.phone.check_result)
	InputRouter.sim_hold("phone", false)
	await secs(0.4)
	check("let go: the phone goes away", not player.hands.phone_up and not player.phone.visible and not hud.phone_view.visible)


func _desk_objects() -> void:
	Shift.begin(4, "23:00")
	player.teleport(Vector3(-4.0, 0.05, 2.9), 0.0)
	await step(4)
	player.sit_at(desk.seat, true)
	await step(3)
	var drawer := world.node(&"obj.drawer_0447") as DeskProp
	var z0 := desk.drawer.position.z
	await _aim(drawer.global_position)
	await _press("interact")
	await secs(0.15)
	var zm := desk.drawer.position.z
	await secs(0.3)
	check("DRAWER slides out (eased: part-way at 0.15 s, out by 0.45 s)", zm > z0 + 0.02 and zm < z0 + 0.29 and absf(desk.drawer.position.z - (z0 + 0.3)) < 0.005, "%.3f %.3f" % [zm, desk.drawer.position.z])
	var card := world.node(&"obj.access_card_0447") as DeskProp
	check("...what is inside moved with it", card.global_position.z > desk.global_position.z + 0.3)
	await _aim(card.global_position)
	await _press("interact")
	check("take the access card: into the pockets (an action)", (Shift.ws.d.player.pockets as Array).has("item.access_card") and not (Shift.ws.d.drawer as Array).has("item.access_card"))
	var lamp := world.node(&"obj.lamp_0447") as DeskProp
	await _aim(lamp.global_position)
	await _press("interact")
	await secs(0.25)
	check("LAMP eases off", desk.lamp.light_energy < 0.01 and not desk.lamp_on())
	var cup := world.node(&"obj.mug_0447") as DeskProp
	var mug_parent := desk.mug.get_parent()
	var mug_xf := desk.mug.transform
	await _aim(cup.global_position)
	await _press("interact")
	check("MUG: the drink is an action at the press (counted at once)", Shift.fact("counter.coffee") == 1)
	await secs(0.55)
	check("...the cup is in the hand mid-sip, the head tips back", desk.mug.get_parent() == player.hands.R.hold and player.camera_rig.sip > 0.3)
	await secs(1.2)
	check("...and back on the desk where it was", desk.mug.get_parent() == mug_parent and desk.mug.transform.is_equal_approx(mug_xf) and player.camera_rig.sip == 0.0)


func _tutorial_and_return_beat() -> void:
	Shift.begin(5, "23:00")
	player.teleport(Vector3(-4.0, 0.05, 2.9), 0.0)
	await step(2)
	player.sit_at(desk.seat, true)
	run_lines(["advance 23:01"])
	check("TUTORIAL: the timesheet assignment is active", Shift.fact("task.timesheet.status") == "active")
	Shift.perform({"verb": "queue_print", "args": {"doc": "doc.timesheet", "version": "1"}})
	await _press("jump")
	await secs(0.6)
	Shift.perform({"verb": "enter", "args": {"room": "room.corridor_a"}})
	Shift.perform({"verb": "enter", "args": {"room": "room.copy"}})
	Shift.perform({"verb": "print", "args": {"printer": "obj.printer_02", "doc": "doc.timesheet", "version": "1", "copies": 1, "job_ref": "TS-2300"}})
	run_lines(["advance +1"])
	var out := Shift.items.at_place("rcpt.printer_02_out")
	check("the printer added a page nobody asked for, UNDER the timesheet", out.size() == 2 and out[0].doc == "doc.attendance_0447" and out[1].doc == "doc.timesheet")
	check("it says PRESENT · 04:47", String(out[0].content.fields.footer).contains("PRESENT · 04:47"))
	Shift.perform({"verb": "take", "args": {"from": "rcpt.printer_02_out"}})
	check("you take your timesheet (on top); the other page stays", Shift.fact("held.doc") == "doc.timesheet" and Shift.items.at_place("rcpt.printer_02_out").size() == 1)
	Shift.perform({"verb": "enter", "args": {"room": "room.desk_pod"}})
	Shift.perform({"verb": "place", "args": {"to": "rcpt.tray_desk_3b", "n": 1}})
	check("delivered: the world registers it at once (settle_early) -> COMPLETE", Shift.fact("task.timesheet.outcome") == "complete")
	check("the automated confirmation mail arrives", Shift.ws.d.mail.has("mail.ts_received") and Shift.mail.current("mail.ts_received").subject == "DELIVERY RECEIVED 1/1 · TS-2300")
	check("no return-beat mail while you are away", not Shift.ws.d.mail.has("mail.return_note"))
	player.teleport(desk.seat.stand_position(), 0.0)
	await step(2)
	check("RETURN BEAT: sitting back down counts a return", player.sit_at(desk.seat) and Shift.fact("counter.desk_returns") == 1)
	check("...and the waiting mail is there, stamped EARLIER than you left", Shift.ws.d.mail.has("mail.return_note") and int(Shift.mail.current("mail.return_note").stamp) < int(Shift.ws.d.desk.left_t))


func _printer_animation() -> void:
	Shift.begin(6, "23:05")
	var pr := world.node(&"obj.printer_02") as PrinterPanel
	var printer := pr.printer
	run_lines(["do queue_print doc=doc.timesheet version=1", "do print printer=obj.printer_02 doc=doc.timesheet version=1 copies=4 job_ref=TS-2300"])
	await get_tree().process_frame
	var job := Shift.printing.busy("obj.printer_02")
	var half := (int(job.t_done) - int(job.t_sent)) / 2
	Shift.advance_game(half)
	await get_tree().process_frame
	check("PRINTER: half-way through a 4-copy job, 2 sheets are out", printer.sheets_shown() == 2, printer.sheets_shown())
	check("the display counts them", printer.display.text == "PRINTING 2/4 · TS-2300", printer.display.text)
	check("no real paper yet (it never pops in early)", Shift.items.at_place("rcpt.printer_02_out").is_empty())
	Shift.advance_game(half + 2)
	await get_tree().process_frame
	check("done: the animated sheets give way to the real stack; the display says the job is complete", printer.sheets_shown() == 0 and printer.display.text.begins_with("JOB COMPLETE 4/4") and printer.display.text.ends_with("READY") and Shift.items.copies_at("rcpt.printer_02_out") == 5, printer.display.text)


func _animation_rules() -> void:
	var dur := player.hands.reach(Vector3(0, 1, 0), "press")
	check("routine reach within 0.15-0.35 s", dur >= 0.15 and dur <= 0.35, dur)
	player.hands._track.clear()
	check("a key or click tap is 0.11 s", OfficeHands.TAP_T == 0.11)
	check("gestures last at most 1.2 s", OfficeHands.GESTURE_T.values().all(func(t: float) -> bool: return t <= 1.2))
	player.teleport(desk.seat.stand_position(), 0.0)
	await step(2)
	player.sit_at(desk.seat, true)
	await step(2)
	check("a gesture starts when idle", player.hands.gesture("rub_eyes") and player.hands.is_busy())
	InputRouter.sim_hold("move_forward", true)
	await step(3)
	InputRouter.sim_hold("move_forward", false)
	check("...and ANY input cancels it", not player.hands.is_busy())


func _exhaustion() -> void:
	run_lines(["begin 7 23:00"])
	var f0 := OfficeCameraRig.fatigue()
	run_lines(["advance 01:00"])
	var f1 := OfficeCameraRig.fatigue()
	run_lines(["advance 04:44"])
	var f2 := OfficeCameraRig.fatigue()
	check("EXHAUSTION follows the night: 0 at 23:00, about a third at 01:00, 1 at 04:44", f0 == 0.0 and absf(f1 - 0.35) < 0.05 and f2 == 1.0, "%.2f %.2f %.2f" % [f0, f1, f2])
	check("...and never touches the mouse (sensitivity unchanged)", InputRouter.look_sensitivity == 0.0035 and Game.mouse_sens == 1.0)


func _save_load_at_desk() -> void:
	run_lines(["begin 8 00:14", "advance 00:46"])
	player.teleport(desk.seat.stand_position(), 0.0)
	await step(2)
	player.sit_at(desk.seat, true)
	Shift.perform({"verb": "pin", "args": {"kind": "task", "id": "task.ops_1215"}})
	Shift.perform({"verb": "read_mail", "args": {"mail": "mail.ops_1215"}})
	om.save_shift(SAVE)
	player.stand_up(true)
	run_lines(["advance 00:50"])
	Shift.load_from(SAVE)
	await step(3)
	check("SAVE/LOAD at the desk: seated again, without a second sit action", player.seat == desk.seat and Shift.fact("player.seat") == "seat.desk_0447")
	check("...pins, read state, the calendar and the clock are back", (Shift.ws.d.pins as Array).has({"kind": "task", "id": "task.ops_1215"}) and bool(Shift.ws.d.mail["mail.ops_1215"].read) and Shift.fact("mtg.sync_0100.state") == "scheduled" and ShiftTime.format(Shift.ws.t()) == "00:46")


## PLAN Phase 5 acceptance: read at the monitor, pin, stand up, play OPS-1215 in the field with only the phone to go by.
## Also: the phone's register check reports SUPERSEDED; photos and printed copies keep their frozen content after revisions.
func _acceptance_ops() -> void:
	run_lines(["begin 9 00:14", "advance 00:36"])
	player.teleport(desk.seat.stand_position(), 0.0)
	await step(2)
	player.sit_at(desk.seat, true)
	for m in ["mail.ops_1215", "mail.pol_0117", "mail.invite_sync_0100"]:
		Shift.perform({"verb": "read_mail", "args": {"mail": m}})
	check("ACCEPTANCE: OPS-1215, the 00:34 policy and the 00:45 invite are readable at the desk", Shift.ws.d.mail.has("mail.ops_1215") and Shift.ws.d.mail.has("mail.pol_0117") and _mail_ids().has("mail.ops_1215"))
	Shift.perform({"verb": "pin", "args": {"kind": "task", "id": "task.ops_1215"}})
	run_lines(["do queue_print doc=doc.q4_report version=3"])
	await _press("jump")
	await secs(0.6)
	check("...pinned, queued, and up out of the chair", player.seat == null and (Shift.ws.d.pins as Array).size() == 1)
	player.phone.tab = OfficePhone.TABS.find("PINNED")
	var pinned := player.phone.compose()
	var reqs: Array = Content.tasks["task.ops_1215"].get("requirements", [])
	check("in the field the phone carries every requirement line", not reqs.is_empty() and reqs.all(func(l: String) -> bool: return pinned.contains(l)), pinned)
	run_lines(["do print printer=obj.printer_02 doc=doc.q4_report version=3 copies=5 job_ref=OPS-1215", "advance +2", "do take from=rcpt.printer_02_out"])
	var held := Shift.items.held()
	var frozen: Dictionary = Shift.items.get_stack(held).duplicate(true) if held != "" else {}
	run_lines(["do place to=rcpt.tray_204_ext n=4", "do place to=rcpt.archive_tray_b n=1", "advance 01:16"])
	check("...and completes it: COMPLETE at the audit, no violation", String(Shift.ws.d.tasks["task.ops_1215"].outcome) == "complete" and (Shift.ws.d.ledgers.compliance as Array).is_empty(),
		str(Shift.ws.d.tasks["task.ops_1215"].get("result", "")))
	Shift.apply_effects([{"type": "revise_mail", "mail": "mail.ops_1215", "body": "Print six copies."}])
	var archived := Shift.items.at_place("rcpt.archive_tray_b")
	check("a printed copy keeps what was on the paper after the mail is edited", not frozen.is_empty() and not archived.is_empty()
		and JSON.stringify(archived.back().content) == JSON.stringify(frozen.content))
	Shift.perform({"verb": "photograph", "args": {"notice": "obj.test_0098", "policy": "pol.0098", "text": "Confidential documents must be hand-delivered inside the meeting room."}})
	var i := (Shift.ws.d.photos as Array).size() - 1
	check("the phone's register check reports SUPERSEDED, and by what", player.phone.check(i) == "POL-0098: Hand delivery of confidential material · SUPERSEDED (superseded by POL-0117)", player.phone.check(i))
	check("...while the photo keeps the words it was taken with", String(Shift.ws.d.photos[i].text).begins_with("Confidential documents must be hand-delivered"))


## The opening comic's last panel ends on EXACTLY the seated game framing (the match cut).
func _opening_data() -> void:
	var d := PanelSequence.load_data(OfficeMain.OPENING)
	var panels: Array = []
	for pg: Dictionary in d.pages:
		panels.append_array(pg.panels)
	var last: Dictionary = panels.back()
	check("OPENING: p01-p05 then the desk panel, which hands off", panels.map(func(p: Dictionary) -> String: return p.id) == ["p01", "p02", "p03", "p04", "p05", "p05_desk"] and bool(last.get("handoff", false)))
	check("p01's clock reads 23:00", String(panels[0].set.clock) == "23:00")
	var to: Dictionary = last.shot.to
	var eye := desk.seat.position + Vector3(0, OfficePlayer.SEATED_EYE, 0)
	check("the last panel's camera = the seated eye in the desk's frame (the match cut)", Vector3(to.pos[0], to.pos[1], to.pos[2]).is_equal_approx(eye), "%s vs %s" % [to.pos, eye])
	check("...looking at the screen's centre, at the game's FOV", Vector3(to.look[0], to.look[1], to.look[2]).distance_to(desk.to_local(desk.screen_center())) < 0.01 and float(to.fov) == player.cfg.base_fov)
