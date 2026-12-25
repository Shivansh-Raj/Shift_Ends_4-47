extends Node
## H4 screenshots: your desk from the chair before and after the night's desk changes (mug, lamp, card, badge).
var out := "user://office_h4_shots"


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
	var desk := p.seat.get_meta("desk") as DeskStation
	p.look_at_point(desk.global_transform * Vector3(0, 0.74, 0.05))
	await _f(30)
	get_viewport().get_texture().get_image().save_png(out + "/a0_desk_before.png")
	for i in DeskChanges.POOL.size():
		Shift.desk_changes.apply("blink")
	desk.sync_edits()
	await _f(20)
	get_viewport().get_texture().get_image().save_png(out + "/a1_desk_after.png")
	get_tree().quit()


func _f(n: int) -> void:
	for i in n:
		await get_tree().process_frame
