class_name TimeClock
extends Interactable
## H2: the time clock by the reception door. Its card reads "0447 · IN 23:00" until you clock out. Pressing it is the action
## `punch_out`; the exit checklist decides (work, paper, request and approval come first), and when it refuses, the HUD line
## is the building's reason. The text on its face is read from state, never stored here.

var _face: Label3D


func _build() -> void:
	set_aim_box(Vector3(0.5, 0.6, 0.2))
	if Engine.is_editor_hint():
		return
	make_box(Vector3(0.34, 0.46, 0.1), Vector3.ZERO, "concrete")
	_face = Label3D.new()
	_face.position = Vector3(0, 0.02, 0.056)
	_face.pixel_size = 0.0021
	_face.outline_size = 4
	_face.modulate = Color(0.95, 0.9, 0.7)
	add_child(_face)
	Shift.state_changed.connect(func(_p: String) -> void: refresh())
	Shift.state_restored.connect(refresh)
	Shift.shift_started.connect(refresh)
	refresh()


func aim_size() -> Vector3:
	return Vector3(0.5, 0.6, 0.2)


func prompt(_ctx: Dictionary) -> Dictionary:
	if Shift.active and Shift.ws.flag("exit.punched"):
		return {"info": "Time clock: you are clocked out."}
	return {"primary": "Clock out", "info": "Time clock"}


func primary(ctx: Dictionary) -> void:
	var p: OfficePlayer = ctx.get("player", null)
	if p:
		p.hands.reach(global_position, "press")
	Juice.play("pr_coin", -18.0, 1.6)
	Shift.perform({"verb": "punch_out", "args": {"clock": String(object_id)}})


func refresh() -> void:
	if _face == null or not Shift.active:
		return
	var ws: WorldState = Shift.ws
	var out: bool = bool(ws.flag("exit.punched"))
	var who := Content.employee_id()
	if not (Shift.replay.st().get("signin", {}) as Dictionary).is_empty():
		who += " · VISITOR"                            # R2: the records have you as someone else now (it changes nothing)
	if str(ws.flag("end.path")) == "door":            # H9: it printed your card
		_face.text = "TIME CLOCK\n%s\nPRESENT · 04:47" % Content.employee_id()
		return
	if ws.flag("end.begun"):                          # H9: a fresh card
		_face.text = "TIME CLOCK\n%s\nIN · 23:00" % Content.employee_id()
		return
	_face.text = "TIME CLOCK\n%s\n%s" % [who, ("OUT  %s" % ShiftTime.format(int(ws.d.flags.get("exit.punched_t", 0)))) if out else "IN   %s" % ShiftTime.format(Content.shift_start_s())]
