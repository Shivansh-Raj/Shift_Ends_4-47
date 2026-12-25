extends Node
## H8 screenshot: seated in Conference 307 at the 1:00 AM sync, the question with your numbered answers.
var out := "user://office_h8_shots"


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
	p.stand_up(true)
	for l in ["begin 1 00:58", "do enter room=room.corridor_a", "do enter room=room.conf_307"]:
		ActionScript.execute(l, Shift)
	var seat := world.node(&"seat.307_you") as Seat
	p.sit_at(seat, true)
	await _f(10)
	p.look_at_point(world.rooms[&"room.conf_307"].global_position + Vector3(0.5, 0.9, -2.0))
	ActionScript.execute("advance 01:01", Shift)
	await _f(30)
	for i in 30:
		if String(Shift.encounters._beat("mtg.sync_0100", int(Shift.encounters.st("mtg.sync_0100").beat)).get("type", "")) == "ask":
			break
		Shift.advance_game(10)
	p.look_at_point(world.rooms[&"room.conf_307"].global_position + Vector3(0.5, 0.9, -1.0))
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 4500:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out + "/e0_meeting_ask.png")
	get_tree().quit()


func _f(n: int) -> void:
	for i in n:
		await get_tree().process_frame
