extends Node
## THE SHIFT work-feedback screenshots: the HUD's work lines after deliveries, and the phone's status card.
## godot --path . res://spike/office_feedback_shots.tscn -- out=<dir>

var out := "user://office_feedback_shots"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	DirAccess.make_dir_recursive_absolute(out)
	Game.is_test = true
	InputRouter.sim = true
	var om := OfficeMain.new()
	add_child(om)
	await _frames(20)
	var p := om.world().player
	Shift.auto_clock = false
	for l in ["begin 1 00:12", "advance 00:16", "do queue_print doc=doc.q4_report version=3",
			"do print printer=obj.printer_02 doc=doc.q4_report version=3 copies=5 job_ref=OPS-1215", "advance +2", "do take from=rcpt.printer_02_out",
			"advance 00:36", "do enter room=room.corridor_a"]:
		ActionScript.execute(l, Shift)
	Shift.perform({"verb": "pin", "args": {"kind": "task", "id": "task.ops_1215"}})
	p.stand_up(true)
	p.teleport(Vector3(12.35, 0.05, 1.45), 0.0)
	await _frames(4)
	p.look_at_point(Vector3(12.35, 0.9, 0.3))
	ActionScript.execute("do place to=rcpt.tray_204_ext n=4", Shift)
	await _frames(30)
	await _shot("30_delivery_received")
	ActionScript.execute("do enter room=room.archive", Shift)
	p.teleport(Vector3(19.3, 0.05, 7.6), 0.0)
	await _frames(4)
	p.look_at_point(Vector3(19.0, 0.92, 8.8))
	ActionScript.execute("do place to=rcpt.archive_tray_b n=1", Shift)
	await _frames(30)
	await _shot("31_requirements_met")
	InputRouter.sim_hold("phone", true)
	await _frames(40)
	await _shot("32_phone_card")
	InputRouter.sim_hold("phone", false)
	await _frames(20)
	ActionScript.execute("advance 01:16", Shift)
	await _frames(30)
	await _shot("33_completed")
	print("SHOTS DONE ", out)
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await _frames(3)
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
