class_name Workstation
extends Control
## THE COMPANY DESKTOP on the employee's monitor (docs/office/PLAN.md 3.4 rev 2, design_refinement 5.1/5.5/5.7). ONE UI:
## it renders into the DeskStation's SubViewport, which is the physical screen's texture; focus mode (OfficeHud) shows the
## same texture enlarged and forwards input here. Nothing here keeps state of its own that matters: every view is rebuilt
## from Shift (mail, tasks, policies, calendar, work log) and everything that matters is an action.
## Apps arrive progressively (WorldState.apps): Mail and Files at 23:00; Assignments with the first assignment; the Policy
## Viewer with the first policy mail; the Calendar with the first invite.
## Authoritative and never distorted (PLAN 3.8): the register, assignments and mail render from content and state only.
## Presentation that moves: the wake transition (the desktop fades in from the lock screen), notifications slide in from
## the top right with a chime, the clock ticks, the cursor follows the mouse.

const BG := Color(0.11, 0.13, 0.15)
const PANEL := Color(0.16, 0.18, 0.21)
const INK := Color(0.9, 0.9, 0.86)
const DIM := Color(0.62, 0.64, 0.66)
const ACCENT := Color(0.55, 0.72, 0.86)
const WARN := Color(0.95, 0.72, 0.45)
const APP_NAMES := {"mail": "Mail", "files": "Files", "assignments": "Assignments", "policies": "Policy Viewer", "calendar": "Calendar", "worklog": "Work log",
	"notices": "Notifications"}
const APP_ORDER := ["mail", "files", "assignments", "policies", "calendar", "worklog", "notices"]
const NOTE_COLORS := {"assignment": "#9fcbff", "progress": "#b9dcb5", "accepted": "#c8f0b8", "correction": "#f2b773", "deadline": "#f2d27a",
	"policy": "#e8e4d6", "record": "#9aa0a6", "warning": "#f2b773", "outcome": "#f29a85"}
var expanded := {}                ## Files: "doc|v" -> showing its details

var desk: DeskStation
var app := "mail"
var open_mail := ""
var show_earlier := false
var cursor := Vector2(480, 280)
var clock_label: Label
var unread_label: Label
var sidebar: VBoxContainer
var body: Control
var toast: PanelContainer
var toast_label: Label
var lock: ColorRect
var verify_result := ""
var _cursor_node: Control
var _tick := 0.0
var _dirty := true


func _ready() -> void:
	position = Vector2.ZERO
	size = Vector2(DeskStation.UI_SIZE)            # the viewport's size: fixed (no anchors, so no override warning)
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var top := ColorRect.new()
	top.color = Color(0.07, 0.08, 0.1)
	top.position = Vector2.ZERO
	top.size = Vector2(size.x, 34)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	var title := _label("OPERATIONS  ·  WORKSTATION %s" % Content.employee_id(), 15, DIM)
	title.position = Vector2(14, 7)
	add_child(title)
	clock_label = _label("", 16, INK)
	clock_label.position = Vector2(size.x - 110, 6)
	add_child(clock_label)
	unread_label = _label("", 15, ACCENT)
	unread_label.position = Vector2(size.x - 260, 7)
	add_child(unread_label)
	sidebar = VBoxContainer.new()
	sidebar.position = Vector2(10, 46)
	sidebar.custom_minimum_size = Vector2(150, 0)
	sidebar.add_theme_constant_override("separation", 6)
	add_child(sidebar)
	body = Control.new()
	body.position = Vector2(172, 44)
	body.size = Vector2(size.x - 182, size.y - 54)
	add_child(body)
	toast = PanelContainer.new()
	toast.position = Vector2(size.x, 44)
	toast.custom_minimum_size = Vector2(300, 0)
	var ts := StyleBoxFlat.new()
	ts.bg_color = Color(0.2, 0.24, 0.3)
	ts.set_content_margin_all(10)
	toast.add_theme_stylebox_override("panel", ts)
	toast_label = _label("", 15, INK)
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast.add_child(toast_label)
	add_child(toast)
	lock = ColorRect.new()
	lock.color = Color(0.02, 0.03, 0.04)
	lock.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lk := _label("", 22, DIM)
	lk.text = "Workstation %s locked\n\nPress any key" % Content.employee_id()
	lk.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lk.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	lock.add_child(lk)
	add_child(lock)
	_cursor_node = _Cursor.new()
	_cursor_node.ws = self
	_cursor_node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cursor_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cursor_node)
	# every change that could alter what the screen shows marks it for a rebuild (methods: auto-disconnected when freed)
	Shift.items_changed.connect(_mark_dirty)
	Shift.state_restored.connect(_mark_dirty)
	Shift.shift_started.connect(_mark_dirty)
	Shift.mail_revised.connect(_mark_dirty.unbind(1))
	Shift.app_installed.connect(_mark_dirty.unbind(1))
	Shift.task_updated.connect(_mark_dirty.unbind(2))
	Shift.policy_changed.connect(_mark_dirty.unbind(2))
	Shift.calendar_note.connect(_mark_dirty.unbind(3))
	Shift.mail_received.connect(_on_mail)


func _mark_dirty() -> void:
	_dirty = true


class _Cursor:
	extends Control
	var ws: Workstation
	func _draw() -> void:
		var p := ws.cursor
		var pts := PackedVector2Array([p, p + Vector2(0, 18), p + Vector2(5, 14), p + Vector2(9, 22), p + Vector2(12, 20), p + Vector2(8, 13), p + Vector2(14, 13)])
		draw_colored_polygon(pts, Color.WHITE)
		draw_polyline(pts + PackedVector2Array([p]), Color.BLACK, 1.2)


func _label(text: String, px: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(text: String, cb: Callable, px := 15) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", px)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b


# ------------------------------------------------------------------ input from focus mode

## The software cursor (drawn here, so the physical monitor shows it too) follows forwarded mouse motion.
func _input(e: InputEvent) -> void:
	if e is InputEventMouse:
		cursor = (e as InputEventMouse).position
		_cursor_node.queue_redraw()
	if e is InputEventKey and (e as InputEventKey).pressed and lock.visible:
		lock.visible = false


func on_wake() -> void:
	lock.visible = true
	lock.modulate.a = 1.0
	var t := create_tween()
	t.tween_interval(0.25)
	t.tween_property(lock, "modulate:a", 0.0, 0.5)
	t.tween_callback(func() -> void: lock.visible = false)


func _on_mail(id: String) -> void:
	_dirty = true
	if not Shift.active or bool(Shift.ws.d.mail[id].read):
		return                              # mail that was already there (read) does not announce itself
	var c := Shift.mail.current(id)
	toast_label.text = "New mail · %s\n%s" % [String((c.from as Dictionary).get("name", "")), c.subject]
	Juice.play("pr_chime", -14.0)
	var t := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(toast, "position:x", size.x - 320, 0.25)
	t.tween_interval(4.0)
	t.tween_property(toast, "position:x", size.x + 10, 0.3).set_ease(Tween.EASE_IN)


# ------------------------------------------------------------------ views

func _process(dt: float) -> void:
	_tick += dt
	if _tick > 0.5:
		_tick = 0.0
		if Shift.active:
			clock_label.text = ShiftTime.format_12h(Shift.ws.t())
	if _dirty and Shift.active:
		_dirty = false
		_rebuild()


func open_app(id: String) -> void:
	app = id
	_dirty = true


func _rebuild() -> void:
	for c in sidebar.get_children():
		c.queue_free()
	var apps: Array = Shift.ws.d.apps
	for a: String in APP_ORDER:
		if apps.has(a) or (a == "worklog" and apps.has("assignments")) or a == "notices":
			var b := _button(APP_NAMES[a], open_app.bind(a), 16)
			b.custom_minimum_size = Vector2(150, 36)
			if a == app:
				b.modulate = ACCENT
			sidebar.add_child(b)
	var n: int = Shift.mail.unread()
	unread_label.text = "%d unread" % n if n > 0 else ""
	for c in body.get_children():
		c.queue_free()
	var scroll := ScrollContainer.new()
	scroll.size = body.size
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(body.size.x - 16, 0)
	col.add_theme_constant_override("separation", 8)
	scroll.add_child(col)
	match app:
		"mail": _mail_view(col)
		"files": _files_view(col)
		"assignments": _tasks_view(col)
		"policies": _policies_view(col)
		"calendar": _calendar_view(col)
		"worklog": _log_view(col)
		"notices": _notices_view(col)


func _rich(text: String, px := 15) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.custom_minimum_size = Vector2(body.size.x - 24, 0)
	r.add_theme_font_size_override("normal_font_size", px)
	r.add_theme_font_size_override("bold_font_size", px)
	r.add_theme_color_override("default_color", INK)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.text = text
	return r


func _mail_view(col: VBoxContainer) -> void:
	if open_mail != "" and Shift.ws.d.mail.has(open_mail):
		var c := Shift.mail.current(open_mail)
		var f: Dictionary = c.from
		col.add_child(_button("< Inbox", func() -> void: open_mail = ""; show_earlier = false; _dirty = true))
		var badges := Shift.mail.badges(open_mail)
		var head := "[b]%s[/b]\nFrom: %s <%s> · %s\nReceived %s · %s%s" % [c.subject, f.get("name", ""), f.get("address", ""),
			String(f.get("department", "")).capitalize(), ShiftTime.format_12h(int(c.stamp)), String(c.priority).to_upper(),
			("\n[color=#f2b773]" + " · ".join(badges) + "[/color]") if not badges.is_empty() else ""]
		col.add_child(_rich(head, 16))
		col.add_child(_rich(c.body, 16))
		var revs: Array = Shift.ws.d.mail[open_mail].revisions
		if not revs.is_empty():
			col.add_child(_button("Hide earlier version" if show_earlier else "Show earlier version", func() -> void: show_earlier = not show_earlier; _dirty = true))
			if show_earlier:
				var r0: Dictionary = revs[0]
				col.add_child(_rich("[color=#9aa0a6]Before %s:\n%s\n\n%s[/color]" % [ShiftTime.format(int(r0.t)), r0.prev_subject, r0.prev_body], 15))
		var task := Shift.mail.task_of(open_mail)
		var row := HBoxContainer.new()
		col.add_child(row)
		var pin := {"kind": "task", "id": task} if task != "" else {"kind": "mail", "id": open_mail}
		if not (Shift.ws.d.pins as Array).has(pin):
			row.add_child(_button("Pin to phone", func() -> void: Shift.perform({"verb": "pin", "args": pin}); _dirty = true))
		else:
			row.add_child(_label("Pinned to your phone", 14, DIM))
		for a: Variant in c.attachments:
			row.add_child(_button("Open %s in Files" % Shift.docs.title(String(a)), open_app.bind("files")))
		_invite_rows(col, open_mail)
		return
	col.add_child(_label("Inbox", 20, INK))
	if Shift.can_wait():                     # gate fix: nothing to do until the next mail -> you may wait for it
		col.add_child(_button("Nothing assigned. Wait at your desk for the next mail (%s)" % ShiftTime.format_12h(Shift.next_mail_at()),
			func() -> void: Shift.wait_for_mail(); _dirty = true, 14))
	var ids: Array[String] = Shift.mail.inbox()
	if ids.is_empty():
		col.add_child(_label("No new messages.", 15, DIM))
	for id in ids:
		var c := Shift.mail.current(id)
		var rec: Dictionary = Shift.ws.d.mail[id]
		var badges := Shift.mail.badges(id)
		var b := _button("%s  %s   %s — %s%s" % ["●" if not rec.read else "  ", ShiftTime.format_12h(int(c.stamp)),
			String((c.from as Dictionary).get("name", "")), c.subject, ("   [" + " · ".join(badges) + "]") if not badges.is_empty() else ""],
			func() -> void:
				open_mail = id
				show_earlier = false
				Shift.perform({"verb": "read_mail", "args": {"mail": id}})
				_dirty = true, 15)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if String(c.priority) in ["high", "urgent"] and not rec.read:
			b.modulate = WARN
		col.add_child(b)


func _files_view(col: VBoxContainer) -> void:
	col.add_child(_label("Files", 20, INK))
	var ids: Array = Content.docs.keys()
	ids.sort()
	for doc: String in ids:
		for v: String in Shift.docs.versions(doc):
			if not Shift.docs.available(doc, v, Shift.ws.t()):
				continue
			var vd: Dictionary = {}
			for x: Dictionary in Content.docs[doc].versions:
				if String(x.v) == v:
					vd = x
			if String(vd.get("file", "")).begins_with("("):
				continue                             # exists only on paper (Records), not on the drive
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 12)
			row.add_child(_label("%s  (v%s)   modified %s · %s" % [vd.get("file", doc), v, vd.get("modified", "?"), vd.get("author", "")], 15, INK))
			var key := "%s|%s" % [doc, v]
			row.add_child(_button("Hide" if expanded.get(key, false) else "Details", func() -> void: expanded[key] = not expanded.get(key, false); _dirty = true, 14))
			row.add_child(_button("Send to print queue", func() -> void: _queue_print(doc, v), 14))
			for to: String in _send_targets(doc):           # T1: an active assignment wants this document sent somewhere
				row.add_child(_button("Send to %s" % Shift._label(to), func() -> void: Shift.perform({"verb": "send_file", "args": {"doc": doc, "version": v, "to": to}}); _dirty = true, 14))
			col.add_child(row)
			if expanded.get(key, false):
				var f: Dictionary = vd.get("fields", {})
				col.add_child(_rich("[color=#9aa0a6]" + "\n".join(f.keys().map(func(k: String) -> String: return "   %s: %s" % [k.capitalize(), str(f[k])])) + "[/color]", 14))
				for pg: Dictionary in vd.get("text", []):    # H3: the document's words, on screen
					col.add_child(_rich("[color=#cfd8c8]" + Paperwork.page_text(pg).replace("[", "[lb]") + "[/color]", 14))
	var q: Array = Shift.ws.d.print_queue
	col.add_child(_label("Print queue: " + (", ".join(q.map(func(e: Dictionary) -> String: return "%s v%s" % [Shift.docs.title(e.doc), e.version])) if not q.is_empty() else "empty") + "   (release them at a printer)", 14, DIM))


func _statement_view(col: VBoxContainer) -> void:
	var scene := get_tree().get_first_node_in_group("statement_scene") as StatementScene
	if scene == null:
		return
	col.add_child(_label("Your statement (in your own words):", 14, DIM))
	var hint := _label("", 14, Color(0.62, 0.66, 0.62))          # the grey suggestion, above the words (always in sight)
	col.add_child(hint)
	var te := TextEdit.new()
	te.custom_minimum_size = Vector2(620, 110)
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.placeholder_text = "Describe your shift."
	te.add_theme_font_size_override("font_size", 15)
	col.add_child(te)
	scene.bind(te, hint)
	te.grab_focus.call_deferred()


## Playtest F1: an invitation answers itself where you read it: Accept / Decline (the same actions as the Calendar), your
## response, and the rule nobody told you (accepting does not mark you present; being in the room does).
func _invite_rows(col: VBoxContainer, mail_id: String) -> void:
	var effs: Array = (Content.mail.get(mail_id, {}) as Dictionary).get("effects_on_receive", [])
	for e: Dictionary in effs.filter(func(x: Dictionary) -> bool: return String(x.get("type", "")) == "invite"):
		var mid := String(e.meeting)
		if not Shift.ws.d.calendar.has(mid):
			continue
		var b := Shift.calendar.block(mid)
		var ent: Dictionary = Shift.ws.d.calendar[mid]
		var resp := String(ent.get("response", ""))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		col.add_child(row)
		row.add_child(_label("%s · %s — your response: %s" % [b.title, ShiftTime.format_12h(Content.time(String(b.start))), resp if resp != "" else "not answered"], 14, INK))
		if String(ent.state) == "scheduled":
			if resp != "accepted":
				row.add_child(_button("Accept", func() -> void: Shift.perform({"verb": "accept_invite", "args": {"meeting": mid}}); _dirty = true, 14))
			if resp != "declined":
				row.add_child(_button("Decline", func() -> void: Shift.perform({"verb": "decline_invite", "args": {"meeting": mid}}); _dirty = true, 14))
		if (Shift.ws.d.apps as Array).has("calendar"):
			row.add_child(_button("Open Calendar", open_app.bind("calendar"), 14))
		if bool(b.get("track", true)):
			col.add_child(_label("Attendance is checked in %s two minutes after the start. Accepting does not mark you present." % Shift._label(String(b.room)), 13, DIM))


## H3: a document that takes your signature (the timesheet) asks for it, once, before it goes to the print queue.
var pad: SignaturePad


func _queue_print(doc: String, v: String) -> void:
	var needs := bool((Content.docs.get(doc, {}) as Dictionary).get("signature", false)) and not (Shift.ws.d.get("signed", {}) as Dictionary).has(doc)
	if not needs:
		Shift.perform({"verb": "queue_print", "args": {"doc": doc, "version": v}})
		_dirty = true
		return
	if pad:
		return
	pad = SignaturePad.new("%s needs your signature before it prints. Draw it with the mouse." % Shift.docs.title(doc))
	add_child(pad)
	pad.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	pad.signed.connect(func(strokes: Array) -> void:
		Shift.perform({"verb": "sign", "args": {"doc": doc, "strokes": strokes}})
		Shift.perform({"verb": "queue_print", "args": {"doc": doc, "version": v}})
		_close_pad())
	pad.cancelled.connect(_close_pad)


func _close_pad() -> void:
	if pad:
		pad.queue_free()
	pad = null
	_dirty = true


## Where active assignments want this document sent (their send objectives).
func _send_targets(doc: String) -> Array[String]:
	var out: Array[String] = []
	for tid: String in Shift.ws.d.tasks:
		if String(Shift.ws.d.tasks[tid].status) != "active":
			continue
		for o: Dictionary in Shift.tasks.def_of(tid).get("objectives", []):
			if String(o.type) == "send" and String(o.doc) == doc and not out.has(String(o.to)):
				out.append(String(o.to))
	return out


func _notices_view(col: VBoxContainer) -> void:
	col.add_child(_label("Notifications", 20, INK))
	var nl: Array = (Shift.ws.d.get("notifications", []) as Array).duplicate()
	nl.reverse()
	if nl.is_empty():
		col.add_child(_label("Nothing yet.", 15, DIM))
	for e: Dictionary in nl.slice(0, 40):
		col.add_child(_rich("[color=%s]%s  %s[/color]  %s" % [NOTE_COLORS.get(String(e.cat), "#cccccc"), ShiftTime.format_12h(int(e.t)),
			(String(e.title) + " ·") if String(e.title) != "" else "", String(e.body)], 14))


func _tasks_view(col: VBoxContainer) -> void:
	col.add_child(_label("Assignments", 20, INK))
	var ids: Array = Shift.ws.d.tasks.keys()
	ids.sort()
	ids.sort_custom(func(a: String, b: String) -> bool:      # H7: the exit statement, while open, comes first (its form is the screen)
		var sa := bool(Shift.tasks.def_of(a).get("statement", false)) and String(Shift.ws.d.tasks[a].status) == "active"
		var sb := bool(Shift.tasks.def_of(b).get("statement", false)) and String(Shift.ws.d.tasks[b].status) == "active"
		return sa and not sb if sa != sb else a < b)
	for tid: String in ids:
		var inst: Dictionary = Shift.ws.d.tasks[tid]
		var d := Shift.tasks.def_of(tid)
		var lines: Array = d.get("requirements", [])
		if lines.is_empty():
			lines = (d.get("objectives", []) as Array).map(func(o: Dictionary) -> String: return Workstation.describe_objective(o))
		var text := "[b]%s[/b] · %s\nFrom: %s · deadline %s\n" % [d.get("title", tid), d.get("ref", ""), String(inst.get("source", "mail")),
			ShiftTime.format_12h(Content.time(String(d.deadline)))]
		for i in lines.size():
			text += "\n%d. %s" % [i + 1, lines[i]]
		for am: Dictionary in inst.amendments:
			text += "\n[color=#f2b773]AMENDED %s: %s [s]%s[/s] -> %s[/color]" % [ShiftTime.format(int(am.t)), am.path, str(am.old), str(am.new)]
		text += "\n\n[color=#cfd8c8]%s[/color]" % TaskStatus.card(Shift.task_status(tid))      # the same card as the phone
		col.add_child(_rich(text, 15))
		var row := HBoxContainer.new()
		col.add_child(row)
		var pin := {"kind": "task", "id": tid}
		if inst.status in ["active", "pending"] and not (Shift.ws.d.pins as Array).has(pin):
			row.add_child(_button("Pin to phone", func() -> void: Shift.perform({"verb": "pin", "args": pin}); _dirty = true, 14))
		if bool(d.get("statement", false)):            # H7: the exit statement: your words (StatementScene plays it)
			_statement_view(col)
		if String(d.get("settle", "world")) == "desk" and inst.status == "active":
			var fields := {}
			var last_claim: Dictionary = {} if (inst.get("claims", []) as Array).is_empty() else ((inst.claims as Array).back().values as Dictionary)
			var pre: Dictionary = inst.get("prefill", {})
			for o: Dictionary in d.get("objectives", []):
				if o.type == "reply":
					# T3: what the form shows: your last answer (a correction is a quick fix), else the pre-filled value
					var shown: Variant = last_claim.get(String(o.field), pre.get(String(o.field), null))
					var fr := HBoxContainer.new()             # one row per answer (a form, not a crowded line)
					fr.add_theme_constant_override("separation", 10)
					col.add_child(fr)
					fr.add_child(_label(String(o.get("label", String(o.field).capitalize())) + ":", 14, DIM))
					if o.has("options"):                      # T1: a choice (Present / Absent ...)
						var ob := OptionButton.new()
						for opt: Variant in o.options:
							ob.add_item(str(opt))
						ob.selected = -1
						if shown != null:
							ob.selected = (o.options as Array).map(func(x: Variant) -> String: return str(x)).find(str(shown))
						fr.add_child(ob)
						fields[String(o.field)] = ob
					else:
						var le := LineEdit.new()
						le.custom_minimum_size = Vector2(120, 0)
						if shown != null:
							le.text = str(shown)
						fr.add_child(le)
						fields[String(o.field)] = le
			col.move_child(row, col.get_child_count() - 1)      # the Submit button after the form
			row.add_child(_button("Submit report", func() -> void:
				var args := {"task": tid}
				for k: String in fields:
					var ctl: Control = fields[k]
					args[k] = (ctl as OptionButton).get_item_text((ctl as OptionButton).selected) if ctl is OptionButton and (ctl as OptionButton).selected >= 0 \
						else ((ctl as LineEdit).text if ctl is LineEdit else "")
				Shift.perform({"verb": "submit", "args": args})
				_dirty = true, 14))


## "Print exactly 5 copies of Q4 Report (latest version), job reference OPS-1215."
static func describe_objective(o: Dictionary) -> String:
	var ver := "latest version" if String(o.get("version", "")) == "latest" else "v" + str(o.get("version", ""))
	var doc := Shift.docs.title(String(o.get("doc", ""))) if Shift.docs else String(o.get("doc", ""))
	match String(o.type):
		"print": return "Print %s%d copies of %s (%s), job reference %s." % ["exactly " if o.get("exact", true) else "at least ", int(o.copies), doc, ver, o.job_ref]
		"deliver": return "Deliver %d copies to %s." % [int(o.copies), Shift._label(String(o.dest))]
		"file": return "Place %d copy in %s." % [int(o.copies), Shift._label(String(o.target))]
		"reply": return "Report the %s." % String(o.field)
		"submit": return "Report the assignment as done."
		"attend": return "Attend %s." % String(o.meeting)
	return String(o.get("id", ""))


func _policies_view(col: VBoxContainer) -> void:
	col.add_child(_label("Policy Viewer", 20, INK))
	var row := HBoxContainer.new()
	row.add_child(_label("Verify a reference:", 15, DIM))
	var le := LineEdit.new()
	le.custom_minimum_size = Vector2(140, 0)
	le.placeholder_text = "POL-0000"
	row.add_child(le)
	row.add_child(_button("Look up", func() -> void:
		var r: Dictionary = Shift.lookup_ref(le.text)
		verify_result = ("%s · %s · %s" % [r.ref, r.title, String(r.state).to_upper()]) if r.found else "No policy with reference '%s'." % le.text
		_dirty = true, 14))
	col.add_child(row)
	if verify_result != "":
		col.add_child(_label(verify_result, 15, ACCENT))
	var ids: Array = Shift.ws.d.policies.keys().filter(func(i: String) -> bool: return bool(Content.policies[i].get("verified", true)))
	ids.sort_custom(func(a: String, b: String) -> bool:
		var sa := Shift.policies.state_at(a, Shift.ws.t()) == "active"
		var sb := Shift.policies.state_at(b, Shift.ws.t()) == "active"
		return sa and not sb if sa != sb else a < b)
	for pid: String in ids:
		var p: Dictionary = Shift.policies.provenance(pid)
		var chain := ""
		if p.superseded_by != "":
			chain = " · superseded by %s at %s" % [p.superseded_by, ShiftTime.format(int(p.superseded_t))]
		elif p.revoked_by != "":
			chain = " · revoked by %s at %s" % [p.revoked_by, ShiftTime.format(int(p.revoked_t))]
		elif int(p.expires_t) >= 0:
			chain = " · until %s" % ShiftTime.format(int(p.expires_t))
		col.add_child(_rich("[b]%s[/b] %s\n%s · %s · effective %s%s\n%s" % [p.ref, p.title, String(p.authority).capitalize(),
			String(p.state).to_upper(), ShiftTime.format(int(p.effective_t)), chain, "\n".join(p.rules)], 15))


func _calendar_view(col: VBoxContainer) -> void:
	col.add_child(_label("Calendar", 20, INK))
	for mid: String in Shift.calendar.entries():
		var c := Shift.calendar.block(mid)
		var e: Dictionary = Shift.ws.d.calendar[mid]
		var acc := String(e.accepted_by)
		col.add_child(_rich("[b]%s – %s  %s[/b]\n%s · organiser %s · %s participants%s\nMaterials: %s\n%s · %s" % [
			ShiftTime.format_12h(Content.time(String(c.start))), ShiftTime.format_12h(Content.time(String(c.end))), c.title,
			Shift._label(String(c.room)), c.get("organiser", "?"), c.get("participants", "?"), " · MANDATORY" if c.get("required", false) else "",
			c.get("materials_text", "none"), String(e.state).to_upper(), ("Accepted by: " + acc) if acc != "" else "[color=#f2b773]Not accepted[/color]"], 15))
		if not bool(c.get("track", true)):
			col.add_child(_label("(scheduling only)", 13, DIM))
		var resp := String(e.get("response", ""))
		if resp != "":
			col.add_child(_label("Your response: %s" % resp.to_upper(), 14, DIM))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		col.add_child(row)
		if resp != "accepted" and String(e.state) == "scheduled":
			row.add_child(_button("Accept", func() -> void: Shift.perform({"verb": "accept_invite", "args": {"meeting": mid}}); _dirty = true, 14))
		if resp != "declined" and String(e.state) == "scheduled":
			row.add_child(_button("Decline", func() -> void: Shift.perform({"verb": "decline_invite", "args": {"meeting": mid}}); _dirty = true, 14))


func _log_view(col: VBoxContainer) -> void:
	col.add_child(_label("Work log", 20, INK))
	var lines: Array = (Shift.ws.d.ledgers.work_log as Array).slice(-30)
	lines.reverse()
	for e: Dictionary in lines:
		col.add_child(_label("%s  %s" % [ShiftTime.format(int(e.t)), e.text], 14, DIM))
