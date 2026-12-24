class_name Interactor
extends Node3D
## Finds what the employee is looking at and routes the verbs to it (docs/office/PLAN.md 3.1).
## One ray from the camera, REACH metres, against the world (layer 1) AND interactables (layer 32): the first thing hit
## wins, so walls and glass panes hide whatever is behind them. Interactables keep a minimum size (Interactable.MIN_SIZE)
## instead of a fuzzy sphere fallback: simpler, and testable.
## Verbs: interact = primary (tap) / hold (hold it HOLD_T s, if the target offers a hold verb) · secondary · mouse wheel.
## A target that offers no hold verb gets its primary on PRESS (snappier); one that does gets it on RELEASE.

signal target_changed(target: Interactable)

const REACH := 2.0
const HOLD_T := 0.45
const LAYER_INTERACT := 32

var player: OfficePlayer
var target: Interactable
var ray: RayCast3D
var _pressing := false
var _press_frame := 0     ## physics frame of the press (frames, not wall time: deterministic under --fixed-fps)
var _hold_fired := false


func _ready() -> void:
	ray = RayCast3D.new()
	ray.target_position = Vector3(0, 0, -REACH)
	ray.collision_mask = OfficePlayer.LAYER_WORLD | LAYER_INTERACT
	ray.collide_with_areas = true
	ray.collide_with_bodies = true
	ray.add_exception(player)
	add_child(ray)


## Phone up: the wheel scrolls it, R changes tab, E photographs the notice in view or checks the selected photo.
func _phone_input() -> void:
	for a: Array in [["count_up", 1], ["count_down", -1]]:
		if InputRouter.buffered(a[0], 0.1):
			InputRouter.consume(a[0])
			player.phone.wheel(a[1])
	if InputRouter.buffered("secondary", 0.1):
		InputRouter.consume("secondary")
		player.phone.next_tab()
	if InputRouter.buffered("interact", 0.1):
		InputRouter.consume("interact")
		player.phone.primary(target)


func ctx() -> Dictionary:
	return {"player": player, "carry": player.carry}


func _physics_process(_dt: float) -> void:
	ray.force_raycast_update()
	var hit := ray.get_collider()
	var t: Interactable = hit as Interactable if hit is Interactable and (hit as Interactable).enabled else null
	if player.state == OfficePlayer.State.LOCKED or player.focused:
		t = null                         # seated: the desk within reach is usable; using the computer or a UI: nothing
	if t != target:
		target = t
		_pressing = false
		_hold_fired = false
		target_changed.emit(target)
	_handle_input()


func _handle_input() -> void:
	if player.phone and player.phone.is_up():
		_phone_input()
		return
	if InputRouter.buffered("count_up", 0.1):
		InputRouter.consume("count_up")
		if target:
			target.wheel(ctx(), 1)
	if InputRouter.buffered("count_down", 0.1):
		InputRouter.consume("count_down")
		if target:
			target.wheel(ctx(), -1)
	if InputRouter.buffered("secondary", 0.1):
		InputRouter.consume("secondary")
		if target and target.prompt(ctx()).has("secondary"):
			target.secondary(ctx())
	if InputRouter.buffered("interact", 0.1):
		InputRouter.consume("interact")
		if target == null and player.carry.holding() and player.seat == null:
			_pressing = true                         # no target, paper in hand: hold E to read the top sheet
			_hold_fired = false
			_press_frame = Engine.get_physics_frames()
		elif target:
			if target.prompt(ctx()).has("hold"):
				_pressing = true
				_hold_fired = false
				_press_frame = Engine.get_physics_frames()
			elif target.prompt(ctx()).has("primary"):
				target.primary(ctx())
	if _pressing and target == null and player.carry.holding():
		var held_paper := float(Engine.get_physics_frames() - _press_frame) / Engine.physics_ticks_per_second
		if InputRouter.held("interact"):
			if not _hold_fired and held_paper >= HOLD_T:
				_hold_fired = true
				player.inspect_paper()
		else:
			_pressing = false
	if _pressing and target:
		var held_s := float(Engine.get_physics_frames() - _press_frame) / Engine.physics_ticks_per_second
		if InputRouter.held("interact"):
			if not _hold_fired and held_s >= HOLD_T:
				_hold_fired = true
				target.hold(ctx())
		else:
			if not _hold_fired and target.prompt(ctx()).has("primary"):
				target.primary(ctx())
			_pressing = false
