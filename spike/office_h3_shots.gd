extends Node
## H3 screenshots: the signature pad on the workstation (a drawn signature, real mouse events), the Handover Notes' last
## page signed in your hand, and page 9 of the Q4 report in the reader.
var out := "user://office_h3_shots"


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
	var desk := p.seat.get_meta("desk") as DeskStation
	ActionScript.execute("advance 23:02", Shift)
	desk.wake_up()
	p.set_focus(true, desk.screen_center())
	await _f(40)
	desk.ui.open_app("files")
	desk.ui._rebuild()
	await _f(5)
	desk.ui._queue_print("doc.timesheet", "1")
	await _f(10)
	var area: Control = desk.ui.pad.area
	var o := area.get_global_rect().position
	var pts: Array[Vector2] = []
	for i in 40:
		var t := float(i) / 39.0
		pts.append(o + Vector2(40 + t * 380, 80 + sin(t * 14.0) * 30.0 - t * 20.0))
	_mouse(desk, pts[0], true)
	for q in pts:
		var mm := InputEventMouseMotion.new()
		mm.position = q
		mm.button_mask = MOUSE_BUTTON_MASK_LEFT
		desk.vp.push_input(mm, true)
	_mouse(desk, pts.back(), false)
	await _f(10)
	get_viewport().get_texture().get_image().save_png(out + "/98_signature_pad.png")
	desk.ui.pad._sign()
	await _f(5)
	p.set_focus(false)
	await _f(10)
	desk._drawer_open = true
	var notes: DeskProp = world.find_children("*", "DeskProp", true, false).filter(func(n: Node) -> bool: return (n as Interactable).object_id == &"obj.handover_notes").front()
	notes.primary_fn.call(p.interactor.ctx())
	om.hud.turn_page(1)
	om.hud.turn_page(1)
	await _f(10)
	get_viewport().get_texture().get_image().save_png(out + "/99_notes_signed.png")
	om.hud.close_reader()
	get_tree().quit()


func _mouse(desk: DeskStation, at: Vector2, down: bool) -> void:
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.pressed = down
	mb.position = at
	desk.vp.push_input(mb, true)


func _f(n: int) -> void:
	for i in n:
		await get_tree().process_frame
