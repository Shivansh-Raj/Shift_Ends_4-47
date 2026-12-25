class_name Inspectable
extends Interactable
## Something you check (T2): a colleague's workstation, the fire panel. Checking is an ACTION (inspect {target}), which
## inspect objectives count, and it tells you what you see. A workstation can show who is logged in (flag_name: a flag set
## by content, "Present" or "Absent"), on its screen and in the words you read.

@export var verb := "Check"
@export var what := "the workstation"
@export var flag_name := ""                   ## e.g. att_desk2: "Present" -> logged in
@export var person := ""                      ## who sits here
@export var static_text := ""                 ## what you read when there is no flag (the fire panel)
@export var size := Vector3(0.5, 0.36, 0.25)
@export var screen := false                   ## show "LOGGED IN · NAME" on the monitor when present
var _screen_label: Label3D


func _ready() -> void:
	super._ready()
	if Engine.is_editor_hint():
		return
	if screen:
		_screen_label = Label3D.new()
		_screen_label.pixel_size = 0.0011
		_screen_label.modulate = Color(0.6, 0.85, 1.0)
		_screen_label.outline_size = 0
		_screen_label.position = Vector3(0, 0.0, 0.03)
		add_child(_screen_label)
		Shift.state_changed.connect(func(_p: String) -> void: _sync())
		Shift.state_restored.connect(_sync)
		Shift.shift_started.connect(_sync)
		Shift.mail_received.connect(func(_id: String) -> void: _sync())
	_sync()


func aim_size() -> Vector3:
	return size


func present() -> bool:
	return flag_name != "" and Shift.active and str(Shift.fact("flag." + flag_name)) == "Present"


func reading() -> String:
	if flag_name == "":
		return static_text
	if not Shift.active or Shift.fact("flag." + flag_name) == null:
		return "%s's workstation. Nothing to check yet." % person
	return ("%s's workstation: logged in tonight. The screen is unlocked." % person) if present() \
		else ("%s's workstation: locked. Nobody has logged in tonight." % person)


func prompt(_ctx: Dictionary) -> Dictionary:
	var seen := Shift.active and (Shift.ws.d.inspected as Dictionary).has(String(object_id))
	return {"primary": "%s %s" % [verb, what], "info": reading() if seen else ""}


func primary(ctx: Dictionary) -> void:
	var p: OfficePlayer = ctx.get("player", null)
	if p:
		p.hands.reach(global_position, "press")
	Shift.perform({"verb": "inspect", "args": {"target": String(object_id)}})


func _sync() -> void:
	if _screen_label:
		_screen_label.text = ("LOGGED IN\n%s" % person) if present() else ""
