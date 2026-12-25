class_name LiftControl
extends Interactable
## A lift's button (the call button on a landing, the panel in the car): its verbs are supplied by the Elevator.

var size := Vector3(0.15, 0.2, 0.15)
var prompt_fn: Callable                 ## (ctx) -> Dictionary
var primary_fn: Callable                ## (ctx) -> void
var wheel_fn: Callable                  ## (ctx, dir) -> void
var secondary_fn: Callable              ## (ctx) -> void (the car panel: open the doors)


func aim_size() -> Vector3:
	return size


func prompt(ctx: Dictionary) -> Dictionary:
	return prompt_fn.call(ctx) if prompt_fn.is_valid() else {}


func primary(ctx: Dictionary) -> void:
	if primary_fn.is_valid():
		primary_fn.call(ctx)


func secondary(ctx: Dictionary) -> void:
	if secondary_fn.is_valid():
		secondary_fn.call(ctx)


func wheel(ctx: Dictionary, dir: int) -> void:
	if wheel_fn.is_valid():
		wheel_fn.call(ctx, dir)
