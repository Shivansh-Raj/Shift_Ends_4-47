@tool
class_name Door
extends Node3D
## A door between two rooms (docs/office/PLAN.md 3.5). The leaf is an AnimatableBody3D on the world layer, so a closed door
## really blocks you and an opening one pushes you aside instead of trapping you. Its DoorHandle (an Interactable riding on
## the leaf) is what you aim at. Placed in a wall opening of the same width (RoomShell "door" openings).
## Local frame: the doorway spans local x (-width/2 .. +width/2), hinge on -x, the leaf swings toward +z by default.
## Locks: Phase 1 is a plain flag with a reason the player can read. Phase 4 asks the policy engine (access rules,
## "ACCESS SUSPENDED: POL-0131").

signal opened
signal closed

@export var object_id: StringName
@export var room_a: StringName
@export var room_b: StringName
@export var width := 1.1
@export var height := 2.2
@export var swing := 1.0           ## +1 swings toward local +z, -1 toward -z
@export var locked := false
@export var locked_reason := "Locked"
@export var start_open := false

const OPEN_DEG := 95.0
const SPEED_DEG := 240.0

var is_open := false
var hinge: Node3D
var leaf: AnimatableBody3D
var handle: DoorHandle
var _angle := 0.0


func _ready() -> void:
	hinge = Node3D.new()
	hinge.name = "Hinge"
	hinge.position = Vector3(-width * 0.5, 0, 0)
	add_child(hinge)
	leaf = AnimatableBody3D.new()
	leaf.name = "Leaf"
	leaf.collision_layer = OfficePlayer.LAYER_WORLD
	leaf.collision_mask = 0
	leaf.sync_to_physics = false   # the leaf turns with its hinge (a parent); with sync on, its collision stayed shut (test caught it)
	leaf.position = Vector3(width * 0.5, 0, 0)
	hinge.add_child(leaf)
	var size := Vector3(width - 0.04, height - 0.02, 0.05)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = Vector3(0, height * 0.5, 0)
	leaf.add_child(cs)
	if Engine.is_editor_hint():
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.position = cs.position
		leaf.add_child(mi)
	else:
		# the modelled leaf (lever on the free edge, kick plates, hinges on the hinge edge) and a frame round the opening;
		# both are built for 1.1 x 2.2 and scaled to this door. The collision box and the handle's aim box are unchanged.
		var k := Vector3(width / 1.1, height / 2.2, 1.0)
		OfficeProps.put(leaf, "DoorLeaf").scale = k
		OfficeProps.put(self, "DoorFrame").scale = k
	handle = DoorHandle.new()
	handle.name = "Handle"
	handle.door = self
	handle.object_id = object_id
	handle.tags = PackedStringArray(["door"])
	leaf.add_child(handle)
	handle.position = Vector3(0, 1.05, 0)
	if start_open:
		is_open = true
		_angle = OPEN_DEG
		_apply_angle()


func open() -> bool:
	if locked or is_open:
		return false
	is_open = true
	opened.emit()
	return true


func close() -> bool:
	if not is_open:
		return false
	is_open = false
	closed.emit()
	return true


func toggle() -> bool:
	return close() if is_open else open()


func is_moving() -> bool:
	return not is_equal_approx(_angle, OPEN_DEG if is_open else 0.0)


func _physics_process(dt: float) -> void:
	if Engine.is_editor_hint():
		return
	var target := OPEN_DEG if is_open else 0.0
	if is_equal_approx(_angle, target):
		return
	_angle = move_toward(_angle, target, SPEED_DEG * dt)
	_apply_angle()


func _apply_angle() -> void:
	hinge.rotation.y = -deg_to_rad(_angle) * swing
