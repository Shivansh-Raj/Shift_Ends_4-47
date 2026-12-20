extends Node
## Entry point: builds the pixel view + HUD, owns mouse capture / pause-on-uncaptured,
## and the debug hotkeys. Runs identically on desktop and in the browser (the
## browser needs a user click before it will lock the pointer or play audio).

var view: PixelView
var companions: Companions
var hud: Hud
var tuning: TuningPanel


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	view = PixelView.new()
	view.name = "PixelView"
	add_child(view)
	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)
	# let the view finish building the level, then hook up tuning for the player
	await get_tree().process_frame
	var player := get_tree().get_first_node_in_group("player") as PlayerController
	companions = Companions.new()
	companions.name = "Companions"
	add_child(companions)
	if player:
		tuning = TuningPanel.new()
		tuning.setup([player.cfg, player.combat.cfg, load("res://config/enemies.tres")], ["movement", "combat", "enemies"])
		tuning.visible = false
		hud.add_child(tuning)


func _unhandled_input(event: InputEvent) -> void:
	# (unhandled, so clicking the sensitivity slider doesn't capture the mouse)
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED \
			and not Game.tuning_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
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
	elif event.is_action_pressed("debug_respawn"):
		var p := get_tree().get_first_node_in_group("player") as PlayerController
		if p:
			p.respawn()


func _process(_dt: float) -> void:
	var need_click := Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not Game.tuning_open and not Game.is_test
	hud.set_overlay_visible(need_click)
	get_tree().paused = need_click
	# speed feedback into the post shader (cheap "you are fast" cue)
	var p := get_tree().get_first_node_in_group("player") as PlayerController
	if p:
		view.set_fx("speed_fx", clampf((p.horizontal_speed() - 12.0) / 14.0, 0.0, 1.0))
