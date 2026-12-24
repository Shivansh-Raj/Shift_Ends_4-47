class_name HandsPresenter
extends Node3D
## What the employee holds, drawn in first person (docs/office/PLAN.md 3.1). PHASE 1 PLACEHOLDER: a paper stack in the lower
## right of the view with its copy count written on the top sheet, so the count is always readable without a menu.
## Drawn on top of the world (no depth test), like the runner's viewmodel, so it never clips into walls.
## Phase 7 replaces the box with the FpRig arms (hold_stack, press, swipe_card, hold_cup poses).

var carry: Carry
var _paper: MeshInstance3D
var _count: Label3D
var _bob := 0.0


func _ready() -> void:
	position = Vector3(0.34, -0.29, -0.6)    # lower right, clear of the HUD prompt line
	rotation_degrees = Vector3(40.0, -12.0, 4.0)   # top face toward the camera (at -38 you saw the underside: text mirrored)
	_paper = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.21, 0.01, 0.297)
	_paper.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.94, 0.92, 0.86)
	m.no_depth_test = true
	m.render_priority = 10
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_paper.material_override = m
	add_child(_paper)
	_count = Label3D.new()
	_count.pixel_size = 0.0011
	_count.no_depth_test = true
	_count.render_priority = 11
	_count.modulate = Color(0.12, 0.11, 0.1)
	_count.outline_size = 0
	_count.rotation_degrees = Vector3(-90, 0, 0)
	_count.position = Vector3(0.0, 0.012, 0.02)
	add_child(_count)
	carry.changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	visible = carry.holding()
	if not visible:
		return
	var s := carry.stack
	(_paper.mesh as BoxMesh).size.y = 0.003 * clampf(float(carry.copies()), 1.0, 12.0)
	_count.text = "%s v%s\n%d copies%s" % [s.get("title", "?"), s.get("version", "?"), carry.copies(),
		("\n" + String(s.job_ref)) if String(s.get("job_ref", "")) != "" else ""]
