@tool
class_name Interactable
extends Area3D
## Base for everything the employee can use (docs/office/PLAN.md 3.1). An Area3D on physics layer 32 ("interact"),
## found by the Interactor's ray. Subclasses build their own shape and look in _build() (also in the editor, so rooms can be
## laid out visually) and answer the verb API below.
##   object_id  stable id (prefix rules in docs/office/conventions.md); content refers to objects by it
##   tags       what kind of thing it is (content and policies match tags, never node names)
##   room_id    filled in by the Room that contains it
## prompt(ctx) returns the verbs on offer right now: {"primary": "...", "secondary": "...", "hold": "...", "info": "..."}
## (only the keys that apply; {} = nothing to do). ctx = {"player": OfficePlayer, "carry": Carry}.
## From Phase 2 the verbs build Actions and go through Shift.perform(); in Phase 1 they act locally.

const LAYER_INTERACT := 32
const MIN_SIZE := 0.25          ## no interactable shape smaller than this on any axis (instead of a fuzzy aim fallback)

@export var object_id: StringName
@export var tags: PackedStringArray = []
@export var display_name := ""

var room_id: StringName
var enabled := true
var _shape: CollisionShape3D


func _ready() -> void:
	collision_layer = LAYER_INTERACT
	collision_mask = 0
	monitoring = false
	monitorable = true
	_build()
	if not Engine.is_editor_hint():
		var w := OfficeWorld.of(self)
		if w:
			w.register(self)


## Subclasses: shape + visuals. Default: a box from `aim_size()`.
func _build() -> void:
	set_aim_box(aim_size())


func aim_size() -> Vector3:
	return Vector3(0.4, 0.4, 0.4)


func set_aim_box(size: Vector3, center := Vector3.ZERO) -> void:
	if _shape == null:
		_shape = CollisionShape3D.new()
		add_child(_shape)
	var b := BoxShape3D.new()
	b.size = Vector3(maxf(size.x, MIN_SIZE), maxf(size.y, MIN_SIZE), maxf(size.z, MIN_SIZE))
	_shape.shape = b
	_shape.position = center


func label() -> String:
	return display_name if display_name != "" else String(object_id)


# --- verbs (override) -----------------------------------------------------------------------------------------------

func prompt(_ctx: Dictionary) -> Dictionary:
	return {}


func primary(_ctx: Dictionary) -> void:
	pass


func secondary(_ctx: Dictionary) -> void:
	pass


func hold(_ctx: Dictionary) -> void:
	pass


func wheel(_ctx: Dictionary, _dir: int) -> void:
	pass


## Re-read state after it changed elsewhere (Phase 2+: Shift signals; load).
func refresh() -> void:
	pass


# --- small look helpers for the greybox ---------------------------------------------------------------------------

func make_box(size: Vector3, center: Vector3, kind: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.material_override = PlaceholderArt.material(kind)
	mi.position = center
	add_child(mi)
	return mi


func make_label(text: String, pos: Vector3, px := 0.004, col := Color(0.95, 0.92, 0.8)) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.pixel_size = px
	l.modulate = col
	l.outline_size = 4
	l.position = pos
	add_child(l)
	return l
