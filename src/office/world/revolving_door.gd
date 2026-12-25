class_name RevolvingDoor
extends Interactable
## H2: the revolving door in the reception wall. Using it is the action `leave`. Locked, it answers with the building's reason
## (the HUD line). When every earlier requirement holds, it turns, and the sequence `seq.revolving_turn` gives you back to
## reception. The wings turn for the sequence's first moments (presentation only: the state change is the action's).

var _wings: Node3D
var _spin := 0.0


func _build() -> void:
	set_aim_box(Vector3(1.9, 2.3, 0.9), Vector3(0, 1.15, 0))
	if Engine.is_editor_hint():
		return
	_wings = Node3D.new()
	_wings.position = Vector3(0, 1.1, 0)
	add_child(_wings)
	for i in 4:
		var wing := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.04, 2.1, 0.8)
		wing.mesh = bm
		wing.material_override = PlaceholderArt.material("concrete")
		wing.position = Vector3(0, 0, 0.4)
		var pivot := Node3D.new()
		pivot.rotation.y = i * PI * 0.5
		pivot.add_child(wing)
		_wings.add_child(pivot)
	var sign3 := Label3D.new()
	sign3.text = "EXIT"
	sign3.position = Vector3(0, 2.3, 0.45)
	sign3.pixel_size = 0.004
	sign3.outline_size = 6
	sign3.modulate = Color(0.55, 1.0, 0.65)
	add_child(sign3)
	Shift.cue.connect(func(kind: String, args: Dictionary) -> void:
		if kind == "sequence" and String(args.get("sequence", "")) == "seq.revolving_turn":
			_spin = 2.4)


func aim_size() -> Vector3:
	return Vector3(1.9, 2.3, 0.9)


func prompt(_ctx: Dictionary) -> Dictionary:
	return {"primary": "Leave the building", "info": "Revolving door"}


func primary(ctx: Dictionary) -> void:
	var p: OfficePlayer = ctx.get("player", null)
	if p:
		p.hands.reach(global_position, "push")
	Shift.perform({"verb": "leave", "args": {"door": String(object_id)}})


func _process(dt: float) -> void:
	if _spin > 0.0 and _wings:
		_spin -= dt
		_wings.rotation.y += dt * 2.4
