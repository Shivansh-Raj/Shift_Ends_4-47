class_name OfficeKit
extends RefCounted
## The office's 3D pieces (docs/office/PLAN.md Phase 7 "OfficeKit", started in Phase 5 for the desk station): meshes from
## assets/models/office.glb (+ props.glb), with the SAME neutral grey materials the comic's office set uses
## (OfficeSet.grey), so the playable desk and the prologue's desk are one object and the comic can cut straight into it.
## Read-only use of the story code: nothing in OfficeSet changes.

const KIT := "res://assets/models/office.glb"
const PROPS := "res://assets/models/props.glb"
static var _pieces := {}


static func mesh(piece: String) -> Mesh:
	if _pieces.is_empty():
		for path in [KIT, PROPS]:
			var n: Node = (load(path) as PackedScene).instantiate()
			for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
				_pieces[String(mi.name)] = mi.mesh
			n.free()
	return _pieces.get(piece, null)


## A kit piece as a MeshInstance3D under `parent` (comic-grey material, no warm rim: nothing in the office has one).
static func put(parent: Node3D, piece: String, pos: Vector3, yaw := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = piece
	mi.mesh = mesh(piece)
	if RenderingServer.get_rendering_device() != null:
		mi.material_override = OfficeSet.grey("props")
		mi.set_instance_shader_parameter("rim", 0.0)
	parent.add_child(mi)
	mi.position = pos
	mi.rotation.y = yaw
	return mi
