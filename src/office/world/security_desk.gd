class_name SecurityDesk
extends Interactable
## H2: the Security desk's request terminal. "Request early departure" is the action `request_departure`; it lodges the request
## and the supervisor's reply follows (ev.exit_reply). Nobody is at the desk: a lit screen, a mug, a sign. The screen reads the
## request's state from WorldState.

var _screen: Label3D


func _build() -> void:
	set_aim_box(Vector3(0.6, 0.45, 0.4))
	if Engine.is_editor_hint():
		return
	_screen = Label3D.new()
	_screen.position = Vector3(0, 0.12, 0.0)
	_screen.pixel_size = 0.0014
	_screen.outline_size = 3
	_screen.modulate = Color(0.7, 0.95, 0.85)
	add_child(_screen)
	Shift.state_changed.connect(func(_p: String) -> void: refresh())
	Shift.state_restored.connect(refresh)
	Shift.shift_started.connect(refresh)
	refresh()


func aim_size() -> Vector3:
	return Vector3(0.6, 0.45, 0.4)


func prompt(_ctx: Dictionary) -> Dictionary:
	if Shift.active and Shift.ws.flag("exit.requested"):
		return {"info": "Security: %s" % ("your request was approved" if Shift.ws.flag("exit.approved") else "your request is pending")}
	return {"primary": "Request early departure", "info": "Security desk"}


func primary(ctx: Dictionary) -> void:
	var p: OfficePlayer = ctx.get("player", null)
	if p:
		p.hands.reach(global_position, "press")
	Juice.play("pr_type", -14.0)
	Shift.perform({"verb": "request_departure", "args": {"desk": String(object_id)}})


func refresh() -> void:
	if _screen == null or not Shift.active:
		return
	var ws := Shift.ws
	var s := "SECURITY\nDEPARTURE REQUESTS\n\n"
	if ws.flag("exit.approved"):
		s += "%s  APPROVED" % Content.employee_id()
	elif ws.flag("exit.requested"):
		s += "%s  PENDING · lodged %s" % [Content.employee_id(), ShiftTime.format(int(ws.d.flags.get("exit.requested_t", 0)))]
	else:
		s += "no requests"
	_screen.text = s
