class_name CastHead
extends RefCounted
## 2026-12-26 (runner aligned with THE SHIFT): the runner's people wear the office cast's faces. A cast member's head
## (assets/models/attendees.glb, head_<who>, modelled for the seated attendee rig) is re-baked into the Queue Jumper rig's
## rest space and skinned rigidly to its `head` bone, so it rides every runner clip, and the character shader's wounds,
## cuts and crumple (which read the rest position from the vertex colour) land on it exactly as on the body.
## Static eyes and lids (the runner's people do not blink). Built once per cast member and shared.

const GLB := "res://assets/models/attendees.glb"
const KIND_CAST := {                          ## who each runner kind may be (a glance still tells the kinds apart by role)
	"jumper": ["manager", "tired", "silent", "familiar"],     # the queue: Varga, Okonjo, the silent one, 0446
	"whistle": ["smiling"],                                   # Pell from HR blows the whistle
	"crawler": ["unidentified"],                              # the one nobody can place, on the ceiling
}
const SINK := 0.04                            ## the cast head sits this much lower than its bone (no gap above the collar)
static var _cache := {}                       ## who -> [ArrayMesh, Skin]


## The cast head for `who`, as a MeshInstance3D ready to sit next to the body's other parts (same skeleton).
static func make(who: String, skel: Skeleton3D) -> MeshInstance3D:
	var built: Array = _build(who, skel)
	if built.is_empty():
		return null
	var mi := MeshInstance3D.new()
	mi.name = "head_cast"
	mi.mesh = built[0]
	mi.skin = built[1]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 1.0
	if RenderingServer.get_rendering_device() != null:
		mi.material_override = ArtLib.mat("face_" + who, 1.0)
	mi.set_instance_shader_parameter("rim", 1.3)
	return mi


static func _build(who: String, skel: Skeleton3D) -> Array:
	if _cache.has(who):
		return _cache[who]
	var inst: Node = (load(GLB) as PackedScene).instantiate()
	var node := inst.find_child("att_" + who, true, false)
	var src: MeshInstance3D = node.find_child("head_" + who, true, false) as MeshInstance3D if node else null
	var ask: Skeleton3D = null
	if node:
		var sks := node.find_children("*", "Skeleton3D", true, false)
		ask = sks[0] if not sks.is_empty() else null
	if src == null or ask == null:
		push_error("CastHead: no head_%s in %s" % [who, GLB])
		inst.free()
		_cache[who] = []
		return []
	var jh := skel.find_bone("head")
	# the cast stand side by side in the file (each att_<who> node is offset), and the head's vertices carry that offset
	var at := Transform3D.IDENTITY
	var up: Node = src.get_parent()
	while up != null and up != inst:
		if up is Node3D:
			at = (up as Node3D).transform * at
		up = up.get_parent()
	# (the skeleton's rest is at the member's own origin; only the vertices carry the file offset, so take it off them)
	var a_head: Transform3D = ask.get_bone_global_rest(ask.find_bone("head"))
	var into: Transform3D = Transform3D(Basis(), Vector3(0, -SINK, 0)) * skel.get_bone_global_rest(jh) * a_head.affine_inverse() * at.affine_inverse()
	var am := ArrayMesh.new()
	for si in src.mesh.get_surface_count():
		var a: Array = src.mesh.surface_get_arrays(si)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var nrm: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var col := PackedColorArray()
		col.resize(v.size())
		var bones := PackedInt32Array()
		bones.resize(v.size() * 4)
		var w := PackedFloat32Array()
		w.resize(v.size() * 4)
		for i in v.size():
			var p := into * v[i]
			v[i] = p
			if nrm.size() == v.size():
				nrm[i] = (into.basis * nrm[i]).normalized()
			col[i] = Color((p.x + 1.0) * 0.5, (p.y + 0.2) / 2.4, (p.z + 1.0) * 0.5)   # the shader's rest-position encoding
			w[i * 4] = 1.0                    # one bind (the head), weight 1: bones stay 0
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = nrm
		a[Mesh.ARRAY_COLOR] = col
		a[Mesh.ARRAY_BONES] = bones
		a[Mesh.ARRAY_WEIGHTS] = w
		# (the two rigs' head rests have the same orientation, so the tangents stay valid as they are)
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var skin := Skin.new()
	skin.add_named_bind("head", skel.get_bone_global_rest(jh).affine_inverse())
	inst.free()
	_cache[who] = [am, skin]
	return _cache[who]

