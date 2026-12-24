@tool
class_name Printer
extends Node3D
## A printer in the copy room (docs/office/PLAN.md 3.2, D10): a solid body, a PANEL you use (PrinterPanel) and an OUTPUT
## tray you take the paper from (a take-only Receptacle). The printer, not the desk, is where you choose how many copies
## and which job reference they are for: the walk and the choice of printer are part of the job (FAC-022 in Phase 4:
## confidential reports must use Printer 02).
## Registers {kind: printer, output, base_s, per_copy_s, tags, label} with Shift.places.
## Local frame: the front (panel, output, sign) faces local +z.

@export var object_id: StringName
@export var output_id: StringName
@export_multiline var sign_text := "PRINTER"
@export var tags: PackedStringArray = ["printer"]
@export var base_s := 20                 ## game seconds per job
@export var per_copy_s := 4              ## game seconds per copy
@export var size := Vector3(1.0, 1.1, 0.8)

var panel: PrinterPanel
var output: Receptacle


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


## Includes the printer's room, so room-scoped policies (FAC-022 in the Copy Room) see where a release happens.
func _register() -> void:
	Shift.register_place(String(object_id), {"kind": "printer", "output": String(output_id), "base_s": base_s,
		"per_copy_s": per_copy_s, "tags": Array(tags), "label": sign_text.split("\n")[0], "room": String(panel.room_id)})
