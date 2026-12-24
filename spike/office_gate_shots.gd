extends Node
## THE SHIFT Phase 6 gate screenshots: the 204 meeting stand-ins, the TMP-0051 PA line, the 01:15 audit mail on the monitor.
## godot --path . res://spike/office_gate_shots.tscn -- out=<dir>

var out := "user://office_gate_shots"
var om: OfficeMain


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
	var p := w.player
	Shift.auto_clock = false
	var desk := p.seat.get_meta("desk") as DeskStation
	for l in ["begin 1 00:12", "advance 00:16", "do queue_print doc=doc.q4_report version=3", "advance 00:25"]:
		ActionScript.execute(l, Shift)
	p.stand_up(true)
	p.teleport(Vector3(12.55, 0.05, 0.9), 0.0)
	await _frames(5)
	p.look_at_point(Vector3(14.0, 0.9, -3.2))
	await _frames(30)
	await _shot("20_room_204_occupied")
	ActionScript.execute("advance 00:40", Shift)
	await _frames(20)
	await _shot("21_tmp_0051_announced")
	for l in ["do enter room=room.corridor_a", "do enter room=room.conf_204", "do enter room=room.corridor_a", "advance 01:16"]:
		ActionScript.execute(l, Shift)
	p.sit_at(desk.seat, true)
	var audit_id := ""
	for id: String in Shift.ws.d.mail_gen:
		if Shift.ws.d.mail_gen[id].category == "audit":
			audit_id = id
	desk.wake_up()
	desk.ui.open_mail = audit_id
	desk.ui.app = "mail"
	desk.ui._rebuild()
	p.set_focus(true, desk.screen_center())
	await _frames(70)
	await _shot("22_audit_mail")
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
