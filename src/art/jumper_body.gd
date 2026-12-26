class_name JumperBody
extends Node3D
## The modelled body of the Waiting Room's people: the Queue Jumper, and (gore-chaos) the Crawler and the Whistle-Blower,
## which share its rig, pieces and one shader (`kind`). Wounds and cuts live in REST space (see shaders/character.gdshader).
## The Queue Jumper's visible body. Gameplay (Rusher) owns state and time; this only FOLLOWS it:
## every clip is stretched so that its commit frame lands exactly on the gameplay commit.
## Layers on top of the clips: hit spring (chest), head aim at the player, enemy-local hit-stop, frost, impact frame.

const SCENE := "res://assets/models/queue_jumper.glb"
const PARTS := ["torso", "arm_L", "arm_R", "leg_L", "leg_R", "ticket"]
## kind -> face shown (the Queue Jumper's comes from settings; the others are fixed so you can tell them apart at a glance)
const KIND_FACE := {"crawler": "doll", "whistle": "clerk"}   ## a "sitter" (Dread) gets its face from Dread
## bones a wound can be pinned to (nearest wins)
const WOUND_BONES := ["hips", "spine", "chest", "neck", "head", "uarm.L", "farm.L", "uarm.R", "farm.R", "thigh.L", "shin.L", "thigh.R", "shin.R"]
const MAX_WOUNDS := 4

var host: TrainingDummy             ## null in the gallery
var kind := "jumper"                ## jumper | crawler | whistle
var cast_who := ""                  ## 2026-12-26: the office cast member whose face it wears ("" = the runner's own faces)
var wounds: Array[Vector4] = []     ## rest-space wounds (xyz, radius), newest last
var cut := Vector4.ZERO
var frozen_pose := false            ## a spare half: holds the pose it was given, no clips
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
	for nm: String in WOUND_BONES:
		var b := _bone(nm)
		if b >= 0:
			_wb.append(b)
	for nm: String in ["farm.L", "farm.R", "finga.L", "finga.R", "fingb.L", "fingb.R"]:
		_stretch.append(_bone(nm))
	set_face(ArtLib.FACES.find(KIND_FACE[kind]) if KIND_FACE.has(kind) else Game.jumper_face)
	if CastHead.KIND_CAST.has(kind) and not frozen_pose:          # the runner's people are the office's people
		var who_list: Array = CastHead.KIND_CAST[kind]
		use_cast(String(who_list[randi() % who_list.size()]))
	(parts["whistle"] as MeshInstance3D).visible = kind == "whistle"
	(parts["ticket"] as MeshInstance3D).visible = kind == "jumper"
	play({"crawler": "crawl", "whistle": "sit", "sitter": "sit"}.get(kind, "dormant"), 0.0)
	if kind == "sitter":
		anim.advance(0.01)
		frozen_pose = true                  # too still: not even breathing
	anim.advance(randf() * 3.0)


func set_face(i: int) -> void:
	for k in ArtLib.FACES.size():
		(parts["head_" + ArtLib.FACES[k]] as MeshInstance3D).visible = k == i


## Wear an office cast member's face (CastHead): the runner's own heads are hidden.
func use_cast(who: String) -> void:
	if cast_who == who:
		return
	if parts.has("head_cast"):
		(parts["head_cast"] as MeshInstance3D).queue_free()
		parts.erase("head_cast")
	var mi := CastHead.make(who, skel)
	if mi == null:
		return
	cast_who = who
	var holder := (parts["torso"] as MeshInstance3D).get_parent()
	holder.add_child(mi)
	mi.skeleton = mi.get_path_to(skel)
	parts["head_cast"] = mi
	for k in _sent:
		mi.set_instance_shader_parameter(k, _sent[k])
	set_face(-1)


func head_part() -> MeshInstance3D:
	if parts.has("head_cast") and (parts["head_cast"] as MeshInstance3D).visible:
		return parts["head_cast"]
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


var _wb: Array[int] = []
var _stretch: Array[int] = []


func _bone(nm: String) -> int:
	var b := skel.find_bone(nm)
	return b if b >= 0 else skel.find_bone(nm.replace(".", "_"))


func _process(dt: float) -> void:
	_clock += dt
	if host and not host.dead:
		match kind:
			"crawler": _follow_crawler(dt)
			"whistle": _follow_whistle(dt)
			_: _follow(dt)
	if frozen_pose:
		pass
	elif host == null or host._hit_freeze <= 0.0:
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


## CRAWLER: hidden in its tile until it drops; skitters on all fours. Forearms and fingers a third too long.
func _follow_crawler(dt: float) -> void:
	var cr := host as Crawler
	_frozen_follow(dt)
	if host.frozen_t > 0.0:
		return
	match cr.c:
		Crawler.C.CEIL, Crawler.C.RATTLE: play("fall", 0.0)
		Crawler.C.FALL: play("fall", 0.05)
		Crawler.C.SKITTER:
			if cr.c_t < 0.18:
				play("land", 0.0, 0.18)
			else:
				play("crawl", 0.06)
				var v := cr.velocity
				anim.speed_scale = clampf(Vector2(v.x, v.z).length() / 5.0, 0.8, 2.2)


## WHISTLE-BLOWER: sits bolt upright; the inhale is exactly the gameplay tell (0.6 s), then the blow.
func _follow_whistle(dt: float) -> void:
	var wb := host as WhistleBlower
	_frozen_follow(dt)
	if host.frozen_t > 0.0:
		return
	match wb.w:
		WhistleBlower.W.IDLE: play("sit", 0.2)
		WhistleBlower.W.INHALE:
			play("inhale", 0.0, WhistleBlower.INHALE_T)
			bib = clampf(wb.w_t / WhistleBlower.INHALE_T, 0.0, 1.0)
		WhistleBlower.W.DONE:
			play("blow", 0.0)
			bib = 0.0
		WhistleBlower.W.STOPPED:
			play("slump", 0.05)
			bib = 0.0


func _frozen_follow(dt: float) -> void:
	var frozen := host.frozen_t > 0.0
	freeze_speed = move_toward(freeze_speed, 0.0 if frozen else 1.0, dt / 0.05)
	frost = move_toward(frost, 1.0 if frozen else 0.0, dt / (0.25 if frozen else 0.12))
	_param("burn", 1.0 if host.burn_t > 0.0 else 0.0)


func _follow(dt: float) -> void:
	var r := host as Rusher
	if r == null:
		return
	var frozen := host.frozen_t > 0.0
	freeze_speed = move_toward(freeze_speed, 0.0 if frozen else 1.0, dt / 0.05)
	frost = move_toward(frost, 1.0 if frozen else 0.0, dt / (0.25 if frozen else 0.12))
	_param("burn", 1.0 if host.burn_t > 0.0 else 0.0)
	if frozen:
		bib = 0.0
		return
	var st: int = r.st
	if r.launched:
		play("launch", 0.03)
		if not anim.is_playing() or anim.current_animation_position > anim.current_animation_length - 0.02:
			anim.seek(14.0 / 30.0)       # keep paddling until it lands
		bib = 0.0
		_last_st = -1
		return
	match st:
		Rusher.St.CHASE, Rusher.St.CIRCLE:
			if r.dormant:
				play("dormant", 0.0)
			else:
				if _was_dormant:
					play("run", 0.0)       # THE SNAP: stillness to full motion with no ease-in at all
				else:
					play("run", 0.10)
				var v := r.velocity
				anim.speed_scale = clampf(Vector2(v.x, v.z).length() / 11.0, 0.75, 1.7)
			bib = 0.12 + 0.05 * sin(_clock * 2.0)
		Rusher.St.TELEGRAPH:
			if _last_st != st:
				play("telegraph", 0.0, r.telegraph_time(), true)
			bib = 1.0 if fmod(r.st_t, 0.14) < 0.09 else 0.25
		Rusher.St.LUNGE:
			if _last_st != st:
				play("lunge", 0.0, Rusher.cfg.rusher_lunge_time, true)
			bib = 1.0
		Rusher.St.RECOVER:
			if _last_st != st:
				play("recover", 0.04, Rusher.cfg.rusher_recover, true)
			bib = 0.0
		Rusher.St.FLINCH:
			if _last_st != st or r.st_t < dt:
				play(_flinch, 0.0, maxf(Rusher.cfg.rusher_flinch, 0.2), true)
			bib = 0.0
		Rusher.St.STUN:
			play("stun", 0.05)
			bib = 0.0
	if st != Rusher.St.CHASE and st != Rusher.St.CIRCLE:
		anim.speed_scale = 1.0
	_was_dormant = r.dormant
	_last_st = st


func _layers(dt: float) -> void:
	if kind == "crawler":
		for b in _stretch:
			if b >= 0:
				skel.set_bone_pose_scale(b, Vector3(1.0, 1.35, 1.0))
	# hit spring on the chest: critically weighted, works during any clip (so a blow mid-lunge still reads)
	_spring_v += (-_spring * 260.0 - _spring_v * 17.0) * dt
	_spring += _spring_v * dt
	_spring = _spring.limit_length(0.6)
	if _spring.length() > 0.002:
		_add_rotation(_b_chest, Quaternion(_spring.normalized(), _spring.length()))
	# aim the face at the player during the tell and the lunge (and, a beat too late, while it recovers)
	var want := 0.0
	var rh := host as Rusher
	if rh and rh._player and not rh.launched and rh.frozen_t <= 0.0:
		want = 1.0 if rh.st in [Rusher.St.TELEGRAPH, Rusher.St.LUNGE] else 0.0
	_look = move_toward(_look, want, dt / 0.06)
	if _look > 0.0 and rh and rh._player:
		var eye := rh._player.camera.global_position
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


# ------------------------------------------------------------------ gore-chaos: wounds and cuts (looks only)

## world point -> the body's REST space, through the nearest deforming bone (so the mark stays on that bone)
func to_rest(world: Vector3) -> Vector3:
	var pl := skel.global_transform.affine_inverse() * world
	var best := -1
	var bd := 1e9
	for b in _wb:
		var o := skel.get_bone_global_pose(b).origin
		var d := o.distance_squared_to(pl)
		var ch := skel.get_bone_children(b)
		if ch.size() > 0:
			d = minf(d, (o + skel.get_bone_global_pose(ch[0]).origin).distance_squared_to(pl * 2.0) * 0.25)
		if d < bd:
			bd = d
			best = b
	if best < 0:
		return pl
	return skel.get_bone_global_rest(best) * (skel.get_bone_global_pose(best).affine_inverse() * pl)


## radius > 0 tears a hole, < 0 only soaks a stain. The oldest of MAX_WOUNDS heals over (is replaced).
func add_wound(world: Vector3, radius: float) -> void:
	add_rest_wound(to_rest(world), radius)


func add_rest_wound(rp: Vector3, radius: float) -> void:
	wounds.append(Vector4(rp.x, rp.y, rp.z, radius))
	while wounds.size() > MAX_WOUNDS:
		wounds.pop_front()
	for i in MAX_WOUNDS:
		_param("wound%d" % i, wounds[i] if i < wounds.size() else Vector4.ZERO)


## cut the body along a plane (given in the world): everything on the `normal` side is gone from THIS body
func set_cut(world_point: Vector3, world_normal: Vector3, bone := "chest") -> void:
	var b := _bone(bone)
	var m := skel.get_bone_global_rest(b) * skel.get_bone_global_pose(b).affine_inverse() * skel.global_transform.affine_inverse()
	var rp := m * world_point
	var rn := (m.basis * world_normal).normalized()
	set_rest_cut(Vector4(rn.x, rn.y, rn.z, rn.dot(rp)))


func set_rest_cut(c: Vector4) -> void:
	cut = c
	_param("cut", c)


func set_crumple(k: float) -> void:
	_param("crumple", k)


## copy pose, wounds and look from another body (the far half of a cut)
func mirror_from(o: JumperBody) -> void:
	if o.cast_who != "" and cast_who != o.cast_who:
		use_cast(o.cast_who)
	for b in skel.get_bone_count():
		skel.set_bone_pose(b, o.skel.get_bone_pose(b))
	for k: String in o.parts:
		(parts[k] as MeshInstance3D).visible = (o.parts[k] as MeshInstance3D).visible
	wounds = o.wounds.duplicate()
	for i in MAX_WOUNDS:
		_param("wound%d" % i, wounds[i] if i < wounds.size() else Vector4.ZERO)
	_param("frost", o.frost)
	global_transform = o.global_transform
