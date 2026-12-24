@tool
class_name GreyBlock
extends StaticBody3D
## Greybox furniture: a solid box with an optional sign (desks, printers, counters, shelves, vending machines). Phase 7
## replaces these with office-kit props (OfficeKit, from office.glb); content never refers to them, so swapping is free.

@export var size := Vector3(1.0, 1.0, 1.0):
	set(v):
		size = v
		if is_inside_tree():
			_build()
@export var kind := "concrete"
@export_multiline var sign_text := ""
@export var collide := true


func _ready() -> void:
	_build()


func _build() -> void:
	for c in get_children():
		if c.has_meta("generated"):
			remove_child(c)
			c.queue_free()
	collision_layer = 1 if collide else 0
	collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.set_meta("generated", true)
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.disabled = not collide
	add_child(cs)
	var mi := MeshInstance3D.new()
	mi.set_meta("generated", true)
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = PlaceholderArt.material(kind)
	add_child(mi)
	if sign_text != "":
		var l := Label3D.new()
		l.set_meta("generated", true)
		l.text = sign_text
		l.pixel_size = 0.006
		l.outline_size = 5
		l.modulate = Color(0.97, 0.93, 0.8)
		l.position = Vector3(0, size.y * 0.5 + 0.18, size.z * 0.5 + 0.01)
		add_child(l)
