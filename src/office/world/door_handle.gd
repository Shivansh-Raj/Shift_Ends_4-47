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


## Opening is an ACTION (Phase 4): a policy may lock the door (enforce "lock": "ACCESS SUSPENDED: POL-..."), and then it
## stays shut and the HUD says why. Closing is never judged. Without a running shift (tests of movement only), the door
## simply opens.
func primary(_ctx: Dictionary) -> void:
	if door == null:
		return
	if door.is_open:
		door.close()
		return
	if door.locked:
		return
	if Shift.active:
		var here := String(Shift.ws.d.player.room)
		var into := String(door.room_b) if here != String(door.room_b) else String(door.room_a)
		var v: Dictionary = Shift.perform({"verb": "open", "args": {"door": String(door.object_id), "room": into}})
		if not v.allowed:
			return
	door.open()
