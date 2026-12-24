class_name OfficeProps
extends RefCounted
## The playable office's furniture and equipment (tools/art/build_office_props.py -> assets/models/office_props.glb, one
## PBR atlas from tools/art/make_office_textures.py), drawn with the same character shader as every other 3D thing, so
## the ink and halftone pass treats them alike. office.glb (the comic's kit) is untouched: the prologue keeps its look.
## Visual only: collision, aim boxes and ids stay with the gameplay nodes that place these.

const GLB := "res://assets/models/office_props.glb"
static var _pieces := {}


static func mesh(piece: String) -> Mesh:
	if _pieces.is_empty():
		var n: Node = (load(GLB) as PackedScene).instantiate()
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			_pieces[String(mi.name)] = mi.mesh
		n.free()
	if not _pieces.has(piece):
		push_error("OfficeProps: no piece '%s'" % piece)
	return _pieces.get(piece, null)


static func has(piece: String) -> bool:
	mesh("WorkDesk")
	return _pieces.has(piece)


## A piece as a MeshInstance3D under `parent`.
static func put(parent: Node3D, piece: String, pos := Vector3.ZERO, yaw := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = piece
	mi.mesh = mesh(piece)
	if RenderingServer.get_rendering_device() != null:
		mi.material_override = ArtLib.mat("office_props")
		mi.set_instance_shader_parameter("rim", 0.0)
	parent.add_child(mi)
	mi.position = pos
	mi.rotation.y = yaw
	return mi
