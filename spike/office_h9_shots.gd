extends Node
## H9 screenshots: the lobby after the door turns you back for good (the clock: IN · 23:00), and the closing card.
var out := "user://office_h9_shots"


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
	ActionScript.execute("begin 1 04:31", Shift)
	for id: String in Shift.ws.d.tasks.keys():
		Shift.apply_effects([{"type": "cancel_task", "task": id}])
	Shift.apply_effects([{"type": "set_flag", "flag": "exit.requested"}, {"type": "set_flag", "flag": "hnd.filed"}, {"type": "set_flag", "flag": "stm.filed"}, {"type": "set_flag", "flag": "exit.approved"}])
	p.stand_up(true)
	for l in ["do enter room=room.corridor_a", "do enter room=room.reception", "do punch_out clock=obj.time_clock"]:
		ActionScript.execute(l, Shift)
	Shift.note_read("doc.q4_report")
	Shift.note_read("doc.handover_notes")
	Shift.perform({"verb": "leave", "args": {"door": "obj.revolving_door"}})
	await _f(420)
	var tc := om.world().node(&"obj.time_clock") as Node3D
	p.look_at_point(tc.global_position)
	await _f(30)
	get_viewport().get_texture().get_image().save_png(out + "/d0_lobby_after.png")
	for i in Ending.PUSHES:
		Shift.perform({"verb": "leave", "args": {"door": "obj.revolving_door"}})
	await _f(600)
	get_viewport().get_texture().get_image().save_png(out + "/d1_ending_card.png")
	get_tree().quit()


func _f(n: int) -> void:
	for i in n:
		await get_tree().process_frame
