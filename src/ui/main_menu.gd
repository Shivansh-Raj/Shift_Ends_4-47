class_name MainMenu
extends CanvasLayer
## THE HOME SCREEN. Shown at launch (after the first-launch content notice, before the loading screen) and from the Esc menu's
## "Main menu". It only decides WHAT to start; the game itself is untouched. `chosen(intent)` fires once with one of:
##   "endless"   Run Mode: a normal endless run                      (the guided first run still happens on a fresh save)
##   "story"     THE NIGHT SHIFT: the comic prologue, then a run     (the narrative path; fragments are found by playing)
##   "training"  Run Mode, started as the guided tutorial run
##   "gym"       the Movement Gym sandbox (no Usher)
##   "shift"     THE SHIFT, the office game that will replace the runner (dev builds only while it is being built;
##               docs/office/PLAN.md). Main hands it to OfficeMain; Game.run_mode is left alone.
## MEMORY FRAGMENTS (the Counter), SETTINGS and QUIT are handled inside the menu. Keyboard: Up/Down + Enter. Mouse: click.
## Motion is slow and low-contrast on purpose (no flashes); the corridor drifts, one tube fails now and then.

signal chosen(intent: String)

const CREAM := Color(0.93, 0.89, 0.76)
const DIM := Color(0.62, 0.6, 0.52)
const ITEMS := [
	["shift", "THE SHIFT (dev)", "The office game, in development. Dev builds only."],
	["endless", "ENDLESS RUN", "Run until the Usher catches you."],
	["story", "STORY", "THE NIGHT SHIFT: the prologue, then your first run."],
	["training", "TRAINING", "The guided first run: jump, slide, fight, and what the glove means."],
	["fragments", "MEMORY FRAGMENTS", ""],
	["gym", "MOVEMENT GYM", "A sandbox for movement and combat. No Usher, no chase."],
	["settings", "SETTINGS", "Volume, mouse, comfort and content."],
	["quit", "QUIT", ""],
]

var _backdrop: MenuBackdrop
var _col: VBoxContainer
var _buttons := {}                  ## id -> Button
var _hint: Label
var _settings: VBoxContainer
var _counter: CounterView
var _title: Label
var _eyes: Label
var _t := 0.0
var _hum: AudioStreamPlayer
var _done := false
var _first_focus: Control


## the menu is a launch feature: tests, the capture tools and "--nomenu" go straight in
static func needed() -> bool:
	if Game.is_test or Game.menu_skip_once:
		return false
	return not (OS.get_cmdline_user_args().has("--nomenu") or OS.get_cmdline_args().has("--nomenu"))


## what each intent means for the launch (kept pure so it can be tested)
static func resolve(intent: String) -> Dictionary:
	return {
		"run_mode": intent != "gym",
		"prologue": intent == "story",
		"tutorial": intent == "training",
	}


## "Best 1234 m · 12 runs", "Fragments 2 of 9": the state lines under the items
static func status(id: String) -> String:
	Progress.ensure()
	match id:
		"endless":
			var runs := Progress.count("runs")
			if runs == 0:
				return "Your first run is the guided one."
			return "Best %d m  ·  %d run%s" % [int(Progress.data.best.distance), runs, "" if runs == 1 else "s"]
		"fragments":
			var frs := Meta.load_fragments()
			var have: Array = Progress.data.fragments
			return "%d of %d found. Read them at the Counter." % [frs.filter(func(f: Dictionary) -> bool: return have.has(f.id)).size(), frs.size()]
		"story":
			return "Seen. Play it again, then run." if Progress.flag("prologue_seen") else "Begin here."
		"quit":
			return "Your seat will be kept."
	for it: Array in ITEMS:
		if it[0] == id:
			return String(it[2])
	return ""


func _ready() -> void:
	layer = 48
	process_mode = Node.PROCESS_MODE_ALWAYS
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_backdrop = MenuBackdrop.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_title = Label.new()
	_title.text = "BAD OMEN"
	_title.position = Vector2(88, 70)
	_title.add_theme_font_size_override("font_size", 92)
	_title.add_theme_color_override("font_color", CREAM)
	_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_title.add_theme_constant_override("outline_size", 8)
	root.add_child(_title)
	_eyes = Label.new()
	_eyes.text = "( )"
	_eyes.position = Vector2(96, 178)
	_eyes.add_theme_font_size_override("font_size", 34)
	_eyes.add_theme_color_override("font_color", DIM)
	root.add_child(_eyes)

	_col = VBoxContainer.new()
	_col.position = Vector2(96, 262)
	_col.custom_minimum_size = Vector2(420, 0)
	_col.add_theme_constant_override("separation", 6)
	root.add_child(_col)
	for it: Array in ITEMS:
		if it[0] == "quit" and OS.has_feature("web"):
			continue
		if it[0] == "shift" and not Game.dev:
			continue
		var b := _mk_button(String(it[1]))
		var id: String = it[0]
		b.pressed.connect(_pick.bind(id))
		b.focus_entered.connect(_on_focus.bind(id))
		b.mouse_entered.connect(func() -> void: b.grab_focus())
		_col.add_child(b)
		_buttons[id] = b

	_hint = Label.new()
	_hint.position = Vector2(96, 634)
	_hint.custom_minimum_size = Vector2(700, 0)
	_hint.add_theme_font_size_override("font_size", 19)
	_hint.add_theme_color_override("font_color", DIM)
	root.add_child(_hint)
	var keys := Label.new()
	keys.text = "Up / Down + Enter, or click.        PLEASE REMAIN SEATED."
	keys.position = Vector2(96, 680)
	keys.add_theme_font_size_override("font_size", 14)
	keys.add_theme_color_override("font_color", Color(0.45, 0.44, 0.4))
	root.add_child(keys)

	_build_settings(root)
	_counter = CounterView.new()
	_counter.visibility_changed.connect(func() -> void:
		if not _counter.visible:
			_show_main(true))
	add_child(_counter)

	_hum = AudioStreamPlayer.new()
	_hum.stream = SfxSynth.get_sfx("pr_hvac_loop")
	_hum.volume_db = -24.0
	add_child(_hum)
	_hum.play()

	_title.modulate.a = 0.0
	_col.modulate.a = 0.0
	create_tween().tween_property(_title, "modulate:a", 1.0, 1.1)
	create_tween().tween_property(_col, "modulate:a", 1.0, 0.8).set_delay(0.5)
	_buttons.endless.grab_focus.call_deferred()


func _mk_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(420, 44)
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", 24)
	b.add_theme_color_override("font_color", DIM)
	b.add_theme_color_override("font_hover_color", CREAM)
	b.add_theme_color_override("font_focus_color", CREAM)
	b.add_theme_color_override("font_pressed_color", Color(1, 0.95, 0.8))
	var flat := StyleBoxFlat.new()
	flat.bg_color = Color(0, 0, 0, 0)
	flat.content_margin_left = 22
	var on := StyleBoxFlat.new()
	on.bg_color = Color(0.93, 0.89, 0.76, 0.08)
	on.border_color = CREAM
	on.border_width_left = 4
	on.content_margin_left = 18
	for sn in ["normal", "disabled"]:
		b.add_theme_stylebox_override(sn, flat)
	for sn in ["hover", "focus", "pressed"]:
		b.add_theme_stylebox_override(sn, on)
	return b


func _on_focus(id: String) -> void:
	_hint.text = status(id)
	if _t > 0.2:
		Juice.play("pr_type", -22.0)


func _pick(id: String) -> void:
	if _done:
		return
	match id:
		"fragments":
			_col.visible = false
			_hint.visible = false
			_counter.open()
		"settings":
			_col.visible = false
			_hint.visible = false
			_settings.visible = true
			_first_focus.grab_focus()
		"quit":
			Game.save_settings()
			get_tree().quit()
		_:
			_done = true
			Game.save_settings()
			chosen.emit(id)


func _show_main(focus_fragments := false) -> void:
	_settings.visible = false
	_col.visible = true
	_hint.visible = true
	var b: Button = _buttons.fragments if focus_fragments else _buttons.settings
	b.grab_focus()


func _build_settings(root: Control) -> void:
	_settings = VBoxContainer.new()
	_settings.position = Vector2(96, 250)
	_settings.custom_minimum_size = Vector2(600, 0)
	_settings.add_theme_constant_override("separation", 12)
	_settings.visible = false
	root.add_child(_settings)
	var head := Label.new()
	head.text = "SETTINGS"
	head.add_theme_font_size_override("font_size", 28)
	head.add_theme_color_override("font_color", CREAM)
	_settings.add_child(head)
	_slider("Volume", 0.0, 1.0, 0.05, func() -> float: return Game.volume, func(v: float) -> void:
		Game.volume = v
		AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.001))), "%.2f")
	_slider("Mouse sensitivity", 0.25, 4.0, 0.05, func() -> float: return Game.mouse_sens, func(v: float) -> void: Game.mouse_sens = v, "%.2f")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_settings.add_child(row)
	var bl := Label.new()
	bl.text = "Brutality"
	bl.custom_minimum_size = Vector2(230, 0)
	bl.add_theme_font_size_override("font_size", 20)
	row.add_child(bl)
	var bo := OptionButton.new()
	for nm in ["Off", "Stylised", "Extreme"]:
		bo.add_item(nm)
	bo.select(Game.brutality)
	bo.item_selected.connect(func(i: int) -> void:
		Game.set_brutality(i)
		Game.save_settings())
	row.add_child(bo)
	_check("Disturbing imagery", Game.disturbing, func(on: bool) -> void: Game.set_disturbing(on))
	_check("Comfort roll (gentler gravity rewrite)", Game.comfort_roll, func(on: bool) -> void: Game.comfort_roll = on)
	_check("Shadows (turn off if the game is choppy)", Game.shadows_on, func(on: bool) -> void: Game.shadows_on = on)
	var back := _mk_button("BACK")
	back.custom_minimum_size = Vector2(220, 44)
	back.pressed.connect(func() -> void:
		Game.save_settings()
		_show_main())
	_settings.add_child(back)


func _slider(title: String, lo: float, hi: float, step: float, getter: Callable, setter: Callable, fmt: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_settings.add_child(row)
	var l := Label.new()
	l.custom_minimum_size = Vector2(230, 0)
	l.add_theme_font_size_override("font_size", 20)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = getter.call()
	s.custom_minimum_size = Vector2(300, 28)
	s.focus_mode = Control.FOCUS_ALL
	var refresh := func() -> void: l.text = ("%s  " + fmt) % [title, getter.call()]
	refresh.call()
	s.value_changed.connect(func(v: float) -> void:
		setter.call(v)
		refresh.call())
	s.drag_ended.connect(func(_c: bool) -> void: Game.save_settings())
	row.add_child(s)
	if _first_focus == null:
		_first_focus = s


func _check(text: String, on: bool, cb: Callable) -> void:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = on
	c.add_theme_font_size_override("font_size", 19)
	c.toggled.connect(func(v: bool) -> void:
		cb.call(v)
		Game.save_settings())
	_settings.add_child(c)


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel") and _settings.visible:
		Game.save_settings()
		_show_main()
		get_viewport().set_input_as_handled()


func _process(dt: float) -> void:
	_t += dt
	# the eyelids in the sub-title open a crack, rarely
	var phase := fmod(_t, 9.0)
	_eyes.text = "( . )" if phase > 8.2 and phase < 8.7 else "( )"


## the corridor behind the menu: one-point perspective, drifting forward very slowly, ceiling tubes, one failing now and then,
## a far door with a tall figure that is only sometimes standing in it (not at all with Disturbing imagery off)
class MenuBackdrop extends Control:
	const DEPTHS := 16
	var _t := 0.0

	func _process(dt: float) -> void:
		_t += dt
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var vp := Vector2(w * 0.66, h * 0.47)
		var fog := Color(0.02, 0.025, 0.03)
		draw_rect(Rect2(Vector2.ZERO, size), fog)
		var drift := fmod(_t * 0.16, 1.0)
		var hx := w * 0.55
		var hy := h * 0.62
		var scale_at := func(j: float) -> float: return pow(0.80, j)
		# far to near, so nearer quads paint over farther ones
		for j in range(DEPTHS, -1, -1):
			var s_in: float = scale_at.call(j + 1.0 - drift)
			var s_out: float = scale_at.call(j - drift)
			var tint := clampf(1.0 - float(j) / DEPTHS, 0.0, 1.0)
			var iL := vp.x - hx * s_in
			var iR := vp.x + hx * s_in
			var iT := vp.y - hy * s_in
			var iB := vp.y + hy * s_in
			var oL := vp.x - hx * s_out
			var oR := vp.x + hx * s_out
			var oT := vp.y - hy * s_out
			var oB := vp.y + hy * s_out
			var wall := Color(0.13, 0.17, 0.14).lerp(fog, 1.0 - tint)
			var floor_c := Color(0.1, 0.085, 0.07).lerp(fog, 1.0 - tint)
			var ceil_c := Color(0.12, 0.13, 0.12).lerp(fog, 1.0 - tint)
			draw_colored_polygon(PackedVector2Array([Vector2(oL, oT), Vector2(iL, iT), Vector2(iL, iB), Vector2(oL, oB)]), wall)
			draw_colored_polygon(PackedVector2Array([Vector2(oR, oT), Vector2(iR, iT), Vector2(iR, iB), Vector2(oR, oB)]), wall.darkened(0.15))
			draw_colored_polygon(PackedVector2Array([Vector2(oL, oB), Vector2(iL, iB), Vector2(iR, iB), Vector2(oR, oB)]), floor_c)
			draw_colored_polygon(PackedVector2Array([Vector2(oL, oT), Vector2(iL, iT), Vector2(iR, iT), Vector2(oR, oT)]), ceil_c)
			# the seams between segments
			var seam := Color(0, 0, 0, 0.5 * tint)
			draw_rect(Rect2(Vector2(oL, oT), Vector2(oR - oL, oB - oT)), seam, false, 2.0)
			# a tube on every other ceiling segment
			if j % 2 == 0:
				var k := (j + int(_t * 0.16)) % 7
				var level := _tube_level(k)
				var a := Color(0.88, 0.86, 0.62, 0.55 * level * tint)
				var tl := Vector2(vp.x - hx * 0.16 * s_out, oT + (oB - oT) * 0.02)
				var tr := Vector2(vp.x + hx * 0.16 * s_out, oT + (oB - oT) * 0.02)
				var bl := Vector2(vp.x - hx * 0.16 * s_in, iT)
				var br := Vector2(vp.x + hx * 0.16 * s_in, iT)
				draw_colored_polygon(PackedVector2Array([tl, tr, br, bl]), a)
		# the far door
		var dw := w * 0.02
		var dh := h * 0.07
		var glow := 0.55 + 0.1 * sin(_t * 0.9)
		draw_rect(Rect2(vp - Vector2(dw, dh * 0.5), Vector2(dw * 2.0, dh)), Color(0.95, 0.8, 0.45, glow))
		if Game.disturbing and _figure_alpha() > 0.0:
			var fa := _figure_alpha()
			draw_rect(Rect2(vp - Vector2(dw * 0.22, dh * 0.5), Vector2(dw * 0.44, dh)), Color(0.0, 0.0, 0.0, fa))
			draw_circle(vp - Vector2(0, dh * 0.5 - dw * 0.2), dw * 0.22, Color(0.0, 0.0, 0.0, fa))
		# a vignette, and a darker left side for the menu text
		for i in 14:
			var f := float(i) / 14.0
			draw_rect(Rect2(Vector2(f * 90.0, f * 60.0), size - Vector2(f * 180.0, f * 120.0)), Color(0, 0, 0, 0.05), false, 70.0)
		for i in 28:                                       # a soft dark side for the text (no hard edge)
			var f2 := float(i) / 28.0
			draw_rect(Rect2(0, 0, w * (0.66 - f2 * 0.5), h), Color(0.015, 0.02, 0.022, 0.034))

	## 0..1: a steady tube, except that now and then one dims and comes back (smooth, no strobing)
	func _tube_level(k: int) -> float:
		var cycle := fmod(_t + k * 3.7, 23.0)
		if k == 3 and cycle > 20.0:
			return 0.35 + 0.25 * (0.5 + 0.5 * sin((cycle - 20.0) * 6.0))
		return 1.0

	func _figure_alpha() -> float:
		var c := fmod(_t, 34.0)
		if c < 26.0:
			return 0.0
		return sin((c - 26.0) / 8.0 * PI) * 0.9
