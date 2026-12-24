extends Node
## THE SHIFT desk and hands screenshots (Phase 5 animation review). Needs a renderer.
## godot --path . res://spike/office_desk_shots.tscn -- out=<dir>
## Drives the real game into each pose and saves <dir>/<n>_<name>.png.

var out := "user://office_desk_shots"
var om: OfficeMain
var w: OfficeWorld
var p: OfficePlayer


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	DirAccess.make_dir_recursive_absolute(out)
	Game.is_test = true
	InputRouter.sim = true
	om = OfficeMain.new()
	add_child(om)
	await _frames(20)
	w = om.world()
	p = w.player
	Shift.auto_clock = false
	var desk := p.seat.get_meta("desk") as DeskStation
	await _shot("01_seated_start")
	p.look_at_point(desk.global_transform * Vector3(0, 0.74, 0.25))
	await _shot("02_seated_looking_at_hands")
	ActionScript.execute("advance 23:01", Shift)
	await _frames(10)
	(desk.get_node("Seat") as Seat)
	desk.wake_up()
	p.set_focus(true, desk.screen_center())
	await _frames(70)
	await _shot("03_focused_mail_notification")
	for i in 3:
		p.hands.key_tap(0.2 + i * 0.1)
		await _frames(2)
	await _shot("04_focused_typing")
	p.set_focus(false)
	await _frames(40)
	p.look_at_point(desk.global_transform * Vector3(0.3, 0.9, -0.1))
	p.hands.drink(desk.mug)
	await _frames(int(0.55 * 60))
	await _shot("05_drinking")
	await _frames(70)
	p.hands.gesture("rub_eyes")
	await _frames(int(0.5 * 60))
	await _shot("06_rubbing_eyes")
	await _frames(60)
	p.stand_up()
	await _frames(50)
	ActionScript.execute("do queue_print doc=doc.timesheet version=1", Shift)
	ActionScript.execute("do print printer=obj.printer_02 doc=doc.timesheet version=1 copies=4 job_ref=TS-2300", Shift)
	p.teleport(Vector3(9.5, 0.05, 6.7), 180.0)
	p.look_at_point(Vector3(9.6, 1.0, 8.2))
	Shift.advance_game(14)
	await _frames(30)
	await _shot("07_printer_mid_job")
	Shift.advance_game(30)
	await _frames(20)
	Shift.perform({"verb": "take", "args": {"from": "rcpt.printer_02_out"}})
	p.look_at_point(Vector3(9.5, 0.9, 5.0))
	await _frames(40)
	await _shot("08_carrying_paper")
	p.inspect_paper()
	await _frames(40)
	await _shot("09_reading_the_top_sheet")
	om.hud.close_reader()
	await _frames(30)
	p.hands.reach(Vector3(9.3, 1.0, 7.6), "press")
	await _frames(8)
	await _shot("10_reaching_to_press")
	await _frames(40)
	InputRouter.sim_hold("phone", true)
	await _frames(40)
	await _shot("11_phone_up")
	InputRouter.sim_hold("phone", false)
	await _frames(20)
	# the workstation's apps at 00:46 (assignment, policy and invite delivered)
	p.teleport(desk.seat.stand_position(), 0.0)
	await _frames(3)
	p.sit_at(desk.seat, true)
	ActionScript.execute("advance 00:46", Shift)
	Shift.perform({"verb": "pin", "args": {"kind": "task", "id": "task.ops_1215"}})
	desk.wake_up()
	p.set_focus(true, desk.screen_center())
	await _frames(60)
	for a in ["assignments", "policies", "calendar"]:
		desk.ui.open_app(a)
		await _frames(8)
		await _shot("12_app_" + a)
	desk.ui.open_app("mail")
	desk.ui.open_mail = "mail.ops_1215"
	await _frames(8)
	await _shot("13_mail_open")
	p.set_focus(false)
	await _frames(30)
	p.look_at_point(desk.global_transform * Vector3(0.42, 0.6, 0.45))
	var dr := w.node(&"obj.drawer_0447") as DeskProp
	dr.primary({"player": p, "carry": p.carry})
	await _frames(40)
	await _shot("14_drawer_open")
	print("SHOTS DONE ", out)
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await _frames(3)
	var path := "%s/%s.png" % [out, name]
	get_viewport().get_texture().get_image().save_png(path)
	print("SHOT ", path)
