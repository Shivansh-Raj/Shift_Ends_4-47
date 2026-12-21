class_name DoorFork
extends Node3D
## TWO DOORS (doc 19 2.3): the Shoulder Vote comes to Run Mode. The end of the chunk splits into two lanes, each ending in a
## door frame:
##   AZRAEL'S  ash-blue sign, STAFF ONLY: QUIET PLEASE      -> the next 2 chunks at heat 1, Gap +gap_azrael, affinity Azrael
##   MALICE'S  his pink-red sign, FIRE EXIT: ALARM WILL SOUND -> the next 2 chunks at heat +1, one guaranteed event,
##                                                              double Stubs for them, affinity Malice
## The lane you are in at the DECISION LINE (where the divider starts) is your choice. Nothing past the doors is built until
## then (RunLevel waits, like the glyph), so the next chunks really are the ones you chose.
## Both companions vote once, early (>= 1.5 s before the decision window, never inside it).
## Twist (variant 'rewrite'): the two signs swap once, before the window, while you are still far enough to re-read them.

signal chosen(who: String)

const AZRAEL := Color(0.62, 0.74, 0.92)
const MALICE := Color(0.9, 0.35, 0.45)

var decide_z := -24.0            ## chunk-local: the divider starts here; your lane here is your choice
var door_z := -44.0
var lane_x := 3.2                ## chunk-local |x| of each lane's centre
var azrael_side := -1.0          ## chunk-local x sign of Azrael's lane (after mirroring)
var rewrite := false             ## the signs swap once (before the window)
var choice := ""                 ## "" until made: "azrael" / "malice"
var level: RunLevel
var _voted := false
var _swapped := false
var _signs := {}                 ## who -> Label3D
var _lights := {}
var _open := {}


func _ready() -> void:
	add_to_group("door_fork")
	for who in ["azrael", "malice"]:
		var sx := lane_x * (azrael_side if who == "azrael" else -azrael_side)
		_door(who, sx)


func _door(who: String, x: float) -> void:
	var col := AZRAEL if who == "azrael" else MALICE
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.09, 0.08, 0.08)
	for part: Array in [[Vector3(0.25, 3.0, 0.3), Vector3(-1.45, 1.5, 0)], [Vector3(0.25, 3.0, 0.3), Vector3(1.45, 1.5, 0)], [Vector3(3.15, 0.3, 0.3), Vector3(0, 3.1, 0)]]:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = part[0]
		b.mesh = bm
		b.material_override = dark
		add_child(b)
		b.position = Vector3(x, 0, door_z) + part[1]
	var lit := StandardMaterial3D.new()
	lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lit.albedo_color = col
	# the opening glows in the door's colour (light beyond it): the two doors read from the far end of the hall
	var open := MeshInstance3D.new()
	var om := BoxMesh.new()
	om.size = Vector3(2.65, 2.95, 0.05)
	open.mesh = om
	var omat := StandardMaterial3D.new()
	omat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	omat.albedo_color = col * 0.8
	open.material_override = omat
	add_child(open)
	open.position = Vector3(x, 1.48, door_z - 0.1)
	_open[who] = open
	var plate := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(3.2, 1.25, 0.1)
	plate.mesh = pm
	plate.material_override = lit
	add_child(plate)
	plate.position = Vector3(x, 3.95, door_z)
	_lights[who] = plate
	var l := Label3D.new()
	l.font = FormLectern.bold_font()
	l.font_size = 64
	l.pixel_size = 0.0095
	l.modulate = Color(0.05, 0.05, 0.06)
	l.outline_size = 0
	l.shaded = false
	l.text = "STAFF ONLY\nQUIET PLEASE" if who == "azrael" else "FIRE EXIT\nALARM WILL SOUND"
	add_child(l)
	l.position = Vector3(x, 3.95, door_z + 0.07)
	_signs[who] = l


func _level() -> RunLevel:
	if level == null:
		level = get_tree().get_first_node_in_group("run_level") as RunLevel
	return level


## chunk-local x -> whose door that lane leads to
func who_at(local_x: float) -> String:
	return "azrael" if signf(local_x) == signf(azrael_side) else "malice"


## the twist: the doors' signs (and their colours) change places
func swap() -> void:
	_swapped = true
	azrael_side = -azrael_side
	var la: Label3D = _signs.azrael
	var lm: Label3D = _signs.malice
	var pa: Vector3 = la.position
	la.position = lm.position
	lm.position = pa
	var a: MeshInstance3D = _lights.azrael
	var m: MeshInstance3D = _lights.malice
	var p2 := a.position
	a.position = m.position
	m.position = p2
	var oa: MeshInstance3D = _open.azrael
	var om2: MeshInstance3D = _open.malice
	var p3 := oa.position
	oa.position = om2.position
	om2.position = p3
	Juice.play("pr_ding", -8.0, 0.8)


func _physics_process(_dt: float) -> void:
	var lv := _level()
	if lv == null or lv.player == null or lv.seated or choice != "" or not (get_parent() is Node3D):
		return
	var local := (get_parent() as Node3D).to_local(lv.player.global_position)
	var ahead := local.z - decide_z
	var v := maxf(lv.player.horizontal_speed(), 8.0)
	# the vote: once, early: at least 1.5 s before the decision line, never inside the window
	if not _voted and ahead > 1.5 * v and ahead < 1.5 * v + 30.0:
		_voted = true
		lv.voice.event("doors_vote")
		Juice.play("vote_open", -6.0)
	# the twist: the signs swap once, while you are still >= 2 s from the decision line (time to re-read them)
	if rewrite and not _swapped and ahead > 2.0 * v and ahead < 2.0 * v + 6.0:
		swap()
	if local.z <= decide_z:
		choice = who_at(local.x)
		Juice.play("vote_pick", -4.0)
		chosen.emit(choice)
