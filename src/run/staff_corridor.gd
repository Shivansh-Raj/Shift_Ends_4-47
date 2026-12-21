class_name StaffCorridor
extends Node3D
## THE STAFF CORRIDOR (doc 19 2.5): the optional skill route. Moth's chalk arrows on the wall point at a service panel;
## break it (hit or shoot it) and veer through into a narrow parallel corridor behind the wall that runs most of the chunk.
## Inside: the employee's desk (doc 18; the secret fragment f_014 the first time), and a maintenance trench you
## wall-run past (the violet outer wall) or jump. Miss it and you drop 0.9 m onto the grate: a little Gap and a little time,
## never death. Out through the exit opening: the Usher cannot follow -> Gap +gap_exit (once).
## Tell: chalk arrows on the wall (visible from the chunk's start), Moth's hum from the panel, the panel rattles.
## Geometry (chunk-local, before mirroring; ChunkLib._staff_corridor builds it): main hall x -6..6; the service corridor
## x 7..10 behind the right-hand wall, its floor at 0 with a low ceiling (3.2 m); entry opening z -8..-16 (the panel),
## exit opening z -36..-46.

const SIDE := 1.0                         ## which wall (before mirroring)

static var cfg := {}

var side := 1.0                           ## after mirroring
var entry_z := Vector2(-8.0, -16.0)
var exit_z := Vector2(-36.0, -46.0)
var trench_z := Vector2(-26.0, -32.0)
var desk_z := -19.5
var panel: Panel_
var entered := false
var exited := false
var fell_in := false
var found_desk := false
var level: RunLevel
var _hum: AudioStreamPlayer3D
var _t := 0.0


static func load_cfg() -> Dictionary:
	if cfg.is_empty():
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://config/mechanics.json"))
		cfg = (j as Dictionary).staff if j is Dictionary else {}
	return cfg


## the service panel: a hit target (sword, shot) that rattles until broken
class Panel_ extends StaticBody3D:
	signal broken
	var done := false
	var _mesh: MeshInstance3D
	var _t := 0.0
	var size := Vector3(0.3, 2.8, 8.0)

	func _ready() -> void:
		add_to_group("assist_target")
		add_to_group("staff_panel")
		collision_layer = PlayerController.LAYER_WORLD | PlayerController.LAYER_ENEMY
		collision_mask = 0
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		add_child(cs)
		_mesh = MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		_mesh.mesh = bm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.42, 0.44, 0.4)
		_mesh.material_override = m
		add_child(_mesh)

	func aim_point() -> Vector3:
		return global_position + global_basis.y * 0.4

	func take_hit(_info: DamageInfo) -> bool:
		smash()
		return false

	func smash() -> bool:
		if done:
			return false
		done = true
		Juice.play("g_snap2", -2.0)
		Juice.play("shatter", -6.0)
		Juice.shake(0.2)
		Fx.burst(get_parent(), global_position, Color(0.6, 0.62, 0.58), 16, 5.0, 0.5, 0.1)
		broken.emit()
		queue_free()
		return true

	func _process(dt: float) -> void:
		_t += dt
		_mesh.position.x = sin(_t * 31.0) * 0.012 * (1.0 if fmod(_t, 2.4) < 0.5 else 0.0)     # it rattles now and then


func _ready() -> void:
	load_cfg()
	add_to_group("staff_corridor")
	var wx := side * 6.5
	panel = Panel_.new()
	add_child(panel)
	panel.position = Vector3(wx, 1.4, (entry_z.x + entry_z.y) * 0.5)
	# Moth's chalk arrows: on the main hall's wall before the panel, pointing at it (pale, child-height)
	for k in 4:
		var a := Label3D.new()
		a.text = "<-" if k < 3 else "( )"        # (on this wall the text runs back toward you: "<-" points on to the panel)
		a.font = FormLectern.bold_font()
		a.font_size = 96
		a.pixel_size = 0.012
		a.modulate = Color(0.95, 0.95, 0.9)
		a.shaded = false
		add_child(a)
		a.position = Vector3(side * 5.97, 0.9 + 0.08 * sin(k * 1.7), -1.0 - k * 2.0)
		a.rotation.y = -side * PI * 0.5
		a.rotation.z = 0.08 * k - 0.1
	_hum = AudioStreamPlayer3D.new()
	_hum.stream = SfxSynth.get_sfx("usher_hum")
	_hum.pitch_scale = 2.0                                  # Moth's hum: higher, the same half-step-flat tune
	_hum.volume_db = -16.0
	_hum.max_distance = 40.0
	add_child(_hum)
	_hum.position = panel.position
	# the employee's desk, against the outer wall, lit by its own lamp
	var kit: Node = (load(OfficeSet.KIT) as PackedScene).instantiate()
	var meshes := {}
	for mi: MeshInstance3D in kit.find_children("*", "MeshInstance3D", true, false):
		meshes[String(mi.name)] = mi.mesh
	kit.free()
	var desk := Node3D.new()
	add_child(desk)
	desk.position = Vector3(side * 9.55, 0.0, desk_z)
	desk.rotation.y = side * PI * 0.5
	for p: Array in [["Desk", Vector3.ZERO], ["Monitor", Vector3(0, 0.74, -0.2)], ["DeskLamp", Vector3(-0.56, 0.74, -0.2)], ["Notepad", Vector3(-0.38, 0.74, 0.12)], ["Mug", Vector3(0.36, 0.74, -0.02)]]:
		var mi2 := MeshInstance3D.new()
		mi2.mesh = meshes.get(p[0])
		mi2.material_override = OfficeSet.grey("props")
		desk.add_child(mi2)
		mi2.position = p[1]
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.94, 0.82)
	lamp.light_energy = 1.4
	lamp.omni_range = 4.0
	desk.add_child(lamp)
	lamp.position = Vector3(-0.4, 1.2, 0.1)
	var note := Label3D.new()
	note.text = "( )"
	note.font_size = 40
	note.pixel_size = 0.0012
	note.modulate = Color(0.08, 0.08, 0.1)
	desk.add_child(note)
	note.position = Vector3(-0.38, 0.755, 0.12)
	note.rotation.x = -PI * 0.5


func _level() -> RunLevel:
	if level == null:
		level = get_tree().get_first_node_in_group("run_level") as RunLevel
	return level


## chunk-local: inside the service corridor (behind the wall)?
func inside(local: Vector3) -> bool:
	return local.x * side > 6.9 and local.z < entry_z.x and local.z > exit_z.y


func _physics_process(dt: float) -> void:
	_t += dt
	var lv := _level()
	if lv == null or lv.player == null or lv.seated or not (get_parent() is Node3D):
		return
	var local := (get_parent() as Node3D).to_local(lv.player.global_position)
	var ahead := local.z - entry_z.x
	if not _hum.playing and ahead > 0.0 and ahead < 40.0 and is_instance_valid(panel):
		_hum.play()
		lv.voice.event("staff_ahead")
	if not entered and inside(local):
		entered = true
		Progress.set_flag("seen_staff")
		lv.voice.event("staff_in")
	if entered and not found_desk and absf(local.z - desk_z) < 2.0 and inside(local):
		found_desk = true
		Progress.set_flag("found_desk")
		lv.voice.event("staff_desk")
	if entered and not fell_in and inside(local) and local.z < trench_z.x and local.z > trench_z.y and local.y < -0.5:
		fell_in = true
		lv.pursuer.change(float(cfg.gap_trench), "staff_trench")
	if entered and not exited and local.x * side < 5.8 and local.z < exit_z.x:
		exited = true
		lv.pursuer.change(float(cfg.gap_exit), "staff_exit")
		lv.voice.event("staff_out")
		lv.telemetry.juice("staff_exit")
		lv.score.highlight("took the staff corridor", 2.5)


## (bots) the world x to aim for on the staff route at chunk-local z
func bot_x(p: PlayerController) -> float:
	if not (get_parent() is Node3D):
		return NAN
	var par := get_parent() as Node3D
	var lp := par.to_local(p.global_position)
	if lp.z > entry_z.x + 14.0 or lp.z < exit_z.y:
		return NAN
	var x := 8.4
	if lp.z > entry_z.x + 2.0:
		x = 4.0 + (entry_z.x + 14.0 - lp.z) * 0.33              # veer toward the wall as you come
	elif lp.z < exit_z.x - 1.0:
		x = 3.0                                                 # out through the exit opening
	return par.to_global(Vector3(side * x, 0.0, lp.z)).x



## (bots) jump the trench: true on the frame to take off
func bot_jump(p: PlayerController) -> bool:
	if not (get_parent() is Node3D) or not entered or exited:
		return false
	var lp := (get_parent() as Node3D).to_local(p.global_position)
	return inside(lp) and lp.z < trench_z.x + 1.2 and lp.z > trench_z.x - 0.2
