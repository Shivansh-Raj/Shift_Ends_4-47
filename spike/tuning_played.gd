extends Node
## Tuning pass: a PLAYED night, approximated: every 10 game minutes alternate "at the desk" (seated, idle 30 s) and "away"
## (walking Corridor A to the Copy Room / 307 / Reception: breadcrumbs), a print at 00:16 and 02:05, a lift ride at 01:25.
## Which beats fire, when, over several seeds. Also: the departure-approval timing against the 04:44 stall.

const ROOMS := ["room.corridor_a", "room.copy", "room.corridor_a", "room.archive", "room.corridor_a", "room.conf_307", "room.corridor_a", "room.reception"]


func _ready() -> void:
	Game.is_test = true
	InputRouter.sim = true
	Content.load_all()
	var out := {}
	for seed in [1, 2, 3, 4, 5, 6]:
		Shift.begin(seed, "23:00")
		Shift.auto_clock = false
		var away := false
		var step := 0
		while Shift.ws.t() < Content.time("04:40"):
			step += 1
			away = not away if step % 2 == 0 else away
			if away:
				Shift.perform({"verb": "stand", "args": {"seat": "seat.desk_0447"}})
				Shift.idle_s = 0.0
				for i in 10:
					var r: String = ROOMS[(step + i) % ROOMS.size()]
					Shift.perform({"verb": "enter", "args": {"room": r}})
					Shift.replay.note_position(Vector3(2.0 + float((step * 3 + i) % 30), 0.05, 1.5 + float(i % 2)), 0.0, r)
					Shift.advance_game(60)
			else:
				Shift.perform({"verb": "enter", "args": {"room": "room.corridor_a"}})
				Shift.perform({"verb": "enter", "args": {"room": "room.desk_pod"}})
				Shift.perform({"verb": "sit", "args": {"seat": "seat.desk_0447"}})
				Shift.idle_s = 30.0
				Shift.advance_game(600)
			if Shift.ws.t() >= Content.time("00:16") and Shift.replay.st().prints.is_empty():
				Shift.replay.note_print({"doc": "doc.q4_report", "version": "3", "copies": 5, "job_ref": "OPS-1215", "printer": "obj.printer_02"})
			if Shift.ws.t() >= Content.time("01:25") and Shift.replay.st().rides.is_empty():
				Shift.replay.note_ride("obj.lift_a", 2)
		var fired := []
		for h: Dictionary in Shift.ws.d.horror.history:
			fired.append("%s %s" % [ShiftTime.format(int(h.t)), String(h.id).replace("beat.", "")])
		out[str(seed)] = fired
		Shift.end()
	# the approval against the stall: request at 04:30 and at 04:38
	var stall := {}
	for at in ["04:30", "04:38"]:
		Shift.begin(1, at)
		Shift.auto_clock = false
		Shift.perform({"verb": "request_departure", "args": {"desk": "obj.security_desk"}})
		Shift.advance_game(3600)
		stall[at] = {"approved": Shift.ws.flag("exit.approved"), "stalled": bool(Shift.ws.d.stalled), "t": ShiftTime.format(Shift.ws.t())}
		Shift.end()
	print("==REPORT==")
	print(JSON.stringify({"played": out, "stall": stall}))
	print("==END==")
	get_tree().quit()
