extends Node
## T2 screenshots: a workstation (logged in / locked), the fire panel, a room switched dark, 307 laid out with the projector on.
var out := "user://office_t2_shots"
var p: OfficePlayer
var world: OfficeWorld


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
	world = om.world()
	p = world.player
	Shift.auto_clock = false
	p.stand_up(true)
	for l in ["begin 1 23:29", "advance 23:31", "do read_mail mail=mail.att_2330"]:
		ActionScript.execute(l, Shift)
	await _shot(&"obj.ws_desk2", 1.3, "70_ws_present.png")
	await _shot(&"obj.ws_desk3b", 1.3, "71_ws_locked.png")
	await _shot(&"obj.fire_panel", 1.4, "72_fire_panel.png")
	await _shot(&"obj.sw_copy_lights", 2.6, "73_copy_lit.png")
	(world.node(&"obj.sw_copy_lights") as Switch).primary(p.interactor.ctx())
	await _shot(&"obj.sw_copy_lights", 2.6, "74_copy_dark.png")
	for l in ["begin 1 01:59", "advance 02:01", "do queue_print doc=doc.agenda_review version=1", "do enter room=room.corridor_a", "do enter room=room.copy",
			"do print printer=obj.printer_02 doc=doc.agenda_review version=1 copies=7 job_ref=FAC-0200", "advance +3", "do take from=rcpt.printer_02_out",
			"do enter room=room.corridor_a", "do enter room=room.conf_307", "do switch room=room.conf_307 key=projector on=true"]:
		ActionScript.execute(l, Shift)
	for i in range(1, 8):
		ActionScript.execute("do place to=rcpt.307_seat_%d n=1" % i, Shift)
	var r := world.node(&"room.conf_307") as Node3D
	p.teleport(r.global_position + Vector3(-3.0, 0.05, 0.0), 0.0)
	await _f(4)
	p.look_at_point(r.global_position + Vector3(3.8, 1.2, 0.0))
	await _f(40)
	get_viewport().get_texture().get_image().save_png(out + "/75_conf307.png")
	get_tree().quit()


func _shot(id: StringName, d: float, file: String) -> void:
	var n := world.node(id) as Node3D
	var gp := n.global_position
	var fwd := n.global_basis.z.normalized()
	p.teleport(Vector3(gp.x + fwd.x * d, 0.05, gp.z + fwd.z * d), 0.0)
	await _f(4)
	p.look_at_point(gp)
	await _f(30)
	get_viewport().get_texture().get_image().save_png(out + "/" + file)


func _f(n: int) -> void:
	for i in n:
		await get_tree().process_frame
