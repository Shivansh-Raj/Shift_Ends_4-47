class_name PrinterCover
extends Interactable
## T3 (PRN-0305): cover A on the front of a printer, and the paper path behind it. Only offered while the printer is in
## error or the cover is open (otherwise it is just the front of the machine). Each use is the service action, which the
## printer refuses when the manual's order does not allow it yet (the reason is shown):
##   closed  -> "Open cover A"
##   open    -> "Pull out the jammed sheet" (while jammed; secondary closes) · "Close cover A"

var printer: Printer
var leaf: Node3D                      ## the cover, hinged at its bottom edge
var sheet: MeshInstance3D             ## the jammed sheet, seen with the cover open


func aim_size() -> Vector3:
	return Vector3(0.5, 0.32, 0.12)


func _ready() -> void:
	super._ready()
	if Engine.is_editor_hint():
		return
	leaf = Node3D.new()
	leaf.position = Vector3(0, -0.16, 0)
	add_child(leaf)
	var panel := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.48, 0.3, 0.02)
	panel.mesh = bm
	panel.position = Vector3(0, 0.15, 0.0)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.78, 0.77, 0.72)
	m.roughness = 0.7
	panel.material_override = m
	leaf.add_child(panel)
	var lbl := Label3D.new()
	lbl.text = "A"
	lbl.pixel_size = 0.0016
	lbl.modulate = Color(0.15, 0.15, 0.15)
	lbl.outline_size = 0
	lbl.position = Vector3(-0.2, 0.26, 0.012)
	leaf.add_child(lbl)
	sheet = MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.26, 0.012, 0.18)
	sheet.mesh = sm
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.94, 0.93, 0.88)
	sheet.material_override = pm
	sheet.position = Vector3(0.02, -0.02, -0.08)
	sheet.rotation_degrees = Vector3(18, 12, -9)               # crumpled in the rollers
	add_child(sheet)
	Shift.state_changed.connect(func(_p: String) -> void: _sync())
	Shift.state_restored.connect(_sync)
	Shift.shift_started.connect(_sync)
	_sync()


func st() -> Dictionary:
	return Shift.printing.pstate(String(printer.object_id)) if Shift.active and Shift.printing else {}


func prompt(_ctx: Dictionary) -> Dictionary:
	var s := st()
	if s.is_empty() or (String(s.state) == "ready" and String(s.cover) == "closed"):
		return {}
	if String(s.cover) == "closed":
		return {"primary": "Open cover A"}
	if bool(s.jam):
		return {"primary": "Pull out the jammed sheet", "secondary": "Close cover A"}
	return {"primary": "Close cover A"}


func primary(ctx: Dictionary) -> void:
	var s := st()
	if s.is_empty():
		return
	var step := "open_cover" if String(s.cover) == "closed" else ("clear_jam" if bool(s.jam) else "close_cover")
	_do(step, ctx)


func secondary(ctx: Dictionary) -> void:
	if not st().is_empty() and String(st().cover) == "open":
		_do("close_cover", ctx)


func _do(step: String, ctx: Dictionary) -> void:
	var p: OfficePlayer = ctx.get("player", null)
	if p:
		p.hands.reach(global_position, "press")
	Juice.play("pr_paper" if step == "clear_jam" else "pr_fold", -16.0, 1.0)
	Shift.perform({"verb": "service", "args": {"printer": String(printer.object_id), "step": step}})
	_sync()


func _sync() -> void:
	if leaf == null:
		return
	var s := st()
	var open := not s.is_empty() and String(s.cover) == "open"
	leaf.rotation_degrees.x = 72.0 if open else 0.0
	sheet.visible = open and bool(s.get("jam", false))
