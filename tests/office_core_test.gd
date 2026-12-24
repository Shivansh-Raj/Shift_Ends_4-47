extends Node
## THE SHIFT, Phase 2 tests: the authoritative core (docs/office/PLAN.md Phase 2). Run with tools/test.sh office_core.
## Headless, on fixture content (tests/fixtures/content_core; the validator's negatives in tests/fixtures/content_broken).
##   validator (good tree clean; every broken case reported) · conditions truth tables + describe + shape check
##   clock (scale, pause, relaxed, carried fractions, stall at 04:44 with beat running on, midnight) · scheduler order
##   events: at / after_beat / on_action (args, once) / edge-triggered when / schedule chains see their own time
##   effects: serve_next, announce, room_state, deliver_mail · the cascade guard stops a content loop
##   ACCEPTANCE: a JSON event at 00:20 sets a flag visible in the inspector at exactly 00:20; a save at 00:19 reloads and
##   fires it once · save -> load -> save is byte-identical · corrupt / wrong-version saves are kept as .bad
##   determinism: same script, same trace hash; RNG survives a save · engines are RefCounted (no Node)
##   ActionScript + DevConsole · the greybox reports enter/exit/move as actions

const CORE := "res://tests/fixtures/content_core"
const BROKEN := "res://tests/fixtures/content_broken"
const SAVE := "user://shift_coretest.json"

var failed := 0
var results: Array[String] = []


func check(name: String, ok: bool, detail: Variant = "") -> void:
	results.append(("PASS  " if ok else "FAIL  ") + name + ("  " + str(detail) if str(detail) != "" else ""))
	if not ok:
		failed += 1


func _ready() -> void:
	Game.is_test = true
	InputRouter.sim = true
	Shift.auto_clock = false
	_validator()
	_conditions()
	_clock()
	_scheduler_unit()
	_events_and_effects()
	_acceptance_and_saves()
	_determinism()
	_tools()
	_engines_are_refcounted()
	await _scene_wiring()
	Shift.end()
	Shift.auto_clock = true
	Content.load_all()
	check("real content restored and valid", Content.errors.is_empty() and Content.root == Content.ROOT, str(Content.errors))
	print("\n=== OFFICE CORE TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func _has(errs: PackedStringArray, needle: String) -> bool:
	for e in errs:
		if e.contains(needle):
			return true
	return false


func _work_log() -> Array:
	return (Shift.ws.d.ledgers.work_log as Array).map(func(e: Dictionary) -> String: return "%s@%s" % [e.text, ShiftTime.format(int(e.t))])


# ----------------------------------------------------------------------------------------------------------------------

func _validator() -> void:
	Content.load_all(BROKEN)
	var e := Content.errors
	check("broken: two trigger kinds reported", _has(e, "exactly one of"), "")
	check("broken: bad trigger time reported", _has(e, "'25:61' is not HH:MM"))
	check("broken: unknown effect type reported", _has(e, "unknown effect type 'explode'"))
	check("broken: missing effect field reported", _has(e, "set_flag needs 'flag'"))
	check("broken: unknown condition operator reported", _has(e, "unknown operator 'approx'"))
	check("broken: dangling event reference reported", _has(e, "unknown event 'ev.nowhere'"))
	check("broken: event id without ev. prefix reported", _has(e, "start with 'ev.'"))
	Content.load_all(CORE)
	check("core fixture content validates", Content.errors.is_empty(), str(Content.errors))
	check("core fixture has its 14 events", Content.events.size() == 14, Content.events.size())


func _conditions() -> void:
	var f := {"flag.a": true, "flag.b": false, "n": 5, "s": "room.copy", "list": ["x", "y"], "time": Content.time("00:30"),
		"room.conf_204.occupied": true}
	var facts := func(p: String) -> Variant: return f.get(p, null)
	var C := Conditions
	check("null is always true", C.eval(null, facts))
	check("eq / ne", C.eval({"fact": "n", "eq": 5}, facts) and C.eval({"fact": "n", "ne": 4}, facts) and not C.eval({"fact": "n", "eq": 4}, facts))
	check("gt gte lt lte", C.eval({"fact": "n", "gt": 4}, facts) and C.eval({"fact": "n", "gte": 5}, facts)
		and C.eval({"fact": "n", "lt": 6}, facts) and C.eval({"fact": "n", "lte": 5}, facts) and not C.eval({"fact": "n", "gt": 5}, facts))
	check("in / has / exists", C.eval({"fact": "s", "in": ["room.copy", "room.x"]}, facts) and C.eval({"fact": "list", "has": "y"}, facts)
		and C.eval({"fact": "n", "exists": true}, facts) and C.eval({"fact": "nothing", "exists": false}, facts))
	check("flag shortcut", C.eval({"flag": "a"}, facts) and not C.eval({"flag": "b"}, facts) and not C.eval({"flag": "missing"}, facts))
	check("all / any / not", C.eval({"all": [{"flag": "a"}, {"fact": "n", "eq": 5}]}, facts)
		and not C.eval({"all": [{"flag": "a"}, {"flag": "b"}]}, facts)
		and C.eval({"any": [{"flag": "b"}, {"flag": "a"}]}, facts) and C.eval({"not": {"flag": "b"}}, facts))
	check("$vars substitute into paths", C.eval({"fact": "$room.occupied", "eq": true}, facts, {"room": "room.conf_204"}))
	check("time compares with HH:MM", C.eval({"fact": "time", "gte": "00:30"}, facts) and not C.eval({"fact": "time", "lt": "00:30"}, facts))
	check("string vs number never equal by accident", not C.eval({"fact": "s", "gt": 1}, facts))
	var said := C.describe({"fact": "$room.occupied", "eq": true}, facts, {"room": "room.conf_204"})
	check("describe explains with the value it saw", said == "room.conf_204.occupied is true (needs eq true)", said)
	check("describe formats time", C.describe({"fact": "time", "gte": "00:20"}, facts) == "time is 00:30 (needs gte 00:20)",
		C.describe({"fact": "time", "gte": "00:20"}, facts))
	check("shape check: unknown operator", _has(C.check_shape({"fact": "n", "approx": 3}, "x"), "unknown operator"))
	check("shape check: unknown node", _has(C.check_shape({"maybe": true}, "x"), "needs all/any/not/flag/fact"))
	check("shape check: valid nested condition is clean", C.check_shape({"all": [{"flag": "a"}, {"not": {"fact": "n", "lt": 2}}]}, "x").is_empty())


func _clock() -> void:
	var ws := WorldState.fresh(1, Content.time("00:00"))
	var c := Clock.new()
	c.setup(ws, 12.0, Content.time("04:44"))
	check("12 real seconds = 60 game seconds", c.take_real(12.0) == 60)
	var sum := 0
	for i in 10:
		sum += c.take_real(0.1)
	check("fractions carry over (10 x 0.1 s = 5 game s)", sum == 5, sum)
	check("relaxed clock runs at half speed", c.take_real(12.0, 0.5) == 30)
	c.paused = true
	check("paused clock gives nothing", c.take_real(12.0) == 0)
	c.paused = false
	Shift.begin(3, "23:58")
	Shift.advance_game(5 * 60)
	check("midnight is monotonic: 23:58 + 5 min = 00:03, later", ShiftTime.format(Shift.ws.t()) == "00:03" and Shift.ws.t() > Content.time("23:58"))
	Shift.begin(3, "04:40")
	Shift.advance_game(10 * 60)
	check("the clock STALLS at 04:44 (design_refinement 1.4)", ShiftTime.format(Shift.ws.t()) == "04:44" and Shift.fact("stalled") == true)
	check("while beat keeps running (04:50)", ShiftTime.format(int(Shift.ws.d.beat)) == "04:50")
	Shift.time_skip(20)
	check("a time skip cannot move a stalled clock", ShiftTime.format(Shift.ws.t()) == "04:44")
	Shift.advance_to("04:46")
	check("advance_to stops at the stall instead of spinning", ShiftTime.format(Shift.ws.t()) == "04:44")


func _scheduler_unit() -> void:
	var ws := WorldState.fresh(1, 100)
	var s := Scheduler.new(ws)
	s.add(300, "ev.c")
	s.add(200, "ev.b")
	s.add(200, "ev.a")
	s.add(150, "ev.beat", "beat")
	ws.d.t = 250
	ws.d.beat = 250
	var due := s.pop_due().map(func(e: Dictionary) -> String: return e.id)
	check("due entries pop in (time, id) order, t before beat", due == ["ev.a", "ev.b", "ev.beat"], str(due))
	check("later entries stay queued", s.has("ev.c") and not s.has("ev.a"))


func _events_and_effects() -> void:
	var mails: Array[String] = []
	var said: Array[String] = []
	var mail_cb := func(m: String) -> void: mails.append(m)
	var ann_cb := func(t: String) -> void: said.append(t)
	Shift.mail_received.connect(mail_cb)
	Shift.announced.connect(ann_cb)
	Shift.begin(5, "00:00")
	check("begin sets the clock", ShiftTime.format(Shift.ws.t()) == "00:00")
	check("NOW SERVING starts at the ticket number (0445)", Shift.fact("narrative.now_serving") == Content.ticket_number())
	Shift.advance_to("00:03")
	check("after_beat event fired 2 min after the start", Shift.fact("flag.beat_two") == true)
	Shift.advance_to("00:16")
	check("deliver_mail at 00:15: the mail exists, unread", Shift.fact("mail.ops_1215.read") == false and Shift.fact("mail.ops_1215.received_t") == Content.time("00:15"))
	check("and mail_received was emitted", mails == ["mail.ops_1215"], str(mails))
	Shift.perform({"verb": "enter", "args": {"room": "room.copy"}})
	Shift.perform({"verb": "enter", "args": {"room": "room.corridor_a"}})
	Shift.perform({"verb": "enter", "args": {"room": "room.copy"}})
	check("on_action with args fires once", Shift.fact("counter.copy_first") == 1, Shift.fact("counter.copy_first"))
	check("on_action without args fires every time", Shift.fact("counter.enters") == 3, Shift.fact("counter.enters"))
	check("enter updates the employee's room", Shift.fact("player.room") == "room.copy")
	Shift.perform({"verb": "move", "args": {"speed_class": "hurry"}})
	Shift.perform({"verb": "move", "args": {"speed_class": "hurry"}})
	check("WHEN is edge-triggered: hurrying twice in a row counts once", Shift.fact("counter.hurries") == 1, Shift.fact("counter.hurries"))
	Shift.perform({"verb": "move", "args": {"speed_class": "walk"}})
	Shift.perform({"verb": "move", "args": {"speed_class": "hurry"}})
	check("and again after it stopped", Shift.fact("counter.hurries") == 2, Shift.fact("counter.hurries"))
	Shift.advance_to("00:31")
	var wl := _work_log()
	check("same-time events fire in id order (a then b) at their own time", wl.slice(-2) == ["a@00:30", "b@00:30"], str(wl))
	Shift.advance_to("00:46")
	check("a schedule chain: 00:40 schedules +5 min; the later event sees 00:45", _work_log().back() == "later@00:45", str(_work_log()))
	Shift.advance_to("00:51")
	check("serve_next: NOW SERVING 0445 -> 0446", Shift.fact("narrative.now_serving") == "0446")
	check("announce reached the signal", said == ["Now serving."], str(said))
	check("room_state: Room 204 is occupied", Shift.fact("room.conf_204.occupied") == true)
	var errors: Array[String] = []
	var err_cb := func(t: String) -> void: errors.append(t)
	Shift.error_logged.connect(err_cb)
	Shift.apply_effects([{"type": "set_flag", "flag": "arm_cycle"}, {"type": "set_flag", "flag": "p"}])
	check("a WHEN cycle settles by itself (edge triggers cannot loop) without errors", errors.is_empty() and Shift.fact("fired.ev.cycle_x") >= 1, str(errors))
	Shift.apply_effects([{"type": "trigger", "event": "ev.loop"}])
	check("a self-triggering loop is stopped by the effect cap and reported", errors.any(func(t: String) -> bool: return t.contains("cascade")), str(errors))
	check("the cap let it run a bounded number of times", Shift.fact("counter.loops") > 10 and Shift.fact("counter.loops") <= Effects.MAX_PER_RUN, Shift.fact("counter.loops"))
	Shift.perform({"verb": "enter", "args": {"room": "room.archive"}})
	check("and the shift keeps working afterwards", Shift.fact("player.room") == "room.archive")
	Shift.error_logged.disconnect(err_cb)
	Shift.mail_received.disconnect(mail_cb)
	Shift.announced.disconnect(ann_cb)


func _acceptance_and_saves() -> void:
	for p in [SAVE, SAVE + ".bad", SAVE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	Shift.begin(9, "00:00")
	Shift.advance_to("00:19")
	check("ACCEPTANCE: at 00:19 the 00:20 flag is not set", Shift.fact("flag.probe") == false)
	check("save at 00:19", Shift.save(SAVE))
	Shift.advance_game(60)
	check("ACCEPTANCE: at exactly 00:20 the flag is set", ShiftTime.format(Shift.ws.t()) == "00:20" and Shift.fact("flag.probe") == true)
	check("ACCEPTANCE: visible in the inspector at 00:20", ShiftInspector.compose(Shift).contains("probe=true") and ShiftInspector.compose(Shift).contains("00:20"))
	Shift.advance_to("00:25")
	check("load the 00:19 save", Shift.load_from(SAVE) and ShiftTime.format(Shift.ws.t()) == "00:19" and Shift.fact("flag.probe") == false)
	Shift.advance_to("00:25")
	var probes := _work_log().filter(func(s: String) -> bool: return s.begins_with("probe"))
	check("ACCEPTANCE: after reloading, the event fires exactly once, at 00:20", probes == ["probe fired@00:20"] and Shift.fact("fired.ev.probe_0020") == 1, str(probes))

	Shift.perform({"verb": "move", "args": {"speed_class": "hurry"}})
	check("save mid-shift", Shift.save(SAVE))
	var a := FileAccess.get_file_as_string(SAVE)
	check("load it", Shift.load_from(SAVE))
	Shift.save(SAVE)
	var b := FileAccess.get_file_as_string(SAVE)
	check("save -> load -> save is byte-identical", a == b and a.length() > 200, "%d vs %d bytes" % [a.length(), b.length()])
	Shift.perform({"verb": "move", "args": {"speed_class": "hurry"}})
	check("edge state survives a save (still hurrying: no re-count)", Shift.fact("counter.hurries") == 1, Shift.fact("counter.hurries"))
	Shift.advance_to("00:31")
	check("pending scheduled events survive a save and fire once", _work_log().filter(func(s: String) -> bool: return s.begins_with("a@") or s.begins_with("b@")).size() == 2)

	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	f.store_string("{ this is not json")
	f.close()
	check("a corrupt save is refused", not Shift.load_from(SAVE))
	check("and kept as .bad for inspection", FileAccess.file_exists(SAVE + ".bad"))
	f = FileAccess.open(SAVE, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 99, "t": 1}))
	f.close()
	check("a save from another version is refused", not Shift.load_from(SAVE))
	check("the shift is untouched by failed loads", ShiftTime.format(Shift.ws.t()) == "00:31")
	check("a missing save reports failure", not Shift.load_from("user://no_such_save.json"))


func _determinism() -> void:
	var script := "begin 42 00:00\nadvance 00:16\ndo enter room=room.copy\ndo move speed_class=hurry\nadvance 00:46\ndo enter room=room.archive\nadvance 00:52"
	ActionScript.run(script, Shift)
	var h1: int = Shift.trace_hash
	var rolls1 := [Shift.ws.randi_range(1, 1000), Shift.ws.randi_range(1, 1000)]
	ActionScript.run(script, Shift)
	var h2: int = Shift.trace_hash
	check("DETERMINISM: the same script gives the same trace hash", h1 == h2 and h1 != 0, "%d / %d" % [h1, h2])
	var rolls2 := [Shift.ws.randi_range(1, 1000), Shift.ws.randi_range(1, 1000)]
	check("the shift RNG repeats with the seed", rolls1 == rolls2, "%s %s" % [rolls1, rolls2])
	ActionScript.run(script.replace("room=room.archive", "room=room.conf_307"), Shift)
	check("a different action gives a different hash", Shift.trace_hash != h1)
	ActionScript.run(script, Shift)
	Shift.save(SAVE)
	var next_rolls := [Shift.ws.randi_range(1, 1000)]
	Shift.load_from(SAVE)
	check("RNG state survives a save exactly", [Shift.ws.randi_range(1, 1000)] == next_rolls)


func _tools() -> void:
	var good := ActionScript.run("begin 1 00:00\nadvance 00:20\nexpect flag.probe == true\nexpect time >= 00:20\ndo enter room=room.copy\nexpect player.room == room.copy\nexpect counter.copy_first == 1", Shift)
	check("ActionScript golden script passes", good.failed == 0, "\n    ".join(good.lines))
	var bad := ActionScript.run("begin 1 00:00\nexpect flag.probe == true\nfrobnicate", Shift)
	check("ActionScript reports a failing expect and an unknown command", bad.failed == 2, "\n    ".join(bad.lines))
	check("expect explains itself", String(bad.lines[1]).contains("FAIL flag.probe is false (needs eq true)"), bad.lines[1])
	Shift.begin(1, "00:00")
	check("console: time", DevConsole.run_line("time 00:21").contains("00:21") and Shift.fact("flag.probe") == true)
	check("console: flag", DevConsole.run_line("flag tested yes").begins_with("ok") and Shift.fact("flag.tested") == "yes")
	check("console: skip", DevConsole.run_line("skip 4").contains("00:25"))
	check("console: serve", DevConsole.run_line("serve").begins_with("ok") and Shift.fact("narrative.now_serving") == "0446")
	check("console: event (by trigger)", DevConsole.run_line("event ev.chain_later").begins_with("ok") and Shift.fact("flag.later") == true)
	check("console: dump", DevConsole.run_line("dump").contains("NOW SERVING 0446"))
	check("console: bad effect is refused with the reason", DevConsole.run_line("effect explode").contains("unknown effect type"))
	var insp := ShiftInspector.compose(Shift)
	check("inspector shows clock, room, serving, flags and trace", insp.contains("00:25") and insp.contains("NOW SERVING 0446") and insp.contains("later=true") and insp.contains("EVENT ev.chain_later"), insp)


func _engines_are_refcounted() -> void:
	var bad: Array[String] = []
	for f in ["clock", "scheduler", "effects", "event_engine", "world_state", "conditions", "save_io", "shift_time"]:
		var src := FileAccess.get_file_as_string("res://src/office/core/%s.gd" % f)
		if not src.contains("extends RefCounted"):
			bad.append(f)
	check("engines are RefCounted, never Nodes (ADR-000)", bad.is_empty(), str(bad))


func _scene_wiring() -> void:
	Shift.begin(1, "00:00")
	var world: OfficeWorld = (load("res://scenes/office/greybox/office_greybox.tscn") as PackedScene).instantiate()
	world.start_seated = false          # this checks the standing spawn's room report (the seated start: office_desk)
	add_child(world)
	for i in 6:
		await get_tree().physics_frame
	check("the greybox reports the spawn room as an enter action", Shift.fact("player.room") == "room.desk_pod", Shift.fact("player.room"))
	var at_spawn := Shift.trace.filter(func(e: Dictionary) -> bool: return e.kind == "action").map(func(e: Dictionary) -> String: return "%s %s" % [e.verb, e.args.get("room", "")])
	check("spawning reports exactly one enter, no boundary bounce", at_spawn == ["enter room.desk_pod"], str(at_spawn))
	check("enter counted by the fixture event", Shift.fact("counter.enters") >= 1)
	world.player.teleport(Vector3(-1.4, 0.05, 1.5), -90.0)
	for i in 4:
		await get_tree().physics_frame
	InputRouter.sim_hold("move_forward", true)
	for i in 150:
		await get_tree().physics_frame
	InputRouter.sim_hold("move_forward", false)
	for i in 30:
		await get_tree().physics_frame
	var verbs := Shift.trace.filter(func(e: Dictionary) -> bool: return e.kind == "action").map(func(e: Dictionary) -> String:
		return "%s %s" % [e.verb, e.args.get("speed_class", "") if e.verb == "move" else e.args.get("room", "")])
	check("walking into the corridor: move walk, exit desk pod, enter corridor, move still", verbs.has("exit room.desk_pod")
		and verbs.has("enter room.corridor_a") and verbs.has("move walk") and verbs.back() == "move still", str(verbs))
	check("WorldState follows the body", Shift.fact("player.room") == "room.corridor_a" and Shift.fact("player.speed_class") == "still")
	world.queue_free()
	await get_tree().process_frame
