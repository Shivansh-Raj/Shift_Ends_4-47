extends Node
## R1 screenshots: the Replay standing on your route (as seen, and a close pose check), and seated at your desk.
var out := "user://office_r1_shots"
var p: OfficePlayer
var world: OfficeWorld
var om: OfficeMain


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	DirAccess.make_dir_recursive_absolute(out)
	Game.is_test = true
	InputRouter.sim = true
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	om = OfficeMain.new()
	add_child(om)
	await _f(20)
	world = om.world()
	p = world.player
	Shift.auto_clock = false
	p.stand_up(true)
	ActionScript.execute("begin 1 00:00", Shift)
	ActionScript.execute("do enter room=room.corridor_a", Shift)
	for i in 12:
		p.teleport(Vector3(1.0 + i * 1.6, 0.05, 1.5), 90.0)
		await _f(3)
	ActionScript.execute("do enter room=room.desk_pod", Shift)
	ActionScript.execute("advance 00:30", Shift)
	p.teleport(Vector3(-8.0, 0.05, 0.5), 90.0)
	await _f(10)
	Shift.horror.fire("beat.replay_distant")
	Shift._flush_notes()
	await _f(40)
	var f := om.replay_view.figure
	if f:
		om.replay_view.phase = "hold"                  # keep it for the pictures
		p.look_at_point(f.global_position + Vector3(0, 1.2, 0))
		await _f(30)
		_shot("80_distant_as_seen.png")
		p.teleport(f.global_position + f.global_basis * Vector3(0.8, 0, 3.2), 0.0)
		await _f(5)
		p.look_at_point(f.global_position + Vector3(0, 1.0, 0))
		await _f(30)
		_shot("81_standing_pose_close.png")
		p.teleport(f.global_position + f.global_basis * Vector3(2.5, 0, -1.5), 0.0)
		await _f(5)
		p.look_at_point(f.global_position + Vector3(0, 1.0, 0))
		await _f(30)
		_shot("82_standing_from_behind.png")
	om.replay_view._clear()
	ActionScript.execute("advance 01:10", Shift)
	ActionScript.execute("do enter room=room.corridor_a", Shift)
	p.teleport(Vector3(12.0, 0.05, 1.5), -90.0)
	await _f(10)
	Shift.horror.fire("beat.replay_desk")
	Shift._flush_notes()
	await _f(40)
	f = om.replay_view.figure
	if f:
		om.replay_view.phase = "hold"
		p.look_at_point(f.global_position + Vector3(0, 1.0, 0))
		await _f(30)
		_shot("83_desk_from_corridor.png")
		var desk := world.find_child("YourDesk", true, false) as DeskStation
		p.teleport(desk.global_transform * Vector3(1.6, 0, 2.4), 0.0)
		await _f(5)
		p.look_at_point(f.global_position + Vector3(0, 0.9, 0))
		await _f(30)
		_shot("84_desk_close.png")
	get_tree().quit()


func _shot(file: String) -> void:
	get_viewport().get_texture().get_image().save_png(out + "/" + file)


func _f(n: int) -> void:
	for i in n:
		await get_tree().process_frame
