extends Node
## THE SHIFT opening review: the comic's first panel, its last (desk) panel, and the first frame after the hand-off into the
## seated game view. godot --path . res://spike/office_opening_shots.tscn -- out=<dir>   (needs a renderer)

var out := "user://office_opening_shots"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	DirAccess.make_dir_recursive_absolute(out)
	OfficeMain.opening_seen = false
	var om := OfficeMain.new()
	add_child(om)
	await _frames(30)
	var seq: PanelSequence = null
	for c in om.get_children():
		if c is PanelSequence:
			seq = c
	if seq == null:
		print("NO OPENING")
		get_tree().quit()
		return
	await _frames(90)
	await _shot("1_first_panel")
	var last := seq.panels.size() - 1
	seq.seek(last, 3.0)
	await _frames(20)
	await _shot("2_desk_panel")
	seq.seek(last, 5.9)
	var handed := [false]
	seq.handoff.connect(func() -> void: handed[0] = true)
	for i in 400:
		await get_tree().process_frame
		if handed[0]:
			break
	await _frames(10)
	await _shot("3_after_handoff")
	var pl := om.world().player
	print("HANDOFF ", handed[0], "  seated ", pl.seat != null, " stance ", pl.hands.stance(), " desk ", pl.hands.desk, " R ", pl.hands.R.position, " L ", pl.hands.L.position, " busy ", pl.hands.is_busy(), " paused ", get_tree().paused, " head ", pl.head.position, " cam ", pl.camera.global_position)
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await _frames(2)
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)
