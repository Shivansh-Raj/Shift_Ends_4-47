class_name TuningPanel
extends PanelContainer
## Live tuning (F2). Auto-generates sliders from any Resource's @export
## properties, so new config resources get a panel for free. Changes apply
## instantly to the running game. "Copy values" puts `name = value` lines on the
## clipboard (paste into the .tres); "Save to .tres" writes directly when running
## from the project folder on desktop.

var _entries: Array[Dictionary] = []   # {res, name, widget, default}


func setup(resources: Array, titles: Array) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	anchor_left = 1.0
	offset_left = -420
	offset_right = 0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.02, 0.09, 0.92)
	add_theme_stylebox_override("panel", sb)

	var outer := VBoxContainer.new()
	add_child(outer)
	var head := Label.new()
	head.text = "TUNING  (F2 to close)"
	head.add_theme_font_size_override("font_size", 16)
	outer.add_child(head)

	# mouse sensitivity first: it's the one setting everyone touches
	var srow := HBoxContainer.new()
	outer.add_child(srow)
	var sl := Label.new()
	sl.text = "Mouse sensitivity"
	sl.custom_minimum_size.x = 150
	srow.add_child(sl)
	var ss := HSlider.new()
	ss.min_value = 0.25
	ss.max_value = 4.0
	ss.step = 0.05
	ss.value = Game.mouse_sens
	ss.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	srow.add_child(ss)
	var sv := Label.new()
	sv.text = "%.2f" % Game.mouse_sens
	sv.custom_minimum_size.x = 44
	srow.add_child(sv)
	ss.value_changed.connect(func(v: float) -> void:
		Game.mouse_sens = v
		sv.text = "%.2f" % v)
	ss.drag_ended.connect(func(_c: bool) -> void: Game.save_settings())

	var buttons := HBoxContainer.new()
	outer.add_child(buttons)
	var b_copy := Button.new()
	b_copy.text = "Copy values"
	b_copy.pressed.connect(_copy)
	buttons.add_child(b_copy)
	var b_reset := Button.new()
	b_reset.text = "Reset"
	b_reset.pressed.connect(_reset)
	buttons.add_child(b_reset)
	if not OS.has_feature("web") and not OS.has_feature("template"):
		var b_save := Button.new()
		b_save.text = "Save to .tres"
		b_save.pressed.connect(func() -> void:
			for r in resources:
				ResourceSaver.save(r, (r as Resource).resource_path))
		buttons.add_child(b_save)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)

	for i in resources.size():
		var res: Resource = resources[i]
		var title := Label.new()
		title.text = "\n=== %s ===" % String(titles[i]).to_upper()
		title.add_theme_color_override("font_color", Color(1.0, 0.8, 0.4))
		list.add_child(title)
		for p in res.get_property_list():
			var usage: int = p.usage
			if usage & PROPERTY_USAGE_GROUP:
				var g := Label.new()
				g.text = "\n" + (p.name as String).to_upper()
				g.add_theme_color_override("font_color", Color(0.7, 0.5, 1.0))
				list.add_child(g)
				continue
			if not (usage & PROPERTY_USAGE_EDITOR) or not (usage & PROPERTY_USAGE_SCRIPT_VARIABLE):
				continue
			_add_row(list, res, p)


func _add_row(list: VBoxContainer, target: Resource, p: Dictionary) -> void:
	var pname: String = p.name
	var value: Variant = target.get(pname)
	var row := HBoxContainer.new()
	list.add_child(row)
	var name_l := Label.new()
	name_l.text = pname
	name_l.custom_minimum_size.x = 150
	name_l.add_theme_font_size_override("font_size", 13)
	row.add_child(name_l)

	if p.type == TYPE_BOOL:
		var cb := CheckBox.new()
		cb.button_pressed = value
		cb.toggled.connect(func(v: bool) -> void: target.set(pname, v))
		row.add_child(cb)
		_entries.append({"res": target, "name": pname, "widget": cb, "default": value})
		return

	var lo := 0.0
	var hi := 1.0
	var step := 0.01
	if p.hint == PROPERTY_HINT_RANGE:
		var parts := (p.hint_string as String).split(",")
		lo = float(parts[0]); hi = float(parts[1])
		if parts.size() > 2:
			step = float(parts[2])
	var s := HSlider.new()
	s.min_value = lo; s.max_value = hi; s.step = step
	s.value = float(value)
	s.custom_minimum_size.x = 140
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(s)
	var val_l := Label.new()
	val_l.custom_minimum_size.x = 48
	val_l.add_theme_font_size_override("font_size", 13)
	val_l.text = _fmt(value)
	row.add_child(val_l)
	var is_int: bool = p.type == TYPE_INT
	s.value_changed.connect(func(v: float) -> void:
		var out: Variant = int(v) if is_int else v
		target.set(pname, out)
		val_l.text = _fmt(out))
	_entries.append({"res": target, "name": pname, "widget": s, "default": value})


func _fmt(v: Variant) -> String:
	return str(snappedf(float(v), 0.01)) if v is float else str(v)


func _copy() -> void:
	var lines := PackedStringArray()
	var last: Resource = null
	for e in _entries:
		if e.res != last:
			last = e.res
			lines.append("# --- %s ---" % (e.res as Resource).resource_path.get_file())
		lines.append("%s = %s" % [e.name, str((e.res as Resource).get(e.name))])
	DisplayServer.clipboard_set("\n".join(lines))


func _reset() -> void:
	for e in _entries:
		(e.res as Resource).set(e.name, e.default)
		var w: Control = e.widget
		if w is HSlider:
			(w as HSlider).value = float(e.default)
		elif w is CheckBox:
			(w as CheckBox).button_pressed = e.default
