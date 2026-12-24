@tool
class_name Receptacle
extends Interactable
## Anywhere paper may be put down or picked up (docs/office/PLAN.md 3.5, design_refinement A16): trays, tables, archive trays,
## seats, a printer's output tray (take only), the shredder. Paper is never dropped anywhere else.
##   serves_room  the LOGICAL destination this receptacle delivers to. The table inside Room 204 AND the external tray in
##                the corridor both serve room.conf_204: the task engine counts both, the policy engine judges the method.
##   tags         e.g. external_tray, inside_table, archive_tray, printer_output, shredder (policies match tags)
##   accepts      false = take only (printer output, scripted piles)
## Phase 3: the CONTENTS live in WorldState.items (this node only draws them). It registers its static facts with
## Shift.register_place, and acts through Shift.perform: take {from} / place {to, n}.

@export var serves_room: StringName
@export var capacity := 99
@export var accepts := true
@export var label_px := 0.0028          ## label size (a tray at arm's length on a desk wants a small one)
@export var size := Vector3(0.42, 0.1, 0.32):
	set(v):
		size = v
		if is_inside_tree():
			_build()

var _count_label: Label3D
var _paper: MeshInstance3D


func _ready() -> void:
	super._ready()
	if Engine.is_editor_hint():
		return
	_register_place.call_deferred()          # deferred: the Room stamps room_id after its children are ready
	Shift.items_changed.connect(_refresh_look)
	Shift.state_restored.connect(_refresh_look)
	Shift.shift_started.connect(_refresh_look)


func _register_place() -> void:
	Shift.register_place(String(object_id), {"kind": "receptacle", "serves_room": String(serves_room), "tags": Array(tags),
		"capacity": capacity, "accepts": accepts, "label": label(), "room": String(room_id)})


func aim_size() -> Vector3:
	return size + Vector3(0.0, 0.2, 0.0)


func _build() -> void:
	for c in get_children():
		if c.has_meta("look"):
			c.queue_free()
	set_aim_box(aim_size(), Vector3(0, 0.1, 0))
	_build_look()
	_refresh_look()


func _build_look() -> void:
	var tray := make_box(size, Vector3.ZERO, "concrete")
	tray.set_meta("look", true)
	var name_l := make_label(label(), Vector3(0, size.y * 0.5 + 0.05, size.z * 0.5 + 0.01), label_px)
	name_l.set_meta("look", true)
	_count_label = make_label("", Vector3(0, size.y * 0.5 + 0.18, 0), 0.0026, Color(1.0, 0.95, 0.7))
	_count_label.set_meta("look", true)
	_count_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_paper = make_box(Vector3(size.x * 0.7, 0.01, size.z * 0.7), Vector3(0, size.y * 0.5, 0), "ceiling")
	_paper.set_meta("look", true)


func contents() -> Array[Dictionary]:
	if Engine.is_editor_hint() or not Shift.active or Shift.items == null:
		return []
	return Shift.items.at_place(String(object_id))


func total() -> int:
	var n := 0
	for s in contents():
		n += int(s.copies)
	return n


## Copies here matching doc (and version / job ref when given).
func count_of(doc: String, version := "", job_ref := "") -> int:
	var n := 0
	for s in contents():
		if s.doc == doc and (version == "" or str(s.version) == version) and (job_ref == "" or s.get("job_ref", "") == job_ref):
			n += int(s.copies)
	return n


func prompt(ctx: Dictionary) -> Dictionary:
	var carry: Carry = ctx.carry
	var here := contents()
	if carry.holding() and accepts:
		var n := carry.place_n
		if not tags.has("shredder") and total() + n > capacity:
			return {"info": "%s is full" % label()}
		var verb := "Shred" if tags.has("shredder") else "Place"
		if n == carry.copies() and carry.confirm_all:
			return {"primary": "Confirm: %s ALL %s %s %s" % [verb.to_lower(), Carry.describe(carry.stack, n), "in" if verb == "Place" else "with", label()]}
		return {"primary": "%s %s %s %s" % [verb, Carry.describe(carry.stack, n), "in" if verb == "Place" else "with", label()], "info": "Wheel: how many copies"}
	if not here.is_empty():
		if carry.can_take(here.back()):
			return {"primary": "Take %s from %s" % [Carry.describe(here.back()), label()]}
		return {"info": "Your hands are full"}
	return {"info": "%s (empty)" % label()}


func primary(ctx: Dictionary) -> void:
	var carry: Carry = ctx.carry
	if carry.holding() and accepts:
		var n := carry.place_n
		if n == carry.copies() and not carry.confirm_all:
			carry.confirm_all = true          # placing (or shredding) everything needs a second press
			carry.changed.emit()
			return
		Shift.perform({"verb": "place", "args": {"to": String(object_id), "n": n}})
	elif not contents().is_empty():
		Shift.perform({"verb": "take", "args": {"from": String(object_id)}})


func wheel(ctx: Dictionary, dir: int) -> void:
	(ctx.carry as Carry).adjust(dir)


func _refresh_look() -> void:
	if _count_label == null or not is_instance_valid(_count_label):
		return
	var n := total()
	_count_label.text = "" if n == 0 else str(n)
	_paper.visible = n > 0
	_paper.scale.y = clampf(float(n), 1.0, 30.0)
