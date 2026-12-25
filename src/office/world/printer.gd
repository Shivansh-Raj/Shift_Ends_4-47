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

## Points on the Copier model (tools/art/build_office_props.py, "PRINTER"): where the paper comes out, the bin it lands in,
## the console's screen and keypad. The collision stays the 1.0 x 1.1 x 0.8 box.
const OUT_POS := Vector3(-0.17, 1.10, 0.06)       ## the output bin's receptacle centre (bin floor 1.07)
const SLOT_POS := Vector3(-0.17, 1.095, -0.10)    ## the exit slot at the back of the bin
const SCREEN_POS := Vector3(0.25, 1.06, 0.405)    ## the console's screen (the display text)
const PANEL_POS := Vector3(0.28, 1.04, 0.43)      ## what you aim at to use the printer (the console)
const COVER_POS := Vector3(-0.12, 0.55, 0.415)    ## T3: cover A on the front of the body (the paper path behind it)

var panel: PrinterPanel
var cover: PrinterCover               ## T3: cover A and the paper path (repairs)
var output: Receptacle
var display: Label3D
var body_mesh: MeshInstance3D
var hum: AudioStreamPlayer3D
var _sheets: Array[Node3D] = []
var _job_id := ""
var _shown := 0
var _last_copies := 0
var _last_ref := ""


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
	add_child(body)
	var mi: MeshInstance3D
	if Engine.is_editor_hint():
		mi = MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.position = cs.position
		body.add_child(mi)
	else:
		mi = OfficeProps.put(body, "Copier")
	body_mesh = mi
	display = Label3D.new()
	display.text = "READY"
	display.pixel_size = 0.0009
	display.modulate = Color(0.55, 0.9, 0.7)
	display.outline_size = 0
	display.position = SCREEN_POS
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
	panel.position = PANEL_POS

	if not Engine.is_editor_hint():
		add_to_group("printers")
		cover = PrinterCover.new()
		cover.name = "CoverA"
		cover.printer = self
		cover.object_id = StringName(String(object_id) + "_cover")
		cover.display_name = "Cover A"
		add_child(cover)
		cover.position = COVER_POS

	output = Receptacle.new()
	output.name = "Output"
	output.object_id = output_id
	output.display_name = "%s OUTPUT" % sign_text.split("\n")[0]
	output.tags = PackedStringArray(["printer_output"])
	output.accepts = false
	output.size = Vector3(0.36, 0.06, 0.3)
	add_child(output)
	output.position = OUT_POS

	if not Engine.is_editor_hint():
		_register.call_deferred()            # deferred: the Room stamps the panel's room_id after its children are ready


func _process(_dt: float) -> void:
	if Engine.is_editor_hint() or not Shift.active or Shift.printing == null:
		return
	var job := Shift.printing.busy(String(object_id))
	if job.is_empty():
		if _job_id != "":
			_finish_job()
		if _fault_display():
			return
		_replay_echo()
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
	_last_copies = int(job.copies)
	_last_ref = String(job.job_ref)
	display.modulate = Color(0.95, 0.8, 0.45)
	body_mesh.position = _rest() + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * 0.0012


## One report: out of the exit slot at the back of the bin, a short arc forward, down onto the pile in the bin (0.65 s).
## It lands exactly where the output receptacle draws that copy, so the hand-over to the real stack does not jump.
func _feed_sheet(n: int) -> void:
	var sheet := OfficeProps.put(self, "ReportStack")
	var start := SLOT_POS
	var land := output.position + output.copy_pos(n)
	var yaw := 0.0 if output.portrait() else PI * 0.5
	sheet.position = start
	sheet.rotation = Vector3(deg_to_rad(-35), yaw, 0)
	var t := create_tween().set_parallel(true)
	t.tween_property(sheet, "position", land + Vector3(0, 0.03, 0.03), 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_property(sheet, "rotation", Vector3(deg_to_rad(4), yaw, 0), 0.35)
	t.chain().tween_property(sheet, "position", land, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(sheet, "rotation", Vector3(0, yaw, 0), 0.3)
	_sheets.append(sheet)
	Juice.play("pr_paper", -22.0, randf_range(0.9, 1.1))


## H5: the Printer Strip's last frame: every printer's display says SCANNING for a moment.
func scanning() -> void:
	display.text = "SCANNING"
	display.modulate = Color(0.85, 1.0, 0.9)
	get_tree().create_timer(2.5).timeout.connect(func() -> void:
		if is_instance_valid(display) and display.text == "SCANNING":
			display.text = "READY"
			display.modulate = Color(0.55, 0.9, 0.7))


## T3: an error shows on the display until it is put right (then READY).
var _was_fault := false


func _fault_display() -> bool:
	var s: Dictionary = Shift.printing.pstate(String(object_id))
	if String(s.state) == "error":
		var f: Dictionary = Printing.FAULTS.get(String(s.code), {})
		display.text = "ERROR %s\n%s%s" % [String(s.code), String(f.get("title", "")), "\nCOVER A OPEN" if String(s.cover) == "open" else ""]
		display.modulate = Color(1.0, 0.4, 0.3)
		_was_fault = true
		return true
	if _was_fault:
		_was_fault = false
		display.text = "READY"
		display.modulate = Color(0.55, 0.9, 0.7)
	return false


## R1 (the Replay, imitation): a job of yours in this printer's log again, released by 0447. The display says so and the
## printer runs for a few seconds, empty (heard from the corridor); nothing comes out.
var _echo_id := ""


func _replay_echo() -> void:
	var e: Dictionary = (Shift.ws.d.get("replay", {}) as Dictionary).get("printer_echo", {})
	if e.is_empty() or String(e.printer) != String(object_id) or String(e.job) == _echo_id:
		return
	_echo_id = String(e.job)
	for j: Dictionary in Shift.ws.d.print_jobs:
		if String(j.id) == _echo_id:
			display.text = "JOB COMPLETE %d/%d%s · USER 0447" % [int(j.copies), int(j.copies), (" · " + String(j.job_ref)) if String(j.job_ref) != "" else ""]
			display.modulate = Color(0.55, 0.9, 0.7)
	if hum and Shift.ws.t() - int(e.t) < 60:
		hum.play()
		get_tree().create_timer(6.0).timeout.connect(func() -> void: if hum and _job_id == "": hum.stop())


func _finish_job() -> void:
	_job_id = ""
	_shown = 0
	for s in _sheets:
		s.queue_free()                   # the real stack is in the tray now (Receptacle draws it)
	_sheets.clear()
	display.text = "JOB COMPLETE %d/%d%s · READY" % [_last_copies, _last_copies, (" · " + _last_ref) if _last_ref != "" else ""]
	display.modulate = Color(0.55, 0.9, 0.7)
	body_mesh.position = _rest()
	if hum:
		hum.stop()


func _rest() -> Vector3:
	return Vector3(0, size.y * 0.5, 0) if Engine.is_editor_hint() else Vector3.ZERO


func sheets_shown() -> int:
	return _sheets.size()


## Includes the printer's room, so room-scoped policies (FAC-022 in the Copy Room) see where a release happens.
func _register() -> void:
	Shift.register_place(String(object_id), {"kind": "printer", "output": String(output_id), "base_s": base_s,
		"per_copy_s": per_copy_s, "tags": Array(tags), "label": sign_text.split("\n")[0], "room": String(panel.room_id)})
