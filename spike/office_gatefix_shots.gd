extends Node
## Gate-fix screenshots: the coat on the chair, the printer prompt (pre-selected reference), the carry hint.
var out := "user://office_gatefix_shots"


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
	var p := om.world().player
	Shift.auto_clock = false
	var desk := om.world().find_child("YourDesk", true, false) as DeskStation
	desk.coat.visible = true
	p.stand_up(true)
	p.teleport(desk.global_transform * Vector3(0.9, 0, 1.9), 0.0)
	await _f(4)
	p.look_at_point(desk.global_transform * Vector3(0, 0.8, 0.7))
	await _f(30)
	get_viewport().get_texture().get_image().save_png(out + "/60_coat.png")
	for l in ["begin 1 00:12", "advance 00:16", "do queue_print doc=doc.q4_report version=3"]:
		ActionScript.execute(l, Shift)
	p.teleport(Vector3(9.4, 0.05, 6.85), 0.0)
	await _f(4)
	p.look_at_point(Vector3(9.25, 1.03, 7.77))
	await _f(30)
	get_viewport().get_texture().get_image().save_png(out + "/61_printer_prompt.png")
	ActionScript.execute("do print printer=obj.printer_02 doc=doc.q4_report version=3 copies=5 job_ref=OPS-1215", Shift)
	ActionScript.execute("advance +2", Shift)
	ActionScript.execute("do take from=rcpt.printer_02_out", Shift)
	p.look_at_point(Vector3(9.0, 1.0, 4.0))
	await _f(40)
	get_viewport().get_texture().get_image().save_png(out + "/62_carry_hint.png")
	get_tree().quit()


func _f(n: int) -> void:
	for i in n:
		await get_tree().process_frame
