extends Node
## H5 screenshots: the Coat Pile asleep and sitting up; (more encounters are added below as they are built).
var out := "user://office_h5_shots"
var om: OfficeMain
var p: OfficePlayer
var world: OfficeWorld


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
	for l in ["begin 1 01:34", "do enter room=room.corridor_a", "do enter room=room.kitchenette"]:
		ActionScript.execute(l, Shift)
	var pile := world.find_child("CoatPile", true, false) as Node3D
	p.teleport(pile.global_position + Vector3(-1.6, 0.05, -0.4), 0.0)
	await _f(5)
	p.look_at_point(pile.global_position + Vector3(0, 0.7, 0))
	await _f(40)
	_shot("b0_coat_pile_asleep.png")
	Shift.perform({"verb": "make_coffee", "args": {}})
	await _f(45)
	_shot("b1_coat_pile_awake.png")
	p.teleport(pile.global_position + Vector3(-1.0, 0.05, 0.9), 0.0)
	await _f(5)
	p.look_at_point(pile.global_position + Vector3(0, 0.6, 0))
	await _f(240)
	_shot("b2_coat_pile_side.png")
	get_tree().quit()


func _shot(file: String) -> void:
	get_viewport().get_texture().get_image().save_png(out + "/" + file)


func _f(n: int) -> void:
	for i in n:
		await get_tree().process_frame
