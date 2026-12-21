extends Node
## The Seated screen with a memory fragment, and THE COUNTER showing a two-panel fragment. Throwaway save.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Progress.path = "user://progress_spike.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.path))
	Progress._loaded = false
	Progress.ensure()
	Progress.set_flag("tutorial_done")
	Progress.set_flag("prologue_seen")
	Game.content_notice_seen = true
	Game.run_mode = true
	Game.tuning_open = true
	get_window().size = Vector2i(1920, 1080)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	while not main.get("ready_to_play"):
		await get_tree().process_frame
	var level: RunLevel = main.get("view").level
	await get_tree().create_timer(1.0).timeout
	level.pursuer.change(-99.0, "test")           # seated
	await get_tree().create_timer(4.0).timeout
	var ui: RunUi = main.get("run_ui")
	print("STRIP visible=", ui.strip.visible, " views=", ui.strip.views.size(), " rect=", ui.strip.get_global_rect(), " a=", ui.strip.modulate.a)
	for l: Label in [ui._frag, ui._head, ui._stats, ui._score, ui._prompt]:
		print("LABEL y=", l.get_global_rect().position.y, " h=", l.get_minimum_size().y)
	get_viewport().get_texture().get_image().save_jpg("res://build/seated.jpg", 0.9)
	Progress.data.fragments = ["f_001", "f_002", "f_003", "f_004", "f_005", "f_006", "f_007", "f_008", "f_009"]
	ui.counter.open()
	ui.counter._pick = 8
	ui.counter.refresh()
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_jpg("res://build/counter.jpg", 0.9)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.path))
	get_tree().quit()
