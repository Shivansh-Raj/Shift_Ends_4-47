class_name Hud
extends CanvasLayer
## Minimal HUD for M0/M1: crosshair, speed, dash charges, debug overlay and the
## click-to-start overlay. Built in code to keep scenes trivial.

var player: PlayerController

var _speed_label: Label
var _speed_bar: ColorRect
var _speed_bar_bg: ColorRect
var _dash_pips: Array[ColorRect] = []
var _power_boxes: Array[ColorRect] = []   # [freeze, ignite]
var _power_fills: Array[ColorRect] = []
var _debug_label: Label
var _overlay: Control
var _wall_hint: Label
var _hp_bar: ColorRect
var _hp_label: Label
var _hitmark: Control
var _hitmark_t := 0.0
var _hitmark_color := Color.WHITE
var _event_label: Label
var _event_t := 0.0
var _connected := false
var _sens_slider: HSlider
var _sens_label: Label


var hurt: HurtFx


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	if Game.run_mode and Game.new_art:
		hurt = HurtFx.new()
		hurt.name = "HurtFx"
		root.add_child(hurt)

	# crosshair
	var ch := ColorRect.new()
	ch.color = Color(1, 1, 1, 0.85)
	ch.size = Vector2(4, 4)
	ch.set_anchors_preset(Control.PRESET_CENTER)
	ch.position = Vector2(-2, -2)
	ch.pivot_offset = Vector2(2, 2)
	ch.anchor_left = 0.5; ch.anchor_right = 0.5; ch.anchor_top = 0.5; ch.anchor_bottom = 0.5
	ch.offset_left = -2; ch.offset_right = 2; ch.offset_top = -2; ch.offset_bottom = 2
	ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(ch)

	# speed readout (bottom-left)
	_speed_label = _label(root, Vector2(24, 0), 22)
	_speed_label.anchor_top = 1.0; _speed_label.anchor_bottom = 1.0
	_speed_label.offset_top = -64; _speed_label.offset_bottom = -34
	_speed_bar_bg = ColorRect.new()
	_speed_bar_bg.color = Color(0, 0, 0, 0.5)
	_speed_bar_bg.anchor_top = 1.0; _speed_bar_bg.anchor_bottom = 1.0
	_speed_bar_bg.offset_left = 24; _speed_bar_bg.offset_right = 244
	_speed_bar_bg.offset_top = -30; _speed_bar_bg.offset_bottom = -20
	_speed_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_speed_bar_bg)
	_speed_bar = ColorRect.new()
	_speed_bar.color = Color(0.6, 0.35, 1.0)
	_speed_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_speed_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speed_bar_bg.add_child(_speed_bar)

	# dash pips (bottom-centre)
	for i in 5:
		var pip := ColorRect.new()
		pip.anchor_left = 0.5; pip.anchor_right = 0.5; pip.anchor_top = 1.0; pip.anchor_bottom = 1.0
		pip.offset_left = -50 + i * 22; pip.offset_right = pip.offset_left + 18
		pip.offset_top = -44; pip.offset_bottom = -36
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(pip)
		_dash_pips.append(pip)
	# power cooldown boxes (Q freeze / E ignite), right of the dash pips
	for i in 2:
		var box := ColorRect.new()
		box.anchor_left = 0.5; box.anchor_right = 0.5; box.anchor_top = 1.0; box.anchor_bottom = 1.0
		box.offset_left = 30 + i * 30; box.offset_right = box.offset_left + 26
		box.offset_top = -58; box.offset_bottom = -34
		box.color = Color(0, 0, 0, 0.45)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(box)
		var fill := ColorRect.new()
		fill.anchor_top = 1.0; fill.anchor_bottom = 1.0; fill.anchor_right = 1.0
		fill.offset_top = 0; fill.offset_bottom = 0
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(fill)
		var lab := Label.new()
		lab.text = "Q" if i == 0 else "E"
		lab.add_theme_font_size_override("font_size", 14)
		lab.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(lab)
		_power_boxes.append(box)
		_power_fills.append(fill)

	# health bar (bottom-left, above speed)
	var hp_bg := ColorRect.new()
	hp_bg.color = Color(0, 0, 0, 0.5)
	hp_bg.anchor_top = 1.0; hp_bg.anchor_bottom = 1.0
	hp_bg.offset_left = 24; hp_bg.offset_right = 244
	hp_bg.offset_top = -100; hp_bg.offset_bottom = -86
	hp_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hp_bg)
	_hp_bar = ColorRect.new()
	_hp_bar.color = Color(0.95, 0.25, 0.3)
	_hp_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_bg.add_child(_hp_bar)
	_hp_label = _label(root, Vector2(24, 0), 16)
	_hp_label.anchor_top = 1.0; _hp_label.anchor_bottom = 1.0
	_hp_label.offset_top = -124; _hp_label.offset_bottom = -102
	if Game.run_mode:        # Run Mode has no HP: the Gap is your life (and is NOT shown)
		hp_bg.visible = false
		_hp_label.visible = false

	# hit marker (X around the crosshair)
	_hitmark = Control.new()
	_hitmark.anchor_left = 0.5; _hitmark.anchor_right = 0.5; _hitmark.anchor_top = 0.5; _hitmark.anchor_bottom = 0.5
	_hitmark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hitmark.modulate.a = 0.0
	root.add_child(_hitmark)
	for ang in [45.0, -45.0]:
		var bar := ColorRect.new()
		bar.color = Color.WHITE
		bar.size = Vector2(26, 3)
		bar.position = Vector2(-13, -1.5)
		bar.pivot_offset = Vector2(13, 1.5)
		bar.rotation_degrees = ang
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hitmark.add_child(bar)

	# event text (PARRY! / KILL / ...)
	_event_label = _label(root, Vector2.ZERO, 34)
	_event_label.anchor_left = 0.5; _event_label.anchor_right = 0.5
	_event_label.offset_left = -200; _event_label.offset_right = 200; _event_label.offset_top = 150
	_event_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_event_label.modulate.a = 0.0

	_wall_hint = _label(root, Vector2.ZERO, 18)
	_wall_hint.anchor_left = 0.5; _wall_hint.anchor_right = 0.5
	_wall_hint.offset_left = -150; _wall_hint.offset_right = 150; _wall_hint.offset_top = 60
	_wall_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# debug overlay (F1)
	_debug_label = _label(root, Vector2(24, 20), 15)
	_debug_label.visible = false

	_build_overlay(root)


func _label(parent: Control, pos: Vector2, font_size: int) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", Color(1, 1, 1))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _build_overlay(root: Control) -> void:
	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE   # clicks fall through to Main (capture); only the slider eats them
	root.add_child(_overlay)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.01, 0.05, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(dim)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.anchor_left = 0.5; box.anchor_right = 0.5; box.anchor_top = 0.5; box.anchor_bottom = 0.5
	box.offset_left = -330; box.offset_right = 330; box.offset_top = -330; box.offset_bottom = 330
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(box)

	var title := Label.new()
	title.text = "BAD OMEN"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color(0.75, 0.5, 1.0))
	box.add_child(title)
	var sub := Label.new()
	sub.text = ("ENDLESS RUN  ·  employee 0447" if Game.run_mode else "Movement Gym") + "\n\nCLICK TO PLAY"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 26)
	box.add_child(sub)
	var help := Label.new()
	help.text = "\nWASD move   Mouse look   Space jump (again in air = double jump)\n" \
		+ "C / Ctrl slide   F / Alt dash   Shift walk (auto-sprint is on)\n" \
		+ "LMB sword   RMB revolver   V parry (reflects orbs)   Q freeze   E ignite (on frozen = DETONATE)\n" \
		+ (("RUN MODE: never stop. SLIDE under orange-housed shutters, JUMP benches + low shutters,\n" \
		+ "cross pits (double jump / dash), parry or dash the Queue Jumpers. The Usher is behind you:\n" \
		+ "watch your SHADOW and the WINDOWS, listen for the KEYS.\n" \
		+ "SHOOT the Whistle-Blower before he blows, RING the gold bell (shoot / slash / parry) to jam shutters, BOUNCE on pink pads, SLIDE under dropping Crawlers.\n" \
		+ "A WHITE GLOVE rising from the bottom = DASH or SLIDE to knock it away.   R = run again   F9 = switch to the Movement Gym\n" \
		+ (("DEV: F4 force event   F6 gap number   F7 pin gap   F8 tailwind speed assist   F10 force chunk type\n") if Game.dev else "")) if Game.run_mode else \
		("Run at a VIOLET wall + hold forward = wall-run.   T rushers   Y echo   G flip gravity\n" \
		+ "1 / 2 Shoulder Vote   F3 cycle rule   F4 vote     F9 = switch to RUN MODE\n")) \
		+ ("F1 debug   F2 tuning   " if Game.dev else "") + "Esc release mouse"
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.add_theme_font_size_override("font_size", 16)
	help.add_theme_color_override("font_color", Color(0.8, 0.8, 0.85))
	box.add_child(help)

	var srow := HBoxContainer.new()
	srow.alignment = BoxContainer.ALIGNMENT_CENTER
	srow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(srow)
	_sens_label = Label.new()
	_sens_label.custom_minimum_size.x = 250
	_sens_label.add_theme_font_size_override("font_size", 20)
	srow.add_child(_sens_label)
	_sens_slider = HSlider.new()
	_sens_slider.min_value = 0.25
	_sens_slider.max_value = 4.0
	_sens_slider.step = 0.05
	_sens_slider.custom_minimum_size = Vector2(300, 28)
	_sens_slider.value = Game.mouse_sens
	_sens_slider.value_changed.connect(func(v: float) -> void:
		Game.mouse_sens = v)
	_sens_slider.drag_ended.connect(func(_c: bool) -> void: Game.save_settings())
	srow.add_child(_sens_slider)
	Game.settings_changed.connect(_refresh_sens)
	_refresh_sens()

	# comfort / performance settings (saved)
	_setting_row(box, "Hit-stop", 0.0, 1.5, 0.05, func() -> float: return Game.hitstop_scale, func(v: float) -> void: Game.hitstop_scale = v, "%.2f")
	_setting_row(box, "Screen shake", 0.0, 1.5, 0.05, func() -> float: return Game.shake_scale, func(v: float) -> void: Game.shake_scale = v, "%.2f")
	_setting_row(box, "Pixel grid (internal height)", 180.0, 450.0, 45.0, func() -> float: return float(Game.render_height), func(v: float) -> void: Game.render_height = int(v), "%dp")
	_setting_row(box, "Volume", 0.0, 1.0, 0.05, func() -> float: return Game.volume, func(v: float) -> void:
		Game.volume = v
		AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.001))), "%.2f")
	var cr := CheckBox.new()
	cr.text = "Comfort roll (gentler 0.9 s gravity rewrite)   [F11]"
	cr.button_pressed = Game.comfort_roll
	cr.add_theme_font_size_override("font_size", 18)
	cr.toggled.connect(func(on: bool) -> void:
		Game.comfort_roll = on
		Game.save_settings())
	box.add_child(cr)
	# gore-chaos content settings (looks only)
	var crow := HBoxContainer.new()
	crow.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(crow)
	var bl := Label.new()
	bl.text = "Brutality"
	bl.add_theme_font_size_override("font_size", 18)
	crow.add_child(bl)
	var bo := OptionButton.new()
	for nm in ["Off", "Stylised", "Extreme"]:
		bo.add_item(nm)
	bo.select(Game.brutality)
	bo.item_selected.connect(func(i: int) -> void:
		Game.set_brutality(i)
		Game.save_settings())
	Game.content_changed.connect(func() -> void: bo.select(Game.brutality))
	crow.add_child(bo)
	var dc := CheckBox.new()
	dc.text = "Disturbing imagery"
	dc.button_pressed = Game.disturbing
	dc.add_theme_font_size_override("font_size", 18)
	dc.toggled.connect(func(on: bool) -> void:
		Game.set_disturbing(on)
		Game.save_settings())
	crow.add_child(dc)
	var mrow := HBoxContainer.new()
	mrow.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(mrow)
	var mb := Button.new()
	mb.text = "Main menu"
	mb.add_theme_font_size_override("font_size", 18)
	mb.pressed.connect(func() -> void: _menu("menu"))
	mrow.add_child(mb)
	if Game.run_mode:
		var brow := HBoxContainer.new()
		brow.alignment = BoxContainer.ALIGNMENT_CENTER
		box.add_child(brow)
		for b in [["Restart run", "restart"], ["Replay the tutorial", "tutorial"], ["Replay the prologue", "prologue"], ["Quit", "quit"]]:
			var bt := Button.new()
			bt.text = b[0]
			bt.add_theme_font_size_override("font_size", 18)
			var what: String = b[1]
			bt.pressed.connect(func() -> void: _menu(what))
			brow.add_child(bt)
	var sh := CheckBox.new()
	sh.text = "Shadows (turn OFF if the game is choppy)"
	sh.button_pressed = Game.shadows_on
	sh.add_theme_font_size_override("font_size", 18)
	sh.toggled.connect(func(on: bool) -> void:
		Game.shadows_on = on
		Game.save_settings())
	box.add_child(sh)


## pause menu buttons (Run Mode)
func _menu(what: String) -> void:
	if what == "quit":
		Game.save_settings()
		get_tree().quit()
		return
	if what == "menu":
		Game.save_settings()
		get_tree().paused = false
		Game.cutscene = false
		get_tree().reload_current_scene()      # Main shows the home screen again
		return
	if what == "prologue":
		Prologue.play(get_parent(), true)          # replay: back to this menu afterwards
		return
	var lvl := get_tree().get_first_node_in_group("run_level") as RunLevel
	if lvl == null:
		return
	lvl.want_tutorial = what == "tutorial"
	lvl.start_run()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _setting_row(parent: Control, title: String, lo: float, hi: float, step: float, getter: Callable, setter: Callable, fmt: String) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)
	var l := Label.new()
	l.custom_minimum_size.x = 250
	l.add_theme_font_size_override("font_size", 20)
	row.add_child(l)
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = step
	sl.custom_minimum_size = Vector2(300, 28)
	sl.value = getter.call()
	var refresh := func() -> void: l.text = ("%s  " + fmt) % [title, getter.call()]
	refresh.call()
	sl.value_changed.connect(func(v: float) -> void:
		setter.call(v)
		refresh.call())
	sl.drag_ended.connect(func(_c: bool) -> void: Game.save_settings())
	row.add_child(sl)


func _refresh_sens() -> void:
	_sens_label.text = "Mouse sensitivity  %.2f" % Game.mouse_sens
	if absf(_sens_slider.value - Game.mouse_sens) > 0.001:
		_sens_slider.set_value_no_signal(Game.mouse_sens)


func set_overlay_visible(v: bool) -> void:
	_overlay.visible = v


func toggle_debug() -> void:
	_debug_label.visible = not _debug_label.visible
	Game.debug_visible = _debug_label.visible


func _process(_dt: float) -> void:
	if player == null:
		player = get_tree().get_first_node_in_group("player") as PlayerController
		if player == null:
			return
	if not _connected and player.combat:
		_connected = true
		player.combat.hit_landed.connect(_on_hit)
		player.combat.parried.connect(func() -> void: _event("PARRY!", Color(0.6, 1.0, 1.0)))
		player.dodged.connect(func() -> void: _event("DODGE", Color(0.5, 0.9, 1.0)))
	var hp_frac := clampf(player.health / player.max_health, 0.0, 1.0)
	_hp_bar.anchor_right = hp_frac
	_hp_label.text = "HP %d" % int(ceil(player.health))
	_hitmark_t = maxf(0.0, _hitmark_t - _dt * 6.0)
	_hitmark.modulate = Color(_hitmark_color.r, _hitmark_color.g, _hitmark_color.b, clampf(_hitmark_t, 0.0, 1.0))
	_event_t = maxf(0.0, _event_t - _dt * 1.6)
	_event_label.modulate.a = clampf(_event_t * 2.0, 0.0, 1.0)
	var sp := player.horizontal_speed()
	_speed_label.text = "%d m/s" % int(round(sp))
	var frac := clampf(sp / 24.0, 0.0, 1.0)
	_speed_bar.anchor_right = frac
	_speed_bar.color = Color(0.6, 0.35, 1.0).lerp(Color(1.0, 0.35, 0.3), clampf((sp - 12.0) / 12.0, 0.0, 1.0))
	var charges := player.dash_charges_float()
	for i in _dash_pips.size():
		var pip := _dash_pips[i]
		pip.visible = i < player.cfg.dash_charges
		var fill := clampf(charges - i, 0.0, 1.0)
		pip.color = Color(0.35, 0.95, 1.0, 0.95) if fill >= 1.0 else Color(0.2, 0.3, 0.4, 0.35 + fill * 0.4)
	var pw := player.combat.powers
	var fr := [pw.freeze_frac(), pw.ignite_frac()]
	var cols := [Color(0.4, 0.9, 1.0), Color(1.0, 0.5, 0.15)]
	for i in 2:
		var f: float = clampf(fr[i], 0.0, 1.0)
		var h := _power_boxes[i].size.y if _power_boxes[i].size.y > 0.0 else 24.0
		_power_fills[i].offset_top = -h * f
		var c: Color = cols[i]
		_power_fills[i].color = Color(c.r, c.g, c.b, 0.95 if f >= 1.0 else 0.35)
	if _debug_label.visible:
		_debug_label.text = "%d fps | internal %s\n%s\nG: flip gravity (%s)  R: respawn" % [
			Engine.get_frames_per_second(), str(get_viewport().get_visible_rect().size),
			player.debug_text(), str(Game.gravity_dir)]


func _on_hit(kind: String, weak: bool, killed: bool) -> void:
	_hitmark_t = 1.0
	_hitmark_color = Color(1.0, 0.3, 0.3) if (weak or killed) else Color.WHITE
	if kind == "detonate":
		_event("DETONATE!", Color(1.0, 0.65, 0.2))
	elif killed:
		_event("KILL", Color(1.0, 0.45, 0.45))
	elif weak:
		_event("WEAK SPOT", Color(1.0, 0.5, 0.4))
	elif kind == "freeze":
		_event("FROZEN", Color(0.5, 0.9, 1.0))
	elif kind == "ignite":
		_event("IGNITED", Color(1.0, 0.55, 0.2))
	elif kind == "heavy":
		_event("LAUNCH", Color(1.0, 0.85, 0.4))
	elif kind == "reflect":
		_event("REFLECTED", Color(0.8, 0.7, 1.0))


func _event(text: String, color: Color) -> void:
	_event_label.text = text
	_event_label.add_theme_color_override("font_color", color)
	_event_t = 1.0
