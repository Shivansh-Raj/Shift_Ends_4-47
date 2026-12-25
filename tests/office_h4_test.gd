extends Node
## THE SHIFT H4: microsleeps and desk changes (docs/office/horror_direction.md, condition 4: rare, fair, non-disruptive).
##   gating     only at your desk, only after 20 s without input; never while reading, on the phone, in a sequence or a
##              meeting (idle at the workstation is allowed explicitly)
##   blink      the change happens only in the dark (the sequence's effects step), and control always comes back
##   time       a lost minute only when nothing is due within ten minutes (it never costs a task)
##   desk diff  away five minutes: one change, drawn only once the desk is out of sight
##   fair       never touches the work; each change once; saved and redrawn on load
## Run with tools/test.sh office_h4.

const SAVE := "user://shift_h4test.json"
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
	check("the microsleep, its sequence and the desk diff validate", Content.errors.is_empty() and Content.beats.has("beat.microsleep") and Content.beats.has("beat.desk_diff")
		and Content.sequences.has("seq.microsleep"), str(Content.errors))
	check("an ambient beat may not take time off the clock (only the microsleep's sequence can)", not HorrorDirector.check_beat("beat.x", {"effects": [{"type": "lose_time", "secs": 60}]}, Content).is_empty())
	check("a lost 'minute' longer than three is rejected", not Effects.check_shape({"type": "lose_time", "secs": 600}, "x").is_empty())
	om = OfficeMain.new()
	add_child(om)
	Shift.auto_clock = false
	for i in 6:
		await get_tree().physics_frame
	world = om.world()
	p = world.player
	_gating()
	await _blink()
	await _desk_diff()
	await _fair()
	Shift.end()
	Shift.auto_clock = true
	print("\n=== OFFICE H4 TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func run(lines: Array) -> void:
	for l: String in lines:
		ActionScript.execute(l, Shift)


func desk() -> DeskStation:
	return world.find_child("YourDesk", true, false) as DeskStation


func eligible_sleep() -> bool:
	return Shift.horror.eligible().has("beat.microsleep")


func _gating() -> void:
	run(["begin 1 01:20", "do sit seat=seat.desk_0447"])
	check("seated at your desk at the start", String(Shift.fact("player.seat")) == "seat.desk_0447")
	Shift.idle_s = 5.0
	check("touching things (idle 5 s): no microsleep", not eligible_sleep())
	Shift.idle_s = 25.0
	check("20 s without input at your desk: a microsleep may come", eligible_sleep())
	Shift.set_busy("workstation", true)
	check("idle at the workstation (focused, not typing): the director may still pick it", Shift.horror.blocked().begins_with("busy") and Shift.horror._only_busy()
		and Shift.horror._pick(["workstation"]) in ["beat.microsleep", ""])
	var only := Shift.horror.eligible().filter(func(id: String) -> bool: return ((Shift.horror.defs[id] as Dictionary).get("allow_busy", []) as Array).has("workstation"))
	check("...and it is the only beat allowed over the workstation", only == ["beat.microsleep"], only)
	Shift.set_busy("reading", true)
	check("reading something: never", Shift.horror._pick(Shift.busy_reasons()) == "")
	Shift.set_busy("reading", false)
	Shift.set_busy("workstation", false)
	run(["do stand"])
	check("not at your desk: never", not eligible_sleep())
	Shift.idle_s = 0.0


func _blink() -> void:
	run(["begin 1 01:20"])
	var t0 := Shift.ws.t()
	var mug0 := desk().mug.position
	var edits0 := (Shift.ws.d.desk_edits as Array).size()
	Shift.horror.fire("beat.microsleep")
	Shift._flush_notes()
	await get_tree().process_frame
	check("a microsleep is a sequence: your body is held", om.sequences.active_id == "seq.microsleep" and Shift.locks > 0)
	var early_change := false                          # by the sequence's own clock (frame timing under load does not matter)
	var t_start := Time.get_ticks_msec()
	while om.sequences.active_id == "seq.microsleep" and Time.get_ticks_msec() - t_start < 5000:
		if om.sequences._t < 1.0 and (Shift.ws.d.desk_edits as Array).size() != edits0:
			early_change = true
		if (Shift.ws.d.desk_edits as Array).size() != edits0:
			break
		await get_tree().process_frame
	check("nothing changes before the eyes are closed (the sequence's 1.0 s mark)", not early_change)
	var e: Array = Shift.ws.d.desk_edits
	check("in the dark: one thing on your desk changed (via the blink)", e.size() == edits0 + 1 and String(e.back().via) == "blink", e)
	check("...and a minute and a half is gone (nothing was due within ten minutes)", Shift.ws.t() - t0 >= 90, Shift.ws.t() - t0)
	await _secs(2.5)
	check("control always comes back (no lock, the sequence over)", Shift.locks == 0 and om.sequences.active_id == "")
	run(["begin 1 01:44", "effect assign_task task=task.cal_0130"])
	var t1 := Shift.ws.t()
	var lost := Shift.desk_changes.lose(90)
	check("with a deadline within ten minutes no time is lost (it never costs a task)", not lost and Shift.ws.t() == t1 and not Shift.safe_to_lose(90))


func _secs(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(s * 1000.0):
		await get_tree().process_frame


func _desk_diff() -> void:
	run(["begin 1 00:40", "do stand", "do enter room=room.corridor_a"])
	p.teleport(Vector3(4.0, 0.05, 1.5), -90.0)                 # in the corridor, looking toward the pod (the desk in sight)
	p.look_at_point(desk().global_position + Vector3(0, 0.9, 0))
	await get_tree().process_frame
	Shift.replay.st().track.append([Shift.ws.t() - 400, -4.0, 0.05, 1.5, 0.0, "room.desk_pod"])
	check("away from the pod for five minutes: the desk diff may come", Shift.horror.eligible().has("beat.desk_diff"))
	var drawn0 := desk()._edits_drawn
	Shift.horror.fire("beat.desk_diff")
	Shift._flush_notes()
	await _secs(0.8)
	check("a change while you are away is recorded (via away)", String((Shift.ws.d.desk_edits as Array).back().via) == "away")
	check("...but not drawn while the desk is in your sight", desk()._edits_drawn == drawn0)
	p.look_at_point(Vector3(20.0, 1.5, 1.5))                   # look down the corridor
	await _secs(0.8)
	check("look away: it is there when you come back", desk()._edits_drawn == drawn0 + 1)


func _fair() -> void:
	run(["begin 1 00:30"])
	var statuses := JSON.stringify(Shift.ws.d.tasks)
	var items := JSON.stringify(Shift.ws.d.items)
	for i in DeskChanges.POOL.size() + 2:
		Shift.desk_changes.apply("away")
	check("each change happens once (six in the pool, then nothing)", (Shift.ws.d.desk_edits as Array).size() == DeskChanges.POOL.size())
	check("changes never touch the work (tasks and paper unchanged)", JSON.stringify(Shift.ws.d.tasks) == statuses and JSON.stringify(Shift.ws.d.items) == items)
	desk().sync_edits(true)
	var moved := desk().mug.position
	om.save_shift(SAVE)
	run(["begin 2 23:00"])
	desk().sync_edits(true)
	check("a new night: the desk is as it was", desk().mug.position != moved and desk()._badge_label.visible)
	Shift.load_from(SAVE)
	await get_tree().process_frame
	check("saved and loaded: every change drawn again (the mug where it was, the badge face down)", desk().mug.position.is_equal_approx(moved) and not desk()._badge_label.visible
		and desk()._edits_drawn == DeskChanges.POOL.size())
	check("the notepad, card and badge say what changed when you read them", desk()._edited("notepad_line") and desk()._edited("card_down") and desk()._edited("badge_down"))
