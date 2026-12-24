@tool
class_name DeskProp
extends Interactable
## A small interactable whose verbs are supplied by its owner (the DeskStation): the mug, the lamp, the badge, the notepad,
## the card, the drawer, the access card in the drawer. One class instead of eight scripts; every rule about what they do
## still lives with their owner, and anything that matters to the game goes through Shift.perform there.

var size := Vector3(0.12, 0.12, 0.12)
var prompt_fn: Callable                 ## (ctx) -> Dictionary
var primary_fn: Callable                ## (ctx) -> void
var hold_fn: Callable                   ## optional (ctx) -> void


func aim_size() -> Vector3:
	return size


func prompt(ctx: Dictionary) -> Dictionary:
	return prompt_fn.call(ctx) if prompt_fn.is_valid() else {}


func primary(ctx: Dictionary) -> void:
	if primary_fn.is_valid():
		primary_fn.call(ctx)


func hold(ctx: Dictionary) -> void:
	if hold_fn.is_valid():
		hold_fn.call(ctx)
