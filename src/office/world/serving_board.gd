@tool
class_name ServingBoard
extends Label3D
## The NOW SERVING board (design_refinement 1.1). Shows the queue number from content (and, from Phase 2, the state value
## WorldState.narrative.now_serving, advanced only by the serve_next effect). Never hard-code the number anywhere else.

func _ready() -> void:
	pixel_size = 0.006
	outline_size = 10
	modulate = Color(1.0, 0.86, 0.45)
	refresh()


func refresh() -> void:
	var n := "0445"
	if not Engine.is_editor_hint():
		n = Content.ticket_number()
	text = "NOW SERVING\n%s" % n
