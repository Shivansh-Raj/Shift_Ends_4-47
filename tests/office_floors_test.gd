extends Node
## THE SHIFT expansion: two floors and the lifts (docs/office/expansion_floors.md), through the real OfficeMain and real
## physics: call, doors, enter, ride (refused without the access card: FAC-031), the car carrying you and your papers,
## arrival on Floor 2, rooms and floor facts, a policy issued while upstairs, the cross-floor assignment HR-0120 with
## SEC-014 (confidential paper in the passenger lift = violation; the service lift = none), ELV-002 hours, save/load on
## Floor 2, the doorway never closing on you, and the anomalies (rare, once, deterministic).
## Run with tools/test.sh office_floors.

const SAVE := "user://shift_floorstest.json"
var failed := 0
var results: Array[String] = []
var om: OfficeMain
var world: OfficeWorld
var player: OfficePlayer
var lift_a: Elevator
var lift_s: Elevator


func check(name: String, ok: bool, detail: Variant = "") -> void:
	results.append(("PASS  " if ok else "FAIL  ") + name + ("  " + str(detail) if str(detail) != "" else ""))
	if not ok:
		failed += 1


func _ready() -> void:
	Game.is_test = true
	InputRouter.sim = true
	Content.load_all()
	om = OfficeMain.new()
	add_child(om)
	Shift.auto_clock = false
	await step(6)
	world = om.world()
	player = world.player
	lift_a = world.find_child("LiftA", true, false) as Elevator
	lift_s = world.find_child("LiftS", true, false) as Elevator
	check("two lifts in the building (passenger A, service S)", lift_a != null and lift_s != null)
	check("the rooms know their floors", Shift.fact("room.hr.floor") == 2 and Shift.fact("room.copy.floor") == 1)
	await _ride_up()
	await _upstairs()
	await _down_with_confidential()
	_finish_task()
	await _hours_and_service()
	await _doorway()
	_anomalies()
	Shift.end()
	Shift.auto_clock = true
	print("\n=== OFFICE FLOORS TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func step(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func run(lines: Array) -> void:
	for l: String in lines:
		ActionScript.execute(l, Shift)


func put(p: Vector3, yaw := 0.0) -> void:
	player.teleport(p, yaw)
	await step(4)


func until(l: Elevator, st: String, max_frames := 900) -> bool:
	for i in max_frames:
		if l.state == st:
			return true
		await get_tree().physics_frame
	return false


func _ride_up() -> void:
	run(["begin 1 01:15", "advance 01:21", "do queue_print doc=doc.attendance_query version=1", "do enter room=room.corridor_a", "do enter room=room.copy",
		"do print printer=obj.printer_02 doc=doc.attendance_query version=1 copies=1 job_ref=HR-0120", "advance +2", "do take from=rcpt.printer_02_out"])
	check("HR-0120 arrived by mail at 01:20, and the summary waits on the Records counter (Floor 2)",
		Shift.ws.d.tasks.has("task.hr_0120") and Shift.items.copies_at("rcpt.records_desk") == 1)
	var held := Shift.items.held()
	var held_content: Dictionary = Shift.items.get_stack(held).duplicate(true)
	player.stand_up(true)
	await put(Vector3(7.7, 0.05, -2.6), 180.0)
	check("in the lift lobby (Floor 1)", world.current_room == &"room.lobby_1" and Shift.fact("player.floor") == 1, world.current_room)
	lift_a.calls[0].primary({"player": player, "carry": player.carry})
	check("CALL: an action (call_lift), the button lights", Shift.trace.any(func(e: Dictionary) -> bool: return e.kind == "action" and e.verb == "call_lift"))
	check("...the car is here: the doors open", await until(lift_a, "open") and lift_a.doors >= 1.0)
	check("...landing and car doors both slid apart", absf(lift_a.landing_doors[0][1].position.x) > 0.4 and absf(lift_a.car_doors[1].position.x) > 0.4)
	await put(Vector3(7.7, 0.05, -4.83), 0.0)
	check("ENTER: standing in the car", lift_a.player_inside())
	lift_a.selected = 1
	lift_a.panel.primary({"player": player, "carry": player.carry})
	var refused: Dictionary = Shift.trace.filter(func(e: Dictionary) -> bool: return e.kind == "action" and e.verb == "ride").back()
	check("FAC-031: no access card -> the panel refuses (a lock), the car stays", not bool(refused.allowed) and lift_a.state != "moving" and int(Shift.lift("obj.lift_a").floor) == 1, refused)
	check("...and says why (the policy's words)", Shift.last_verdict.get("verdict", {}).get("refused_text", "").contains("access card") or String(refused.refused) == "policy")
	Shift.perform({"verb": "take_item", "args": {"item": "item.access_card"}})
	lift_a.panel.primary({"player": player, "carry": player.carry})
	check("with the card: the ride is allowed and registered at once (the car is going to 2)", int(Shift.lift("obj.lift_a").floor) == 2 and lift_a.target_i == 1)
	check("...the doors close first", await until(lift_a, "moving"))
	var y0 := player.global_position.y
	await step(120)
	check("TRAVEL: the car really moves and carries you (no teleport)", lift_a.car.position.y > 0.3 and player.global_position.y > y0 + 0.3, [lift_a.car.position.y, player.global_position.y])
	check("...arrives at Floor 2, and the doors open", await until(lift_a, "open") and absf(lift_a.car.position.y - 4.0) < 0.01)
	check("...you are on Floor 2 with it", absf(player.global_position.y - 4.0) < 0.2 and lift_a.player_inside(), player.global_position)
	check("...the indicator says 2", lift_a.car_ind.text == "2" and lift_a.landing_ind[1].text == "2")
	var held2 := Shift.items.held()
	check("PAPERS survive the ride: the same stack in hand, the same frozen content", held2 == held and JSON.stringify(Shift.items.get_stack(held2)) == JSON.stringify(held_content))
	await put(Vector3(8.5, 4.05, -1.4), 0.0)
	check("EXIT: into the Floor 2 lobby (player.floor = 2)", world.current_room == &"room.lobby_2" and Shift.fact("player.floor") == 2, world.current_room)
	check("the task did not notice the ride: still active, the print counted", Shift.ws.d.tasks["task.hr_0120"].status == "active" and Shift.task_status("task.hr_0120").lines[0].ok)


func _upstairs() -> void:
	Shift.apply_effects([{"type": "issue_policy", "policy": "pol.0117"}])
	check("a policy issued while you are on Floor 2 takes effect like anywhere", Shift.fact("pol.0117.state") == "active")
	run(["do enter room=room.corridor_b", "do enter room=room.hr", "do place to=rcpt.hr_intake n=1"])
	var s := Shift.task_status("task.hr_0120")
	check("CROSS-FLOOR delivery: HR's intake tray counts it (Human Resources 1/1)", (s.lines as Array).any(func(l: Dictionary) -> bool: return String(l.text) == "Human Resources: 1/1" and l.ok), TaskStatus.card(s))
	om.save_shift(SAVE)
	var pos := player.global_position
	player.teleport(Vector3(-4, 0.05, 2.6), 0.0)
	Shift.load_from(SAVE)
	await step(4)
	player.teleport(pos, 0.0)
	await step(4)
	check("SAVE/LOAD on Floor 2: the lift is still at 2, the task and the delivery are back", int(Shift.lift("obj.lift_a").floor) == 2 and lift_a.floor_i == 1
		and Shift.items.copies_at("rcpt.hr_intake") == 1 and Shift.ws.d.tasks["task.hr_0120"].status == "active")
	run(["do enter room=room.corridor_b", "do enter room=room.records", "do take from=rcpt.records_desk"])
	check("the confidential summary in hand (Records, Floor 2)", Shift.items.held() != "" and String(Shift.items.get_stack(Shift.items.held()).doc) == "doc.personnel_summary")


func _down_with_confidential() -> void:
	await put(Vector3(8.5, 4.05, -1.4), 180.0)
	lift_a.calls[1].primary({"player": player, "carry": player.carry})
	await until(lift_a, "open")
	await put(Vector3(7.7, 4.05, -4.83), 0.0)
	var n0 := (Shift.ws.d.ledgers.compliance as Array).size()
	lift_a.selected = 0
	lift_a.panel.primary({"player": player, "carry": player.carry})
	check("SEC-014: confidential paper in the PASSENGER lift -> allowed, but a violation is recorded",
		(Shift.ws.d.ledgers.compliance as Array).size() == n0 + 1 and (Shift.ws.d.ledgers.compliance as Array).back().ref == "SEC-014")
	check("...against HR-0120 (it concerned that assignment's document)", ((Shift.ws.d.ledgers.compliance as Array).back().tasks as Array).has("task.hr_0120"))
	await until(lift_a, "moving")
	check("RETURN: back down to Floor 1", await until(lift_a, "open") and absf(player.global_position.y) < 0.2, player.global_position)


func _finish_task() -> void:
	run(["do enter room=room.lobby_1", "do enter room=room.corridor_a", "do enter room=room.desk_pod", "do place to=rcpt.desk_tray n=1"])
	check("the summary filed at the desk: HR-0120 REQUIREMENTS MET", Shift.task_status("task.hr_0120").code == "requirements_met", Shift.task_status("task.hr_0120").code)
	run(["advance 02:01"])
	check("...and at its audit (02:00): COMPLETED; the SEC-014 finding stays on its record", Shift.task_status("task.hr_0120").code == "completed"
		and TaskStatus.card(Shift.task_status("task.hr_0120")).contains("SEC-014"))


func _hours_and_service() -> void:
	run(["begin 2 03:05"])
	await step(4)
	Shift.perform({"verb": "take_item", "args": {"item": "item.access_card"}})
	await put(Vector3(7.7, 0.05, -2.6), 180.0)
	lift_a.calls[0].primary({"player": player, "carry": player.carry})
	await until(lift_a, "open")
	await put(Vector3(7.7, 0.05, -4.83), 0.0)
	lift_a.selected = 1
	lift_a.panel.primary({"player": player, "carry": player.carry})
	check("ELV-002: after 03:00 the passenger lift refuses staff (even with the card)", int(Shift.lift("obj.lift_a").floor) == 1 and lift_a.state != "moving")
	await put(Vector3(9.13, 0.05, -2.6), 180.0)
	lift_s.calls[0].primary({"player": player, "carry": player.carry})
	await until(lift_s, "open")
	await put(Vector3(9.13, 0.05, -4.83), 0.0)
	run(["effect spawn_stack doc=doc.personnel_summary version=1 copies=1 at=rcpt.desk_tray"])
	var n0 := (Shift.ws.d.ledgers.compliance as Array).size()
	lift_s.selected = 1
	lift_s.panel.primary({"player": player, "carry": player.carry})
	check("...the SERVICE lift goes (no violation: nothing confidential, and it is the right lift anyway)", int(Shift.lift("obj.lift_s").floor) == 2
		and (Shift.ws.d.ledgers.compliance as Array).size() == n0)
	await until(lift_s, "open")
	check("...and arrives at Floor 2", absf(player.global_position.y - 4.0) < 0.2)


func _doorway() -> void:
	await put(Vector3(9.13, 4.05, -4.83 + 0.85), 0.0)            # standing in the doorway
	lift_s.state = "open"
	lift_s._open_t = 10.0
	await step(90)
	check("DOORS never close on you: standing in the doorway keeps them open", lift_s.doors > 0.9 and lift_s.state in ["open", "opening"], [lift_s.state, lift_s.doors])
	await put(Vector3(8.5, 4.05, -1.0), 0.0)
	await step(150)
	check("...step away and they close", lift_s.doors < 0.05, lift_s.doors)


func _anomalies() -> void:
	run(["begin 3 01:00"])
	var seen := []
	for i in 12:
		Shift.lift("obj.lift_s").rides = i + 1
		var an := Shift.lift_anomaly("obj.lift_s")
		if not an.is_empty():
			seen.append(String(an.id))
	check("ANOMALIES: rare and once each (never repeated in a shift)", seen.size() <= 2 and seen.size() == seen.duplicate().filter(func(x: String) -> bool: return seen.count(x) == 1).size(), seen)
	check("...logged in the trace, and nothing else changed", Shift.trace.filter(func(e: Dictionary) -> bool: return e.kind == "anomaly").size() == seen.size()
		and (Shift.ws.d.ledgers.compliance as Array).is_empty())
	run(["begin 3 01:00"])
	var again := []
	for i in 12:
		Shift.lift("obj.lift_s").rides = i + 1
		var an := Shift.lift_anomaly("obj.lift_s")
		if not an.is_empty():
			again.append(String(an.id))
	check("...deterministic (the same seed, the same anomalies)", again == seen, [seen, again])
