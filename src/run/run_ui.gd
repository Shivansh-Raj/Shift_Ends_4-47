class_name RunUi
extends CanvasLayer
## Run Mode overlay: the SEATED screen (M1a: minimal; the house-lights scene is M1b) and the DEV tools:
##   F6  Gap readout (exact number)        F8  tailwind assist cycle OFF/12/16/20/22 m/s
## Dev tools exist only when Game.dev (debug builds, --dev, or ?dev on the web build). They never
## appear in normal play, and the Gap number is never part of the real HUD.

var level: RunLevel
var _dev: Label
var _banner: Label
var _seated: Control
var _seated_label: Label
var _fade: ColorRect
var _show_gap := false
var _seated_t := 0.0
const ASSIST_STEPS := [0.0, 12.0, 16.0, 20.0, 22.0]


func _ready() -> void:
	layer = 12
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_dev = _mk(root, 15, Color(0.6, 1.0, 0.7))
	_dev.position = Vector2(14, 120)
	_dev.visible = false
	_banner = _mk(root, 20, Color(1.0, 0.25, 0.25))
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_top = 8; _banner.offset_left = -300; _banner.offset_right = 300
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.visible = false
	_fade = ColorRect.new()
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_fade)
	_seated = Control.new()
	_seated.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_seated.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_seated.visible = false
	root.add_child(_seated)
	_seated_label = _mk(_seated, 28, Color(1.0, 0.9, 0.7))
	_seated_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_seated_label.offset_left = -420; _seated_label.offset_right = 420
	_seated_label.offset_top = -120; _seated_label.offset_bottom = 120
	_seated_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_seated_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	level.run_started.connect(_on_started)
	level.run_ended.connect(_on_ended)


func _mk(parent: Control, size: int, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _on_started() -> void:
	_seated.visible = false
	_fade.color.a = 0.0
	_seated_t = 0.0


func _on_ended(rec: Dictionary) -> void:
	_seated.visible = true
	_seated_t = 0.0
	_seated_label.text = "SEATED\n\n%d m   %.0f s   avg %.1f m/s   peak %.1f m/s\n\npress R / Space / click to run again" % [
		rec.get("distance_m", 0), rec.get("time_s", 0), rec.get("avg_speed", 0), rec.get("peak_speed", 0)]


func _input(event: InputEvent) -> void:
	if not Game.dev:
		return
	if event.is_action_pressed("debug_gap"):
		_show_gap = not _show_gap
	elif event.is_action_pressed("debug_pin") and level.pursuer:
		var steps := [0.0, 9.0, 5.0, 2.5, 1.0]
		var j := steps.find(level.pursuer.dev_pin)
		level.pursuer.dev_pin = steps[(j + 1) % steps.size()]
		if level.pursuer.dev_pin > 0.0:
			level.pursuer.gap = level.pursuer.dev_pin
	elif event.is_action_pressed("debug_assist"):
		var i := ASSIST_STEPS.find(Game.assist_speed)
		Game.assist_speed = ASSIST_STEPS[(i + 1) % ASSIST_STEPS.size()]


func _unhandled_input(event: InputEvent) -> void:
	if level.seated and _seated_t > 0.5:
		var go: bool = event.is_action_pressed("restart_run") or event.is_action_pressed("jump") \
			or (event is InputEventMouseButton and event.pressed)
		if go:
			level.start_run()
			get_viewport().set_input_as_handled()


var _perf_t := 0.0


func _process(dt: float) -> void:
	if Game.dev:
		_perf_t += dt
		if _perf_t >= 5.0:
			_perf_t = 0.0
			print("PERF fps=%d frame_ms=%.1f draw_calls=%d objects=%d" % [Engine.get_frames_per_second(),
				1000.0 / maxf(Engine.get_frames_per_second(), 1), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)])
	if level.seated:
		_seated_t += dt
		_fade.color.a = minf(_seated_t * 1.2, 0.85)
	elif Input.is_action_just_pressed("restart_run") and Game.dev and false:
		pass
	_banner.visible = Game.dev and Game.assist_speed > 0.0
	if _banner.visible:
		_banner.text = "DEV TOOL: TAILWIND ASSIST %d m/s  (F8)" % int(Game.assist_speed)
	if Game.dev and level.pursuer and level.pursuer.dev_pin > 0.0 and not _banner.visible:
		_banner.visible = true
		_banner.text = "DEV TOOL: GAP PINNED AT %.1f s  (F7)" % level.pursuer.dev_pin
	_dev.visible = Game.dev and _show_gap
	if _dev.visible and level.pursuer:
		var p := level.pursuer
		var t := level.telemetry
		_dev.text = "DEV\nGAP %.2f s   phase %s   closeness %.2f\nspeed %.1f  (run avg %.1f / peak %.1f)\nusher avg-5s %.1f   last: %s\nz %.0f   chunk %s" % [
			p.gap, Pursuer.Phase.keys()[p.phase], p.closeness(), level.player.horizontal_speed(), t.avg_speed(), t.peak,
			p.avg_speed, p.last_reason, level.player.global_position.z, level.current_chunk().get("id", "-")]
