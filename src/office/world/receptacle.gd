@tool
class_name Receptacle
extends Interactable
## Anywhere paper may be put down (docs/office/PLAN.md 3.5, design_refinement A16): trays, tables, archive trays, seats,
## the shredder. Paper is never dropped anywhere else, so every copy always has exactly one valid place.
##   serves_room  the LOGICAL destination this receptacle delivers to. The table inside Room 204 AND the external tray in
##                the corridor both serve room.conf_204: the task engine counts both, the policy engine judges the method.
##   tags         e.g. external_tray, inside_table, archive_tray (policies match these)
## Contents: a list of stacks; identical stacks (doc, version, job ref) merge. Phase 3 moves contents into WorldState.

@export var serves_room: StringName
@export var capacity := 99
@export var size := Vector3(0.42, 0.1, 0.32):
	set(v):
		size = v
		if is_inside_tree():
			_build()

var contents: Array[Dictionary] = []
var _count_label: Label3D
var _paper: MeshInstance3D


func aim_size() -> Vector3:
	return size + Vector3(0.0, 0.2, 0.0)


func _build() -> void:
	for c in get_children():
		if c.has_meta("look"):
			c.queue_free()
	set_aim_box(aim_size(), Vector3(0, 0.1, 0))
	var tray := make_box(size, Vector3.ZERO, "concrete")
	tray.set_meta("look", true)
	var name_l := make_label(label(), Vector3(0, size.y * 0.5 + 0.05, size.z * 0.5 + 0.01), 0.0028)
	name_l.set_meta("look", true)
	_count_label = make_label("", Vector3(0, size.y * 0.5 + 0.18, 0), 0.0026, Color(1.0, 0.95, 0.7))
	_count_label.set_meta("look", true)
	_count_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_paper = make_box(Vector3(size.x * 0.7, 0.01, size.z * 0.7), Vector3(0, size.y * 0.5, 0), "ceiling")
	_paper.set_meta("look", true)
	_refresh_look()


func total() -> int:
	var n := 0
	for s in contents:
		n += int(s.copies)
	return n


## Copies here matching doc (and version / job ref when given).
func count_of(doc: String, version := "", job_ref := "") -> int:
	var n := 0
	for s in contents:
		if s.doc == doc and (version == "" or str(s.version) == version) and (job_ref == "" or s.get("job_ref", "") == job_ref):
			n += int(s.copies)
	return n


func put(s: Dictionary) -> bool:
	if int(s.get("copies", 0)) <= 0 or total() + int(s.copies) > capacity:
		return false
	for c in contents:
		if Carry.identity(c) == Carry.identity(s):
			c.copies = int(c.copies) + int(s.copies)
			_refresh_look()
			return true
	contents.append(s.duplicate())
	_refresh_look()
	return true


## Take the most recently placed stack (whole).
func take_top() -> Dictionary:
	if contents.is_empty():
		return {}
	var s: Dictionary = contents.pop_back()
	_refresh_look()
	return s


func prompt(ctx: Dictionary) -> Dictionary:
	var carry: Carry = ctx.carry
	if carry.holding():
		var n := carry.place_n
		if total() + n > capacity:
			return {"info": "%s is full" % label()}
		if n == carry.copies() and carry.confirm_all:
			return {"primary": "Confirm: place ALL %s in %s" % [Carry.describe(carry.stack, n), label()]}
		return {"primary": "Place %s in %s" % [Carry.describe(carry.stack, n), label()], "info": "Wheel: how many copies"}
	if not contents.is_empty():
		return {"primary": "Take %s from %s" % [Carry.describe(contents.back()), label()]}
	return {"info": "%s (empty)" % label()}


func primary(ctx: Dictionary) -> void:
	var carry: Carry = ctx.carry
	if carry.holding():
		var n := carry.place_n
		if total() + n > capacity:
			return
		if n == carry.copies() and not carry.confirm_all:
			carry.confirm_all = true          # placing everything needs a second press
			carry.changed.emit()
			return
		put(carry.split(n))
	elif not contents.is_empty() and carry.can_take(contents.back()):
		carry.take(take_top())


func wheel(ctx: Dictionary, dir: int) -> void:
	(ctx.carry as Carry).adjust(dir)


func _refresh_look() -> void:
	if _count_label == null:
		return
	var n := total()
	_count_label.text = "" if n == 0 else str(n)
	_paper.visible = n > 0
	_paper.scale.y = clampf(float(n), 1.0, 30.0)
