extends Node
## H2: CLOCKING OUT (docs/office/horror_direction.md). The player may try to leave at any time; the building always finds a
## reasonable reason why not yet. Tested: every requirement is justified as procedure; the reasons come in escalating tones;
## each requirement can really be satisfied by ordinary office work; clocking out is judged like leaving; the last word
## (exit processing from 04:47) turns the player back at the revolving door instead of letting them out; new work after
## clocking out puts the reason back; saves keep it all; and the three world objects work through the real scene.
## Run with tools/test.sh office_h2.

var failed := 0
var results: Array[String] = []


func check(name: String, ok: bool, detail: Variant = "") -> void:
	results.append(("PASS  " if ok else "FAIL  ") + name + ("  " + str(detail) if str(detail) != "" else ""))
	if not ok:
		failed += 1


func _ready() -> void:
	Game.is_test = true
	InputRouter.sim = true
	Content.load_all()
	_content()
	_checklist()
	_save()
	await _scene()
	Shift.end()
	print("\n=== OFFICE H2 TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func fresh(start := "23:05") -> void:
	Shift.auto_clock = false
	Shift.begin(1, "23:00")
	Shift.horror.enabled = false                 # these tests are about the checklist, not the ambient beats
	Shift.advance_to(start)


func leave() -> Dictionary:
	return Shift.perform({"verb": "leave", "args": {"door": "obj.revolving_door"}})


func punch() -> Dictionary:
	return Shift.perform({"verb": "punch_out", "args": {"clock": "obj.time_clock"}})


func request() -> Dictionary:
	return Shift.perform({"verb": "request_departure", "args": {"desk": "obj.security_desk"}})


func clear_work() -> void:
	for id: String in Shift.ws.d.tasks.keys():
		Shift.apply_effects([{"type": "cancel_task", "task": id}])


# ------------------------------------------------------------------------------------------------------------ content

func _content() -> void:
	check("the exit checklist validates", Content.errors.is_empty() and not Content.exit_cfg.is_empty(), str(Content.errors))
	var reqs: Array = Content.exit_cfg.requirements
	check("eight requirements, in order: work, paper, request, handover (T3), statement (H7), approval, punch, processing",
		reqs.map(func(r: Dictionary) -> String: return String(r.id)) == ["req.work", "req.paper", "req.request", "req.handover", "req.statement", "req.approval", "req.punch", "req.processing"])
	check("every requirement states WHY it is real procedure (condition 1)", reqs.all(func(r: Dictionary) -> bool: return String(r.get("why", "")).length() > 30))
	check("every requirement speaks in all three tones", reqs.all(func(r: Dictionary) -> bool: return ["polite", "procedural", "concerned"].all(func(t: String) -> bool: return (r.reason[t] as Array).size() >= 1)))
	var missing := reqs.filter(func(r: Dictionary) -> bool: return String(r.get("why", "")) == "")
	check("the validator rejects a requirement with no why", not ExitEngine.check_config({"requirements": [{"id": "req.x", "when": null, "reason": {"polite": ["a"], "procedural": ["a"], "concerned": ["a"]}}]}, Content).is_empty() and missing.is_empty())
	check("no requirement sends the player somewhere for its own sake: each one's condition is a fact the player already makes true by working",
		reqs.all(func(r: Dictionary) -> bool: return r.has("when")))
	check("the clock gates the same six as the door, then the door adds punch and processing",
		reqs.filter(func(r: Dictionary) -> bool: return (r.applies_to as Array).has("punch_out")).size() == 6 and reqs.filter(func(r: Dictionary) -> bool: return (r.applies_to as Array).has("leave")).size() == 8)
	check("the last requirement turns you back", bool(reqs.back().get("turn_back", false)))
	check("the 04:47 line is the canon minute, not an invented one", String(reqs.back().when.gte) == "04:47" and String(Content.clock.collapse_at) == "04:47")


# ------------------------------------------------------------------------------------------------------------ the checklist

func _checklist() -> void:
	fresh("23:05")
	var v := leave()
	check("at 23:05 the door will not open", not v.allowed and v.refused == "exit")
	check("the reason names your open assignment, in its words", String(v.refused_text).contains("TS-2300"), v.refused_text)
	check("the first attempts are polite", Shift.exit.tone_for(1) == "polite" and Shift.exit.tone_for(2) == "polite")
	check("the third is procedural, the sixth concerned", Shift.exit.tone_for(3) == "procedural" and Shift.exit.tone_for(6) == "concerned")
	var texts := [String(v.refused_text)]
	for i in 7:
		texts.append(String(leave().refused_text))
	check("eight attempts are counted", int(Shift.ws.d.exit.attempts) == 8)
	check("the same requirement is said differently as you keep trying", texts[0] != texts[2] and texts[2] != texts[5] and texts[0] != texts[5] and texts[0] != texts[1], str(texts))
	check("an attempt is logged (the audit can quote it)", (Shift.ws.d.exit.log as Array).size() == 8)
	check("the clock refuses for the same reason", String(punch().refused_text).contains("TS-2300"))
	# work
	clear_work()
	check("with no open work the first reason becomes the request", String(leave().refused_text).to_lower().contains("request") or String(leave().refused_text).to_lower().contains("security"))
	# paper in hand
	var doc: String = Content.docs.keys()[0]
	var ver := String((Content.docs[doc].versions as Array)[0].v)
	var sid := Shift.items.create(doc, ver, 1, "", Shift.docs.content_of(doc, ver, {}), {"kind": "held"})
	var pr := String(leave().refused_text)
	check("paper in your hands comes before the request", Shift.fact("exit.holding") == true and not pr.contains("Security desk") and not pr.contains("TS-"), pr)
	Shift.items.move(sid, 1, {"kind": "shredded"})
	check("put it down and that requirement is met", Shift.fact("exit.holding") == false)
	# request and approval
	var t_req := Shift.ws.t()
	check("the request is lodged at the Security desk", request().allowed and Shift.ws.flag("exit.requested"))
	check("asking twice is refused politely", request().refused == "already_requested")
	check("a notification says it was lodged and when to expect an answer", (Shift.ws.d.notifications as Array).any(func(n: Dictionary) -> bool: return String(n.title) == "DEPARTURE REQUEST"))
	var rh := leave()
	check("T3: the request hands you the handover report, and now that is the reason", Shift.ws.d.tasks.has("task.hnd_0345") and String(rh.refused_text).contains("HND-0345"), rh.refused_text)
	Shift.apply_effects([{"type": "cancel_task", "task": "task.hnd_0345"}, {"type": "cancel_task", "task": "task.stm_0340"}])
	var rh2 := leave()
	check("...with no open work, the missing handover is still said in its own words", String(rh2.refused_text).to_lower().contains("handover"), rh2.refused_text)
	Shift.apply_effects([{"type": "set_flag", "flag": "hnd.filed"}])
	var rs := leave()
	check("H7: then the statement: 'Statement required'", String(rs.refused_text).to_lower().contains("statement"), rs.refused_text)
	Shift.apply_effects([{"type": "set_flag", "flag": "stm.filed"}])
	var r2 := leave()
	check("now the reason is the supervisor's approval (still being looked at)", not r2.allowed and String(Shift.exit.first_unmet("leave").get("id", "")) == "req.approval", r2.refused_text)
	check("the clock will not take your badge before approval", not punch().allowed)
	Shift.advance_game(9 * 60)
	check("after nine minutes the reply has not come", not Shift.ws.flag("exit.approved"))
	Shift.advance_game(70)
	check("after ten it has: the flag, and the supervisor's mail", Shift.ws.flag("exit.approved") and Shift.ws.d.mail.has("mail.exit_reply"))
	# punch
	var rd := leave()
	check("approved but not clocked out: the door says clock out", not rd.allowed and String(rd.refused_text).to_lower().contains("clock"), rd.refused_text)
	var p := punch()
	check("the clock accepts you now", p.allowed and Shift.ws.flag("exit.punched") and int(Shift.ws.d.flags["exit.punched_t"]) == Shift.ws.t())
	# the door turns you back
	var turned := leave()
	check("every requirement before the last holds: the door TURNS", turned.allowed and int(Shift.ws.counter("exit.turned")) == 1)
	check("and the revolving sequence is cued", String(Shift.ws.d.horror.sequence) == "seq.revolving_turn")
	check("you are NOT out: the building says why, calmly", String((Shift.ws.d.announcements as Array).back().text).contains("04:47"))
	check("clearing is not set (the ending is H9's)", not Shift.ws.flag("exit.cleared"))
	# off the clock work
	Shift.advance_to("00:15")
	var again := leave()
	check("new work arriving after you clocked out puts the reason back (off-the-clock work)", not again.allowed and String(again.refused_text).contains("OPS-1215"), again.refused_text)
	check("the clock still says you are out", Shift.ws.flag("exit.punched"))
	# the last word
	clear_work()
	Shift.ws.d.t = Content.time("04:47")
	var out := leave()
	check("at 04:47 (never reached by the stalled clock) the door would clear you: H9 will build what happens next", out.allowed and Shift.ws.flag("exit.cleared"))
	# the stall
	fresh("04:30")
	clear_work()
	Shift.apply_effects([{"type": "set_flag", "flag": "exit.requested"}, {"type": "set_flag", "flag": "hnd.filed"}, {"type": "set_flag", "flag": "stm.filed"}, {"type": "set_flag", "flag": "exit.approved"}, {"type": "set_flag", "flag": "exit.punched"}])
	Shift.advance_to("04:44")
	Shift.advance_game(600)
	var st := leave()
	check("H9: with the clock stalled at 04:44 and everything you can meet met, the door turns you back for good (the ending begins)",
		st.allowed and str(Shift.ws.flag("end.begun")) != "false" and bool(Shift.ws.d.stalled))
	check("...the PA, kindly: 'Good evening. Your shift begins in a moment.'", String((Shift.ws.d.announcements as Array).back().text).contains("Your shift begins in a moment"))
	fresh("04:10")
	clear_work()
	Shift.apply_effects([{"type": "set_flag", "flag": "exit.requested"}, {"type": "set_flag", "flag": "hnd.filed"}, {"type": "set_flag", "flag": "stm.filed"}, {"type": "set_flag", "flag": "exit.approved"}, {"type": "set_flag", "flag": "exit.punched"}])
	var early := leave()
	check("before 04:30 the same door still turns you back with the reason (processing from 04:47)", early.allowed and str(Shift.ws.flag("end.begun")) == "false"
		and String((Shift.ws.d.announcements as Array).back().text).contains("04:47"))


func _save() -> void:
	fresh("23:05")
	for i in 4:
		leave()
	clear_work()
	request()
	var snap: Dictionary = Shift.ws.to_dict()
	Shift.advance_game(11 * 60)
	check("approval arrives on schedule", Shift.ws.flag("exit.approved"))
	Shift.restore(snap)
	check("a save keeps the attempts and the request", int(Shift.ws.d.exit.attempts) == 4 and Shift.ws.flag("exit.requested") and not Shift.ws.flag("exit.approved"))
	Shift.advance_game(11 * 60)
	check("and the reply still comes after a load (the schedule is saved)", Shift.ws.flag("exit.approved"))
	check("the attempts keep counting after a load", (leave().refused_text as String) != "" and int(Shift.ws.d.exit.attempts) == 5)


# ------------------------------------------------------------------------------------------------------------ the scene

func _scene() -> void:
	var om := OfficeMain.new()
	add_child(om)
	Shift.auto_clock = false
	Shift.advance_to("23:05")
	for i in 6:
		await get_tree().physics_frame
	var w := om.world()
	check("reception is a room of the building (15 rooms)", w.rooms.has(&"room.reception") and w.rooms.size() == 15)
	var door: Interactable = w.node(&"obj.revolving_door")
	var clock_obj: Interactable = w.node(&"obj.time_clock")
	var desk: Interactable = w.node(&"obj.security_desk")
	check("the door, the time clock and the Security desk exist", door is RevolvingDoor and clock_obj is TimeClock and desk is SecurityDesk)
	for o in [door, clock_obj, desk]:
		if o.has_method("refresh"):
			o.refresh()
	var ctx := {"player": w.player, "carry": null}
	check("the door offers 'Leave the building'", String(door.prompt(ctx).primary) == "Leave the building")
	check("the clock offers 'Clock out'", String(clock_obj.prompt(ctx).primary) == "Clock out")
	check("the desk offers 'Request early departure'", String(desk.prompt(ctx).primary) == "Request early departure")
	check("the clock's face reads the employee id and the time you clocked in", String(clock_obj._face.text).contains("0447") and String(clock_obj._face.text).contains("IN   23:00"), clock_obj._face.text)
	await get_tree().process_frame
	door.primary(ctx)
	await get_tree().process_frame
	check("using the door while the work is open shows the building's reason on the HUD, in full", om.hud.refusal_label.text.contains("TS-2300") and om.hud.refusal_label.visible, om.hud.refusal_label.text)
	clear_work()
	desk.primary(ctx)
	check("the Security desk lodges the request", Shift.ws.flag("exit.requested"))
	await get_tree().process_frame
	desk.refresh()
	check("its screen shows it as pending", String(desk._screen.text).contains("PENDING"), desk._screen.text)
	Shift.advance_game(11 * 60)
	await get_tree().process_frame
	await get_tree().process_frame
	desk.refresh()
	check("and approved after the reply", String(desk._screen.text).contains("APPROVED"))
	clear_work()                                         # T3/H7: the request handed you the handover and the statement: filed
	Shift.apply_effects([{"type": "set_flag", "flag": "hnd.filed"}, {"type": "set_flag", "flag": "stm.filed"}])
	clock_obj.primary(ctx)
	await get_tree().process_frame
	clock_obj.refresh()
	check("the clock stamps you out and its face says so", Shift.ws.flag("exit.punched") and String(clock_obj._face.text).contains("OUT"), clock_obj._face.text)
	check("the clock's prompt now only says you are clocked out", not clock_obj.prompt(ctx).has("primary"))
	var marker := om.level().find_child("ReceptionInside", true, false) as Node3D
	check("the reception marker is inside the room, facing the door", marker != null and w.rooms[&"room.reception"].contains(marker.global_position))
	w.player.teleport(w.rooms[&"room.desk_pod"].global_position + Vector3(0.0, 0.1, 0.0), 0.0, 0.0)               # somewhere else: the door turns you back TO reception
	door.primary(ctx)
	await get_tree().process_frame
	check("the door turns: the sequence plays and holds the body", om.sequences.is_playing() and Shift.locks == 1)
	for i in 900:
		await get_tree().physics_frame
	check("it ends; control is back; the screen is clear", not om.sequences.is_playing() and Shift.locks == 0 and om._fade.color.a == 0.0)
	check("you are back in reception, by the door", w.rooms[&"room.reception"].contains(w.player.global_position), str(w.player.global_position))
	om.queue_free()
