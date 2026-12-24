@tool
class_name RoomShell
extends Node3D
## Generates a room's floor, ceiling and walls from a few numbers, in the editor and at runtime (docs/office/ADR-000 9):
## rooms stay text-authorable by a coding agent AND visible/nudgeable in the Godot editor. The generated pieces are not
## saved into the .tscn (no owner); they are rebuilt from the exports every time.
##   size      interior size (x, height, z); the node's origin is the centre of the floor
##   walls     which walls THIS room owns: "n" (-z), "s" (+z), "e" (+x), "w" (-x). A wall shared with a neighbour is owned by
##             exactly one of the two rooms (no doubled, z-fighting walls).
##   openings  "side:kind:offset:width:height[:sill]"   kind = open | door | glass
##             offset = centre of the opening along the wall, from the wall's centre (+x for n/s walls, +z for e/w walls)
##             open/door leave a hole (a Door scene fills a door hole); glass fills the hole with a pane you can see through
##             but not walk or reach through; sill = wall below a glass pane (a window).

@export var size := Vector3(8.0, 3.0, 8.0):
	set(v):
		size = v
		_queue_rebuild()
@export var walls: PackedStringArray = ["n", "s", "e", "w"]:
	set(v):
		walls = v
		_queue_rebuild()
@export var openings: PackedStringArray = []:
	set(v):
		openings = v
		_queue_rebuild()
@export var thickness := 0.12
@export var floor_kind := "carpet"
@export var wall_kind := "wall"
@export var ceiling_kind := "ceiling"

const GLASS_COLOR := Color(0.55, 0.75, 0.78, 0.16)

var _pending := false
static var _glass_mat: StandardMaterial3D


func _ready() -> void:
	rebuild()


func _queue_rebuild() -> void:
	if not is_inside_tree() or _pending:
		return
	_pending = true
	rebuild.call_deferred()


## Parsed openings for one side: [{kind, offset, width, height, sill}], sorted by offset. Bad specs are skipped with an error.
func openings_on(side: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for spec in openings:
		var p := spec.split(":")
		if p.size() < 5 or p[0] != side:
			if p.size() < 5:
				push_error("RoomShell %s: bad opening '%s'" % [name, spec])
			continue
		out.append({"kind": p[1], "offset": float(p[2]), "width": float(p[3]), "height": float(p[4]),
			"sill": float(p[5]) if p.size() > 5 else 0.0})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.offset < b.offset)
	return out


func rebuild() -> void:
	_pending = false
	for c in get_children():
		if c.has_meta("generated"):
			remove_child(c)
			c.queue_free()
	var h := size.y
	_piece(Vector3(0, -0.05, 0), Vector3(size.x, 0.1, size.z), floor_kind)
	_piece(Vector3(0, h + 0.05, 0), Vector3(size.x, 0.1, size.z), ceiling_kind)
	for side in walls:
		_wall(side)


func _wall(side: String) -> void:
	var along_x := side == "n" or side == "s"
	var length := size.x if along_x else size.z
	var plane := (-size.z * 0.5 if side == "n" else size.z * 0.5) if along_x else (size.x * 0.5 if side == "e" else -size.x * 0.5)
	var h := size.y
	var cursor := -length * 0.5
	for o in openings_on(side):
		var a := float(o.offset) - float(o.width) * 0.5
		var b := float(o.offset) + float(o.width) * 0.5
		_segment(along_x, plane, cursor, a, 0.0, h)                       # solid wall up to the opening
		_segment(along_x, plane, a, b, minf(float(o.height), h), h)       # lintel above it
		if o.kind == "glass":
			if float(o.sill) > 0.0:
				_segment(along_x, plane, a, b, 0.0, float(o.sill))       # wall below a window
			_glass(along_x, plane, a, b, float(o.sill), minf(float(o.height), h))
		cursor = b
	_segment(along_x, plane, cursor, length * 0.5, 0.0, h)


func _segment(along_x: bool, plane: float, a: float, b: float, y0: float, y1: float) -> void:
	if b - a < 0.01 or y1 - y0 < 0.01:
		return
	var mid := (a + b) * 0.5
	var c := Vector3(mid, (y0 + y1) * 0.5, plane) if along_x else Vector3(plane, (y0 + y1) * 0.5, mid)
	var s := Vector3(b - a, y1 - y0, thickness) if along_x else Vector3(thickness, y1 - y0, b - a)
	_piece(c, s, wall_kind)


func _glass(along_x: bool, plane: float, a: float, b: float, y0: float, y1: float) -> void:
	var mid := (a + b) * 0.5
	var c := Vector3(mid, (y0 + y1) * 0.5, plane) if along_x else Vector3(plane, (y0 + y1) * 0.5, mid)
	var s := Vector3(b - a, y1 - y0, 0.03) if along_x else Vector3(0.03, y1 - y0, b - a)
	var body := _piece(c, s, "")
	body.set_meta("glass", true)
	if _glass_mat == null:
		_glass_mat = StandardMaterial3D.new()
		_glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass_mat.albedo_color = GLASS_COLOR
		_glass_mat.roughness = 0.1
		_glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	(body.get_child(1) as MeshInstance3D).material_override = _glass_mat


func _piece(center: Vector3, s: Vector3, kind: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.set_meta("generated", true)
	body.collision_layer = 1        # world (OfficePlayer.LAYER_WORLD; a literal so the editor needs no other script)
	body.collision_mask = 0
	body.position = center
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = s
	cs.shape = bs
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = s
	mi.mesh = bm
	if kind != "":
		mi.material_override = PlaceholderArt.material(kind)
	body.add_child(mi)
	add_child(body)
	return body
