class_name OfficeMain
extends Node
## THE SHIFT entry point (docs/office/PLAN.md, Phase 0). Main hands over to this when the home screen's intent is "shift".
## It owns the office game's presentation stack: the existing PixelView (low-res 3D + post grade) showing the office level,
## and (from later phases) the office HUD, workstation, phone, dialogue box, audio and distortion directors, dev tools.
## Esc opens a small pause card (Resume / Home screen). Nothing here touches the runner.
##
## Phase 1: the level is the greybox floor (scenes/office/greybox/office_greybox.tscn, PLAN 5.1) with the walking player.
## Mouse: captured while playing; Esc or losing focus shows the pause card (paused); clicking anywhere resumes.

const DEFAULT_LEVEL := "res://scenes/office/greybox/office_greybox.tscn"

@export_file("*.tscn") var level_path := DEFAULT_LEVEL

var view: PixelView
var hud: OfficeHud
var inspector: ShiftInspector
var console: DevConsole
var pause_card: Control
var _caption: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Content.ensure_loaded()
	view = PixelView.new()
	view.name = "PixelView"
	view.level_path = level_path
	view.process_mode = Node.PROCESS_MODE_PAUSABLE   # the office stops while the pause card is up
	add_child(view)
	var w := world()
	if w:
		hud = OfficeHud.new()
		hud.name = "OfficeHud"
		hud.world = w
		hud.player = w.player
		add_child(hud)
	_build_overlay()
	_build_dev()
	Shift.state_restored.connect(_on_restored)
	Shift.begin()
	if not Game.is_test and not OS.has_feature("web"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED    # THE SHIFT was chosen with a click: no second "click to play"


func _exit_tree() -> void:
	Shift.end()
	get_tree().paused = false


## Dev builds: F1 the ShiftInspector, ` the DevConsole (both start hidden).
func _build_dev() -> void:
	if not Game.dev:
		return
	inspector = ShiftInspector.new()
	inspector.name = "ShiftInspector"
	inspector.visible = false
	add_child(inspector)
	console = DevConsole.new()
	console.name = "DevConsole"
	console.visible = false
	add_child(console)


## Before a save: the body's position goes into WorldState (the only thing the scene owns).
func save_shift(path := "") -> bool:
	var w := world()
	if w:
		Shift.note_player(w.player.global_position, w.player.rotation_degrees.y, w.player.head.rotation_degrees.x)
	return Shift.save(path)


## After a load: put the body back where the state says it was.
func _on_restored() -> void:
	var w := world()
	if w == null:
		return
	var p: Array = Shift.ws.d.player.pos
	w.player.teleport(Vector3(float(p[0]), float(p[1]), float(p[2])), float(Shift.ws.d.player.yaw), float(Shift.ws.d.player.pitch))


func level() -> Node:
	return view.level if view else null


func world() -> OfficeWorld:
	return level() as OfficeWorld


func _build_overlay() -> void:
	var ui := CanvasLayer.new()
	ui.name = "OfficeOverlay"
	ui.layer = 40
	add_child(ui)
	_caption = Label.new()
	_caption.text = "THE SHIFT  ·  greybox  ·  WASD walk · Shift hurry · E use · wheel copies · Esc pause"
	_caption.position = Vector2(24, 18)
	_caption.add_theme_font_size_override("font_size", 16)
	_caption.add_theme_color_override("font_color", Color(0.93, 0.89, 0.76, 0.8))
	ui.add_child(_caption)

	pause_card = PanelContainer.new()
	pause_card.name = "PauseCard"
	pause_card.visible = false
	pause_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	ui.add_child(pause_card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	pause_card.add_child(col)
	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var resume := Button.new()
	resume.name = "Resume"
	resume.text = "Resume"
	resume.pressed.connect(set_paused.bind(false))
	col.add_child(resume)
	var home := Button.new()
	home.name = "Home"
	home.text = "Home screen"
	home.pressed.connect(go_home)
	col.add_child(home)


func set_paused(on: bool) -> void:
	pause_card.visible = on
	get_tree().paused = on
	if Game.is_test:
		return
	if on:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		(pause_card.find_child("Resume", true, false) as Button).grab_focus()
	elif not OS.has_feature("web"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(_dt: float) -> void:
	if Game.is_test:
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if console and console.visible:
		return                           # typing in the dev console: the mouse is free on purpose
	if not captured and not pause_card.visible:
		set_paused(true)                 # focus lost (alt-tab) or the mouse got released: pause, never play blind
	elif captured and pause_card.visible:
		set_paused(false)                # Main captures the mouse on any click outside the card: treat it as Resume


## Back to the home screen: reload Main (it shows the menu again).
func go_home() -> void:
	get_tree().paused = false
	Game.menu_skip_once = false
	get_tree().reload_current_scene()


func _input(event: InputEvent) -> void:
	if not Game.dev or inspector == null:
		return
	if event.is_action_pressed("debug_toggle"):
		inspector.visible = not inspector.visible
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("dev_console"):
		console.visible = not console.visible
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if console.visible else Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_ESCAPE:
		set_paused(not pause_card.visible)
		get_viewport().set_input_as_handled()
