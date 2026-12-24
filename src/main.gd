extends Node
## Entry point: builds the pixel view + HUD, owns mouse capture / pause-on-uncaptured,
## and the debug hotkeys. Runs identically on desktop and in the browser (the
## browser needs a user click before it will lock the pointer or play audio).

var view: PixelView
var companions: Companions
var run_ui: RunUi
var hud: Hud
var tuning: TuningPanel
var ready_to_play := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if ContentNotice.needed():
		var cn := ContentNotice.new()
		add_child(cn)
		await cn.done                # the first launch: the content notice (both settings) before anything else
	Game.start_intent = ""
	if MainMenu.needed():
		var menu := MainMenu.new()
		menu.name = "MainMenu"
		add_child(menu)
		Game.start_intent = await menu.chosen     # the home screen: endless / story / training / gym / shift
		menu.queue_free()
		if Game.start_intent != "shift":          # THE SHIFT never changes the runner's saved mode
			Game.run_mode = MainMenu.resolve(Game.start_intent).run_mode
			Game.save_settings()
	Game.menu_skip_once = false
	if Game.start_intent == "shift":
		_start_shift()
		return
	var story_music: StoryMusic = null
	if Game.start_intent == "story" and Game.run_mode:
		story_music = StoryMusic.new()         # the trailer's horror bed: from the click on STORY, through the loading screen and the prologue
		story_music.name = "StoryMusic"
		add_child(story_music)
		story_music.start()
	var loader: BootLoader = null
	if (not Game.is_test or Game.force_boot) and RenderingServer.get_rendering_device() != null:
		loader = BootLoader.new()
		loader.name = "BootLoader"
		add_child(loader)
		await loader.run()          # staged shader warm-up, before the level exists
	view = PixelView.new()
	view.name = "PixelView"
	if Game.run_mode:
		view.level_path = "res://scenes/levels/run_level.tscn"
	add_child(view)
	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)
	# let the view finish building the level, then hook up tuning for the player
	await get_tree().process_frame
	var story_held: Array = []
	if Game.start_intent == "story" and Game.run_mode:
		Prologue.hush(view, true, story_held)      # the run's muzak must not play under the story while it loads
	var player := get_tree().get_first_node_in_group("player") as PlayerController
	companions = Companions.new()
	companions.name = "Companions"
	companions.votes_enabled = not Game.run_mode
	add_child(companions)
	if Game.run_mode and view.level is RunLevel:
		run_ui = RunUi.new()
		run_ui.name = "RunUi"
		run_ui.level = view.level
		add_child(run_ui)
	if player:
		tuning = TuningPanel.new()
		tuning.setup([player.cfg, player.combat.cfg, load("res://config/enemies.tres")], ["movement", "combat", "enemies"])
		tuning.visible = false
		hud.add_child(tuning)
	if view.level is RunLevel and not view.level.prewarm_done:
		await view.level.prewarmed  # chunks, enemies and effects compile behind the same screen
	if loader:
		if OS.is_debug_build():
			loader.print_report()
		loader.queue_free()
	var want_prologue := Prologue.needed() if Game.start_intent == "" else (Game.start_intent == "story" and Game.run_mode)
	if want_prologue:
		await Prologue.play(self, false).finished   # THE NIGHT SHIFT (doc 18): the first launch, or STORY on the home screen; it hands off into the run
	elif Game.start_intent != "" and not OS.has_feature("web"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED   # chosen with a click: no second "click to play"
	Prologue.hush(view, false, story_held)
	if story_music:
		story_music.stop(7.0)                  # the run's own muzak takes over
	ready_to_play = true


## THE SHIFT (docs/office/PLAN.md): the office game owns everything below Main from here. The runner path above is not
## built at all (no PixelView, HUD, companions or run UI), so every runner handler in this script stays inert (hud == null).
func _start_shift() -> void:
	var office := OfficeMain.new()
	office.name = "OfficeMain"
	add_child(office)
	ready_to_play = true


func _unhandled_input(event: InputEvent) -> void:
	# (unhandled, so clicking the sensitivity slider doesn't capture the mouse)
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED \
			and not Game.tuning_open and not Game.cutscene:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if hud == null:
		return
	if event.is_action_pressed("debug_toggle"):
		hud.toggle_debug()
	elif event.is_action_pressed("tuning_toggle") and tuning:
		Game.tuning_open = not Game.tuning_open
		tuning.visible = Game.tuning_open
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Game.tuning_open else Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("debug_gravity"):
		Game.cycle_debug_gravity()
	elif event.is_action_pressed("debug_spawn"):
		if view.level and view.level.has_method("debug_spawn_wave"):
			view.level.debug_spawn_wave(4)
	elif event.is_action_pressed("debug_spawn_echo"):
		if view.level and view.level.has_method("debug_spawn_echo"):
			view.level.debug_spawn_echo()
	elif event.is_action_pressed("debug_rule"):
		Rules.cycle()
	elif event.is_action_pressed("mode_toggle"):
		Game.run_mode = not Game.run_mode
		Game.menu_skip_once = true
		Game.save_settings()
		get_tree().paused = false
		get_tree().reload_current_scene()
	elif event.is_action_pressed("debug_respawn") and not Game.run_mode:
		var p := get_tree().get_first_node_in_group("player") as PlayerController
		if p:
			p.respawn()


func _process(_dt: float) -> void:
	if view == null or hud == null or Game.cutscene:
		if hud and Game.cutscene:
			hud.set_overlay_visible(false)
		return      # still behind the loading screen, or a comic is playing (it owns pausing)
	var need_click := Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not Game.tuning_open and not Game.is_test
	hud.set_overlay_visible(need_click)
	get_tree().paused = need_click
	# speed feedback into the post shader (cheap "you are fast" cue)
	var p := get_tree().get_first_node_in_group("player") as PlayerController
	if p:
		view.set_fx("speed_fx", clampf((p.horizontal_speed() - 12.0) / 14.0, 0.0, 1.0))
