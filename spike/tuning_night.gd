extends Node
## Tuning pass (analysis only): the night's timeline from content + an untouched night through the real engine.
## Prints a JSON report to stdout (between ==REPORT== markers).

func _ready() -> void:
	Game.is_test = true
	InputRouter.sim = true
	Content.load_all()
	var rep := {"tasks": [], "calls": [], "meetings": [], "beats_def": [], "events": [], "fired": [], "mails": []}
	var assign_at := {}
	for id: String in Content.mail:
		var m: Dictionary = Content.mail[id]
		var at := String((m.get("deliver", {}) as Dictionary).get("at", ""))
		rep.mails.append({"id": id, "at": at, "subject": String(m.get("subject", ""))})
		for e: Dictionary in m.get("effects_on_receive", []):
			if String(e.get("type", "")) == "assign_task":
				assign_at[String(e.task)] = at
	for id: String in Content.calls:
		var c: Dictionary = Content.calls[id]
		rep.calls.append({"id": id, "at": String(c.at), "quiet": bool(c.get("quiet", false))})
		for e: Dictionary in c.get("effects", []):
			if String(e.get("type", "")) == "assign_task":
				assign_at[String(e.task)] = String(c.at)
	for id: String in Content.tasks:
		var t: Dictionary = Content.tasks[id]
		rep.tasks.append({"id": id, "ref": String(t.get("ref", "")), "assigned": String(assign_at.get(id, "?")), "deadline": String(t.get("deadline", "")),
			"audit": String(t.get("audit_at", "")), "settle": String(t.get("settle", "")), "objectives": (t.get("objectives", []) as Array).size()})
	for id: String in Content.meetings:
		var mt: Dictionary = Content.meetings[id]
		rep.meetings.append({"id": id, "start": String(mt.calendar.start), "end": String(mt.calendar.end), "track": bool(mt.calendar.get("track", true)), "play": mt.has("play")})
	for id: String in Content.beats:
		var b: Dictionary = Content.beats[id]
		rep.beats_def.append({"id": id, "from": String(b.get("from", "")), "until": String(b.get("until", "")), "cooldown": int(b.get("cooldown", 1800)), "group": String(b.get("group", "")), "once": bool(b.get("once", false))})
	for id: String in Content.events:
		var ev: Dictionary = Content.events[id]
		rep.events.append({"id": id, "trigger": ev.get("trigger", {})})
	# untouched night through the engine (player at the desk pod, idle; three seeds)
	for seed in [1, 2, 3]:
		Shift.begin(seed, "23:00")
		Shift.auto_clock = false
		Shift.idle_s = 0.0
		Shift.advance_to("04:44")
		var fired := []
		for h: Dictionary in Shift.ws.d.horror.history:
			fired.append({"id": String(h.id), "t": ShiftTime.format(int(h.t))})
		rep.fired.append({"seed": seed, "beats": fired})
		Shift.end()
	# the same night with the player idle at the desk (microsleeps) and away (desk diff): seed 1
	Shift.begin(1, "23:00")
	Shift.auto_clock = false
	Shift.idle_s = 30.0
	Shift.advance_to("04:44")
	var idle := []
	for h: Dictionary in Shift.ws.d.horror.history:
		idle.append({"id": String(h.id), "t": ShiftTime.format(int(h.t))})
	rep["fired_idle_desk"] = idle
	Shift.end()
	print("==REPORT==")
	print(JSON.stringify(rep))
	print("==END==")
	get_tree().quit()
