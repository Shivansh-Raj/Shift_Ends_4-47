extends Node
## THE SHIFT: the tuning pass (docs/office/tuning_report.md), its seven changes checked through the engine.
##   #1 the departure approval always lands before the clocks stop (04:44)   #2 ambient beats are filler
##   #3 the Printer Strip arms at a fixed 01:50   #4 the distant Replay at most twice   #5 the sign-off round at 03:10 + the hint
##   #6 the mug points at the Kitchenette   #7 Hold Music at 02:15
## Run with tools/test.sh office_tuning.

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
	check("content validates", Content.errors.is_empty(), str(Content.errors))
	Shift.auto_clock = false
	_approval()
	_filler()
	_strip()
	_content()
	Shift.end()
	Shift.auto_clock = true
	print("\n=== OFFICE TUNING TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func request() -> Dictionary:
	return Shift.perform({"verb": "request_departure", "args": {"desk": "obj.security_desk"}})


func reply_at() -> int:
	for e: Dictionary in Shift.ws.d.scheduler:
		if String(e.id) == "ev.exit_reply":
			return int(e.at)
	return -1


func _approval() -> void:
	Shift.begin(1, "04:00")
	var v := request()
	check("#1 setup: a departure request is accepted", bool(v.get("allowed", false)), str(v))
	check("#1 at 04:00 the reply still takes ten minutes (04:10)", reply_at() == Content.time("04:10"), ShiftTime.format(reply_at()))
	Shift.begin(1, "04:38")
	request()
	check("#1 at 04:38 the reply comes by 04:43, before the stall", reply_at() == Content.time("04:43"), ShiftTime.format(reply_at()))
	Shift.advance_to("04:44")
	Shift.advance_game(30)
	check("#1 ...and the request is approved (the ending stays reachable)", Shift.ws.flag("exit.approved") == true)
	Shift.begin(1, "04:43")
	Shift.advance_to("04:44")
	Shift.advance_game(60)
	request()
	Shift.advance_game(10)
	check("#1 lodged after the clocks stopped: approved at once", Shift.ws.flag("exit.approved") == true and reply_at() == -1)


func _filler() -> void:
	Shift.begin(1, "23:00")
	var h := Shift.horror
	for id in ["beat.hum_drop", "beat.corridor_dim", "beat.pod_flicker"]:
		check("#2 %s is filler" % id, bool((h.defs.get(id, {}) as Dictionary).get("filler", false)))
	Shift.ws.d.player.room = "room.desk_pod"
	h.enabled = false                                  # nothing fires while we get there: only the choice is under test
	Shift.advance_to("23:45")
	var alone: Array = h.eligible()
	var only_filler := not alone.is_empty() and alone.all(func(id: String) -> bool: return bool((h.defs[id] as Dictionary).get("filler", false)))
	check("#2 with nothing authored eligible, a filler beat is still picked", only_filler and h._pick() in alone, str(alone))
	h.defs["beat.test_authored"] = {"id": "beat.test_authored", "weight": 1, "effects": [{"type": "set_flag", "flag": "t.x"}]}
	var picks := {}
	for i in 60:
		picks[h._pick()] = true
	h.defs.erase("beat.test_authored")
	check("#2 with an authored beat eligible, filler is never picked (60 draws)", picks.keys() == ["beat.test_authored"], str(picks.keys()))


func _strip() -> void:
	check("#3 the Printer Strip is no longer a director beat", not Content.beats.has("beat.printer_strip"))
	Shift.begin(1, "01:40")
	Shift.advance_to("01:49")
	check("#3 not armed at 01:49", Shift.ws.flag("enc.strip_armed") != true)
	Shift.advance_to("01:51")
	check("#3 armed at 01:50 by a timed event", Shift.ws.flag("enc.strip_armed") == true)


func _content() -> void:
	check("#4 the distant Replay waits 40 minutes before repeating", int(Content.beats["beat.replay_distant"].get("cooldown", 0)) == 2400)
	var m: Dictionary = Content.mail["mail.sgn_0335"]
	var t: Dictionary = Content.tasks["task.sgn_0335"]
	check("#5 the sign-off round arrives at 03:10, due 03:55 (SGN-0310)", String(m.deliver.at) == "03:10" and String(t.deadline) == "03:55" and String(t.ref) == "SGN-0310"
		and String(m.body).contains("3:55 AM"))
	check("#5 the handover mail says to lodge the departure request early", String(Content.mail["mail.hnd_0345"].body).contains("lodge your departure request with Security early"))
	var src := FileAccess.get_file_as_string("res://src/office/world/desk_station.gd")
	check("#6 the cold mug points at the Kitchenette", src.contains("Cold by now. (There is fresh in the Kitchenette.)"))
	check("#7 Hold Music rings at 02:15", String(Content.calls["call.hold_0117"].at) == "02:15")
