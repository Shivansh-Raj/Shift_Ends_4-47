extends Node
## THE SHIFT H8: meetings, played (PLAN Phase 8), through the real OfficeMain: the 1:00 AM quick sync in Conference 307.
##   start      only by sitting in the free chair during its window; never sit and it is attendance only (golden hour)
##   beats      say, wait, ask (checked against your night), moment (the head-turn), choose, outcome
##   outcomes   closed · flagged · excused · left_early, and the Room 204 question right / wrong / unanswered: each a line
##              in the audit
##   rules      no save mid-meeting; the dialogue box shows the lines and your numbered answers
## Run with tools/test.sh office_h8.

var failed := 0
var results: Array[String] = []
var om: OfficeMain
var world: OfficeWorld
var p: OfficePlayer
const M := "mtg.sync_0100"


func check(name: String, ok: bool, detail: Variant = "") -> void:
	results.append(("PASS  " if ok else "FAIL  ") + name + ("  " + str(detail) if str(detail) != "" else ""))
	if not ok:
		failed += 1


func _ready() -> void:
	Game.is_test = true
	InputRouter.sim = true
	Content.load_all()
	check("the meeting's play validates", Content.errors.is_empty() and Content.meetings[M].has("play"), str(Content.errors))
	check("a play with an unknown beat or an undefined outcome is rejected", not EncounterRunner.check_play("mtg.x", {"play": {"seat": "s", "outcomes": {"left_early": []},
		"beats": [{"type": "dance"}, {"type": "outcome", "id": "nope"}]}}, Content).is_empty())
	om = OfficeMain.new()
	add_child(om)
	Shift.auto_clock = false
	for i in 6:
		await get_tree().physics_frame
	world = om.world()
	p = world.player
	_untouched()
	await _closed_right()
	_flagged_wrong()
	_left_early()
	_excused_and_timeout()
	Shift.end()
	Shift.auto_clock = true
	print("\n=== OFFICE H8 TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func run(lines: Array) -> void:
	for l: String in lines:
		ActionScript.execute(l, Shift)


func st() -> Dictionary:
	return Shift.encounters.st(M)


func perf() -> String:
	return "\n".join((Shift.ws.d.ledgers.performance as Array).map(func(e: Dictionary) -> String: return String(e.text)))


func answer(opt: String) -> void:
	Shift.perform({"verb": "answer", "args": {"meeting": M, "option": opt}})


## To the meeting, four copies in Room 204's tray, and (if asked) sat in the free chair.
func to_meeting(sit := true) -> void:
	run(["begin 1 00:54", "do stand"])
	Shift.items.create("doc.q4_report", "3", 4, "OPS-1215", Shift.docs.content_of("doc.q4_report", "3", {"job_ref": "OPS-1215"}), {"kind": "place", "id": "rcpt.tray_204_ext"})
	run(["do enter room=room.corridor_a", "do enter room=room.conf_307"])
	if sit:
		run(["do sit seat=seat.307_you"])
	Shift.present["room.conf_307"] = true          # its people are there (_closed_right tests how they arrive)


func to_beat(type: String) -> void:
	for i in 150:
		if String(Shift.encounters._beat(M, int(st().beat)).get("type", "")) == type or String(st().state) != "running":
			return
		Shift.advance_game(10)


func _untouched() -> void:
	to_meeting(false)
	run(["advance 01:02"])
	check("STANDING in the room once it has started: Varga tells you to sit (once; it records nothing) (playtest 2026-12-26)",
		bool(st().get("nudged", false)) and om.hud.dialogue.visible and om.hud.dialogue_text.text.contains("Sit down") and String(st().state) == "idle")
	run(["advance 01:05", "do enter room=room.corridor_a"])
	check("NOT SITTING: the meeting is attendance only (nothing played, nothing recorded beyond attendance)", String(st().state) == "idle"
		and not perf().contains("1:00 sync"))


func _closed_right() -> void:
	to_meeting()
	Shift.present["room.conf_307"] = false         # this one waits for them for real
	check("SIT in the free chair: you are in it (it waits for 1:00, when they are all there)", String(st().state) == "running" and Shift.encounters.running() == M
		and String(Shift.encounters._beat(M, int(st().beat)).get("type", "")) == "wait")
	run(["advance 01:00"])
	Shift.advance_game(5)
	var occ := world.find_child("Occupants307", true, false) as Occupancy
	for i in 3:
		await get_tree().physics_frame
	check("at 1:00, with the seats in view and nobody shown yet: no one speaks from an empty chair (playtest 2026-12-26)",
		not occ.shown() and not om.hud.dialogue.visible and String(Shift.encounters._beat(M, int(st().beat)).get("type", "")) == "wait")
	p.look_at_point(p.global_position + p.global_basis * Vector3(0, 1.6, 3.0))   # look away from the table (behind you)
	var tb := Time.get_ticks_msec()
	while not occ.shown() and Time.get_ticks_msec() - tb < 12000:
		await get_tree().process_frame
	Shift.advance_game(5)
	await get_tree().process_frame
	check("look away: they are there, and only now the meeting begins", occ.shown() and Shift.present.get("room.conf_307", false) == true)
	check("...a line: who speaks and what (the dialogue box)", om.hud.dialogue.visible and om.hud.dialogue_text.text.contains("Everyone's here"))
	check("...no saving mid-meeting", not Shift.safe_to_save())
	to_beat("ask")
	await get_tree().process_frame
	check("ASK: a question checked against your night, with numbered answers", om.hud.dialogue_text.text.contains("how many copies") and om.hud.dialogue_text.text.contains("[1] Four."))
	om.hud.answer_option(0)
	check("...'Four.' (you delivered four): right, and the audit will say so", bool(st().answers.get("q204.ok", false)) and perf().contains("right figure for Room 204"))
	to_beat("choose")
	check("SAY / MOMENT / WAIT on the way: 'Thank you, 0447.', then every head turns", int(st().beat) >= 7)
	answer("nothing")
	check("CHOOSE 'Nothing from me.': the meeting closes (outcome closed)", String(st().state) == "done" and String(st().outcome) == "closed" and perf().contains("No other business"))
	check("...and saving is allowed again", Shift.safe_to_save())
	check("...the audit carries it", Shift.mail.audit_text().contains("Attended the 1:00 sync to the end"))


func _flagged_wrong() -> void:
	to_meeting()
	to_beat("ask")
	answer("five")
	check("a wrong figure is noted in the audit", perf().contains("wrong figure for Room 204"))
	to_beat("choose")
	answer("who")
	check("'Who is that, at the end of the table?': outcome flagged (minuted: no such attendee), and 'Noted.'", String(st().outcome) == "flagged"
		and perf().contains("no such attendee") and String((Shift.ws.d.announcements as Array).back().text) == "Noted.")


func _left_early() -> void:
	to_meeting()
	Shift.advance_game(30)
	run(["do stand", "do enter room=room.corridor_a"])
	check("walking out once seated: outcome left_early (a severity-1 line in the audit)", String(st().outcome) == "left_early" and perf().contains("Left the 1:00 sync early"))


func _excused_and_timeout() -> void:
	to_meeting()
	to_beat("choose")
	check("no answer to the question: it times out, and the audit says you could not say", perf().contains("could not say how many copies"))
	answer("excuse")
	check("'I need to get back to my desk.': outcome excused", String(st().outcome) == "excused" and perf().contains("Excused yourself"))
	check("four distinct outcomes are reachable by your choices (closed, flagged, excused, left_early)", (Content.meetings[M].play.outcomes as Dictionary).size() == 4)
	run(["begin 1 01:20"])
	run(["do enter room=room.corridor_a", "do enter room=room.conf_307", "do sit seat=seat.307_you"])
	check("after its window, sitting there is just sitting", String(st().state) == "idle")
