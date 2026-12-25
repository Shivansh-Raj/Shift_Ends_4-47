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
const OPENING := "res://config/prologue_shift.json"     ## tools/office/opening.py
## Phase 5: the opening comic (p01-p05 + the desk panel) plays over the waiting desk and hands off into the seated view.
## Off in tests, with --noopening, and after the first time this session.
static var opening_seen := false

@export_file("*.tscn") var level_path := DEFAULT_LEVEL

var view: PixelView
var hud: OfficeHud
var inspector: ShiftInspector
var console: DevConsole
var sequences: SequenceRunner
var audio: AudioDirector
var replay_view: ReplayView
var lights_out: LightsOut
var statement: StatementScene
var ending: EndingView
var pause_card: Control
var _caption: Label
var _fade: ColorRect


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
	sequences = SequenceRunner.new()               # H1: scripted moments; control always comes back
	sequences.name = "SequenceRunner"
	sequences.player = w.player if w else null
	sequences.hud = hud
	sequences.overlay = _fade
	add_child(sequences)
	if w and (OS.get_cmdline_user_args().has("--lightsout") or OS.get_cmdline_args().has("--lightsout")):
		lights_out = LightsOut.new()                 # H5: Lights Out, a throwaway prototype, only with -- --lightsout
		lights_out.name = "LightsOut"
		lights_out.world = w
		add_child(lights_out)
	ending = EndingView.new()                        # H9: the ending's card
	ending.name = "EndingView"
	ending.world = w
	ending.hud = hud
	ending.home = go_home
	add_child(ending)
	if w:
		statement = StatementScene.new()             # H7: The Statement (the exit statement form, played)
		statement.name = "StatementScene"
		statement.world = w
		statement.hud = hud
		add_child(statement)
	if w:
		replay_view = ReplayView.new()               # R1: the Replay (where a sighting can be seen; your route is remembered)
		replay_view.name = "ReplayView"
		replay_view.world = w
		w.add_child(replay_view)
	if not Game.is_test:
		audio = AudioDirector.new()                # H1: the building's hum (and its absence)
		audio.name = "AudioDirector"
		add_child(audio)
	Shift.state_restored.connect(_on_restored)
	var from := start_from()
	Shift.begin(1, from)
	if not Game.is_test and not opening_seen and from == "" and not _arg("--noopening"):
		opening_seen = true
		var seq := Prologue.play(self, true, OPENING, true)
		seq.finished.connect(func(_skipped: bool) -> void:
			if not OS.has_feature("web"):
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)     # straight into play: no pause card after the comic
	if not Game.is_test and not OS.has_feature("web"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED    # THE SHIFT was chosen with a click: no second "click to play"


## Phase 6 gate, part 2: `-- --from=00:12` starts the shift at that time, seated, without the opening (the 12:15 hour on
## its own). Part 1 is a normal start (the opening and the 23:00 timesheet).
static func start_from() -> String:
	for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if a.begins_with("--from="):
			var t := a.substr(7)
			return t if Content.time(t) >= 0 else ""
	return ""


static func _arg(flag: String) -> bool:
	return OS.get_cmdline_user_args().has(flag) or OS.get_cmdline_args().has(flag)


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
	var seat_id := String(Shift.ws.d.player.get("seat", ""))
	if seat_id != "" and w.node(StringName(seat_id)) is Seat:
		w.player.sit_at(w.node(StringName(seat_id)) as Seat, true, false)     # saved at the desk: back in the chair


func level() -> Node:
	return view.level if view else null


func world() -> OfficeWorld:
	return level() as OfficeWorld


func _build_overlay() -> void:
	var ui := CanvasLayer.new()
	ui.name = "OfficeOverlay"
	ui.layer = 40
	add_child(ui)
	_fade = ColorRect.new()                        # H1: the sequences' fade to black
	_fade.name = "Fade"
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(_fade)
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
	var bw := world()
	if bw and bw.player:                                  # H1: what the player is busy with (the HorrorDirector never fires over it)
		Shift.set_busy("workstation", bw.player.focused)
		Shift.set_busy("reading", hud != null and hud.reader != null and hud.reader.visible)
		Shift.set_busy("phone", hud != null and hud.phone_view != null and hud.phone_view.visible)
	if not Game.is_test:                                  # H4: how long since the player touched anything (tests set it)
		Shift.idle_s = float(Time.get_ticks_msec() - _last_input_ms) / 1000.0
	if Game.is_test:
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if console and console.visible:
		return                           # typing in the dev console: the mouse is free on purpose
	var w := world()
	if w and w.player.focused:
		return                           # using the computer: the mouse drives its cursor on purpose
	if Game.cutscene:
		return                           # the opening comic owns pausing and the mouse
	if not captured and not pause_card.visible:
		set_paused(true)                 # focus lost (alt-tab) or the mouse got released: pause, never play blind
	elif captured and pause_card.visible:
		set_paused(false)                # Main captures the mouse on any click outside the card: treat it as Resume


## Back to the home screen: reload Main (it shows the menu again).
func go_home() -> void:
	get_tree().paused = false
	Game.menu_skip_once = false
	get_tree().reload_current_scene()


var _last_input_ms := 0


func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventMouseButton or (event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() > 2.0):
		_last_input_ms = Time.get_ticks_msec()            # H4: any real input resets the idle time (no microsleep over input)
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
