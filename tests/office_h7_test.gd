extends Node
## THE SHIFT H7: The Statement (the signature sequence), through the real OfficeMain.
##   the form      the exit statement at your desk; grey suggestions are your night, accurately; Tab accepts
##   the sequence  the hum goes, keys move, the text goes on by itself, your view turns, your body stands, the pod's
##                 monitors wake with your words, one chair rolls; "He sits down."
##   the rules     the body held for at most 1.5 s in total, control always back, once, filed in your name (a clock-out
##                 requirement met), suggestions never again, save/load safe
## Run with tools/test.sh office_h7.

const SAVE := "user://shift_h7test.json"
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
	check("the exit statement and its requirement validate", Content.errors.is_empty() and Content.tasks.has("task.stm_0340")
		and (Content.exit_cfg.requirements as Array).any(func(r: Dictionary) -> bool: return r.id == "req.statement"), str(Content.errors))
	om = OfficeMain.new()
	add_child(om)
	Shift.auto_clock = false
	for i in 6:
		await get_tree().physics_frame
	world = om.world()
	p = world.player
	await _suggestions()
	await _sequence()
	await _after()
	Shift.end()
	Shift.auto_clock = true
	print("\n=== OFFICE H7 TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func run(lines: Array) -> void:
	for l: String in lines:
		ActionScript.execute(l, Shift)


func desk() -> DeskStation:
	return world.find_child("YourDesk", true, false) as DeskStation


func secs(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(s * 1000.0):
		await get_tree().process_frame


func _suggestions() -> void:
	run(["begin 1 00:12", "advance 00:16", "do queue_print doc=doc.q4_report version=3", "do enter room=room.corridor_a", "do enter room=room.copy",
		"do print printer=obj.printer_02 doc=doc.q4_report version=3 copies=5 job_ref=OPS-1215", "advance +2", "do inspect target=obj.fire_panel",
		"advance 03:39", "do enter room=room.corridor_a", "do enter room=room.desk_pod", "do sit seat=seat.desk_0447", "advance 03:41"])
	check("STM-0340 arrives at 3:40 (HR: your shift, in your own words)", Shift.ws.d.tasks.has("task.stm_0340"))
	var lines := Statement.lines(Shift)
	check("the suggestions are your night, accurately (when you came in, what you printed, what you checked)", lines[0].contains("10:58 PM")
		and lines.any(func(l: String) -> bool: return l.contains("5 copies of the Q4 Report under OPS-1215"))
		and lines.any(func(l: String) -> bool: return l.contains("fire panel")), lines)
	check("...then the present tense: 'I am writing this at my desk.'", lines.has("I am writing this at my desk."))
	desk().ui.open_app("assignments")
	desk().ui._rebuild()
	await get_tree().process_frame
	var te: Array = desk().ui.body.find_children("*", "TextEdit", true, false)
	var hints := desk().ui.body.find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return l.text.begins_with("Tab: "))
	check("the form: a text field for your words, and a grey suggestion (Tab accepts)", te.size() == 1 and hints.size() == 1 and String(hints[0].text).contains("10:58 PM"))
	var sc := om.statement
	sc.accept()
	check("Tab: the suggestion becomes your words", sc.text.begins_with("I came in at 10:58 PM") and (te[0] as TextEdit).text == sc.text)
	(te[0] as TextEdit).text = sc.text + " It was quiet."
	(te[0] as TextEdit).text_changed.emit()
	check("you can type your own words too", sc.text.ends_with("It was quiet."))
	desk().ui._rebuild()
	await get_tree().process_frame
	var te2: Array = desk().ui.body.find_children("*", "TextEdit", true, false)
	check("the words survive the screen being redrawn", te2.size() == 1 and (te2[0] as TextEdit).text == sc.text)


func _sequence() -> void:
	var sc := om.statement
	p.set_focus(true, desk().screen_center())
	await get_tree().process_frame
	sc.accept()
	sc.accept()
	var t0 := Time.get_ticks_msec()
	var hum_gone := false
	var keys_moved := false
	while sc.stage < 4 and Time.get_ticks_msec() - t0 < 25000:
		await get_tree().process_frame
		hum_gone = hum_gone or String(Shift.ws.d.horror.hum) == "missing"
		keys_moved = keys_moved or sc.stage == 2
	check("THE STATEMENT: three suggestions in, it begins (once)", Shift.ws.flag("stm.done"))
	check("...the building's hum drops out", hum_gone)
	check("...keys move under your resting hands", keys_moved)
	check("...the text goes on by itself: He stops typing. He looks at the desk pod. He stands up. He sits down.", sc.text.contains("He stops typing.") and sc.text.contains("He looks at the desk pod.")
		and sc.text.contains("He stands up.") and sc.text.strip_edges().ends_with("He sits down."), sc.text.right(120))
	check("...your body stood (out of the chair, the screen left)", p.seat == null and not p.focused)
	check("...held for at most 1.5 s in all", sc.locked_total <= StatementScene.LOCK_MAX + 0.05, sc.locked_total)
	check("...and control is yours again", p.state != OfficePlayer.State.LOCKED)
	var screens := world.find_children("*", "Inspectable", true, false).filter(func(n: Inspectable) -> bool: return n.screen)
	check("the pod's monitors woke, each with your statement on it", screens.size() >= 4 and screens.all(func(n: Inspectable) -> bool: return n._screen_label.text.begins_with("EXIT STATEMENT · 0447")), screens.size())
	check("filed in your name: the assignment complete, the clock-out requirement met", Shift.ws.flag("stm.filed") and String(Shift.task_status("task.stm_0340").code) == "completed"
		and Shift.exit.met((Content.exit_cfg.requirements as Array).filter(func(r: Dictionary) -> bool: return r.id == "req.statement").front()))
	check("...the words you wrote are kept (once, in the state)", String(Shift.ws.d.statement).begins_with("I came in at 10:58 PM") and String(Shift.ws.d.statement).contains("It was quiet."))


func _after() -> void:
	var sc := om.statement
	check("suggestions never come back", sc.suggestion() == "" and not sc.predictive())
	var stage := sc.stage
	sc.accept()
	await secs(0.5)
	check("it never happens twice", sc.stage == stage and int(Shift.trace.filter(func(e: Dictionary) -> bool: return e.kind == "action" and e.verb == "file_statement").size()) == 1)
	sc.locked_total = 1.4
	sc._hold(5.0)
	check("a hold is always capped by what is left of the 1.5 s", sc._lock_t <= 0.11)
	await secs(0.3)
	check("...and released by its timer", p.state != OfficePlayer.State.LOCKED)
	om.save_shift(SAVE)
	run(["begin 2 23:00"])
	check("a new night: no statement", not Shift.ws.flag("stm.filed") and om.statement.predictive() == false or om.statement.stage == 0)
	Shift.load_from(SAVE)
	await get_tree().process_frame
	var screens := world.find_children("*", "Inspectable", true, false).filter(func(n: Inspectable) -> bool: return n.screen)
	check("saved and loaded: filed, no suggestions, the monitors still on your words", Shift.ws.flag("stm.filed") and om.statement.stage == 4 and om.statement.suggestion() == ""
		and screens.all(func(n: Inspectable) -> bool: return n._screen_label.text.begins_with("EXIT STATEMENT")))
