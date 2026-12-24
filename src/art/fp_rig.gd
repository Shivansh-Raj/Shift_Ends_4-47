class_name FpRig
extends Node3D
## One modelled first-person arm (player right/left, or the Usher's). The node IS the wrist: fingers point along -Z.
## Finger poses are curls in degrees; blending between them is springy so hands never look like switches.

const SCENE := "res://assets/models/fp_arms.glb"
const FINGERS := ["f0", "f1", "f2", "f3", "th"]
## curl per joint (a, b, c) for index..little + thumb
const POSE := {
	"fist": [[66, 92, 48], [70, 94, 50], [74, 94, 50], [78, 92, 48], [34, 42, 30]],
	"gun": [[26, 46, 30], [70, 92, 50], [74, 94, 50], [78, 92, 48], [26, 30, 22]],
	"trigger": [[40, 78, 46], [72, 94, 52], [76, 96, 52], [80, 94, 50], [38, 46, 34]],
	"open": [[-10, 8, 6], [-12, 6, 4], [-10, 8, 6], [-6, 12, 8], [-18, 4, 2]],
	"relax": [[18, 26, 16], [24, 32, 18], [30, 36, 20], [34, 40, 22], [12, 16, 12]],
	"claw": [[4, 44, 34], [2, 46, 36], [4, 48, 36], [8, 50, 36], [-6, 36, 28]],
	"snap": [[58, 70, 40], [44, 84, 40], [80, 96, 60], [84, 96, 60], [40, 30, 20]],
	# THE SHIFT (office hands, src/office/player/office_hands.gd): additive, unused by the runner
	"point": [[-4, 6, 4], [64, 90, 48], [70, 92, 50], [74, 90, 48], [30, 36, 26]],     ## index out: press a button, a key
	"rest": [[22, 30, 14], [26, 34, 16], [30, 36, 18], [34, 38, 20], [14, 18, 10]],    ## lying on a desk
	"type": [[30, 44, 22], [32, 46, 24], [34, 46, 24], [36, 44, 22], [18, 22, 14]],    ## curved over the keys
	"pinch": [[30, 52, 30], [44, 70, 40], [60, 84, 46], [68, 88, 48], [30, 26, 18]],   ## paper between thumb and fingers
	"cup": [[34, 40, 26], [38, 44, 28], [42, 46, 30], [46, 46, 30], [20, 22, 16]],     ## around a mouse or a mug
}
const SPREAD := [7.0, 2.0, -3.0, -8.0, 0.0]

var side := 1.0                      ## +1 right, -1 left
var skel: Skeleton3D
var mesh: MeshInstance3D
var meshes: Array[MeshInstance3D] = []
var wrist := Vector3.ZERO            ## flex (+ = palm side), deviation (+ = blade forward), twist: degrees
var pose := "fist"
var finger_rate := 22.0
var spread := 0.0
var extra: Array = [0.0, 0.0, 0.0, 0.0, 0.0]   ## additive curl per finger (degrees): a key press, a mouse click (office)
var _curl: Array = []
var _hand := -1
var _bones: Array = []
var hold: Node3D                     ## grip frame: +Y along the thumb side, -Z the way the knuckles face
var _wq := Quaternion.IDENTITY


static func make(which: String) -> FpRig:
	var r := FpRig.new()
	r.side = -1.0 if which == "L" else 1.0
	var s: Node3D = (load(SCENE) as PackedScene).instantiate()
	for c in s.get_children():
		if String(c.name) != "Rig" + which:
			s.remove_child(c)
			c.free()
	r.add_child(s)
	r.skel = s.find_children("*", "Skeleton3D", true, false)[0]
	r.mesh = s.find_children("*", "MeshInstance3D", true, false)[0]
	r._setup()
	return r


func _setup() -> void:
	_hand = skel.find_bone("hand")
	for f: String in FINGERS:
		_bones.append([skel.find_bone(f + "a"), skel.find_bone(f + "b"), skel.find_bone(f + "c")])
	for i in 5:
		_curl.append(Vector3(POSE[pose][i][0], POSE[pose][i][1], POSE[pose][i][2]))
	adopt(mesh)
	var at := BoneAttachment3D.new()
	at.bone_name = "hand"
	skel.add_child(at)
	hold = Node3D.new()
	at.add_child(hold)
	var want := Transform3D(Basis(Vector3(0, side, 0), Vector3(-side, 0, 0), Vector3(0, 0, 1)), Vector3(0, -0.030, -0.101))
	hold.transform = skel.get_bone_global_rest(_hand).affine_inverse() * want


func adopt(m: MeshInstance3D) -> void:
	m.material_override = ArtLib.mat("fp_arms")
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.extra_cull_margin = 2.0
	m.set_instance_shader_parameter("rim", 0.12)
	meshes.append(m)


## a weapon piece from the same file, mounted in the hand
func mount(piece: String, parent: Node3D = null) -> MeshInstance3D:
	var s: Node3D = (load(SCENE) as PackedScene).instantiate()
	var src := s.find_child(piece, true, false) as MeshInstance3D
	var m := MeshInstance3D.new()
	m.name = piece
	m.mesh = src.mesh
	s.free()
	(parent if parent else hold).add_child(m)
	adopt(m)
	return m


func set_param(k: String, v: Variant) -> void:
	for m in meshes:
		m.set_instance_shader_parameter(k, v)


func _rot(b: int, axis: Vector3, q: Quaternion) -> void:
	var g := skel.get_bone_global_rest(b).basis.get_rotation_quaternion()
	skel.set_bone_pose_rotation(b, skel.get_bone_rest(b).basis.get_rotation_quaternion() * (g.inverse() * q * g))


func tick(dt: float) -> void:
	# wrist. Axes in arm space: thumb axis = -X*side, back of hand = +Y, fingers = -Z
	_wq = Quaternion(Vector3.UP, deg_to_rad(-wrist.y * side)) * Quaternion(Vector3.RIGHT, deg_to_rad(-wrist.x)) * Quaternion(Vector3.FORWARD, deg_to_rad(wrist.z * side))
	_rot(_hand, Vector3.UP, _wq)
	var k := 1.0 - exp(-finger_rate * dt)
	var P: Array = POSE[pose]
	for i in 5:
		var ex := float(extra[i])
		_curl[i] = (_curl[i] as Vector3).lerp(Vector3(P[i][0] + ex, P[i][1] + ex * 0.8, P[i][2] + ex * 0.5), k)
		var c: Vector3 = _curl[i]
		for j in 3:
			var q: Quaternion
			if i == 4:
				# the thumb closes across the palm
				q = Quaternion(Vector3(0.45, 0.35 * side, 0.82 * side).normalized(), deg_to_rad(-c[j]))
			else:
				q = Quaternion(Vector3.RIGHT, deg_to_rad(-c[j]))
				if j == 0:
					q = Quaternion(Vector3.UP, deg_to_rad(SPREAD[i] * spread * side)) * q
			_rot(_bones[i][j], Vector3.RIGHT, q)
