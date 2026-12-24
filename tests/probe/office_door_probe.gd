extends Node
## Probe (not a suite): where does each greybox door leaf end up when open? Prints the leaf centre and which room holds it.
func _ready() -> void:
	Game.is_test = true
	var w: OfficeWorld = (load("res://scenes/office/greybox/office_greybox.tscn") as PackedScene).instantiate()
	add_child(w)
	await get_tree().physics_frame
	for id in ["obj.door_204", "obj.door_copy", "obj.door_archive", "obj.door_307"]:
		var d := (w.node(StringName(id)) as DoorHandle).door
		d.open()
	for i in 120:
		await get_tree().physics_frame
	for id in ["obj.door_204", "obj.door_copy", "obj.door_archive", "obj.door_307"]:
		var d := (w.node(StringName(id)) as DoorHandle).door
		var p := d.leaf.global_position
		var inside := "?"
		for r: Room in w.rooms.values():
			if r.contains(p):
				inside = String(r.room_id)
		print("DOOR %s leaf %s in %s (room_b %s)" % [id, p.snapped(Vector3.ONE * 0.01), inside, d.room_b])
	get_tree().quit()
