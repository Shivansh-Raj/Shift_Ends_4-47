class_name JumperBody
extends Node3D
## The Queue Jumper's visible body. Gameplay (Rusher) owns state and time; this only FOLLOWS it:
## every clip is stretched so that its commit frame lands exactly on the gameplay commit.
## Layers on top of the clips: hit spring (chest), head aim at the player, enemy-local hit-stop, frost, impact frame.

const SCENE := "res://assets/models/queue_jumper.glb"
const PARTS := ["torso", "arm_L", "arm_R", "leg_L", "leg_R", "ticket"]

var host: Rusher                    ## null in the gallery
var skel: Skeleton3D
var anim: AnimationPlayer
var parts := {}                     ## name -> MeshInstance3D (the pre-cut pieces)
var clip := ""
var freeze_speed := 1.0             ## eases to 0 when frozen (a 3-frame stop, then rigid)
var frost := 0.0
var impact := 0.0
var bib := 0.0                      ## bib light 0..1
var _spring := Vector3.ZERO         ## extra chest rotation (radians) from hits
var _spring_v := Vector3.ZERO
var _look := 0.0
var _b_chest := -1
var _b_head := -1
var _was_dormant := true
var _last_st := -1
var _clock := randf() * 10.0
var _flinch := "flinch_front"


func _ready() -> void:
	var s: Node3D = (load(SCENE) as PackedScene).instantiate()
	add_child(s)
	skel = s.find_children("*", "Skeleton3D", true, false)[0]
	anim = s.find_children("*", "AnimationPlayer", true, false)[0]
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
		parts[String(mi.name)] = mi
		var head := String(mi.name).begins_with("head_")
		mi.material_override = ArtLib.mat(String(mi.name) if head else "jumper_body", 1.0)
		mi.extra_cull_margin = 1.0
		if String(mi.name) == "ticket" or head:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF      # tiny shadows, one draw call each per light
		mi.set_instance_shader_parameter("rim", 1.3)      # readability: warm edge against the cool room
	_b_chest = skel.find_bone("chest")
	_b_head = skel.find_bone("head")
	set_face(Game.jumper_face)
	play("dormant", 0.0)
	anim.advance(randf() * 3.0)


func set_face(i: int) -> void:
	for k in ArtLib.FACES.size():
		(parts["head_" + ArtLib.FACES[k]] as MeshInstance3D).visible = k == i


func head_part() -> MeshInstance3D:
	for f: String in ArtLib.FACES:
		if (parts["head_" + f] as MeshInstance3D).visible:
			return parts["head_" + f]
	return null


## play `name` so that it lasts exactly `dur` seconds (0 = authored speed)
func play(name: String, blend := 0.08, dur := 0.0, restart := false) -> void:
	if clip == name and not restart:
		return
	clip = name
	var sp := 1.0 if dur <= 0.0 else anim.get_animation(name).length / dur
	if restart:
		anim.stop(true)
	anim.play(name, blend, sp)


func hit(dir_world: Vector3, strength := 1.0) -> void:
	## directional: which way the blow came from, in the body's own space (+Z = the way it faces)
	impact = 1.0
	var d := global_basis.orthonormalized().inverse() * dir_world
	d.y = 0.0
	d = d.normalized() if d.length() > 0.01 else Vector3(0, 0, -1)
	if absf(d.x) > absf(d.z):
		_flinch = "flinch_left" if d.x < 0.0 else "flinch_right"     # pushed toward its right / left
	else:
		_flinch = "flinch_front" if d.z < 0.0 else "flinch_back"
	_spring_v += Vector3(d.z, 0.0, -d.x) * 14.0 * strength


func _process(dt: float) -> void:
	_clock += dt
	if host and not host.dead:
		_follow(dt)
	if host == null or host._hit_freeze <= 0.0:
		anim.advance(dt * freeze_speed)
	_layers(dt)
	_param("impact", 1.0 if impact > 0.0 else 0.0)
	_param("frost", frost)
	_param("glow", Color(1.0, 0.13, 0.03, snappedf(bib * 2.4, 0.05)))
	if impact > 0.0:
		impact -= dt / 0.034             # two frames at 60


var _sent := {}

## only talk to the renderer when a value changed (12 enemies x 9 pieces x 4 values per frame adds up)
func _param(k: String, v: Variant) -> void:
	if _sent.get(k) == v:
		return
	_sent[k] = v
	for mi: MeshInstance3D in parts.values():
		mi.set_instance_shader_parameter(k, v)


func _follow(dt: float) -> void:
	var frozen := host.frozen_t > 0.0
	freeze_speed = move_toward(freeze_speed, 0.0 if frozen else 1.0, dt / 0.05)
	frost = move_toward(frost, 1.0 if frozen else 0.0, dt / (0.25 if frozen else 0.12))
	_param("burn", 1.0 if host.burn_t > 0.0 else 0.0)
	if frozen:
		bib = 0.0
		return
	var st: int = host.st
	if host.launched:
		play("launch", 0.03)
		if not anim.is_playing() or anim.current_animation_position > anim.current_animation_length - 0.02:
			anim.seek(14.0 / 30.0)       # keep paddling until it lands
		bib = 0.0
		_last_st = -1
		return
	match st:
		Rusher.St.CHASE, Rusher.St.CIRCLE:
			if host.dormant:
				play("dormant", 0.0)
			else:
				if _was_dormant:
					play("run", 0.0)       # THE SNAP: stillness to full motion with no ease-in at all
				else:
					play("run", 0.10)
				var v := host.velocity
				anim.speed_scale = clampf(Vector2(v.x, v.z).length() / 11.0, 0.75, 1.7)
			bib = 0.12 + 0.05 * sin(_clock * 2.0)
		Rusher.St.TELEGRAPH:
			if _last_st != st:
				play("telegraph", 0.0, host.telegraph_time(), true)
			bib = 1.0 if fmod(host.st_t, 0.14) < 0.09 else 0.25
		Rusher.St.LUNGE:
			if _last_st != st:
				play("lunge", 0.0, Rusher.cfg.rusher_lunge_time, true)
			bib = 1.0
		Rusher.St.RECOVER:
			if _last_st != st:
				play("recover", 0.04, Rusher.cfg.rusher_recover, true)
			bib = 0.0
		Rusher.St.FLINCH:
			if _last_st != st or host.st_t < dt:
				play(_flinch, 0.0, maxf(Rusher.cfg.rusher_flinch, 0.2), true)
			bib = 0.0
		Rusher.St.STUN:
			play("stun", 0.05)
			bib = 0.0
	if st != Rusher.St.CHASE and st != Rusher.St.CIRCLE:
		anim.speed_scale = 1.0
	_was_dormant = host.dormant
	_last_st = st


func _layers(dt: float) -> void:
	# hit spring on the chest: critically weighted, works during any clip (so a blow mid-lunge still reads)
	_spring_v += (-_spring * 260.0 - _spring_v * 17.0) * dt
	_spring += _spring_v * dt
	_spring = _spring.limit_length(0.6)
	if _spring.length() > 0.002:
		_add_rotation(_b_chest, Quaternion(_spring.normalized(), _spring.length()))
	# aim the face at the player during the tell and the lunge (and, a beat too late, while it recovers)
	var want := 0.0
	if host and host._player and not host.launched and host.frozen_t <= 0.0:
		want = 1.0 if host.st in [Rusher.St.TELEGRAPH, Rusher.St.LUNGE] else 0.0
	_look = move_toward(_look, want, dt / 0.06)
	if _look > 0.0 and host and host._player:
		var eye := host._player.camera.global_position
		var h := skel.global_transform * skel.get_bone_global_pose(_b_head).origin
		var to := global_basis.orthonormalized().inverse() * (eye - h)
		var yaw := clampf(atan2(to.x, to.z), -1.2, 1.2) * _look
		_add_rotation(_b_head, Quaternion(Vector3.UP, yaw * 0.8))


## rotate a bone about an axis given in the BODY's space, on top of the clip
func _add_rotation(b: int, q: Quaternion) -> void:
	if b < 0:
		return
	var par := skel.get_bone_parent(b)
	var pg := skel.get_bone_global_pose(par).basis.get_rotation_quaternion() if par >= 0 else Quaternion.IDENTITY
	var g := skel.get_bone_global_pose(b).basis.get_rotation_quaternion()
	skel.set_bone_pose_rotation(b, (pg.inverse() * q * g).normalized())
