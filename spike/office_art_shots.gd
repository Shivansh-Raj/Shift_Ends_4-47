extends Node
## THE SHIFT art review: the same seven views before and after a visual pass (desk, monitor close-up, tray with paper,
## printer mid-job, archive, conference room, corridor). godot --path . res://spike/office_art_shots.tscn -- out=<dir>

var out := "user://office_art_shots"
var om: OfficeMain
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
	var w := om.world()
	p = w.player
	Shift.auto_clock = false
	var desk := p.seat.get_meta("desk") as DeskStation
	for l in ["begin 1 00:12", "advance 00:16", "do queue_print doc=doc.q4_report version=3", "advance 00:25",
			"effect spawn_stack doc=doc.q4_report version=3 copies=4 at=rcpt.tray_204_ext",
			"effect spawn_stack doc=doc.q4_report version=3 copies=1 at=rcpt.archive_tray_b"]:
		ActionScript.execute(l, Shift)
	p.sit_at(desk.seat, true)
	await _frames(30)
	await _shot("1_desk_seated")
	p.stand_up(true)
	await _view(desk.global_transform * Vector3(-0.9, 0, -1.6), desk.global_transform * Vector3(0, 0.75, 0))
	await _shot("1b_desk_standing")
	p.sit_at(desk.seat, true)
	desk.wake_up()
	p.set_focus(true, desk.screen_center())
	await _frames(60)
	await _shot("2_monitor_keyboard_mouse")
	p.set_focus(false)
	p.stand_up(true)
	await _view(Vector3(12.35, 0.05, 1.45), Vector3(12.35, 0.9, 0.3))
	await _shot("3_tray_with_paper")
	ActionScript.execute("do print printer=obj.printer_02 doc=doc.q4_report version=3 copies=5 job_ref=OPS-1215", Shift)
	Shift.advance_game(20)
	await _view(Vector3(9.3, 0.05, 6.5), Vector3(9.5, 0.8, 8.2))
	await _shot("4_printer_mid_job")
	await _view(Vector3(19.0, 0.05, 5.0), Vector3(20.0, 0.9, 8.8))
	await _shot("5_archive")
	await _view(Vector3(16.8, 0.05, -1.0), Vector3(13.8, 0.6, -3.6))
	await _shot("6_conference_204")
	await _view(Vector3(1.0, 0.05, 1.5), Vector3(20.0, 1.3, 1.5))
	await _shot("7_corridor")
	# close-ups: alignment of paper, drawer, chair, trays
	await _view(Vector3(9.62, 0.05, 7.45), Vector3(9.67, 1.08, 8.14))
	await _shot("8_printer_output_close")
	await _view(Vector3(19.3, 0.05, 7.6), Vector3(19.0, 0.92, 8.8))
	await _shot("9_archive_trays_close")
	await _view(Vector3(-2.7, 0.05, 3.3), Vector3(-4.0, 0.55, 2.2))
	await _shot("10_assigned_chair")
	await _view(Vector3(32.9, 0.05, 2.8), Vector3(38.0, 1.2, 1.0))
	await _shot("11_conference_307")
	ActionScript.execute("effect spawn_stack doc=doc.q4_report version=3 copies=3 at=rcpt.desk_tray", Shift)
	p.sit_at(desk.seat, true)
	await _frames(5)
	p.look_at_point(desk.global_transform * Vector3(0.5, 0.74, -0.15))
	await _frames(25)
	await _shot("12_desk_tray_paper")
	var dr := om.world().node(&"obj.drawer_0447") as DeskProp
	dr.primary({"player": p, "carry": p.carry})
	await _frames(5)
	p.look_at_point(desk.global_transform * Vector3(0.42, 0.55, 0.45))
	await _frames(40)
	await _shot("13_drawer_open")
	p.stand_up(true)
	await _view(desk.global_transform * Vector3(1.25, 0, 1.1), desk.global_transform * Vector3(0.42, 0.5, 0.35))
	await _shot("14_drawer_open_side")
	await _view(Vector3(-5.3, 0.05, -1.75), Vector3(-5.5, 0.8, -3.0))
	await _shot("15_desk_3b")
	print("SHOTS DONE ", out)
	get_tree().quit()


func _view(at: Vector3, look: Vector3) -> void:
	p.teleport(at, 0.0)
	await _frames(4)
	p.look_at_point(look)
	await _frames(25)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await _frames(3)
	var path := "%s/%s.png" % [out, name]
	get_viewport().get_texture().get_image().save_png(path)
	print("SHOT ", path, " at ", p.global_position, " state ", p.state, " seat ", p.seat)
