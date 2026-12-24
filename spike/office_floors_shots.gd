extends Node
## THE SHIFT expansion screenshots: the lift lobby, the doors, inside the car, travelling, Floor 2 (lobby, Corridor B, HR,
## Records, Boardroom). godot --path . res://spike/office_floors_shots.tscn -- out=<dir>

var out := "user://office_floors_shots"
var p: OfficePlayer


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
	await _frames(20)
	p = om.world().player
	Shift.auto_clock = false
	ActionScript.execute("begin 1 01:15", Shift)
	ActionScript.execute("advance 01:21", Shift)
	Shift.perform({"verb": "take_item", "args": {"item": "item.access_card"}})
	p.stand_up(true)
	var lift := om.world().find_child("LiftA", true, false) as Elevator
	await _view(Vector3(8.4, 0.05, -0.6), Vector3(8.5, 1.4, -4.2))
	await _shot("50_lift_lobby_floor1")
	lift.calls[0].primary({"player": p, "carry": p.carry})
	await _frames(90)
	await _shot("51_doors_open")
	await _view(Vector3(7.7, 0.05, -5.1), Vector3(8.3, 1.25, -4.3))
	await _shot("52_inside_the_car_panel")
	lift.selected = 1
	lift.panel.primary({"player": p, "carry": p.carry})
	for i in 200:
		await get_tree().physics_frame
		if lift.state == "moving" and lift.car.position.y > 1.5:
			break
	p.look_at_point(lift.car.global_position + Vector3(0, 2.2, 0.7))
	await _frames(4)
	await _shot("53_travelling_indicator")
	for i in 600:
		await get_tree().physics_frame
		if lift.state == "open":
			break
	await _frames(60)
	p.look_at_point(Vector3(8.5, 5.4, -1.0))
	await _frames(20)
	await _shot("54_arrival_floor2")
	await _view(Vector3(8.8, 4.05, -1.4), Vector3(7.1, 5.6, -1.4))
	await _shot("55_floor2_directory")
	await _view(Vector3(2.0, 4.05, 1.5), Vector3(20.0, 5.3, 1.5))
	await _shot("56_corridor_b")
	await _view(Vector3(12.0, 4.05, -0.8), Vector3(14.0, 4.8, -4.6))
	await _shot("57_hr")
	await _view(Vector3(11.0, 4.05, 3.8), Vector3(16.0, 5.0, 8.5))
	await _shot("58_records")
	await _view(Vector3(9.4, 4.05, 3.6), Vector3(5.0, 4.6, 6.5))
	await _shot("59_boardroom")
	print("SHOTS DONE ", out)
	get_tree().quit()


func _view(at: Vector3, look: Vector3) -> void:
	p.teleport(at, 0.0)
	await _frames(4)
	p.look_at_point(look)
	await _frames(30)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await _frames(2)
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
