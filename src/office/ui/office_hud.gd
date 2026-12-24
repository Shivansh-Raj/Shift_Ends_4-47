class_name OfficeHud
extends CanvasLayer
## THE SHIFT's minimal HUD (docs/office/PLAN.md 3.1): a crosshair dot, the context prompt for what you are looking at, and
## (greybox aid) the name of the room you just entered, and (Phase 3) a short line when an action is REFUSED and why.
## Phase 4: every policy VIOLATION is stated with its reference and text (never a silent penalty), a policy LOCK says why
## the door stays shut, and the notice READER shows a notice's words exactly as content defines them.
## No meters: composure and focus are read from the world.
## Crisp: it lives outside PixelView, at native resolution. The prompt is recomputed every frame because it depends on what
## you are holding as much as on what you are looking at.

const CREAM := Color(0.95, 0.92, 0.82)

var player: OfficePlayer
var world: OfficeWorld
var dot: Label
var prompt_label: Label
var info_label: Label
var room_label: Label
var refusal_label: Label
var violation_label: Label
var reader: PanelContainer
var reader_text: Label
var _violation_t := 0.0
var _room_t := 0.0
var _refusal_t := 0.0

const REFUSALS := {
	"hands_full": "Your hands are full.", "hands_empty": "You are not holding anything.", "nothing_there": "There is nothing to take.",
	"full": "That is full.", "does_not_accept": "Nothing goes in there.", "printer_busy": "The printer is busy.",
	"not_in_queue": "That document is not in the print queue.", "bad_count": "That is not a number of copies you have.",
	"version_not_available": "That version is not available.", "no_such_document": "No such document.",
	"no_active_task": "There is no such assignment to report.", "not_a_place": "You cannot put that there.",
}


func _ready() -> void:
	layer = 20
	dot = _label("·", 28, Color(1, 1, 1, 0.85))
	dot.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	dot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt_label = _label("", 20, CREAM)
	prompt_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.offset_top = -150
	prompt_label.offset_bottom = -96
	prompt_label.offset_left = -500
	prompt_label.offset_right = 500
	info_label = _label("", 15, Color(0.75, 0.73, 0.66))
	info_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info_label.offset_top = -92
	info_label.offset_bottom = -70
	info_label.offset_left = -500
	info_label.offset_right = 500
	room_label = _label("", 18, Color(0.9, 0.88, 0.78, 0.0))
	room_label.position = Vector2(24, 48)
	refusal_label = _label("", 17, Color(1.0, 0.82, 0.6))
	refusal_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	refusal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	refusal_label.offset_top = -190
	refusal_label.offset_bottom = -160
	refusal_label.offset_left = -500
	refusal_label.offset_right = 500
	Shift.action_performed.connect(_on_action)   # a method, not a lambda: auto-disconnected when the HUD is freed
	Shift.violation_recorded.connect(_on_violation)
	violation_label = _label("", 17, Color(1.0, 0.55, 0.45))
	violation_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	violation_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	violation_label.offset_top = 70
	violation_label.offset_bottom = 120
	violation_label.offset_left = -560
	violation_label.offset_right = 560
	violation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reader = PanelContainer.new()
	reader.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	reader.custom_minimum_size = Vector2(620, 0)
	reader.offset_left = -310
	reader.offset_right = 310
	reader.visible = false
	add_child(reader)
	reader_text = Label.new()
	reader_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reader_text.add_theme_font_size_override("font_size", 19)
	reader.add_child(reader_text)
	if world:
		world.notice_read.connect(open_reader)
	if world:
		world.room_changed.connect(func(_from: StringName, to: StringName) -> void:
			room_label.text = world.room_name(to)
			_room_t = 2.5)


func _on_action(a: Dictionary, v: Dictionary) -> void:
	if not v.allowed and a.actor == "player" and v.has("refused"):
		if v.refused == "policy":
			refusal_label.text = "ACCESS SUSPENDED · %s" % String(v.get("refused_text", ""))
		else:
			refusal_label.text = String(REFUSALS.get(String(v.refused), String(v.refused)))
		_refusal_t = 3.0


func _on_violation(e: Dictionary) -> void:
	violation_label.text = "%s §%s · %s" % [e.ref, e.rule, e.text]
	_violation_t = 4.5


## Show a notice's words (the authoritative text from content, never distorted) until E or Esc.
func open_reader(notice: Node) -> void:
	reader_text.text = String(notice.call("reader_text")) + "\n\n[E] Close"
	reader.visible = true
	if player:
		player.set_locked(true)


func close_reader() -> void:
	reader.visible = false
	InputRouter.consume("interact")
	if player:
		player.set_locked(false)


func _input(event: InputEvent) -> void:
	if reader and reader.visible and (event.is_action_pressed("interact") or event.is_action_pressed("ui_cancel")):
		close_reader()
		get_viewport().set_input_as_handled()


func _label(text: String, px: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


## The prompt text for a target (pure: tested headless).
static func compose(p: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	if p.has("primary"):
		lines.append("[E] %s" % p.primary)
	if p.has("hold"):
		lines.append("[hold E] %s" % p.hold)
	if p.has("secondary"):
		lines.append("[R] %s" % p.secondary)
	return lines


func _process(dt: float) -> void:
	if player == null:
		return
	var t := player.interactor.target
	var p: Dictionary = t.prompt(player.interactor.ctx()) if t else {}
	prompt_label.text = "\n".join(compose(p))
	info_label.text = String(p.get("info", ""))
	dot.modulate.a = 1.0 if t else 0.45
	_room_t = maxf(0.0, _room_t - dt)
	_refusal_t = maxf(0.0, _refusal_t - dt)
	refusal_label.visible = _refusal_t > 0.0
	_violation_t = maxf(0.0, _violation_t - dt)
	violation_label.visible = _violation_t > 0.0
	room_label.add_theme_color_override("font_color", Color(0.9, 0.88, 0.78, clampf(_room_t, 0.0, 1.0)))
