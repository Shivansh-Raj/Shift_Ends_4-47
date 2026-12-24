@tool
class_name DocPile
extends Receptacle
## Paper lying on a surface that is not a tray: a desk, the floor, the top of a cabinet (docs/office/PLAN.md 3.1).
## A take-only Receptacle with no tray: what lies here is put here by content (the spawn_stack effect: the extra
## "PRESENT · 04:47" sheet, a ticket stub on the floor), never by the player (design_refinement A16).

func _init() -> void:
	accepts = false
	size = Vector3(0.24, 0.02, 0.32)


func _build_look() -> void:
	_count_label = make_label("", Vector3(0, 0.14, 0), 0.0022, Color(1.0, 0.95, 0.7))
	_count_label.set_meta("look", true)
	_count_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_paper = Node3D.new()                     # modelled reports, as in a tray (Receptacle._refresh_look)
	_paper.set_meta("look", true)
	add_child(_paper)


func tray_piece() -> String:
	return ""


func floor_y() -> float:
	return 0.0                                # lies on the surface it was put on
