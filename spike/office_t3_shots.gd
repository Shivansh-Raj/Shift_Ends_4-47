extends Node
## T3 screenshots: Printer 01 in error and with cover A open (the jammed sheet), the manual, the HR duty stamp, the desk
## phone ringing, the lift overload display.
var out := "user://office_t3_shots"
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
	for l in ["begin 1 03:04", "advance 03:06", "do enter room=room.corridor_a", "do enter room=room.copy"]:
		ActionScript.execute(l, Shift)
	var pr: Printer = world.find_children("*", "Printer", true, false).filter(func(n: Printer) -> bool: return n.object_id == &"obj.printer_01").front()
	p.teleport(pr.global_transform * Vector3(0.2, 0, 1.6), 0.0)
	await _f(4)
	p.look_at_point(pr.global_transform * Vector3(0.0, 0.8, 0.4))
	await _f(30)
	_shot("90_printer_error.png")
	ActionScript.execute("do service printer=obj.printer_01 step=open_cover", Shift)
	await _f(10)
	p.look_at_point(pr.global_transform * Vector3(-0.12, 0.55, 0.4))
	await _f(20)
	_shot("91_cover_open_jam.png")
	var man := world.node(&"obj.printer_manual") as Node3D
	p.teleport(man.global_position + man.global_basis * Vector3(0, -1.36, 1.4) * Vector3(1, 0, 1), 0.0)
	await _f(4)
	p.look_at_point(man.global_position)
	await _f(30)
	_shot("92_manual.png")
	var st := world.node(&"obj.stamp_hr") as Node3D
	ActionScript.execute("do enter room=room.hr", Shift)
	p.teleport(st.global_position + Vector3(0.3, -0.79, 1.1), 0.0)
	await _f(6)
	p.look_at_point(st.global_position)
	await _f(30)
	_shot("93_hr_stamp.png")
	for l in ["begin 1 03:19", "advance 03:21", "do enter room=room.desk_pod"]:
		ActionScript.execute(l, Shift)
	var desk := world.find_child("YourDesk", true, false) as DeskStation
	p.teleport(desk.global_transform * Vector3(-0.9, 0, 1.3), 0.0)
	await _f(6)
	p.look_at_point(desk.phone.global_position)
	await _f(30)
	_shot("94_phone_ringing.png")
	var lift: Elevator = world.find_children("*", "Elevator", true, false).filter(func(n: Elevator) -> bool: return n.object_id == &"obj.lift_a").front()
	ActionScript.execute("do enter room=room.lobby_1", Shift)
	lift._place_car(0)
	lift.floor_i = 0
	lift.state = "open"
	lift.doors = 1.0
	p.teleport(lift.car.global_position + Vector3(0, 0.1, -0.2), 0.0)
	await _f(4)
	lift.overload = 0.001
	await _f(300)
	p.look_at_point(lift.occupancy.global_position)
	await _f(20)
	_shot("95_lift_overload.png")
	get_tree().quit()


func _shot(file: String) -> void:
	get_viewport().get_texture().get_image().save_png(out + "/" + file)


func _f(n: int) -> void:
	for i in n:
		await get_tree().process_frame
