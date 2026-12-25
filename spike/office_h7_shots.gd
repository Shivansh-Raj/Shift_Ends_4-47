extends Node
## H7 screenshots: the statement form with a suggestion; and, standing after "He stands up.", the pod's monitors with your words.
var out := "user://office_h7_shots"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	DirAccess.make_dir_recursive_absolute(out)
	Game.is_test = true
	InputRouter.sim = true
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	var om := OfficeMain.new()
	add_child(om)
	await _f(20)
	var world := om.world()
	var p := world.player
	Shift.auto_clock = false
	var desk := p.seat.get_meta("desk") as DeskStation
	for l in ["begin 1 03:39", "do sit seat=seat.desk_0447", "advance 03:41"]:
		ActionScript.execute(l, Shift)
	desk.wake_up()
	p.set_focus(true, desk.screen_center())
	desk.ui.open_app("assignments")
	desk.ui._rebuild()
	await _f(40)
	om.statement.accept()
	await _f(20)
	get_viewport().get_texture().get_image().save_png(out + "/c0_statement_form.png")
	om.statement.accept()
	om.statement.accept()
	var t0 := Time.get_ticks_msec()
	while om.statement.stage < 4 and Time.get_ticks_msec() - t0 < 25000:
		await get_tree().process_frame
		if om.statement.stage == 3 and om.statement.text.contains("He stands up.") and not om.statement.text.contains("He sits down."):
			pass
	await _f(10)
	get_viewport().get_texture().get_image().save_png(out + "/c1_pod_monitors.png")
	var ws2 := world.node(&"obj.ws_desk2") as Node3D
	p.teleport(ws2.global_position + ws2.global_basis.z * 1.4 * Vector3(1, 0, 1) + Vector3(0, -1.0, 0), 0.0)
	await _f(4)
	p.look_at_point(ws2.global_position)
	await _f(20)
	get_viewport().get_texture().get_image().save_png(out + "/c2_monitor_close.png")
	get_tree().quit()


func _f(n: int) -> void:
	for i in n:
		await get_tree().process_frame
