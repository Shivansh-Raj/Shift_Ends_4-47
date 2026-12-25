extends Node
## THE SHIFT H9: the ending (The Revolving Door) and the full night, through the real OfficeMain.
##   golden A   everything met, after 04:30 the door turns you back for good; walk to your desk and sit: the card
##   golden B   the same, but keep pushing the door: the lights go out toward you, the clock prints PRESENT · 04:47
##   reading    the card names what you read (and stays ambiguous if you read nothing)
##   the night  a whole night, untouched, runs to the 04:44 stall without errors, with rare beats and no lock left
## Run with tools/test.sh office_h9.

var failed := 0
var results: Array[String] = []
var om: OfficeMain
var world: OfficeWorld
var p: OfficePlayer
var errors: Array = []


func check(name: String, ok: bool, detail: Variant = "") -> void:
	results.append(("PASS  " if ok else "FAIL  ") + name + ("  " + str(detail) if str(detail) != "" else ""))
	if not ok:
		failed += 1


func _ready() -> void:
	Game.is_test = true
	InputRouter.sim = true
	Content.load_all()
	check("the ending's sequence validates", Content.errors.is_empty() and Content.sequences.has("seq.ending_turn"), str(Content.errors))
	om = OfficeMain.new()
	add_child(om)
	Shift.auto_clock = false
	for i in 6:
		await get_tree().physics_frame
	world = om.world()
	p = world.player
	Shift.error_logged.connect(func(t: String) -> void: errors.append(t))
	await _night()
	await _golden_sit()
	await _golden_door()
	await _reading()
	Shift.end()
	Shift.auto_clock = true
	print("\n=== OFFICE H9 TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func run(lines: Array) -> void:
	for l: String in lines:
		ActionScript.execute(l, Shift)


func secs(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(s * 1000.0):
		await get_tree().process_frame


func flag_set(name: String) -> bool:
	return str(Shift.ws.flag(name)) != "false"


## Everything you can meet, met (the rest of the night's work is the other suites').
func ready_to_leave(at: String) -> void:
	run(["begin 1 " + at])
	for id: String in Shift.ws.d.tasks.keys():
		Shift.apply_effects([{"type": "cancel_task", "task": id}])
	Shift.apply_effects([{"type": "set_flag", "flag": "exit.requested"}, {"type": "set_flag", "flag": "hnd.filed"}, {"type": "set_flag", "flag": "stm.filed"},
		{"type": "set_flag", "flag": "exit.approved"}])
	run(["do stand", "do enter room=room.corridor_a", "do enter room=room.reception"])


func leave() -> Dictionary:
	return Shift.perform({"verb": "leave", "args": {"door": "obj.revolving_door"}})


func _night() -> void:
	run(["begin 1 23:00"])
	Shift.advance_to("04:44")
	Shift.advance_game(600)
	var beats: Array = Shift.ws.d.horror.history
	check("THE NIGHT: untouched, it runs from 23:00 to the 04:44 stall without an error", bool(Shift.ws.d.stalled) and errors.is_empty(), errors)
	check("...the beats stay rare (an untouched night draws a handful, not dozens)", beats.size() <= 24, beats.size())
	check("...and nothing has ended (you never tried to leave)", not flag_set("end.begun") and not flag_set("end.path"))
	await secs(0.5)
	check("...no lock is left over", Shift.locks == 0)


func _golden_sit() -> void:
	ready_to_leave("04:25")
	var v := Shift.perform({"verb": "punch_out", "args": {"clock": "obj.time_clock"}})
	check("GOLDEN A: everything met, the clock takes your card", bool(v.allowed) and Shift.ws.flag("exit.punched"))
	var early := leave()
	check("...before 04:30 the door still turns you back (processing from 04:47)", bool(early.allowed) and not flag_set("end.begun"))
	await secs(6.0)
	run(["advance 04:31"])
	leave()
	check("after 04:30 it turns you back for good: night air, the lobby again", flag_set("end.begun") and om.sequences.active_id == "seq.ending_turn")
	check("...the PA, kindly: 'Good evening. Your shift begins in a moment.'", String((Shift.ws.d.announcements as Array).back().text) == "Good evening. Your shift begins in a moment.")
	var tc := world.node(&"obj.time_clock")
	tc.refresh()
	check("...a fresh card in the clock: IN · 23:00", String(tc._face.text).contains("IN · 23:00"), tc._face.text)
	check("...the building dark but the way to your desk", Shift.fact("room.copy.lights") == false and Shift.fact("room.archive.lights") == false
		and Shift.fact("room.desk_pod.lights") != false and Shift.fact("room.reception.lights") != false)
	var desk := world.find_child("YourDesk", true, false) as DeskStation
	check("...and your coat on your chair", desk.coat.visible)
	await secs(9.5)
	check("control comes back after the turn (no lock)", Shift.locks == 0 and om.sequences.active_id == "")
	run(["do enter room=room.corridor_a", "do enter room=room.desk_pod", "do sit seat=seat.desk_0447"])
	check("you walk to your desk and sit: the ending (sit)", str(Shift.ws.flag("end.path")) == "sit")
	await secs(5.5)
	check("...“Please remain seated.”, then the card", om.ending.card.visible and om.ending.text().contains("Please remain seated") and om.ending.text().contains("someone's first night"))
	check("...read nothing, and it stays ambiguous", om.ending.text().contains("nobody tells you"))


func _golden_door() -> void:
	om.ending.shown = false
	om.ending.card.visible = false
	om.ending.black.color.a = 0.0
	p.set_locked(false)
	ready_to_leave("04:31")
	Shift.note_read("doc.q4_report")
	Shift.note_read("doc.personnel_summary")
	run(["do punch_out clock=obj.time_clock"])
	leave()
	check("GOLDEN B: the door turns you back for good", flag_set("end.begun"))
	await secs(9.5)
	for i in Ending.PUSHES:
		leave()
	check("you keep pushing the door: the ending (door)", str(Shift.ws.flag("end.path")) == "door")
	check("...the clock prints your card: PRESENT · 04:47 (in your hands)", Shift.items.get_stack(Shift.items.held()).get("doc", "") == "doc.attendance_0447")
	var room := world.rooms[&"room.reception"] as Room
	await secs(8.0)
	check("...the lobby's lights went out toward you", room.lights.all(func(l: OmniLight3D) -> bool: return not l.visible))
	check("...then the card, naming what you read (the vacancy, the 31 timesheets)", om.ending.card.visible and om.ending.text().contains("VACATED")
		and om.ending.text().contains("Timesheets on file for desk 0447: 31. All identical."))


func _reading() -> void:
	run(["begin 1 00:12", "advance 00:16", "do queue_print doc=doc.q4_report version=3", "do enter room=room.corridor_a", "do enter room=room.copy",
		"do print printer=obj.printer_02 doc=doc.q4_report version=3 copies=1 job_ref=OPS-1215", "advance +2", "do take from=rcpt.printer_02_out"])
	p.set_locked(false)
	await get_tree().process_frame
	p.inspect_paper()
	await get_tree().process_frame
	check("READING: the cover alone is not reading it", not (Shift.ws.d.get("reads", {}) as Dictionary).has("doc.q4_report"))
	om.hud.turn_page(1)
	check("...turn a page and the ending knows you read it", (Shift.ws.d.get("reads", {}) as Dictionary).has("doc.q4_report"))
	om.hud.close_reader()
	check("one document read: the card says so, and that the rest is somewhere you did not look", Ending.text("sit", {"doc.q4_report": 1}).contains("somewhere you did not look"))
