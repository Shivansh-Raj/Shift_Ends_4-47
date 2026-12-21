class_name CrowdRunner
extends TrainingDummy
## A body in an event crowd (stampede, the Understudies of the mass Echo). One hit kills it (gore, as any enemy); it does
## not think: its event moves it (kinematic) and decides what touching you does. Capped by EventDirector.MAX_CROWD.

var body: JumperBody
var face := ""                    ## "" = the Queue Jumper face from settings
var pale := 0.0                   ## Understudies: frosted pale


func _ready() -> void:
	max_hp = 1.0
	immobile = true
	respawns = false
	super._ready()
	_hp_label.visible = false
	for ch in get_children():
		if ch is MeshInstance3D:
			(ch as MeshInstance3D).visible = false
	if Game.new_art:
		body = JumperBody.new()
		add_child(body)
		if face != "":
			body.set_face(ArtLib.FACES.find(face))
		for mi: MeshInstance3D in body.parts.values():
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF     # crowds cast no shadows (draw-call cap)
		body.frost = pale
		body._param("frost", pale)
		body.play("run", 0.0)


func _own_death() -> bool:
	return body != null and Gore.active()


func take_hit(info: DamageInfo) -> bool:
	if body and not dead:
		Gore.hit(aim_point(), info.direction, info.heavy, body, info)
	return super.take_hit(info)


func _die() -> void:
	if body:
		var p := get_tree().get_first_node_in_group("player") as PlayerController
		Gore.die(body, cause(), last_info.direction if last_info else Vector3(0, 0, -1), p.velocity if p else Vector3.ZERO, get_parent())
		body = null
	super._die()
