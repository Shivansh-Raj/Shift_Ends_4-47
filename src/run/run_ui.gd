class_name RunUi
extends CanvasLayer
## Run Mode overlay: the SEATED screen (M1a: minimal; the house-lights scene is M1b) and the DEV tools:
##   F6  Gap readout (exact number)        F8  tailwind assist cycle OFF/12/16/20/22 m/s
## Dev tools exist only when Game.dev (debug builds, --dev, or ?dev on the web build). They never
## appear in normal play, and the Gap number is never part of the real HUD.

var level: RunLevel
var _dev: Label
var _banner: Label
var _glove: ReachGlove
var _was_reaching := false
var _score: Label       ## M6: Stubs, best chain, personal best
var _frag: Label        ## M6: the memory fragment you just earned
var counter: CounterView
var strip: FragmentStrip       ## story-3: the fragment as comic panels
var _report_note := ""
var _seated: Control
var _stats: Label
var _prompt: Label
var _head: Label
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
	_glove = ReachGlove.new()
	root.add_child(_glove)
	level.pursuer.reach_broken.connect(_on_reach_broken)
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
	_head = _mk(_seated, 30, Color(1.0, 0.88, 0.6))
	_stats = _mk(_seated, 20, Color(0.9, 0.9, 0.85))
	_prompt = _mk(_seated, 26, Color(1.0, 0.95, 0.8))
	_score = _mk(_seated, 22, Color(1.0, 0.85, 0.45))
	_score.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_score.offset_left = -440; _score.offset_right = 440; _score.offset_top = 30; _score.offset_bottom = 110
	_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_frag = _mk(_seated, 18, Color(0.85, 0.92, 1.0))
	_frag.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_frag.offset_left = -420; _frag.offset_right = 420; _frag.offset_top = 184; _frag.offset_bottom = 300
	_frag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	strip = FragmentStrip.new()
	_seated.add_child(strip)
	counter = CounterView.new()
	root.add_child(counter)
	var y := [-170.0, -20.0, 120.0]
	for i in 3:
		var l: Label = [_head, _stats, _prompt][i]
		l.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		l.offset_left = -440; l.offset_right = 440
		l.offset_top = y[i]; l.offset_bottom = y[i] + 120
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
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
	_glove.amount = 0.0
	_glove.knock = 0.0


func _on_ended(rec: Dictionary) -> void:
	_seated.visible = true
	_seated_t = 0.0
	_head.text = "YOUR SEAT, PLEASE.\nTHE SHOW WILL BEGIN SHORTLY."
	_stats.text = "%d m    %.0f s    avg %.1f m/s    peak %.1f m/s" % [
		rec.get("distance_m", 0), rec.get("time_s", 0), rec.get("avg_speed", 0), rec.get("peak_speed", 0)]
	_prompt.text = "AGAIN?   [SPACE]          THE COUNTER  [C]          INCIDENT REPORT  [I]"
	var m: Dictionary = level.last_meta
	var r: Dictionary = m.get("run", {})
	_score.text = "+%d STUBS   (total %d)     BEST CHAIN x%d     KILLS %d     NEAR-MISSES %d%s" % [m.get("stubs", 0), m.get("total_stubs", 0), r.get("best_chain", 0), r.get("kills", 0), r.get("near_misses", 0), "\nPERSONAL BEST" if m.get("pb", false) else ""]
	var fr: Dictionary = m.get("fragment", {})
	_frag.text = "" if fr.is_empty() else "MEMORY FRAGMENT: %s  (%s)\n%s" % [fr.title, Companions.display_name(String(fr.voiced_by)), "\n".join(fr.text)]
	_layout_seated(not fr.is_empty())
	if fr.is_empty():
		strip.clear()
	else:
		strip.show_fragment(fr)
		strip.position = Vector2((_seated.size.x - strip.size.x) * 0.5, 10.0)      # centred at the top
		strip.modulate.a = 0.0
	_score.modulate.a = 0.0
	_frag.modulate.a = 0.0
	_head.modulate.a = 0.0
	_stats.modulate.a = 0.0
	_prompt.modulate.a = 0.0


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
	elif event.is_action_pressed("debug_chunk"):
		var ids := [""] + ChunkLib.IDS
		var k := ids.find(level.dev_chunk)
		level.dev_force_chunk(ids[(k + 1) % ids.size()])
	elif event.is_action_pressed("comfort_roll"):
		Game.comfort_roll = not Game.comfort_roll
		Game.save_settings()
		Juice.play("dash_ready", -10.0)
		_banner.visible = true
		_banner.text = "COMFORT ROLL: %s (gravity rewrites roll %s)" % ["ON" if Game.comfort_roll else "OFF", "slowly over 0.9 s" if Game.comfort_roll else "in 0.4 s"]
		_comfort_t = 2.5
	elif event.is_action_pressed("debug_assist"):
		var i := ASSIST_STEPS.find(Game.assist_speed)
		Game.assist_speed = ASSIST_STEPS[(i + 1) % ASSIST_STEPS.size()]


func _write_report() -> void:
	var m: Dictionary = level.last_meta
	var run: Dictionary = m.get("run", {}).duplicate()
	run["pb"] = m.get("pb", false)
	var card := IncidentReport.compose(run, m.get("quip", []))
	var path: String = await IncidentReport.render(self, card)
	_prompt.text = "INCIDENT REPORT SAVED:  %s" % path


## With a memory fragment (panels on top, its words under them) the rest of the Seated screen moves down; without one it
## sits centred. Offsets are from the centre of the 720-high canvas.
func _layout_seated(with_fragment: bool) -> void:
	var y: Array = [-50.0, 38.0, 172.0, 78.0] if with_fragment else [-170.0, -20.0, 120.0, 30.0]
	for i in 3:
		var l: Label = [_head, _stats, _prompt][i]
		l.offset_top = y[i]
		l.offset_bottom = y[i] + (84.0 if i == 0 else 40.0)
	_score.offset_top = y[3]
	_score.offset_bottom = y[3] + 70.0


func _on_reach_broken() -> void:
	_glove.knock = 1.0
	level.player.combat.viewmodel.shove()
	Juice.play("reach_break", -4.0)
	Juice.flash(Color(1.0, 0.95, 0.8), 0.3)
	Juice.shake(0.3)


func _unhandled_input(event: InputEvent) -> void:
	if level.seated and counter.visible:
		return
	if level.seated and _seated_t > 0.4 and event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).keycode == KEY_C:
			counter.open()
			get_viewport().set_input_as_handled()
			return
		if (event as InputEventKey).keycode == KEY_I:
			_write_report()
			get_viewport().set_input_as_handled()
			return
	if level.seated and _seated_t > 0.4:
		var go: bool = event.is_action_pressed("restart_run") or event.is_action_pressed("jump") \
			or (event is InputEventMouseButton and event.pressed)
		if go:
			level.start_run()
			get_viewport().set_input_as_handled()


var _perf_t := 0.0
var _comfort_t := 0.0


func _process(dt: float) -> void:
	if Game.dev:
		_perf_t += dt
		if _perf_t >= 5.0:
			_perf_t = 0.0
			print("PERF fps=%d frame_ms=%.1f draw_calls=%d objects=%d" % [Engine.get_frames_per_second(),
				1000.0 / maxf(Engine.get_frames_per_second(), 1), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)])
	var ra := level.pursuer.reach_amount() if not level.seated else 0.0
	if ra > 0.0 and not _was_reaching:
		Juice.play("reach_in", -10.0)
	_was_reaching = ra > 0.0
	_glove.amount = ra
	if level.seated:
		_seated_t += dt
		_fade.color.a = minf(_seated_t * 0.9, 0.55)
		_head.modulate.a = clampf((_seated_t - 0.5) * 2.0, 0.0, 1.0)
		_stats.modulate.a = clampf((_seated_t - 0.9) * 2.0, 0.0, 1.0)
		_prompt.modulate.a = clampf((_seated_t - 1.3) * 2.0, 0.0, 1.0) * (0.75 + 0.25 * sin(_seated_t * 5.0))
		_score.modulate.a = clampf((_seated_t - 1.0) * 2.0, 0.0, 1.0)
		_frag.modulate.a = clampf((_seated_t - 1.6) * 1.5, 0.0, 1.0)
		strip.modulate.a = _frag.modulate.a            # the panels fade in with their words
	elif Input.is_action_just_pressed("restart_run") and Game.dev and false:
		pass
	_comfort_t -= dt
	if _comfort_t > 0.0:
		return
	_banner.visible = Game.dev and Game.assist_speed > 0.0
	if _banner.visible:
		_banner.text = "DEV TOOL: TAILWIND ASSIST %d m/s  (F8)" % int(Game.assist_speed)
	if Game.dev and level.dev_chunk != "" and not _banner.visible:
		_banner.visible = true
		_banner.text = "DEV TOOL: ONLY '%s' CHUNKS  (F10 cycles)" % level.dev_chunk
	if Game.dev and level.pursuer and level.pursuer.dev_pin > 0.0 and not _banner.visible:
		_banner.visible = true
		_banner.text = "DEV TOOL: GAP PINNED AT %.1f s  (F7)" % level.pursuer.dev_pin
	_dev.visible = Game.dev and _show_gap
	if _dev.visible and level.pursuer:
		var p := level.pursuer
		var t := level.telemetry
		_dev.text = "DEV\nGAP %.2f s   phase %s   closeness %.2f\nspeed %.1f  (run avg %.1f / peak %.1f)\nusher avg-5s %.1f   last: %s\nz %.0f   chunk %s\nfps %d   frame %.1f ms   draw calls %d   objects %d" % [
			p.gap, Pursuer.Phase.keys()[p.phase], p.closeness(), level.player.horizontal_speed(), t.avg_speed(), t.peak,
			p.avg_speed, p.last_reason, level.player.global_position.z, level.current_chunk().get("id", "-"),
			Engine.get_frames_per_second(), 1000.0 / maxf(Engine.get_frames_per_second(), 1),
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)]
