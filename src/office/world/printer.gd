@tool
class_name Printer
extends Node3D
## A printer in the copy room (docs/office/PLAN.md 3.2, D10): a solid body, a PANEL you use (PrinterPanel) and an OUTPUT
## tray you take the paper from (a take-only Receptacle). The printer, not the desk, is where you choose how many copies
## and which job reference they are for: the walk and the choice of printer are part of the job (FAC-022 in Phase 4:
## confidential reports must use Printer 02).
## Registers {kind: printer, output, base_s, per_copy_s, tags, label} with Shift.places.
## Local frame: the front (panel, output, sign) faces local +z.
## ANIMATION (Phase 5, tied to the real job): while a job prints, sheets come out ONE AT A TIME, paced by the job's own
## game-time progress (a 5-copy job: a sheet about every 1.6 s), slide out of the top and settle in the output tray; the
## display counts them ("PRINTING 2/5 · OPS-1215", then "READY"); the body hums and trembles a little. When the job
## completes, the real stack appears in the tray and the animated sheets are cleared: the paper never pops into a hand.

@export var object_id: StringName
@export var output_id: StringName
@export_multiline var sign_text := "PRINTER"
@export var tags: PackedStringArray = ["printer"]
@export var base_s := 20                 ## game seconds per job
@export var per_copy_s := 4              ## game seconds per copy
@export var size := Vector3(1.0, 1.1, 0.8)

var panel: PrinterPanel
var output: Receptacle
var display: Label3D
var body_mesh: MeshInstance3D
var hum: AudioStreamPlayer3D
var _sheets: Array[Node3D] = []
var _job_id := ""
var _shown := 0


func _ready() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = Vector3(0, size.y * 0.5, 0)
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = PlaceholderArt.material("concrete")
	mi.position = cs.position
	body.add_child(mi)
	add_child(body)
	body_mesh = mi
	display = Label3D.new()
	display.text = "READY"
	display.pixel_size = 0.0016
	display.modulate = Color(0.55, 0.9, 0.7)
	display.outline_size = 0
	display.position = Vector3(size.x * 0.28, size.y - 0.02, size.z * 0.5 + 0.012)
	add_child(display)
	if not Engine.is_editor_hint():
		hum = AudioStreamPlayer3D.new()
		hum.stream = SfxSynth.get_sfx("pr_printer_loop")
		hum.volume_db = -14.0
		hum.max_distance = 14.0
		add_child(hum)
		hum.position = Vector3(0, size.y * 0.6, 0)
	var l := Label3D.new()
	l.text = sign_text
	l.pixel_size = 0.0035                     # readable from the doorway, not a billboard at arm's length
	l.outline_size = 5
	l.modulate = Color(0.97, 0.93, 0.8)
	l.position = Vector3(0, size.y + 0.45, size.z * 0.5)
	add_child(l)

	panel = PrinterPanel.new()
	panel.name = "Panel"
	panel.printer = self
	panel.object_id = object_id
	panel.display_name = sign_text.split("\n")[0]
	panel.tags = tags
	add_child(panel)
	panel.position = Vector3(size.x * 0.28, size.y - 0.12, size.z * 0.5 + 0.02)

	output = Receptacle.new()
	output.name = "Output"
	output.object_id = output_id
	output.display_name = "%s OUTPUT" % sign_text.split("\n")[0]
	output.tags = PackedStringArray(["printer_output"])
	output.accepts = false
	output.size = Vector3(0.36, 0.06, 0.3)
	add_child(output)
	output.position = Vector3(-size.x * 0.2, size.y + 0.03, size.z * 0.15)

	if not Engine.is_editor_hint():
		_register.call_deferred()            # deferred: the Room stamps the panel's room_id after its children are ready


func _process(_dt: float) -> void:
	if Engine.is_editor_hint() or not Shift.active or Shift.printing == null:
		return
	var job := Shift.printing.busy(String(object_id))
	if job.is_empty():
		if _job_id != "":
			_finish_job()
		return
	if String(job.id) != _job_id:
		_job_id = String(job.id)
		_shown = 0
		if hum and not hum.playing:
			hum.play()
	var span := maxi(int(job.t_done) - int(job.t_sent), 1)
	var progress := clampf(float(Shift.ws.t() - int(job.t_sent)) / float(span), 0.0, 1.0)
	var due := mini(int(floor(progress * float(job.copies) + 0.5)), int(job.copies))
	while _shown < due:
		_shown += 1
		_feed_sheet(_shown)
	display.text = "PRINTING %d/%d%s" % [_shown, int(job.copies), (" · " + String(job.job_ref)) if String(job.job_ref) != "" else ""]
	display.modulate = Color(0.95, 0.8, 0.45)
	body_mesh.position = Vector3(0, size.y * 0.5, 0) + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * 0.0012


## One sheet: out of the top, a short arc forward, down into the tray, flat on the pile (0.65 s).
func _feed_sheet(n: int) -> void:
	var sheet := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.21, 0.002, 0.297)
	sheet.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.95, 0.94, 0.9)
	sheet.material_override = m
	add_child(sheet)
	var start := Vector3(-size.x * 0.2, size.y + 0.02, -size.z * 0.15)
	var land := output.position + Vector3(0, 0.035 + 0.0025 * n, 0)
	sheet.position = start
	sheet.rotation_degrees = Vector3(-35, 0, 0)
	var t := create_tween().set_parallel(true)
	t.tween_property(sheet, "position", land + Vector3(0, 0.05, 0.04), 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_property(sheet, "rotation_degrees", Vector3(4, 0, 0), 0.35)
	t.chain().tween_property(sheet, "position", land, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(sheet, "rotation_degrees", Vector3.ZERO, 0.3)
	_sheets.append(sheet)
	Juice.play("pr_paper", -22.0, randf_range(0.9, 1.1))


func _finish_job() -> void:
	_job_id = ""
	_shown = 0
	for s in _sheets:
		s.queue_free()                   # the real stack is in the tray now (Receptacle draws it)
	_sheets.clear()
	display.text = "READY"
	display.modulate = Color(0.55, 0.9, 0.7)
	body_mesh.position = Vector3(0, size.y * 0.5, 0)
	if hum:
		hum.stop()


func sheets_shown() -> int:
	return _sheets.size()


## Includes the printer's room, so room-scoped policies (FAC-022 in the Copy Room) see where a release happens.
func _register() -> void:
	Shift.register_place(String(object_id), {"kind": "printer", "output": String(output_id), "base_s": base_s,
		"per_copy_s": per_copy_s, "tags": Array(tags), "label": sign_text.split("\n")[0], "room": String(panel.room_id)})
