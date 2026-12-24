@tool
class_name DoorHandle
extends Interactable
## The aimable part of a Door: rides on the leaf (so an open door is aimed at where the leaf is, not at the empty doorway)
## and forwards the verbs. Carries the door's object_id, so content and the registry see one object.

var door: Door


func aim_size() -> Vector3:
	return Vector3((door.width if door else 1.0) - 0.1, 1.9, 0.3)


func _build() -> void:
	set_aim_box(aim_size(), Vector3(0, -0.05, 0))


func prompt(_ctx: Dictionary) -> Dictionary:
	if door == null:
		return {}
	if door.locked and not door.is_open:
		return {"info": door.locked_reason}
	return {"primary": "Close" if door.is_open else "Open"}


func primary(_ctx: Dictionary) -> void:
	if door:
		door.toggle()
