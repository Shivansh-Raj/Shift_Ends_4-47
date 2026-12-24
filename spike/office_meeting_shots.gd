extends Node
## THE SHIFT meeting attendees in the real build: the six at the table, faces, a normal moment, the coordinated head-turn,
## seen through the glass from the corridor, and walking in. godot --path . res://spike/office_meeting_shots.tscn -- out=<dir>

var out := "user://office_meeting_shots"
var p: OfficePlayer


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	DirAccess.make_dir_recursive_absolute(out)
	Game.is_test = true
	InputRouter.sim = true
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)   # an occluded window stops rendering on macOS
	var om := OfficeMain.new()
	add_child(om)
	await _frames(20)
	p = om.world().player
	Shift.auto_clock = false
	for l in ["begin 1 00:12", "advance 00:25"]:
		ActionScript.execute(l, Shift)
	p.stand_up(true)
	var occ := om.world().find_child("Occupants204", true, false) as Occupancy
	await _frames(20)
	await _view(Vector3(12.6, 0.05, -0.7), Vector3(14.0, 0.9, -3.0))
	await _frames(90)
	await _shot("40_six_at_the_table")
	for a in occ.attendees:
		var f := a.face_point()
		var fwd := a.global_basis.z
		await _view(f + fwd * 0.75 + Vector3(0, -1.55, 0), f)
		await _frames(30)
		await _shot("41_face_" + a.who)
	await _view(Vector3(16.6, 0.05, -1.2), Vector3(14.0, 0.95, -3.0))
	await _frames(120)
	await _shot("42_normal_meeting")
	occ.coordinated_turn(6.0)
	await _frames(70)
	await _shot("43_coordinated_turn")
	occ.release()
	await _frames(60)
	ActionScript.execute("do enter room=room.corridor_a", Shift)
	await _view(Vector3(15.0, 0.05, 1.6), Vector3(14.0, 1.0, -2.8))
	await _frames(120)
	await _shot("44_through_the_glass")
	await _view(Vector3(11.4, 0.05, -0.9), Vector3(13.5, 1.0, -2.6))
	ActionScript.execute("do enter room=room.conf_204", Shift)
	await _frames(150)
	await _shot("45_walking_in")
	print("SHOTS DONE ", out)
	get_tree().quit()


func _view(at: Vector3, look: Vector3) -> void:
	p.teleport(at, 0.0)
	await _frames(4)
	p.look_at_point(look)
	await _frames(10)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await _frames(2)
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
