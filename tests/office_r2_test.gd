extends Node
## THE SHIFT R2: the Replay, stages 4–5 (presence and replacement), records only, through the real OfficeMain.
##   closer    the echo is 15 minutes behind you, then 8 (02:30), then 3 (03:30)
##   paper     a copy of a paper you printed, in your desk tray, with a routing slip "From 0447" (counts for nothing;
##             never a document an open assignment needs); reading it is the sighting
##   signin    the sign-in book has you twice (EMPLOYEE, then VISITOR); the time clock's face agrees; clocking out still works
## Run with tools/test.sh office_r2.

const SAVE := "user://shift_r2test.json"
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
	check("the R2 beats validate", Content.errors.is_empty() and ["beat.replay_paper", "beat.replay_signin", "beat.replay_close"].all(
		func(b: String) -> bool: return Content.beats.has(b)), str(Content.errors))
	om = OfficeMain.new()
	add_child(om)
	Shift.auto_clock = false
	for i in 6:
		await get_tree().physics_frame
	world = om.world()
	p = world.player
	p.stand_up(true)
	_closer()
	await _paper()
	await _signin()
	Shift.end()
	Shift.auto_clock = true
	print("\n=== OFFICE R2 TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func run(lines: Array) -> void:
	for l: String in lines:
		ActionScript.execute(l, Shift)


func fire(id: String) -> void:
	Shift.horror.fire(id)
	Shift._flush_notes()


func _closer() -> void:
	check("a little later each time: 15 minutes behind before 02:30, 8 after, 3 after 03:30",
		ReplayEngine.min_age(Content.time("01:00")) == 900 and ReplayEngine.min_age(Content.time("02:40")) == 480 and ReplayEngine.min_age(Content.time("03:40")) == 180)
	run(["begin 1 00:50", "do enter room=room.desk_pod"])
	Shift.replay.st().track.append([Shift.ws.t() - 600, 5.0, 0.05, 1.5, 0.0, "room.corridor_a"])
	check("at 00:50 a route from 10 minutes ago is too recent to echo", Shift.replay.echo_points().is_empty())
	run(["begin 1 02:40", "do enter room=room.desk_pod"])
	Shift.replay.st().track.append([Shift.ws.t() - 600, 5.0, 0.05, 1.5, 0.0, "room.corridor_a"])
	check("at 02:40 the same 10-minute-old route is echoed (it is closer behind you now)", Shift.replay.echo_points().size() == 1)
	check("the distant sighting returns in the late night (replay_close)", Content.beats["beat.replay_close"].effects[0].stage == "distant"
		and Content.time(String(Content.beats["beat.replay_close"].from)) == Content.time("02:30"))


func _paper() -> void:
	run(["begin 1 00:12", "advance 00:16", "do queue_print doc=doc.q4_report version=3", "do enter room=room.corridor_a", "do enter room=room.copy",
		"do print printer=obj.printer_02 doc=doc.q4_report version=3 copies=5 job_ref=OPS-1215", "advance +2", "do enter room=room.corridor_a"])
	var saved_fn: Callable = Shift.replay.active_docs
	Shift.replay.active_docs = func() -> Array: return ["doc.q4_report"]
	check("PAPER never echoes a document an open assignment still needs", Shift.replay.paper_candidate().is_empty() and Shift.fact("replay.paper_ok") == false)
	Shift.replay.active_docs = saved_fn
	run(["advance 02:35"])
	var tray_before := Shift.items.copies_at("rcpt.desk_tray")
	var statuses := {}
	for id: String in Shift.ws.d.tasks:
		statuses[id] = String(Shift.task_status(id).code)
	fire("beat.replay_paper")
	var st: Dictionary = Shift.items.at_place("rcpt.desk_tray").back() if not Shift.items.at_place("rcpt.desk_tray").is_empty() else {}
	check("PAPER: a copy of your OPS-1215 report is in your desk tray, with a routing slip from 0447", Shift.items.copies_at("rcpt.desk_tray") == tray_before + 1
		and String(st.get("doc", "")) == "doc.q4_report" and String((st.get("content", {}) as Dictionary).get("routing", {}).get("from", "")) == "0447")
	var same := true
	for id: String in statuses:
		if String(Shift.task_status(id).code) != String(statuses[id]):
			same = false
	check("...it is real paper (copies conserved) and changes no assignment", Shift.items.check_conservation().ok and same)
	run(["do enter room=room.desk_pod", "do take from=rcpt.desk_tray"])
	await get_tree().process_frame
	var text := String(p._Sheet.new(Shift.items.get_stack(Shift.items.held()), p).reader_text())
	check("reading it: 'Routing slip: From 0447 · 2:35 AM · For your file.'", text.contains("Routing slip: From 0447 · 2:35 AM"), text)
	if p.carry.holding():
		p.inspect_paper()
		om.hud.close_reader()
	else:
		Shift.replay_report("paper", true)
	var log: Array = Shift.replay.st().log
	check("...reading the slip is the sighting (seen, naming your print)", bool(log.back().seen) and String(log.back().stage) == "paper" and String(log.back().ref).begins_with("your print at"), log.back())


func _signin() -> void:
	run(["begin 1 03:34", "advance 03:36", "do enter room=room.corridor_a"])
	var book := world.node(&"obj.signin_book") as SignInBook
	check("the sign-in book is on the Security desk (Reception)", book != null and world.rooms[&"room.reception"].contains(book.global_position))
	Shift.replay.st().signin = {}                       # the director may already have drawn it on the way here: start clean
	check("before: you, once (EMPLOYEE)", book.reader_text().contains("EMPLOYEE") and not book.reader_text().contains("VISITOR"))
	fire("beat.replay_signin")
	await get_tree().process_frame
	check("SIGN-IN: a second line in your number — 0447 · VISITOR · host: Operations", book.reader_text().contains("0447   VISITOR") and book.reader_text().contains("0447   EMPLOYEE"), book.reader_text())
	var tc := world.node(&"obj.time_clock")
	tc.refresh()
	check("the time clock's face agrees: 0447 · VISITOR", String(tc._face.text).contains("0447 · VISITOR"), tc._face.text)
	om.save_shift(SAVE)
	run(["begin 2 23:00"])
	Shift.load_from(SAVE)
	check("saved and loaded: the records still have you twice", book.reader_text().contains("VISITOR"))
	book.primary(p.interactor.ctx())
	await get_tree().process_frame
	om.hud.close_reader()
	check("reading the book is the sighting", String((Shift.replay.st().log as Array).back().stage) == "signin" and bool((Shift.replay.st().log as Array).back().seen))
	for id: String in Shift.ws.d.tasks.keys():
		Shift.apply_effects([{"type": "cancel_task", "task": id}])
	Shift.apply_effects([{"type": "set_flag", "flag": "exit.requested"}, {"type": "set_flag", "flag": "hnd.filed"}, {"type": "set_flag", "flag": "stm.filed"}, {"type": "set_flag", "flag": "exit.approved"}])
	run(["do enter room=room.reception"])
	var v := Shift.perform({"verb": "punch_out", "args": {"clock": "obj.time_clock"}})
	check("it changes nothing: the clock still takes your badge", bool(v.allowed) and Shift.ws.flag("exit.punched"), v.get("refused_text", ""))
