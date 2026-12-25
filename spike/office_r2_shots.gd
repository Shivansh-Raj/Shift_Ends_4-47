extends Node
## R2 screenshots: the sign-in book on the Security desk, and what it says once the records have you twice.
var out := "user://office_r2_shots"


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
	for l in ["begin 1 03:34", "advance 03:36", "do enter room=room.corridor_a"]:
		ActionScript.execute(l, Shift)
	Shift.horror.fire("beat.replay_signin")
	Shift._flush_notes()
	ActionScript.execute("do enter room=room.reception", Shift)
	var book := world.node(&"obj.signin_book") as Node3D
	p.teleport(book.global_position + Vector3(1.0, -0.92, 0.9), 0.0)
	await _f(6)
	p.look_at_point(book.global_position)
	await _f(30)
	get_viewport().get_texture().get_image().save_png(out + "/96_signin_book.png")
	(book as SignInBook).primary(p.interactor.ctx())
	await _f(20)
	get_viewport().get_texture().get_image().save_png(out + "/97_signin_read.png")
	get_tree().quit()


func _f(n: int) -> void:
	for i in n:
		await get_tree().process_frame
