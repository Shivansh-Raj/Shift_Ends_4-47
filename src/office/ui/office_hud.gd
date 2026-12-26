class_name OfficeHud
extends CanvasLayer
## THE SHIFT's minimal HUD (docs/office/PLAN.md 3.1): a crosshair dot, the context prompt for what you are looking at, and
## (greybox aid) the name of the room you just entered, and (Phase 3) a short line when an action is REFUSED and why.
## Phase 4: every policy VIOLATION is stated with its reference and text (never a silent penalty), a policy LOCK says why
## the door stays shut, and the notice READER shows a notice's words exactly as content defines them.
## Phase 5: the FOCUS VIEW (seated at your computer): the monitor's own texture (the DeskStation SubViewport) drawn crisp
## over the projected screen, enlarged until it is readable, with the desk and your hands on the keyboard still visible
## below it. Mouse and keys are forwarded to that one UI; the right hand moves the real mouse and clicks, the left hand's
## fingers tap the keys you press. Esc or right-click: look away. Away from the desk, a new mail's HEADER shows as a toast.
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
var work_box: VBoxContainer       ## work feedback (Shift.task_feedback): short stamped lines, lower left, fading
const WORK_TONES := {"received": [Color(0.78, 0.92, 0.78), "pr_fold", -15.0, 1.15], "met": [Color(0.85, 0.95, 0.8), "pr_ding", -16.0, 1.0],
	"submitted": [Color(0.85, 0.9, 0.95), "pr_ding", -18.0, 0.9], "settled_ok": [Color(0.9, 0.97, 0.85), "pr_chime", -14.0, 0.85],
	"wrong": [Color(1.0, 0.78, 0.55), "pr_detune", -19.0, 0.95], "not_counted": [Color(1.0, 0.78, 0.55), "pr_detune", -19.0, 0.95],
	"unmet": [Color(1.0, 0.82, 0.6), "pr_detune", -22.0, 1.2], "settled_bad": [Color(1.0, 0.66, 0.55), "pr_detune", -15.0, 0.7],
	"deadline": [Color(1.0, 0.84, 0.5), "pr_coin", -20.0, 0.6], "correction": [Color(1.0, 0.72, 0.4), "pr_detune", -16.0, 0.85]}
## T1: the notice card (top right) for the notifications that are not work lines: a new assignment, a policy update
const CARD_COLORS := {"assignment": Color(0.62, 0.8, 1.0), "policy": Color(0.95, 0.93, 0.85)}
var notice_card: Label
var pa_label: Label                ## the PA line (announce effects): a subtitle until Phase 7's AudioDirector gives it a voice
var _pa_tween: Tween
var violation_label: Label
var reader: PanelContainer
var reader_text: Label
var reader_sig: TextureRect          ## H3: your signature, when the paper carries it
var dialogue: PanelContainer         ## H8: a meeting's lines and your choices (1-4)
var dialogue_text: Label
var _dlg_ids: Array = []
var _dlg_meeting := ""
var reader_foot: Label               ## H3: the page hint and [E] Close, under the signature
var _pages: Array = []               ## H3: a document's pages (reader turns them: A/D, arrows, wheel)
var _page := 0
var _violation_t := 0.0
var _reader_src: Object
var focus_view: TextureRect
var focus_desk: DeskStation
var phone_view: TextureRect
var hint_label: Label
var mail_toast: Label
var _mail_t := 0.0
const KEY_ROWS := ["1234567890", "QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"]
var _room_t := 0.0
var _refusal_t := 0.0

const REFUSALS := {
	"hands_full": "Your hands are full.", "hands_empty": "You are not holding anything.", "nothing_there": "There is nothing to take.",
	"full": "That is full.", "does_not_accept": "Nothing goes in there.", "printer_busy": "The printer is busy.",
	"not_in_queue": "That document is not in the print queue.", "bad_count": "That is not a number of copies you have.",
	"version_not_available": "That version is not available.", "no_such_document": "No such document.",
	"no_active_task": "There is no such assignment to report.", "not_a_place": "You cannot put that there.",
	"not_a_lift": "That is not a lift.", "out_of_service": "The lift is out of service.", "no_such_floor": "There is no such floor.",
	"already_there": "You are already on that floor.",
	"already_requested": "Your request is already with Security.",
	"printer_error": "The printer shows an error code. Look it up in the printer manual (the binder in the Copy Room).",
	"cover_closed": "Cover A is closed: open it first.", "still_jammed": "RESET refused: the paper path is still jammed.",
	"cover_open": "RESET refused: close cover A first.", "no_fault": "There is nothing to reset.", "no_jam": "There is no jammed sheet.",
	"cover_already_open": "Cover A is already open.", "cover_already_closed": "Cover A is already closed.", "no_call": "The phone is not ringing.",
	"not_signable": "That does not take a signature.", "already_signed": "You have signed it already.", "no_signature": "Draw your signature first.",
	"not_stampable": "That stamp is not for this paper.", "already_stamped": "It already has these initials.",
	"stamp_order": "Not yet: the form needs the earlier initials first (HR, then Management).",
	"already_seated": "You are already sitting down.", "not_seated": "You are not sitting down.", "no_such_mail": "That mail is not here.",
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
	refusal_label.offset_top = -222
	refusal_label.offset_bottom = -160
	refusal_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART        # H2: the building's reasons are sentences
	refusal_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	refusal_label.offset_left = -500
	refusal_label.offset_right = 500
	pa_label = _label("", 18, Color(0.78, 0.86, 0.95))
	pa_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	pa_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pa_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pa_label.offset_top = -250
	pa_label.offset_bottom = -196
	pa_label.offset_left = -520
	pa_label.offset_right = 520
	pa_label.modulate.a = 0.0
	pa_label.add_theme_constant_override("outline_size", 7)
	pa_label.add_theme_color_override("font_outline_color", Color(0.04, 0.05, 0.07, 0.9))
	Shift.announced.connect(_on_announced)
	work_box = VBoxContainer.new()
	work_box.position = Vector2(24, 0)
	work_box.anchor_top = 1.0
	work_box.anchor_bottom = 1.0
	work_box.offset_top = -260
	work_box.offset_bottom = -150
	work_box.offset_left = 24
	work_box.offset_right = 760
	work_box.alignment = BoxContainer.ALIGNMENT_END
	work_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(work_box)
	Shift.task_feedback.connect(_on_task_feedback)
	notice_card = _label("", 16, CARD_COLORS.assignment)
	notice_card.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	notice_card.offset_left = -560
	notice_card.offset_right = -24
	notice_card.offset_top = 64
	notice_card.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	notice_card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice_card.modulate.a = 0.0
	Shift.notified.connect(_on_notified)
	carry_hint = _label("", 15, Color(0.86, 0.9, 0.95))
	carry_hint.anchor_top = 1.0
	carry_hint.anchor_bottom = 1.0
	carry_hint.offset_top = -292
	carry_hint.offset_bottom = -266
	carry_hint.offset_left = 24
	carry_hint.offset_right = 900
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
	reader.grow_vertical = Control.GROW_DIRECTION_BOTH     # H3: long pages grow from the centre, never off the bottom
	reader.visible = false
	add_child(reader)
	var rcol := VBoxContainer.new()
	reader.add_child(rcol)
	reader_text = Label.new()
	reader_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reader_text.add_theme_font_size_override("font_size", 19)
	rcol.add_child(reader_text)
	reader_sig = TextureRect.new()
	reader_sig.custom_minimum_size = Vector2(240, 74)
	reader_sig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	reader_sig.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	reader_sig.visible = false
	rcol.add_child(reader_sig)
	reader_foot = Label.new()
	reader_foot.add_theme_font_size_override("font_size", 16)
	reader_foot.modulate = Color(1, 1, 1, 0.7)
	rcol.add_child(reader_foot)
	_build_dialogue()
	if world:
		world.notice_read.connect(open_reader)
	focus_view = TextureRect.new()
	focus_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	focus_view.stretch_mode = TextureRect.STRETCH_SCALE
	focus_view.mouse_filter = Control.MOUSE_FILTER_STOP
	focus_view.visible = false
	focus_view.gui_input.connect(_focus_gui_input)
	add_child(focus_view)
	move_child(focus_view, 0)
	phone_view = TextureRect.new()
	phone_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	phone_view.stretch_mode = TextureRect.STRETCH_SCALE
	phone_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	phone_view.visible = false
	add_child(phone_view)
	move_child(phone_view, 1)
	hint_label = _label("", 15, Color(0.75, 0.73, 0.66))
	hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.offset_top = -40
	hint_label.offset_bottom = -16
	hint_label.offset_left = -500
	hint_label.offset_right = 500
	mail_toast = _label("", 15, Color(0.85, 0.9, 1.0))
	mail_toast.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	mail_toast.offset_left = -420
	mail_toast.offset_top = 16
	mail_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	Shift.mail_received.connect(_on_mail)
	if world:
		world.room_changed.connect(func(_from: StringName, to: StringName) -> void:
			room_label.text = world.room_name(to)
			_room_t = 2.5)


## A work line: what the world registered (delivery received, requirements met, settled...). Stays 6 s, fades; at most
## three on screen; a quiet sound by tone (paper settling, a ding, a chime, a flat tone for a problem).
func _on_task_feedback(text: String, tone: String, _task: String) -> void:
	var spec: Array = WORK_TONES.get(tone, [CREAM, "", 0.0, 1.0])
	var l := _label(text, 15, spec[0])
	l.reparent(work_box)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.04, 0.9))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(720, 0)
	while work_box.get_child_count() > 3:
		work_box.get_child(0).free()
	var t := l.create_tween()
	l.modulate.a = 0.0
	t.tween_property(l, "modulate:a", 1.0, 0.2)
	t.tween_interval(6.0)
	t.tween_property(l, "modulate:a", 0.0, 0.8)
	t.tween_callback(l.queue_free)
	if String(spec[1]) != "" and not Game.is_test:
		Juice.play(String(spec[1]), float(spec[2]), float(spec[3]))
	last_work_line = text


var last_work_line := ""
var last_card := ""


func _on_notified(e: Dictionary) -> void:
	if not CARD_COLORS.has(String(e.cat)):
		return                                       # work lines already show the rest
	notice_card.text = "%s\n%s" % [String(e.title), String(e.body)]
	notice_card.add_theme_color_override("font_color", CARD_COLORS[String(e.cat)])
	last_card = notice_card.text
	var t := notice_card.create_tween()
	t.tween_property(notice_card, "modulate:a", 1.0, 0.25)
	t.tween_interval(6.0)
	t.tween_property(notice_card, "modulate:a", 0.0, 0.8)
	if not Game.is_test:
		Juice.play("pr_chime" if e.cat == "assignment" else "pr_ding", -18.0, 1.1 if e.cat == "assignment" else 0.9)
var carry_hint: Label             ## gate fix: what the paper in your hands is for, while you hold it
var _hint_acc := 0.0


## "OPS-1215 · 5 in hand · deliver: Conference Room 204 0/4 · Archive · Tray B 0/1" (from authoritative task state).
func carry_text() -> String:
	if player == null or not Shift.active or not player.carry.holding():
		return ""
	var st: Dictionary = player.carry.stack
	var out: Array[String] = []
	for id: String in Shift.ws.d.tasks:
		if String(Shift.ws.d.tasks[id].status) != "active":
			continue
		var d := Shift.tasks.def_of(id)
		var where: Array[String] = []
		var s := Shift.task_status(id)
		for i in (d.get("objectives", []) as Array).size():
			var o: Dictionary = d.objectives[i]
			if String(o.type) in ["deliver", "file"] and String(o.get("doc", "")) == String(st.get("doc", "")):
				var l: Dictionary = s.lines[i]
				if not l.ok:
					where.append("%s %d/%d" % [l.name, int(l.have), int(l.want)])
		if not where.is_empty():
			out.append("%s · %d in hand · still to deliver: %s" % [s.ref, player.carry.copies(), " · ".join(where)])
	return "\n".join(out)


## The PA: the line fades in, stays 7 s, fades out (subtitle style; non-blocking).
## A line of building speech from a sequence (H1): the same subtitle as the PA.
func say(text: String) -> void:
	_on_announced(text)


## H5: a person speaking near you (not the PA): the same subtitle, without the "PA ·".
func speak(text: String) -> void:
	_on_announced(text)
	pa_label.text = text


func _on_announced(text: String) -> void:
	pa_label.text = "PA · " + text
	if _pa_tween:
		_pa_tween.kill()
	_pa_tween = create_tween()
	_pa_tween.tween_property(pa_label, "modulate:a", 1.0, 0.25)
	_pa_tween.tween_interval(7.0)
	_pa_tween.tween_property(pa_label, "modulate:a", 0.0, 0.6)


func _on_action(a: Dictionary, v: Dictionary) -> void:
	if not v.allowed and a.actor == "player" and v.has("refused"):
		if v.refused == "policy":
			refusal_label.text = "ACCESS SUSPENDED · %s" % String(v.get("refused_text", ""))
		elif v.refused == "exit":
			refusal_label.text = String(v.get("refused_text", ""))          # H2: the building speaks, in its own words
			_refusal_t = 7.0
			return
		else:
			refusal_label.text = String(REFUSALS.get(String(v.refused), "You can't do that."))   # never a raw code
		_refusal_t = 3.0


func _on_violation(e: Dictionary) -> void:
	violation_label.text = "%s §%s · %s" % [e.ref, e.rule, e.text]
	_violation_t = 6.0
	# gate fix: also in the work lines (with a tone), where the player is already looking
	_on_task_feedback("POLICY VIOLATION RECORDED — %s §%s: %s" % [e.ref, e.rule, e.text], "settled_bad", "")


## Show a notice's words (the authoritative text from content, never distorted) until E or Esc.
func open_reader(notice: Object) -> void:
	_reader_src = notice
	if notice.has_signal("reader_changed") and not notice.is_connected("reader_changed", _on_reader_changed):
		notice.connect("reader_changed", _on_reader_changed)       # H5: a held line connects while you read
	_pages = notice.call("pages") if notice.has_method("pages") else []
	_page = 0
	_show_page()
	reader.visible = true
	if player:
		player.set_locked(true)


## H3: what the reader shows: the whole text, or one page of a document with the page hint; and the signature where the
## page carries it (the last page, or the only one).
func _show_page() -> void:
	if _reader_src == null:
		return
	var sig := _reader_src.has_method("signature") and bool(_reader_src.call("signature"))
	if _pages.size() > 1:
		reader_text.text = String(_pages[_page])
		reader_foot.text = "[A/D] Page %d of %d   ·   [E] Close" % [_page + 1, _pages.size()]
		sig = sig and _page == _pages.size() - 1
	else:
		reader_text.text = String(_pages[0]) if _pages.size() == 1 else String(_reader_src.call("reader_text"))
		reader_foot.text = "[E] Close"
	if _page > 0 and _reader_src.has_method("doc_id") and Shift.active:       # H9: past the cover: you read it
		Shift.note_read(String(_reader_src.call("doc_id")))
	elif _pages.size() == 1 and _reader_src.has_method("doc_id") and Shift.active:
		Shift.note_read(String(_reader_src.call("doc_id")))
	if _reader_src.has_method("scan_on_page") and bool(_reader_src.call("scan_on_page", _page, maxi(_pages.size(), 1))) and not _scanned:
		scan_sweep()
	reader_sig.visible = sig
	if sig and Shift.ws:
		reader_sig.texture = Signature.texture(Signature.current(Shift.ws), 360, 110, Color(0.62, 0.72, 1.0))      # light ink on the dark reader


func _on_reader_changed() -> void:
	if reader.visible:
		_show_page()


## H5: the printer's scan light passes across your view, top to bottom (you were the document). Printers say SCANNING.
var _scanned := false


func scan_sweep() -> void:
	_scanned = true
	var bar := ColorRect.new()
	bar.color = Color(0.85, 1.0, 0.9, 0.55)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.size = Vector2(get_viewport().get_visible_rect().size.x, 26)
	bar.position = Vector2(0, -30)
	add_child(bar)
	get_tree().call_group("printers", "scanning")
	Juice.play("pr_compressor", -8.0, 2.4)
	var t := create_tween()
	t.tween_property(bar, "position:y", get_viewport().get_visible_rect().size.y + 30, 1.6).set_trans(Tween.TRANS_SINE)
	t.tween_callback(bar.queue_free)
	if Shift.active:
		Shift.encounter_seen("strip")


## H8: the meeting's dialogue box: who speaks and what, and while a question is open, your numbered answers (1-4).
func _build_dialogue() -> void:
	dialogue = PanelContainer.new()
	dialogue.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	dialogue.custom_minimum_size = Vector2(760, 0)
	dialogue.offset_left = -380
	dialogue.offset_right = 380
	dialogue.offset_top = -250
	dialogue.offset_bottom = -110
	dialogue.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dialogue.visible = false
	add_child(dialogue)
	dialogue_text = Label.new()
	dialogue_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue_text.add_theme_font_size_override("font_size", 18)
	dialogue.add_child(dialogue_text)
	Shift.cue.connect(_on_meeting_cue)


func _on_meeting_cue(kind: String, args: Dictionary) -> void:
	if kind != "meeting":
		return
	match String(args.get("what", "")):
		"say", "ask", "choose":
			_dlg_meeting = String(args.meeting)
			_dlg_ids = args.get("ids", [])
			var t := "%s\n“%s”" % [String(args.get("speaker", "")), String(args.get("text", ""))]
			var opts: Array = args.get("options", [])
			for i in opts.size():
				t += "\n  [%d] %s" % [i + 1, opts[i]]
			dialogue_text.text = t
			dialogue.visible = true
		"wait":
			dialogue.visible = false
		"nudge":                                       # standing in the room: a line telling you to sit (then it fades)
			if _dlg_ids.is_empty():
				dialogue_text.text = "%s\n“%s”" % [String(args.get("speaker", "")), String(args.get("text", ""))]
				dialogue.visible = true
				var tn := create_tween()
				tn.tween_interval(6.0)
				tn.tween_callback(func() -> void: if _dlg_ids.is_empty() and dialogue_text.text.contains(String(args.get("text", ""))): dialogue.visible = false)
		"answered":
			_dlg_ids = []
			dialogue_text.text = "You: “%s”" % String(args.get("text", ""))
		"end":
			_dlg_ids = []
			var t2 := create_tween()
			t2.tween_interval(2.5)
			t2.tween_callback(func() -> void: if _dlg_ids.is_empty(): dialogue.visible = false)


## A number key while a question is open: your answer (the answer action).
func answer_option(i: int) -> bool:
	if i < 0 or i >= _dlg_ids.size():
		return false
	Shift.perform({"verb": "answer", "args": {"meeting": _dlg_meeting, "option": String(_dlg_ids[i])}})
	return true


func turn_page(dir: int) -> void:
	if _pages.size() > 1:
		_page = clampi(_page + dir, 0, _pages.size() - 1)
		_show_page()


func close_reader() -> void:
	reader.visible = false
	if _reader_src and _reader_src.has_method("on_close"):
		_reader_src.call("on_close")
	_reader_src = null
	InputRouter.consume("interact")
	if player:
		player.set_locked(false)


func _input(event: InputEvent) -> void:
	if reader and reader.visible and (event.is_action_pressed("interact") or event.is_action_pressed("ui_cancel")):
		close_reader()
		get_viewport().set_input_as_handled()
		return
	if reader and reader.visible and _pages.size() > 1:       # H3: turn the page
		var dir := 0
		if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
			match (event as InputEventKey).keycode:
				KEY_D, KEY_RIGHT:
					dir = 1
				KEY_A, KEY_LEFT:
					dir = -1
		elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			match (event as InputEventMouseButton).button_index:
				MOUSE_BUTTON_WHEEL_DOWN:
					dir = 1
				MOUSE_BUTTON_WHEEL_UP:
					dir = -1
		if dir != 0:
			turn_page(dir)
			get_viewport().set_input_as_handled()
			return
	if dialogue and dialogue.visible and not _dlg_ids.is_empty() and event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var k0 := (event as InputEventKey).keycode
		if k0 >= KEY_1 and k0 <= KEY_4 and answer_option(k0 - KEY_1):     # H8: answer in the meeting
			get_viewport().set_input_as_handled()
			return
	if focus_view and focus_view.visible and event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and k.keycode == KEY_ESCAPE:
			leave_focus()
		else:
			focus_desk.vp.push_input(event, true)
			if k.pressed and not k.echo:
				player.hands.key_tap(key_column(k.keycode))
		get_viewport().set_input_as_handled()


## Where a key sits on the keyboard, 0 (left edge) .. 1 (right edge): which hand and finger taps it.
static func key_column(code: int) -> float:
	var ch := OS.get_keycode_string(code).to_upper()
	if code == KEY_SPACE:
		return 0.45
	for row: String in KEY_ROWS:
		var i := row.find(ch)
		if i >= 0 and ch.length() == 1:
			return (float(i) + 0.5) / float(row.length())
	return 0.85 if code in [KEY_ENTER, KEY_BACKSPACE, KEY_DELETE] else 0.5


func _focus_gui_input(e: InputEvent) -> void:
	if not (e is InputEventMouse) or focus_desk == null:
		return
	var m := e.duplicate() as InputEventMouse
	m.position = (e as InputEventMouse).position / focus_view.size * Vector2(DeskStation.UI_SIZE)
	if m is InputEventMouseMotion:
		(m as InputEventMouseMotion).relative = (e as InputEventMouseMotion).relative / focus_view.size * Vector2(DeskStation.UI_SIZE)
		focus_desk.move_mouse((m as InputEventMouseMotion).relative)
	if m is InputEventMouseButton and (m as InputEventMouseButton).pressed:
		if (m as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
			leave_focus()
			return
		player.hands.click()
	focus_desk.vp.push_input(m, true)
	focus_view.accept_event()


func leave_focus() -> void:
	if player:
		player.set_focus(false)
	if not Game.is_test and not OS.has_feature("web"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## The screen's projected rectangle, enlarged around its centre until it is readable (60% of the window's height), and
## kept above the bottom quarter so the keyboard and the hands stay in view.
func focus_rect(desk: DeskStation) -> Rect2:
	var cam := player.camera
	var vp := cam.get_viewport()
	var scale := get_viewport().get_visible_rect().size / Vector2(vp.get_visible_rect().size)
	var pts: Array = desk.screen_corners().map(func(p: Vector3) -> Vector2: return cam.unproject_position(p) * scale)
	var r := Rect2(pts[0], Vector2.ZERO)
	for p: Vector2 in pts:
		r = r.expand(p)
	var win := get_viewport().get_visible_rect().size
	var h := win.y * 0.6
	var w := h * float(DeskStation.UI_SIZE.x) / float(DeskStation.UI_SIZE.y)
	var c := r.get_center()
	var out := Rect2(c - Vector2(w, h) * 0.5, Vector2(w, h))
	out.position.x = clampf(out.position.x, 8.0, win.x - w - 8.0)
	out.position.y = clampf(out.position.y, 8.0, win.y * 0.74 - h)
	return out


func _on_mail(id: String) -> void:
	if player and player.seat == null and Shift.active and not bool(Shift.ws.d.mail[id].read):
		var c := Shift.mail.current(id)
		mail_toast.text = "New mail · %s\n%s" % [String((c.from as Dictionary).get("name", "")), c.subject]
		_mail_t = 4.0


## The phone's screen, crisp, over the projected phone (enlarged to be readable: 62% of the window's height).
func _update_phone() -> void:
	var ph := player.phone
	var on := ph != null and ph.raised > 0.9
	phone_view.visible = on
	if not on:
		return
	phone_view.texture = ph.vp.get_texture()
	var cam := player.camera
	var scale := get_viewport().get_visible_rect().size / Vector2(cam.get_viewport().get_visible_rect().size)
	var c := Vector2.ZERO
	for p3: Vector3 in ph.screen_corners():
		c += cam.unproject_position(p3) * scale * 0.25
	var win := get_viewport().get_visible_rect().size
	var h := win.y * 0.62
	var w := h * float(OfficePhone.SCREEN.x) / float(OfficePhone.SCREEN.y)
	phone_view.size = Vector2(w, h)
	phone_view.position = Vector2(clampf(c.x - w * 0.5, 8.0, win.x - w - 8.0), clampf(c.y - h * 0.5, 8.0, win.y - h - 8.0))


func _update_focus() -> void:
	var on := player.focused and player.seat != null and player.seat.has_meta("desk")
	if on:
		focus_desk = player.seat.get_meta("desk")
		focus_view.texture = focus_desk.vp.get_texture()
		var r := focus_rect(focus_desk)
		focus_view.position = r.position
		focus_view.size = r.size
		if not Game.is_test and Input.mouse_mode != Input.MOUSE_MODE_HIDDEN:
			Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	focus_view.visible = on
	dot.visible = not on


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
	if t == null and player.carry.holding() and player.seat == null and not player.hands.phone_up:
		p = {"hold": "Read the top sheet"}
	if player.hands.phone_up:
		p = {"secondary": "Next tab", "info": "Wheel: scroll"}
		if t is Notice:
			p["primary"] = "Check its reference" if player.phone.photographed(String((t as Notice).object_id)) else "Photograph the notice"
		elif OfficePhone.TABS[player.phone.tab] == "CHECK" and not (Shift.ws.d.photos as Array).is_empty():
			p["primary"] = "Check the selected reference"      # playtest F3: only where E does something
	_update_focus()
	_update_phone()
	hint_label.text = ""
	if player.seat != null and not player.focused:
		hint_label.text = "[Space] Stand up"
	elif player.focused:
		hint_label.text = "Esc / right-click: look away"
	_mail_t = maxf(0.0, _mail_t - dt)
	mail_toast.visible = _mail_t > 0.0
	prompt_label.text = "\n".join(compose(p))
	info_label.text = String(p.get("info", ""))
	dot.modulate.a = 1.0 if t else 0.45
	_hint_acc += dt
	if _hint_acc > 0.3:
		_hint_acc = 0.0
		carry_hint.text = carry_text()
	_room_t = maxf(0.0, _room_t - dt)
	_refusal_t = maxf(0.0, _refusal_t - dt)
	refusal_label.visible = _refusal_t > 0.0
	_violation_t = maxf(0.0, _violation_t - dt)
	violation_label.visible = _violation_t > 0.0
	room_label.add_theme_color_override("font_color", Color(0.9, 0.88, 0.78, clampf(_room_t, 0.0, 1.0)))
