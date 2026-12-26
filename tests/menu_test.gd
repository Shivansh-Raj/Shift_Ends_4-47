extends Node
## Home screen tests: every item exists and is reachable, each mode picks the right launch plan, the status lines read the save,
## the menu is skipped in tests / with --nomenu / once after F9, and the settings panel changes the real settings.

var failed := 0
var results: Array[String] = []


func check(name: String, ok: bool) -> void:
	results.append(("PASS  " if ok else "FAIL  ") + name)
	if not ok:
		failed += 1


func _ready() -> void:
	Game.is_test = true
	Progress.path = "user://progress_menutest.json"
	for p in [Progress.path, Progress.path + ".bad"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	Progress.load_file()
	var vol0 := Game.volume
	var menu := MainMenu.new()
	add_child(menu)
	await get_tree().process_frame
	await get_tree().process_frame
	for id in ["shift", "endless", "story", "training", "fragments", "gym", "settings", "quit"]:
		check("item %s exists" % id, menu._buttons.has(id) and (menu._buttons[id] as Button).text != "")
	check("THE SHIFT is first and has focus (Enter starts the office game), in every build, with no DEV label",
		(menu._buttons.shift as Button).has_focus() and menu._col.get_child(0) == menu._buttons.shift and not (menu._buttons.shift as Button).text.to_lower().contains("dev"))

	check("endless: run mode, no prologue, no tutorial", MainMenu.resolve("endless") == {"run_mode": true, "prologue": false, "tutorial": false})
	check("story: run mode, prologue", MainMenu.resolve("story") == {"run_mode": true, "prologue": true, "tutorial": false})
	check("training: run mode, tutorial", MainMenu.resolve("training") == {"run_mode": true, "prologue": false, "tutorial": true})
	check("gym: no run mode", MainMenu.resolve("gym").run_mode == false)

	check("menu is skipped in tests", not MainMenu.needed())
	Game.is_test = false
	check("menu is shown outside tests", MainMenu.needed())
	Game.menu_skip_once = true
	check("menu is skipped once after F9", not MainMenu.needed())
	Game.menu_skip_once = false
	Game.is_test = true

	check("fresh save: first run is the guided one", MainMenu.status("endless").contains("guided"))
	Progress.set_count("runs", 3)
	Progress.data.best.distance = 1234
	check("status shows best distance and run count", MainMenu.status("endless").contains("1234 m") and MainMenu.status("endless").contains("3 runs"))
	check("fragment count reads the save", MainMenu.status("fragments").begins_with("0 of "))
	Progress.data.fragments = [Meta.load_fragments()[0].id]
	check("fragment count follows the save", MainMenu.status("fragments").begins_with("1 of "))
	check("story describes the prologue until it is seen", MainMenu.status("story").contains("prologue"))
	Progress.set_flag("prologue_seen")
	check("story offers a replay afterwards", MainMenu.status("story").contains("again"))

	# choosing emits exactly once, with the intent
	var got: Array[String] = []
	menu.chosen.connect(func(i: String) -> void: got.append(i))
	(menu._buttons.training as Button).pressed.emit()
	(menu._buttons.gym as Button).pressed.emit()
	check("choosing emits once, with the intent", got == ["training"])

	# settings panel is real
	var menu2 := MainMenu.new()
	add_child(menu2)
	await get_tree().process_frame
	(menu2._buttons.settings as Button).pressed.emit()
	await get_tree().process_frame
	check("settings panel opens and hides the list", menu2._settings.visible and not menu2._col.visible)
	var sl: HSlider = menu2._first_focus
	sl.value = 0.35
	check("the volume slider changes the volume", is_equal_approx(Game.volume, 0.35))
	menu2._show_main()
	check("back returns to the list", menu2._col.visible and not menu2._settings.visible)
	(menu2._buttons.fragments as Button).pressed.emit()
	check("fragments opens the Counter", menu2._counter.visible and not menu2._col.visible)
	menu2._counter.visible = false
	await get_tree().process_frame
	check("closing the Counter returns to the list", menu2._col.visible)
	Game.volume = vol0
	Game.save_settings()

	var w := StoryMusic.stream()
	var smp := w.data.decode_s16(0)
	check("story music: a 24 s mono loop, not silent", w.loop_mode == AudioStreamWAV.LOOP_FORWARD and w.data.size() == int(StoryMusic.LOOP * StoryMusic.RATE) * 2)
	var peak := 0
	var last := w.data.size() / 2 - 1
	for i in range(0, last, 7):
		peak = maxi(peak, absi(w.data.decode_s16(i * 2)))
	check("story music has body (peak > 40% of full scale)", peak > 13000)
	var seam := absi(w.data.decode_s16(last * 2) - smp)
	check("story music loops without a click (seam step %d)" % seam, seam < 6000)
	var sm := StoryMusic.new()
	add_child(sm)
	sm.start(0.1)
	await get_tree().create_timer(0.3).timeout
	check("story music plays when started", sm.player.playing and sm.player.volume_db > -40.0)
	sm.stop(0.1)
	await get_tree().create_timer(0.4).timeout
	check("story music frees itself after the fade", not is_instance_valid(sm))

	print("\n=== MENU TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)
