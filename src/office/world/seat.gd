@tool
class_name Seat
extends Interactable
## A chair you can sit in (docs/office/PLAN.md 3.1, design_refinement 5.1). The Seat's origin is where the body is while
## seated (on the floor under the seat), facing its local -Z. Standing up puts you STAND_BACK metres behind it.
## The chair you see (`chair`) rolls back when you stand and in when you sit (0.5 s, the same ease as the body).
## Tags: "assigned" = your desk chair (seat.desk_0447 in narrative.json): sitting back down there after being away is the
## return beat (Shift counts desk.returns).

const STAND_BACK := 0.62
const ROLL := 0.28

@export var chair_path: NodePath

var chair: Node3D
var _chair_rest := Transform3D.IDENTITY
var _tw: Tween


func aim_size() -> Vector3:
	return Vector3(0.6, 0.9, 0.6)


func _build() -> void:
	set_aim_box(aim_size(), Vector3(0, 0.45, 0))


func _ready() -> void:
	super._ready()
	chair = get_node_or_null(chair_path) as Node3D
	if chair:
		_chair_rest = chair.transform
		chair.transform = _rolled(1.0)


func sit_position() -> Vector3:
	return global_position


func stand_position() -> Vector3:
	return global_transform * Vector3(0, 0, STAND_BACK)


## The chair rolls in (on) or back out (off).
func occupied(on: bool, instant := false) -> void:
	if _shape:
		_shape.set_deferred("disabled", on)     # the chair you sit in is not in the way of what is on the desk
	if chair == null:
		return
	if _tw:
		_tw.kill()
	var to := _rolled(0.0 if on else 1.0)
	if instant:
		chair.transform = to
		return
	_tw = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tw.tween_property(chair, "transform", to, OfficePlayer.SIT_T)


## 0 = tucked in at the desk, 1 = pushed back and turned a little (someone just got up).
func _rolled(k: float) -> Transform3D:
	var t := _chair_rest
	t.origin += _chair_rest.basis.z * ROLL * k
	return t.rotated_local(Vector3.UP, deg_to_rad(14.0) * k)


func prompt(ctx: Dictionary) -> Dictionary:
	var p: OfficePlayer = ctx.player
	if p.seat != null:
		return {}
	return {"primary": "Sit down"}


func primary(ctx: Dictionary) -> void:
	(ctx.player as OfficePlayer).sit_at(self)
