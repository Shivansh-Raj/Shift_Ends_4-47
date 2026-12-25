class_name Attendee
extends Node3D
## One seated meeting attendee (tools/art/build_attendees.py -> assets/models/attendees.glb; cast: attendee_cast.py).
## PROCEDURAL animation on the shared rig, layered in the character's own space (it faces +Z):
##   breathing (chest), posture (slump, lowered head), gaze (neck 40% / head 60%, clamped), eyes (aimed exactly, clamped
##   to the head), blinks (upper lids), note-taking (the right forearm), small idle shifts.
## Behaviour is per attendee (PROFILES) and can be overridden by the meeting (Occupancy): lock the gaze on a point at a
## chosen speed (the coordinated head-turn), or freeze every motion at once. Nothing here changes the game's state.

const GLB := "res://assets/models/attendees.glb"
static var _scene: PackedScene

## blink [min, max] seconds between blinks (0 = never), blink length, lid rest (0 open .. 1 shut), gaze speed (1/s), slump,
## head lowered (rad), writes (note-taking), watches_player (turns to the player when in the room), eyes_lag (0 = exact)
const PROFILES := {
	"manager": {"blink": [9.0, 14.0], "blink_t": 0.16, "lid": 0.08, "speed": 2.2, "slump": 0.0, "lower": 0.05, "writes": true, "watch": 0.85, "eyes_lag": 0.0, "breath": 0.22},
	"tired": {"blink": [2.5, 4.5], "blink_t": 0.45, "lid": 0.32, "speed": 0.9, "slump": 0.07, "lower": 0.22, "writes": false, "watch": 0.1, "eyes_lag": 0.25, "breath": 0.18},
	"smiling": {"blink": [14.0, 22.0], "blink_t": 0.14, "lid": 0.04, "speed": 1.6, "slump": 0.0, "lower": 0.0, "writes": false, "watch": 0.5, "eyes_lag": 0.05, "breath": 0.24},
	"silent": {"blink": [6.0, 9.0], "blink_t": 0.2, "lid": 0.18, "speed": 1.0, "slump": 0.02, "lower": 0.48, "writes": false, "watch": 0.0, "eyes_lag": 0.15, "breath": 0.2},
	"familiar": {"blink": [4.0, 6.5], "blink_t": 0.17, "lid": 0.1, "speed": 1.4, "slump": 0.0, "lower": 0.1, "writes": true, "watch": 0.65, "eyes_lag": 0.1, "breath": 0.25},
	"unidentified": {"blink": [0.0, 0.0], "blink_t": 0.0, "lid": 0.0, "speed": 0.35, "slump": -0.02, "lower": 0.0, "writes": false, "watch": 1.0, "eyes_lag": 0.0, "breath": 0.2},
	# R1: the Replay. Your posture at your desk: head down over the work, typing; it never looks at you.
	"self": {"blink": [3.5, 6.0], "blink_t": 0.2, "lid": 0.2, "speed": 1.0, "slump": 0.05, "lower": 0.38, "writes": true, "watch": 0.0, "eyes_lag": 0.1, "breath": 0.2},
}
## Who they are, as far as a badge and a glance can tell (identities are original; no lore implied).
const BADGES := {"manager": "VARGA · 0118", "tired": "OKONJO · 0392", "smiling": "PELL · 0251", "silent": "",
	"familiar": "0446", "unidentified": "", "self": "0447"}
const NOTES := {"manager": "Operations. He has not looked away from you.", "tired": "Accounts. Eyes half-closed; a pen that never moves.",
	"smiling": "HR. The smile has not changed since you arrived.", "silent": "No badge. Head down. Hands folded.",
	"familiar": "The name on the badge is worn away. Only the number is left: 0446. You know this face.",
	"unidentified": "The badge is turned face-down.", "self": ""}

@export var who := "manager"
@export var standing := false      ## R1: the seated rig stood up (legs straight, arms hanging); used by the Replay
var skel: Skeleton3D
var focus := Vector3.ZERO          ## where the meeting's attention is (world): the speaker's chair, the documents
var player: Node3D                 ## set by the meeting; null = nobody to watch
var override_target := Vector3.INF ## the meeting's lock (world), INF = none
var override_speed := 0.0
var frozen := false                ## every motion stops at once (and resumes from where it was)
var observed := false              ## the player is looking at this one (set by the meeting each frame)
var p: Dictionary

var _b := {}
var _rest := {}                    ## bone -> global rest Transform3D (skeleton space)
var _t := 0.0
var _gaze := Quaternion.IDENTITY   ## current head look (skeleton space)
var _eye := {"L": Quaternion.IDENTITY, "R": Quaternion.IDENTITY}
var _blink := 0.0
var _blink_at := 2.0
var _blink_k := 0.0
var _shift := 0.0
var _shift_to := 0.0
var _shift_at := 4.0
var _glance_at := 8.0
var _glance := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	p = PROFILES.get(who, PROFILES.manager)
	_rng.seed = hash(who) + int(global_position.x * 100.0)
	if _scene == null:
		_scene = load(GLB)
	var inst := _scene.instantiate()
	var node := inst.find_child("att_" + who, true, false) as Node3D
	if node == null:
		push_error("Attendee: no 'att_%s' in %s" % [who, GLB])
		inst.free()
		return
	node.get_parent().remove_child(node)
	inst.free()
	add_child(node)
	node.transform = Transform3D.IDENTITY
	skel = node.find_child("*", true, false) as Skeleton3D if node is not Skeleton3D else node as Skeleton3D
	for s in node.find_children("*", "Skeleton3D", true, false):
		skel = s
	var gpu := RenderingServer.get_rendering_device() != null
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if gpu:
			mi.material_override = ArtLib.mat("attendee_body" if mi.name.begins_with("body_") else "face_" + who)
			mi.set_instance_shader_parameter("rim", 0.0)
	for n in ["hips", "spine", "chest", "neck", "head", "eye.L", "eye.R", "lid.L", "lid.R", "clav.R", "uarm.R", "farm.R", "clav.L", "uarm.L",
			"farm.L", "hand.L", "hand.R", "thigh.L", "thigh.R", "shin.L", "shin.R", "foot.L", "foot.R"]:
		_b[n] = skel.find_bone(n)
		_rest[n] = skel.get_bone_global_rest(_b[n])
	if standing:
		# the rig is built seated (hips on a 0.50 m seat, thighs forward): straighten the legs and lift it by a thigh's length
		node.position.y = ((_rest["shin.L"] as Transform3D).origin - (_rest["thigh.L"] as Transform3D).origin).length()
	_blink_at = _rng.randf_range(0.5, 4.0)
	_glance_at = _rng.randf_range(10.0, 25.0)
	_badge()


## The ID card's text (a Label3D on the chest, so it is data, not paint).
func _badge() -> void:
	var text := String(BADGES.get(who, ""))
	if text == "" or skel == null:
		return
	var at := BoneAttachment3D.new()
	at.bone_name = "chest"
	skel.add_child(at)
	var l := Label3D.new()
	l.text = text
	l.pixel_size = 0.00045
	l.font_size = 32
	l.modulate = Color(0.12, 0.14, 0.14)
	l.outline_size = 0
	at.add_child(l)
	# the card is at (0, -0.113, 0.855) in Blender = (0, 0.855, 0.113) in the character's frame; the attachment follows the chest
	var chest_rest: Transform3D = _rest["chest"]
	l.transform = chest_rest.affine_inverse() * Transform3D(Basis(), Vector3(0, 0.842, 0.1165))


func _process(dt: float) -> void:
	if skel == null or not is_visible_in_tree():
		return                              # an empty meeting room costs nothing
	if frozen:
		return                              # everything holds exactly where it is
	_t += dt
	var to_local := skel.global_transform.affine_inverse()
	# ---- posture: breathing + slump + slow shifts
	var breath := sin(_t * TAU * float(p.breath)) * 0.012
	_shift_at -= dt
	if _shift_at <= 0.0:
		_shift_at = _rng.randf_range(6.0, 14.0)
		_shift_to = _rng.randf_range(-0.035, 0.035)
	_shift = lerpf(_shift, _shift_to, 1.0 - exp(-0.8 * dt))
	var r_chest := Quaternion(Vector3.UP, _shift) * Quaternion(Vector3.RIGHT, float(p.slump) + breath)
	# ---- where to look
	var target := _target(dt)
	var head_rest: Transform3D = _rest["head"]
	var pivot := head_rest.origin
	var want := Quaternion.IDENTITY
	if target != Vector3.INF:
		var d := (to_local * target - pivot).normalized()
		var yaw := clampf(atan2(d.x, d.z), -1.25, 1.25)
		var pitch := clampf(asin(clampf(-d.y, -1.0, 1.0)), -0.45, 0.75)
		want = Quaternion(Vector3.UP, yaw) * Quaternion(Vector3.RIGHT, pitch)
	want = want * Quaternion(Vector3.RIGHT, float(p.lower) * (1.0 - _glance))
	var speed := override_speed if override_target != Vector3.INF and override_speed > 0.0 else float(p.speed)
	_gaze = _gaze.slerp(want, 1.0 - exp(-speed * dt))
	var r_neck := r_chest * Quaternion.IDENTITY.slerp(_gaze, 0.4)
	var r_head := r_chest * _gaze
	_pose("chest", "spine", r_chest, Quaternion.IDENTITY)
	_pose("neck", "chest", r_neck, r_chest)
	_pose("head", "neck", r_head, r_neck)
	# ---- eyes: aimed at the target, a little behind the head (or exactly, for some)
	for s in ["L", "R"]:
		var eb: Transform3D = _rest["eye." + s]
		var eye_pos := pivot + r_head * (eb.origin - pivot)
		var we := r_head
		if target != Vector3.INF:
			var de := (to_local * target - eye_pos).normalized()
			var local_d := r_head.inverse() * de
			local_d = Vector3(clampf(local_d.x, -0.5, 0.5), clampf(local_d.y, -0.4, 0.4), maxf(local_d.z, 0.6)).normalized()
			we = r_head * Quaternion(Vector3.BACK, local_d)
		var lag := float(p.eyes_lag)
		_eye[s] = we if lag <= 0.0 else (_eye[s] as Quaternion).slerp(we, 1.0 - exp(-dt / lag))
		_pose("eye." + s, "head", _eye[s], r_head)
	# ---- blinks (upper lids swing down over the eyes)
	_blink_k = _blink_update(dt)
	var lid := clampf(float(p.lid) + (1.0 - float(p.lid)) * _blink_k, 0.0, 1.0)
	for s in ["L", "R"]:
		var r_lid := r_head * Quaternion(Vector3.RIGHT, deg_to_rad(68.0) * lid)        # the lid bone sits at the eye centre
		_pose("lid." + s, "head", r_lid, r_head)
	if standing:
		_stand_pose(r_chest)
		return
	# ---- arms stay on the table (they do not follow the chest), the right forearm writes
	_pose("clav.R", "chest", Quaternion.IDENTITY, r_chest)
	_pose("clav.L", "chest", Quaternion.IDENTITY, r_chest)
	if bool(p.writes):
		var w := Quaternion(Vector3.UP, sin(_t * 7.3) * 0.035 + sin(_t * 1.1) * 0.05) * Quaternion(Vector3.RIGHT, sin(_t * 11.0) * 0.012)
		_pose("farm.R", "uarm.R", w, Quaternion.IDENTITY)


## R1: standing. Thighs swing down to vertical, shins and feet keep their rest (world) orientation, the arms hang at the
## sides with a slight bend. A still pose: the Replay does not walk in front of you (horror_direction.md: lightweight).
func _stand_pose(r_chest: Quaternion) -> void:
	var r_thigh := Quaternion(Vector3.RIGHT, PI * 0.5)
	for s in ["L", "R"]:
		_pose("thigh." + s, "hips", r_thigh, Quaternion.IDENTITY)
		_pose("shin." + s, "thigh." + s, Quaternion.IDENTITY, r_thigh)
		_pose("foot." + s, "shin." + s, Quaternion.IDENTITY, Quaternion.IDENTITY)
		_pose("clav." + s, "chest", Quaternion.IDENTITY, r_chest)
		var u_dir := ((_rest["farm." + s] as Transform3D).origin - (_rest["uarm." + s] as Transform3D).origin).normalized()
		var f_dir := ((_rest["hand." + s] as Transform3D).origin - (_rest["farm." + s] as Transform3D).origin).normalized()
		var side := -1.0 if s == "R" else 1.0
		var r_u := Quaternion(u_dir, Vector3(side * 0.08, -1.0, 0.02).normalized())
		var r_f := Quaternion(f_dir, Vector3(side * 0.04, -1.0, 0.12).normalized())
		_pose("uarm." + s, "clav." + s, r_u, r_chest)
		_pose("farm." + s, "uarm." + s, r_f, r_u)
		_pose("hand." + s, "farm." + s, r_f, r_f)


## A bone's pose from the extra GLOBAL rotation it has (r_self) and its parent has (r_parent), on top of the rest pose.
func _pose(bone: String, parent: String, r_self: Quaternion, r_parent: Quaternion) -> void:
	var g_self: Basis = Basis(r_self) * (_rest[bone] as Transform3D).basis
	var g_par: Basis = Basis(r_parent) * (_rest[parent] as Transform3D).basis if _rest.has(parent) else Basis(r_parent) * skel.get_bone_global_rest(skel.find_bone(parent)).basis
	skel.set_bone_pose_rotation(_b[bone], (g_par.inverse() * g_self).get_rotation_quaternion())


func _target(dt: float) -> Vector3:
	if override_target != Vector3.INF:
		return override_target
	var eye_on_player := player != null and is_instance_valid(player)
	# the silent one: now and then the head comes up and turns to you, the body does not move
	if who == "silent" and eye_on_player:
		_glance_at -= dt
		if _glance_at <= 0.0 and _glance <= 0.0:
			_glance = 1.0
			_glance_at = _rng.randf_range(14.0, 28.0)
		if _glance > 0.0:
			_glance = maxf(0.0, _glance - dt / 3.0)
			return _cam()
	if who == "unidentified" and eye_on_player:
		return _cam()                       # slowly, while you are not looking (the meeting freezes it when you are)
	if eye_on_player and float(p.watch) > 0.0 and fmod(_t * 0.07 + float(hash(who) % 10) * 0.1, 1.0) < float(p.watch):
		return _cam()                       # a share of the time on you, the rest on the meeting
	return focus


var _last := Vector3.INF


func _cam() -> Vector3:
	var c := player.get_viewport().get_camera_3d() if player.is_inside_tree() else null
	_last = c.global_position if c else player.global_position + Vector3(0, 1.6, 0)
	return _last


func _blink_update(dt: float) -> float:
	var range_: Array = p.blink
	if float(range_[1]) <= 0.0:
		return 0.0
	_blink_at -= dt
	if _blink_at <= 0.0 and _blink <= 0.0:
		_blink = 1.0
		_blink_at = _rng.randf_range(float(range_[0]), float(range_[1]))
	if _blink > 0.0:
		_blink = maxf(0.0, _blink - dt / maxf(float(p.blink_t), 0.05))
		return sin(_blink * PI)
	return 0.0


## Blink now (the meeting's synchronised blink).
func blink_now() -> void:
	_blink = 1.0


func head_turn() -> Quaternion:
	return _gaze


func lid_amount() -> float:
	return clampf(float(p.lid) + (1.0 - float(p.lid)) * _blink_k, 0.0, 1.0)


## The world point between the eyes (for aiming at a face, and for tests).
func face_point() -> Vector3:
	if skel == null:
		return global_position + Vector3(0, 1.3, 0)
	return skel.global_transform * skel.get_bone_global_pose(_b["head"]).origin + global_basis * Vector3(0, 0.12, 0.08)
