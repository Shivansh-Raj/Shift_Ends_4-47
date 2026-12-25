class_name SignInBook
extends Interactable
## R2: the night sign-in book on the Security desk. E reads it (the HUD reader). Its lines come from the state: your own
## arrival (IN at the shift's start, employee) and, once the Replay has reached "replacement", a second line in the same
## number: 0447 · VISITOR. Reading it after that is the sighting. It changes nothing: it is a record.

var _book: MeshInstance3D


func _ready() -> void:
	super._ready()
	if Engine.is_editor_hint():
		return
	_book = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.34, 0.03, 0.24)
	_book.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.16, 0.2, 0.3)
	m.roughness = 0.8
	_book.material_override = m
	add_child(_book)
	var page := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.32, 0.004, 0.22)
	page.mesh = pm
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.93, 0.91, 0.85)
	page.material_override = pmat
	page.position = Vector3(0, 0.017, 0)
	add_child(page)
	var l := Label3D.new()
	l.text = "SIGN-IN · NIGHT"
	l.pixel_size = 0.0008
	l.outline_size = 0
	l.modulate = Color(0.12, 0.12, 0.16)
	l.position = Vector3(0, 0.021, -0.07)
	l.rotation_degrees = Vector3(-90, 0, 0)
	add_child(l)


func aim_size() -> Vector3:
	return Vector3(0.36, 0.08, 0.26)


func prompt(_ctx: Dictionary) -> Dictionary:
	return {"primary": "Read the sign-in book"}


func primary(_ctx: Dictionary) -> void:
	if Shift.active:
		Shift.perform({"verb": "read", "args": {"notice": String(object_id)}})
		if not (Shift.replay.st().get("signin", {}) as Dictionary).is_empty():
			Shift.replay_report("signin", true)
	var w := OfficeWorld.of(self)
	if w:
		w.notice_read.emit(self)


func reader_text() -> String:
	var id := Content.employee_id()
	var lines := ["SIGN-IN · NIGHT SHIFT · ALL PERSONS ON THE PREMISES", "",
		"TIME      ID      STATUS      HOST / DEPARTMENT",
		"%s  %s   EMPLOYEE    Operations" % [ShiftTime.format_12h(Content.shift_start_s() - 120).lpad(8), id]]
	if Shift.active:
		var s: Dictionary = Shift.replay.st().get("signin", {})
		if not s.is_empty():
			lines.append("%s  %s   VISITOR     host: Operations" % [ShiftTime.format_12h(int(s.t)).lpad(8), id])
	lines.append("")
	lines.append("Sign out at the Security desk when you leave.")
	return "\n".join(lines)
