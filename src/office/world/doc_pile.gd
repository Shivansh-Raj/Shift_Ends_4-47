@tool
class_name DocPile
extends Interactable
## A stack of paper lying somewhere (docs/office/PLAN.md 3.1). In Phase 1 it stands in for a printer's output so carrying
## can be built and tested; from Phase 3 printers produce stacks into their output Receptacle and piles only exist for
## scripted spawns. Picking it up takes the whole stack (or merges it into an identical one in your hands).

@export var doc: StringName = &"doc.q4_report"
@export var title := "Q4 Report"
@export var version := "3"
@export var copies := 5
@export var job_ref := ""


func aim_size() -> Vector3:
	return Vector3(0.3, 0.25, 0.4)


func _build() -> void:
	set_aim_box(aim_size(), Vector3(0, 0.1, 0))
	make_box(Vector3(0.21, 0.004 * maxi(copies, 1), 0.297), Vector3(0, 0.002 * maxi(copies, 1), 0), "ceiling")


func as_stack() -> Dictionary:
	return {"doc": String(doc), "title": title, "version": version, "copies": copies, "job_ref": job_ref}


func prompt(ctx: Dictionary) -> Dictionary:
	if copies <= 0:
		return {}
	if not (ctx.carry as Carry).can_take(as_stack()):
		return {"info": "Your hands are full"}
	return {"primary": "Pick up %s" % Carry.describe(as_stack())}


func primary(ctx: Dictionary) -> void:
	if copies > 0 and (ctx.carry as Carry).take(as_stack()):
		copies = 0
		enabled = false
		visible = false
