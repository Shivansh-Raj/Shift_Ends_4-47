extends Node
## Repro (playtest 2026-12-26): seated in 307's free chair, real clock, looking at the table. Logs the meeting each second.
var out := "user://meeting_repro"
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
	for i in 20:
		await get_tree().process_frame
	var world := om.world()
	var p := world.player
	p.stand_up(true)
	ActionScript.execute("begin 1 00:59", Shift)
	for l in ["do stand", "do enter room=room.corridor_a", "do enter room=room.conf_307"]:
		ActionScript.execute(l, Shift)
	var seat := world.node(&"seat.307_you") as Node3D
	p.teleport(seat.global_position + Vector3(0, 0.05, 0), 0.0)
	for i in 3:
		await get_tree().process_frame
	(seat as Interactable).primary(p.interactor.ctx())
	var occ := world.find_child("Occupants307", true, false) as Occupancy
	Shift.auto_clock = true
	var room := world.rooms[&"room.conf_307"] as Node3D
	var turned := false
	for s in 40:
		await get_tree().create_timer(1.0).timeout
		if occ.lures > 0 and not turned:
			turned = true
			print("LURE heard: turning round")
			p.look_at_point(room.global_position + Vector3(0.5, 1.1, 8.0))
			await get_tree().create_timer(1.0).timeout
			p.look_at_point(room.global_position + Vector3(0.5, 1.1, 0.0))
		var st: Dictionary = Shift.encounters.st("mtg.sync_0100")
		print("t=%s seat=%s room=%s state=%s beat=%d shown=%s present=%s dlg=%s '%s'" % [ShiftTime.format(Shift.ws.t()), Shift.ws.d.player.get("seat", ""), Shift.ws.d.player.room,
			st.state, int(st.beat), occ.shown(), Shift.present.get("room.conf_307", "-"), om.hud.dialogue.visible, om.hud.dialogue_text.text.left(50)])
		if s in [2, 12, 25]:
			get_viewport().get_texture().get_image().save_png(out + "/m%02d.png" % s)
	get_tree().quit()
