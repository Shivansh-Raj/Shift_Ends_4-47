class_name SignaturePad
extends PanelContainer
## H3: draw your signature with the mouse (once a night). Clear starts again; Sign keeps it (at least one stroke).
## Emits `signed(strokes)` with points in 0..1, or `cancelled`.

signal signed(strokes: Array)
signal cancelled

const AREA := Vector2(480, 150)

var area: Control
var strokes: Array = []
var _cur: Array = []
var _drawing := false
var _prompt := ""


func _init(prompt := "Sign here") -> void:
	_prompt = prompt


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.12, 0.14, 0.98)
	sb.set_content_margin_all(14)
	sb.set_corner_radius_all(4)
	add_theme_stylebox_override("panel", sb)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	add_child(col)
	var l := Label.new()
	l.text = _prompt
	l.add_theme_font_size_override("font_size", 16)
	col.add_child(l)
	area = Control.new()
	area.custom_minimum_size = AREA
	area.mouse_filter = Control.MOUSE_FILTER_STOP
	area.gui_input.connect(_area_input)
	area.draw.connect(_draw_area)
	col.add_child(area)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)
	for spec: Array in [["Clear", _clear], ["Sign", _sign], ["Cancel", func() -> void: cancelled.emit()]]:
		var b := Button.new()
		b.text = String(spec[0])
		b.pressed.connect(spec[1])
		row.add_child(b)


func _area_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_drawing = (e as InputEventMouseButton).pressed
		if _drawing:
			_cur = [_norm((e as InputEventMouseButton).position)]
			strokes.append(_cur)
		area.queue_redraw()
	elif e is InputEventMouseMotion and _drawing:
		_cur.append(_norm((e as InputEventMouseMotion).position))
		area.queue_redraw()


func _norm(p: Vector2) -> Array:
	return [clampf(p.x / AREA.x, 0.0, 1.0), clampf(p.y / AREA.y, 0.0, 1.0)]


func _draw_area() -> void:
	area.draw_rect(Rect2(Vector2.ZERO, AREA), Color(0.95, 0.94, 0.9))
	area.draw_line(Vector2(20, AREA.y * 0.78), Vector2(AREA.x - 20, AREA.y * 0.78), Color(0.6, 0.6, 0.6), 1.0)
	for s: Array in strokes:
		for i in range(1, s.size()):
			area.draw_line(Vector2(s[i - 1][0], s[i - 1][1]) * AREA, Vector2(s[i][0], s[i][1]) * AREA, Color(0.12, 0.16, 0.42), 2.5, true)


func _clear() -> void:
	strokes.clear()
	area.queue_redraw()


func _sign() -> void:
	var clean := Signature.normalize(strokes)
	if clean.is_empty():
		return
	signed.emit(clean)
