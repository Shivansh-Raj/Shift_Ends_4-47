class_name StampPad
extends Interactable
## T3 (SGN-0335): a department's duty stamp on its desk. With a form in your hands that needs initials, E initials it:
## the stamp action {office}. The ORDER is the procedure (the document's `stamps` list: HR, then Management): a stamp
## out of order is refused, with the reason. The initials are on the paper (its frozen content), so reading it shows them.

@export var office := "hr"                    ## the key in the document's `stamps` list
@export var office_name := "HR"
@export var size := Vector3(0.16, 0.08, 0.12)


func _ready() -> void:
	super._ready()
	if Engine.is_editor_hint():
		return
	var base := MeshInstance3D.new()                 # a self-inking stamp on its pad
	var bm := BoxMesh.new()
	bm.size = Vector3(0.14, 0.015, 0.09)
	base.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.12, 0.12, 0.16)
	base.material_override = m
	add_child(base)
	var handle := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.018
	cm.bottom_radius = 0.026
	cm.height = 0.07
	handle.mesh = cm
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color(0.55, 0.12, 0.1)
	handle.material_override = hm
	handle.position = Vector3(0.0, 0.045, 0.0)
	add_child(handle)
	var l := Label3D.new()
	l.text = "%s · DUTY STAMP" % office_name.to_upper()
	l.pixel_size = 0.0007
	l.outline_size = 0
	l.modulate = Color(0.1, 0.1, 0.12)
	l.position = Vector3(0, 0.009, 0.05)
	l.rotation_degrees = Vector3(-90, 0, 0)
	add_child(l)


func aim_size() -> Vector3:
	return size


func prompt(ctx: Dictionary) -> Dictionary:
	var c: Carry = ctx.get("carry", null)
	if c == null or not c.holding():
		return {"info": "%s duty stamp. Initials for forms that need them." % office_name}
	return {"primary": "Initial with the %s stamp" % office_name}


func primary(ctx: Dictionary) -> void:
	var p: OfficePlayer = ctx.get("player", null)
	if p:
		p.hands.reach(global_position, "press")
	Juice.play("pr_coin", -18.0, 0.7)
	Shift.perform({"verb": "stamp", "args": {"office": office, "office_name": office_name}})
