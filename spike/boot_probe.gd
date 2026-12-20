extends Node
## Times the staged loader by itself. Run cold with tools/cold_run.sh.
func _ready() -> void:
	Game.is_test = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var l := BootLoader.new()
	add_child(l)
	await l.run()
	l.print_report()
	get_tree().quit()
