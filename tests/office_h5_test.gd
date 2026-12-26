extends Node
## THE SHIFT H5: encounters, chosen for quality (docs/office/horror_direction.md), through the real OfficeMain.
##   Hold Music     a quiet call: on hold, then the line opens onto your room and your lamp clicks off (missed: a voicemail)
##   Coat Pile      make a coffee with your back to the heap: it sits up, speaks, lies down; later your coat is on the chair
##   Printer Strip  once: your next print brings a sheet of frames of your own walk; its last frame scans you
##   The lift       stay in the overloaded car: the doors close, the light dims, breathing until you arrive
##   Lights Out     a throwaway prototype (only with -- --lightsout): sensors, a light that goes to the most recent light
## Each: its trigger, its fallout, and nothing lingering (no lock, no task touched).
## Run with tools/test.sh office_h5.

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
	check("the encounters' content validates", Content.errors.is_empty() and Content.calls.has("call.hold_0117") and Content.events.has("ev.strip_arm")
		and Content.sequences.has("seq.lights_out_caught"), str(Content.errors))
	om = OfficeMain.new()
	add_child(om)
	Shift.auto_clock = false
	for i in 6:
		await get_tree().physics_frame
	world = om.world()
	p = world.player
	check("Lights Out is not part of the night unless launched with -- --lightsout", om.lights_out == null)
	await _hold_music()
	await _coat_pile()
	await _printer_strip()
	await _lift()
	await _lights_out()
	Shift.end()
	Shift.auto_clock = true
	print("\n=== OFFICE H5 TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func run(lines: Array) -> void:
	for l: String in lines:
		ActionScript.execute(l, Shift)


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func secs(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(s * 1000.0):
		await get_tree().process_frame


func desk() -> DeskStation:
	return world.find_child("YourDesk", true, false) as DeskStation


func _hold_music() -> void:
	run(["begin 1 02:14", "advance 02:16"])
	check("HOLD MUSIC: at 2:15 the phone rings, quietly (no notification: horror never uses the work channel)", Shift.calls.ringing() == "call.hold_0117"
		and not (Shift.ws.d.notifications as Array).any(func(n: Dictionary) -> bool: return String(n.title) == "DESK PHONE" and String(n.body).contains("Facilities ·")))
	var ph := desk().phone
	ph.primary(p.interactor.ctx())
	await frames(2)
	check("answered: 'Please hold', on hold (the music plays)", om.hud.reader.visible and om.hud.reader_text.text.contains("ON HOLD") and ph._hold != null and ph._hold.playing)
	check("...no assignment, no call note (it is not work)", not Shift.ws.d.tasks.has("task.msg_0320") and not Shift.mail.inbox().any(func(id: String) -> bool: return String(Shift.mail.current(id).get("subject", "")).begins_with("Call note")))
	Shift.advance_game(50)
	await frames(3)
	check("then 'Connecting you now.': your room on the line, “Turn the lamp off.”", om.hud.reader_text.text.contains("Connecting you now") and om.hud.reader_text.text.contains("Turn the lamp off") and not ph._hold.playing)
	check("...and your desk lamp clicks off by itself", Shift.desk_changes.has("lamp_off") and not desk()._lamp_on and desk().lamp.light_energy == 0.0)
	om.hud.close_reader()
	run(["begin 1 02:14", "advance 02:19"])
	check("missed: a voicemail of hold music and breathing (and the lamp stays on)", Shift.mail.inbox().any(func(id: String) -> bool: return String(Shift.mail.current(id).get("body", "")).contains("Forty seconds of hold music"))
		and not Shift.desk_changes.has("lamp_off"))


func _coat_pile() -> void:
	run(["begin 1 01:20", "do stand", "do enter room=room.corridor_a", "do enter room=room.kitchenette"])
	var pile := world.find_child("CoatPile", true, false) as CoatPile
	Shift.perform({"verb": "make_coffee", "args": {}})
	check("COAT PILE: before 1:30 a coffee is just a coffee", not Shift.ws.flag("enc.coat_pile") and not pile.awake())
	run(["advance 01:35"])
	var machine := world.node(&"obj.coffee_machine") as CoffeeMachine
	machine.primary(p.interactor.ctx())
	check("the machine pours (you wait, facing it)", machine.brewing() and String(machine.prompt({}).get("info", "")) == "Pouring…")
	var tb := Time.get_ticks_msec()
	while str(Shift.ws.flag("enc.coat_pile")) == "false" and Time.get_ticks_msec() - tb < 15000:
		await get_tree().process_frame
	check("the coats are coats (no figure under them: playtest 2026-12-26)", pile.find_children("*", "Attendee", true, false).is_empty() and pile.coats.size() == 3)
	var turned := 0.0
	var moving := false
	var tt := Time.get_ticks_msec()
	while Time.get_ticks_msec() - tt < 1400:        # (real time: how far it swivels, however slow the frames)
		turned = maxf(turned, absf(pile.rotation.y - pile._yaw))
		moving = moving or pile.awake()
		await get_tree().process_frame
	check("the brew clicks: the chair creaks round toward you, coats and all", str(Shift.ws.flag("enc.coat_pile")) != "false" and moving and turned > 0.3, turned)
	var tv := Time.get_ticks_msec()
	while om.hud.pa_label.text != "“Is it five already?”" and Time.get_ticks_msec() - tv < 2000:
		await get_tree().process_frame
	check("...“Is it five already?” (a voice under the coats, not the PA)", om.hud.pa_label.text == "“Is it five already?”", om.hud.pa_label.text)
	var tr := Time.get_ticks_msec()
	while pile.awake() and Time.get_ticks_msec() - tr < 9000:
		await get_tree().process_frame
	check("...and turns back to the wall", not pile.awake() and absf(pile.rotation.y - pile._yaw) < 0.01)
	check("the coats are still there while you stay", pile.coats.all(func(c: Node3D) -> bool: return c.visible) and not pile.your_coat.visible)
	run(["do enter room=room.corridor_a"])
	await frames(2)
	check("leave and come back: the coats are gone, and your coat is on the chair", not pile.coats.any(func(c: Node3D) -> bool: return c.visible) and pile.your_coat.visible and Shift.ws.flag("enc.coat_gone"))
	run(["do enter room=room.kitchenette"])
	Shift.perform({"verb": "make_coffee", "args": {}})
	check("once only (another coffee: nothing)", not pile.awake())


func _printer_strip() -> void:
	run(["begin 1 01:49", "do stand"])
	check("PRINTER STRIP: not armed before 1:50", Shift.ws.flag("enc.strip_armed") != true)
	run(["advance +1"])
	for i in 8:
		Shift.replay.st().track.append([Shift.ws.t() - 600 + i * 60, 2.0 + i, 0.05, 1.5, 0.0, "room.corridor_a"])
	check("PRINTER STRIP: armed at 1:50 by a timed event (silently)", Shift.ws.flag("enc.strip_armed") == true)
	run(["do queue_print doc=doc.q4_report version=3", "do enter room=room.corridor_a", "do enter room=room.copy",
		"do print printer=obj.printer_02 doc=doc.q4_report version=3 copies=2 job_ref=OPS-1215", "advance +1"])
	var out := Shift.items.at_place("rcpt.printer_02_out")
	var strip: Array = out.filter(func(s: Dictionary) -> bool: return s.doc == "doc.print_strip")
	check("your next print brings a warm continuous sheet with it", strip.size() == 1 and bool(strip[0].content.strip))
	check("...under your copies (you take yours first)", Shift.items.at_place("rcpt.printer_02_out").back().doc == "doc.q4_report")
	var text: Array = strip[0].content.text if not strip.is_empty() else []
	check("...frames of your own walk (with your times), the last from inside the output slot", text.size() >= 3 and String(text[0].body).contains("Corridor A")
		and String(text.back().body).contains("from inside the output slot") and String(text.back().body).contains("Reading this"))
	check("...it counts for nothing (OPS-1215 sees only your two copies)", int(Shift.printing.printed_under("OPS-1215", "doc.q4_report", "3").match) == 2 and Shift.items.check_conservation().ok)
	run(["do take from=rcpt.printer_02_out", "do place to=rcpt.shredder n=2", "do take from=rcpt.printer_02_out"])   # yours first, then the strip
	await frames(2)
	check("...you pick it up (it is on top of your copies)", Shift.items.get_stack(Shift.items.held()).get("doc", "") == "doc.print_strip")
	p.inspect_paper()
	await frames(1)
	for i in text.size() + 1:
		om.hud.turn_page(1)
	await frames(2)
	var pr: Printer = world.find_children("*", "Printer", true, false).filter(func(n: Printer) -> bool: return n.object_id == &"obj.printer_02").front()
	check("reaching the last frame: the scan light passes over your view; the printer says SCANNING", om.hud._scanned and pr.display.text == "SCANNING" and Shift.ws.flag("enc.strip_seen"))
	om.hud.close_reader()
	run(["do place to=rcpt.shredder n=1", "do enter room=room.copy", "do queue_print doc=doc.q4_report version=3", "do print printer=obj.printer_02 doc=doc.q4_report version=3 copies=1 job_ref=OPS-1215", "advance +1"])
	check("once only (the next print is just paper)", Shift.items.at_place("rcpt.printer_02_out").filter(func(s: Dictionary) -> bool: return s.doc == "doc.print_strip").is_empty())


func _lift() -> void:
	run(["begin 1 02:10", "do enter room=room.lobby_1", "do take_item item=item.access_card"])
	var lift: Elevator = world.find_children("*", "Elevator", true, false).filter(func(n: Elevator) -> bool: return n.object_id == &"obj.lift_a").front()
	lift._place_car(0)
	lift.floor_i = 0
	lift.state = "open"
	p.teleport(lift.car.global_position + Vector3(0, 0.1, 0), 0.0)
	await get_tree().physics_frame
	lift.overload = 0.001
	var t0 := Time.get_ticks_msec()
	while not lift.crowded and Time.get_ticks_msec() - t0 < 20000:
		await get_tree().physics_frame
	check("THE LIFT: stay in the overloaded car and the doors finally close; the light drops; breathing", lift.crowded and lift.overload <= 0.0 and lift.state in ["closing", "idle"]
		and lift._breath != null and lift._breath.playing)
	check("...the panel works again (no overload): you can ride", not String(lift._panel_prompt({}).get("info", "")).begins_with("OVERLOAD"))
	lift._arrive()
	check("...and it is over when you arrive", not lift.crowded and not lift._breath.playing)


func _lights_out() -> void:
	run(["begin 1 03:01", "do take_item item=item.access_card", "do enter room=room.lobby_2", "do enter room=room.corridor_b"])
	p.teleport(world.rooms[&"room.corridor_b"].global_position + Vector3(-6.0, 0.05, 0.0), 90.0)
	await frames(3)
	var lo := LightsOut.new()
	lo.world = world
	add_child(lo)
	run(["do queue_print doc=doc.q4_report version=3"])
	Shift.items.create("doc.q4_report", "3", 1, "", Shift.docs.content_of("doc.q4_report", "3"), {"kind": "held"})
	lo.start()
	await frames(3)
	var dark := lo.rooms().all(func(r: Room) -> bool: return r.sensor_mode and r.lights.all(func(l: OmniLight3D) -> bool: return not l.visible) or String(r.room_id) == lo.presence_room)
	check("LIGHTS OUT (prototype): Floor 2 on sensors, every room dark (but where it is)", lo.active and dark)
	check("...it starts far from you", lo.presence_room != String(Shift.ws.d.player.room))
	var pres0 := lo.presence
	await secs(1.5)
	check("standing still: nothing lights for you, and it does not come for you (it goes to light, not to you)", not world.rooms[&"room.corridor_b"].sensor_lit or lo.presence_room == "room.corridor_b"
		and lo.presence.distance_to(pres0) < 0.1)
	lo._lit("room.corridor_b", LightsOut.SENSOR_SECS)
	lo._last_lit = "room.corridor_b"
	var tl := Time.get_ticks_msec()                 # (real time: under a loaded machine the presence re-targets later)
	while lo.target_room != "room.corridor_b" and Time.get_ticks_msec() - tl < 4000:
		await get_tree().process_frame
	check("move: your corridor lights (and it turns toward the most recent light)", world.rooms[&"room.corridor_b"].sensor_lit and lo.target_room == "room.corridor_b")
	lo.presence = p.global_position + Vector3(1.0, 0, 0)
	lo.presence_room = "room.corridor_b"
	lo._moved_t = lo._t
	var t_before := Shift.ws.t()
	lo._process(0.016)
	await secs(0.3)
	check("caught moving in its light: black, and you wake at your desk a quarter of an hour later", not lo.active and Shift.ws.t() - t_before >= 900 and int(Shift.ws.counter("lights_out_caught")) == 1,
		[lo.active, Shift.ws.t() - t_before, om.sequences.active_id, Shift.ws.counter("lights_out_caught")])
	check("...what you carried is in your desk tray (not lost), and the night records it", Shift.items.held() == "" and Shift.items.at_place("rcpt.desk_tray").any(func(s: Dictionary) -> bool: return s.doc == "doc.q4_report")
		and int(Shift.ws.counter("lights_out_caught")) == 1)
	check("...the floor is off sensors again", lo.rooms().all(func(r: Room) -> bool: return not r.sensor_mode))
	await secs(4.0)
	check("control always comes back (no lock)", Shift.locks == 0 and om.sequences.active_id == "")
	lo.queue_free()
