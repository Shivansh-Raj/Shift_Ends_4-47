class_name LevelBuilder
extends RefCounted
## Tiny helpers for building greybox geometry in code (placeholder levels).
## Surfaces use PlaceholderArt materials; wall-run surfaces get physics layer 2.

static func box(parent: Node3D, center: Vector3, size: Vector3, kind: String, wallrun := false, basis := Basis.IDENTITY, collide := true) -> Node3D:
	var node: Node3D
	if collide:
		var body := StaticBody3D.new()
		body.collision_layer = PlayerController.LAYER_WORLD | (PlayerController.LAYER_WALLRUN if wallrun else 0)
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		body.add_child(cs)
		node = body
	else:
		node = Node3D.new()
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = PlaceholderArt.material(kind)
	node.add_child(mi)
	node.transform = Transform3D(basis, center)
	parent.add_child(node)
	return node


## Slab whose TOP face spans x0..x1, z0..z1 at height top_y, with bright edge trim.
static func slab(parent: Node3D, x0: float, x1: float, z0: float, z1: float, top_y: float, kind := "concrete", thickness := 1.0, trim := true) -> void:
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	var sx := absf(x1 - x0)
	var sz := absf(z1 - z0)
	box(parent, Vector3(cx, top_y - thickness * 0.5, cz), Vector3(sx, thickness, sz), kind)
	if trim:
		edge_trim(parent, Vector3(cx, top_y, cz), sx, sz)


## Bright emissive lines along the top perimeter (ledge readability).
static func edge_trim(parent: Node3D, center_top: Vector3, sx: float, sz: float, w := 0.14) -> void:
	var y := center_top.y + 0.025
	box(parent, Vector3(center_top.x, y, center_top.z - sz * 0.5 + w * 0.5), Vector3(sx, 0.05, w), "trim", false, Basis.IDENTITY, false)
	box(parent, Vector3(center_top.x, y, center_top.z + sz * 0.5 - w * 0.5), Vector3(sx, 0.05, w), "trim", false, Basis.IDENTITY, false)
	box(parent, Vector3(center_top.x - sx * 0.5 + w * 0.5, y, center_top.z), Vector3(w, 0.05, sz), "trim", false, Basis.IDENTITY, false)
	box(parent, Vector3(center_top.x + sx * 0.5 - w * 0.5, y, center_top.z), Vector3(w, 0.05, sz), "trim", false, Basis.IDENTITY, false)


## Ramp whose top surface runs from point `a` to point `b` (centre line).
static func ramp(parent: Node3D, a: Vector3, b: Vector3, width: float, kind := "concrete", thickness := 1.0) -> void:
	var dir := (b - a).normalized()
	var bs := Basis.looking_at(dir, Vector3.UP)
	var mid := (a + b) * 0.5 - bs.y * thickness * 0.5
	box(parent, mid, Vector3(width, thickness, a.distance_to(b)), kind, false, bs)


static func sign3d(parent: Node3D, text: String, pos: Vector3, yaw_deg := 0.0, size := 0.02, color := Color(1.0, 0.9, 0.5)) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = 96
	l.pixel_size = size
	l.modulate = color
	l.outline_size = 0
	l.shaded = false
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	l.position = pos
	l.rotation_degrees.y = yaw_deg
	parent.add_child(l)
	return l


static func omni(parent: Node3D, pos: Vector3, color: Color, energy: float, light_range: float, shadow := false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = light_range
	l.omni_attenuation = 1.2
	l.shadow_enabled = shadow
	parent.add_child(l)
	return l
