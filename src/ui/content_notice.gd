class_name ContentNotice
extends CanvasLayer
## First-launch CONTENT NOTICE (gore-chaos section 1). Shown once, before the first run, and always reachable again from the
## Esc menu. Two settings, both LOOKS ONLY (nothing in play depends on them):
##   Brutality           Off / Stylised / Extreme
##   Disturbing imagery  On / Off (body-horror props and scenes)
## Saved in user://settings.cfg (Game.content_notice_seen).

signal done

const TEXT := "BAD OMEN is a horror game for adults.\n\nIt contains strong stylised violence (bodies of paper, ink and stuffing torn apart), body horror and psychological dread: wrong people, rooms that breathe, a place that is quietly taking you in.\n\nYou can change both settings below at any time from the Esc menu. Neither changes how the game plays."

var _brut: Array[Button] = []
var _dist: Array[Button] = []


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.025, 0.03, 0.96)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.custom_minimum_size = Vector2(760, 0)
	box.position = Vector2(-380, -260)
	box.add_theme_constant_override("separation", 18)
	dim.add_child(box)
	var title := Label.new()
	title.text = "CONTENT NOTICE"
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.92, 0.88, 0.78))
	box.add_child(title)
	var body := Label.new()
	body.text = TEXT
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(760, 0)
	body.add_theme_font_size_override("font_size", 18)
	box.add_child(body)
	box.add_child(_row("Brutality", ["Off", "Stylised", "Extreme"], _brut, func(i: int) -> void: Game.set_brutality(i)))
	box.add_child(_row("Disturbing imagery", ["On", "Off"], _dist, func(i: int) -> void: Game.set_disturbing(i == 0)))
	var go := Button.new()
	go.text = "CONTINUE"
	go.custom_minimum_size = Vector2(220, 48)
	go.pressed.connect(close)
	box.add_child(go)
	_refresh()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	go.grab_focus()


func _row(title: String, opts: Array, store: Array[Button], cb: Callable) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 10)
	var l := Label.new()
	l.text = title
	l.custom_minimum_size = Vector2(230, 0)
	l.add_theme_font_size_override("font_size", 20)
	r.add_child(l)
	for i in opts.size():
		var b := Button.new()
		b.text = opts[i]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(130, 40)
		b.pressed.connect(func() -> void:
			cb.call(i)
			_refresh())
		r.add_child(b)
		store.append(b)
	return r


func _refresh() -> void:
	for i in _brut.size():
		_brut[i].button_pressed = i == Game.brutality
	_dist[0].button_pressed = Game.disturbing
	_dist[1].button_pressed = not Game.disturbing


func close() -> void:
	Game.content_notice_seen = true
	Game.save_settings()
	done.emit()
	queue_free()


## main.gd: show it on the first launch only
static func needed() -> bool:
	return not Game.is_test and not Game.content_notice_seen
