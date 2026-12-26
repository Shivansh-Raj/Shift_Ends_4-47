class_name CoatPile
extends Node3D
## H5 encounter, the Coat Pile (Kitchenette, once, from 01:30). Coats left on the corner chair: one over the back, one
## across the seat, one slid half to the floor. Furniture, you would think, the twentieth time you pass it. Make a coffee
## with your back to it; when the brew clicks, the chair creaks and swivels slowly round toward you, coats and all, and a
## voice from under the coats, close: "Is it five already?" It turns back to the wall. Nobody is in it. Leave the room and come back: the
## coats are gone, and your coat is on the chair (not on your chair any more).
## Playtest (2026-12-26): the first version showed a sleeping figure under ellipsoid "coats" that sat up; it did not look
## natural, so no body is ever shown now: only real coats, a sound and a voice.
## State: flags enc.coat_pile (it happened) and enc.coat_gone (you left the room after it): Shift sets both.

const LINE := "“Is it five already?”"

var coats: Array[Node3D] = []
var your_coat: Node3D
var _rest := {}
var _awake := false
var _chair: Node3D          ## the corner chair (greybox CornerChair); it turns with the coats
var _chair_yaw := 0.0
var _yaw := 0.0
const TURN := 0.6           ## how far the chair swivels toward you (radians, about 35 degrees)


func _ready() -> void:
	# Every coat HANGS (the piece is modelled hanging over a chair back; laid flat it reads as a board): two over the back,
	# one over the right armrest. [position, yaw] in the chair's frame (MeetingChair, the same origin).
	var lay := [
		[Vector3.ZERO, 0.0],                                         # over the back, as anyone leaves a coat
		[Vector3(0.025, 0.03, 0.03), 0.09],                          # another on top of it, not quite square
		[Vector3(-0.01, -0.42, 0.04), -PI / 2.0],                    # over the armrest, hanging outside
	]
	for l: Array in lay:
		var c := OfficeProps.put(self, "Coat", l[0], float(l[1]))
		coats.append(c)
		_rest[c] = c.transform
	_chair = get_parent().get_node_or_null(^"CornerChair") as Node3D
	if _chair:
		_chair_yaw = _chair.rotation.y
	_yaw = rotation.y
	your_coat = OfficeProps.put(self, "Coat", Vector3(0, 0, 0), 0.0)
	your_coat.name = "YourCoat"
	your_coat.visible = false
	Shift.cue.connect(_on_cue)
	Shift.state_changed.connect(func(_p: String) -> void: _sync())
	Shift.state_restored.connect(_sync)
	Shift.shift_started.connect(_sync)
	_sync()


func _sync() -> void:
	var gone := Shift.active and bool(Shift.ws.flag("enc.coat_gone"))
	for c in coats:
		c.visible = not gone
	your_coat.visible = gone


## The brew clicked (Shift: make_coffee, the encounter's moment): the chair creaks and swivels slowly toward you, coats
## and all; the voice, from under the coats; then it turns back to the wall. Nobody is in it.
func _on_cue(kind: String, args: Dictionary) -> void:
	if kind != "encounter" or String(args.get("id", "")) != "coat_pile" or _awake:
		return
	_awake = true
	var dir := 1.0
	var cam := get_viewport().get_camera_3d()
	if cam:                                          # turn the way that faces the player more
		var to := cam.global_position - global_position
		dir = 1.0 if to.dot(global_transform.basis.x) >= 0.0 else -1.0
	Juice.play("pr_chairroll", -12.0, 0.7)
	_swivel(dir * TURN, 1.1, Tween.EASE_OUT)
	await get_tree().create_timer(1.0).timeout
	var hud := get_tree().root.find_child("OfficeHud", true, false)
	if hud and hud.has_method("speak"):
		hud.call("speak", LINE)
	Juice.play("pr_fold", -10.0, 0.8)
	await get_tree().create_timer(2.4).timeout
	Juice.play("pr_chairroll", -16.0, 0.6)
	await _swivel(0.0, 2.2, Tween.EASE_IN_OUT).finished
	_awake = false


func _swivel(off: float, secs: float, ease: Tween.EaseType) -> Tween:
	var t := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(ease)
	t.tween_property(self, "rotation:y", _yaw + off, secs)
	if _chair:
		t.tween_property(_chair, "rotation:y", _chair_yaw + off, secs)
	return t


func awake() -> bool:
	return _awake


## Has it happened (the coats have settled empty)?
func stirred() -> bool:
	return Shift.active and str(Shift.ws.flag("enc.coat_pile")) != "false"
