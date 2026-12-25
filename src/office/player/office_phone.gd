class_name OfficePhone
extends Node3D
## THE PHONE: the field kit (design_refinement 5.1, D6 rev 2). Hold Tab: the left hand raises it (OfficeHands "phone"
## stance, about 0.25 s); let go: it goes back in the pocket. A real object with a live screen (its own SubViewport).
## While it is up:  wheel = scroll · R = next tab · E = photograph the notice you aim at, or check the selected photo's
## reference against the Policy Register (the field verification of design_refinement A3).
## Tabs: PINNED (the pinned assignment, its requirements word for word, no progress ticks) · CALENDAR · CHECK (photos and
## their register answers) · INBOX (notification HEADERS only: full mail is at the desk) · LOG (the work log).
## When mail arrives away from the desk the phone buzzes (sound; the hand shakes a little if it is up).
## PRESENTATION: the 3D phone rides in camera space while up (raised from below in 0.25 s, screen tilted toward the eyes),
## the left hand eases under it; OfficeHud draws this phone's own screen texture crisp and enlarged over it (one UI, two
## views, like the workstation): a 300 px screen at arm's length would otherwise be unreadable.

const UP_POS := Vector3(-0.07, -0.115, -0.27)
const DOWN_POS := Vector3(-0.07, -0.5, -0.27)
const UP_ROT := Vector3(74, 9, -4)

const SCREEN := Vector2i(300, 560)
const TABS := ["PINNED", "CALENDAR", "CHECK", "INBOX", "LOG"]

var player: OfficePlayer
var vp: SubViewport
var ui: Control
var label: RichTextLabel
var tab := 0
var scroll := 0
var selected_photo := 0
var check_result := ""
var _buzz := 0.0
var _screen: MeshInstance3D
var _tw: Tween
var raised := 0.0                         ## 0 down .. 1 up (eased): the HUD shows the crisp screen near 1


func _ready() -> void:
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.072, 0.008, 0.148)
	body.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.07, 0.07, 0.08)
	m.roughness = 0.3
	body.material_override = m
	add_child(body)
	vp = SubViewport.new()
	vp.size = SCREEN
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	ui = ColorRect.new()
	(ui as ColorRect).color = Color(0.08, 0.1, 0.13)
	ui.size = Vector2(SCREEN)
	vp.add_child(ui)
	label = RichTextLabel.new()
	label.bbcode_enabled = true
	label.position = Vector2(12, 10)
	label.size = Vector2(SCREEN) - Vector2(24, 20)
	label.add_theme_font_size_override("normal_font_size", 17)
	label.add_theme_font_size_override("bold_font_size", 17)
	label.add_theme_color_override("default_color", Color(0.9, 0.9, 0.86))
	label.scroll_active = false
	ui.add_child(label)
	var scr := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.064, 0.128)
	scr.mesh = q
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_texture = vp.get_texture()
	scr.material_override = sm
	add_child(scr)
	scr.position = Vector3(0, 0.0045, 0)
	scr.rotation_degrees = Vector3(-90, 0, 0)
	_screen = scr
	visible = false
	position = DOWN_POS
	rotation_degrees = UP_ROT
	Shift.mail_received.connect(_on_mail)


func is_up() -> bool:
	return player.hands.phone_up


func _process(dt: float) -> void:
	var want := InputRouter.held("phone") and player.seat == null and player.state != OfficePlayer.State.LOCKED
	if want != player.hands.phone_up:
		player.hands.phone_up = want
		if _tw:
			_tw.kill()
		_tw = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT if want else Tween.EASE_IN)
		_tw.tween_property(self, "raised", 1.0 if want else 0.0, 0.25)
		Juice.play("pr_paper", -30.0, 1.6)
	visible = raised > 0.01
	_buzz = maxf(0.0, _buzz - dt)
	position = DOWN_POS.lerp(UP_POS, raised) + Vector3(sin(_buzz * 120.0) * 0.002 if _buzz > 0.0 else 0.0, 0, 0)
	if visible:
		label.text = compose()


## The screen's four corners in world space (the HUD projects them for the crisp view).
func screen_corners() -> Array[Vector3]:
	var t := _screen.global_transform
	return [t * Vector3(-0.032, 0.064, 0), t * Vector3(0.032, 0.064, 0), t * Vector3(0.032, -0.064, 0), t * Vector3(-0.032, -0.064, 0)]


func _on_mail(_id: String) -> void:
	if player and player.seat == null:
		_buzz = 0.5
		Juice.play("pr_chime", -24.0, 0.8)


# ------------------------------------------------------------------ verbs while up (the Interactor routes them here)

func next_tab() -> void:
	tab = (tab + 1) % TABS.size()
	scroll = 0


func wheel(dir: int) -> void:
	if TABS[tab] == "CHECK":
		var n: int = Shift.ws.d.photos.size()
		selected_photo = clampi(selected_photo - dir, 0, maxi(n - 1, 0))
		check_result = ""
	else:
		scroll = maxi(0, scroll - dir)


## E with the phone up: photograph the notice you aim at; E on a notice you have already photographed (or with nothing in
## view, on the CHECK tab) checks the selected photo's reference.
func primary(target: Interactable) -> void:
	if target is Notice and not photographed(String((target as Notice).object_id)):
		var n := target as Notice
		Shift.perform({"verb": "photograph", "args": {"notice": String(n.object_id), "policy": String(n.policy_id), "text": n.reader_text()}})
		tab = TABS.find("CHECK")
		selected_photo = Shift.ws.d.photos.size() - 1
		check_result = ""
		Juice.play("pr_coin", -20.0, 2.6)
		return
	if target is Notice:
		var ph: Array = Shift.ws.d.photos
		for i in range(ph.size() - 1, -1, -1):
			if ph[i].notice == String((target as Notice).object_id):
				selected_photo = i
				break
		tab = TABS.find("CHECK")
		check_result = check(selected_photo)
		return
	if TABS[tab] == "CHECK" and not (Shift.ws.d.photos as Array).is_empty():
		check_result = check(selected_photo)


func photographed(notice_id: String) -> bool:
	return (Shift.ws.d.photos as Array).any(func(p: Dictionary) -> bool: return p.notice == notice_id)


## The register's answer for a photographed notice (pure: tested).
func check(i: int) -> String:
	var ph: Dictionary = Shift.ws.d.photos[i]
	if String(ph.ref) == "":
		return "No reference on this notice. Nothing to check it against."
	var r: Dictionary = Shift.lookup_ref(String(ph.ref))
	if not r.found:
		return "%s: not in the Policy Register." % ph.ref
	var extra := ""
	if r.superseded_by != "":
		extra = " (superseded by %s)" % r.superseded_by
	elif r.revoked_by != "":
		extra = " (revoked by %s)" % r.revoked_by
	return "%s: %s · %s%s" % [r.ref, r.title, String(r.state).to_upper(), extra]


## The screen's text for the current tab (pure: tested).
func compose() -> String:
	if not Shift.active:
		return ""
	var head := "[b]%s[/b]   %s\n" % [ShiftTime.format_12h(Shift.ws.t()), "  ".join(TABS.map(func(t: String) -> String: return ("[u]%s[/u]" % t) if t == TABS[tab] else t))]
	var lines: Array[String] = []
	match TABS[tab]:
		"PINNED":
			for pin: Dictionary in Shift.ws.d.pins:
				if pin.kind == "task" and Shift.ws.d.tasks.has(pin.id):
					var d := Shift.tasks.def_of(String(pin.id))
					var req: Array = d.get("requirements", [])
					if req.is_empty():
						req = (d.get("objectives", []) as Array).map(func(o: Dictionary) -> String: return Workstation.describe_objective(o))
					lines.append("[b]%s[/b]\n%s · by %s" % [d.get("title", ""), d.get("ref", ""), ShiftTime.format_12h(Content.time(String(d.deadline)))])
					lines.append(TaskStatus.card(Shift.task_status(String(pin.id))))     # the authoritative state first (as at the desk)
					lines.append("")
					for i in req.size():
						lines.append("%d. %s" % [i + 1, req[i]])
					lines.append("")
				elif pin.kind == "mail" and Shift.ws.d.mail.has(pin.id):
					lines.append("[b]%s[/b] (mail: read it at your desk)" % Shift.mail.current(String(pin.id)).subject)
			if lines.is_empty():
				lines.append("Nothing pinned. Pin an assignment at your desk.")
		"CALENDAR":
			for mid: String in Shift.calendar.entries():
				var c := Shift.calendar.block(mid)
				var e: Dictionary = Shift.ws.d.calendar[mid]
				var resp := String(e.get("response", ""))         # playtest F2: your response, not only the state
				var said := "ACCEPTED" if resp == "accepted" else ("DECLINED" if resp == "declined" else "NOT ANSWERED")
				if resp != "declined" and String(e.get("accepted_by", "")) != "":
					said = "ACCEPTED (%s)" % String(e.accepted_by)          # accepted in your name (CAL-0130)
				lines.append("%s  %s\n%s · %s · %s" % [ShiftTime.format_12h(Content.time(String(c.start))), c.title, Shift._label(String(c.room)), String(e.state).to_upper(), said])
			if lines.is_empty():
				lines.append("No meetings.")
			else:
				lines.append("[color=#9aa0a6]Respond at your desk (Calendar). Attendance is checked in the room, two minutes after the start.[/color]")
		"CHECK":
			var ph: Array = Shift.ws.d.photos
			for i in ph.size():
				lines.append("%s %s  %s" % [">" if i == selected_photo else " ", ShiftTime.format(int(ph[i].t)), ph[i].ref if ph[i].ref != "" else "(no reference)"])
			if ph.is_empty():
				lines.append("No photos. Aim at a notice and press E.")
			elif check_result != "":
				lines.append("\n" + check_result)
			else:
				lines.append("\nE: check the selected reference")
		"INBOX":
			for id in Shift.mail.inbox():
				var c := Shift.mail.current(id)
				lines.append("%s %s\n%s" % ["●" if not Shift.ws.d.mail[id].read else " ", String((c.from as Dictionary).get("name", "")), c.subject])
			lines.append("\nFull messages: at your desk.")
		"LOG":                                         # T1: the Notification Center (newest first)
			var nl: Array = (Shift.ws.d.get("notifications", []) as Array).slice(-10)
			nl.reverse()
			for e: Dictionary in nl:
				lines.append("%s %s%s" % [ShiftTime.format(int(e.t)), (String(e.title) + " · ") if String(e.title) != "" else "", String(e.body)])
			if nl.is_empty():
				lines.append("No notifications yet.")
	return head + "\n" + "\n".join(lines.slice(scroll))
