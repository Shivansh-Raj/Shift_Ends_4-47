class_name WhistleBlower
extends TrainingDummy
## WHISTLE-BLOWER: a small, apologetic clerk on a chair with a whistle too big for him. Stationary, in your path.
## He INHALES (comic, 0.6 s, rising tone, chest swells) then BLOWS: the Usher's pace jumps (Gap -1.5 s).
## ANY hit before the blow stops him (no Gap loss); KILLING him before he blows gives +0.5 s Gap.

signal blew
signal stopped

enum W { IDLE, INHALE, DONE, STOPPED }

const INHALE_T := 0.6

var trigger_dist := 24.0
var w := W.IDLE
var w_t := 0.0
var _player: PlayerController


func _ready() -> void:
	max_hp = 20.0
	immobile = true
	respawns = false
	body_color = Color(0.35, 0.45, 0.62)
	super._ready()
	_hp_label.visible = false
	if Game.new_art:
		for ch in get_children():
			if ch is MeshInstance3D:
				(ch as MeshInstance3D).visible = false
		body = JumperBody.new()
		body.kind = "whistle"
		body.host = self
		add_child(body)
	# the chair (visual only)
	var seat := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.7, 0.12, 0.7)
	seat.mesh = bm
	seat.material_override = PlaceholderArt.material("trim")
	seat.position = Vector3(0, 0.05, 0)
	add_child(seat)


func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	if dead or frozen_t > 0.0:
		return
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as PlayerController
		if _player == null:
			return
	w_t += dt
	match w:
		W.IDLE:
			var ahead := -_player.global_basis.z.dot(global_position - _player.global_position)
			if ahead > 0.0 and ahead < trigger_dist:
				w = W.INHALE
				w_t = 0.0
				Juice.play("whistle_inhale", -6.0)
		W.INHALE:
			Juice.telegraph_at(global_position)
			var k := clampf(w_t / INHALE_T, 0.0, 1.0)
			scale = Vector3.ONE * (1.0 + 0.45 * k)
			_body_mat.emission = Color(1.0, 0.7, 0.2)
			_body_mat.emission_energy_multiplier = 0.4 + 1.6 * k
			if w_t >= INHALE_T:
				_blow()
		W.DONE, W.STOPPED:
			scale = scale.lerp(Vector3.ONE, minf(1.0, 8.0 * dt))


func _pursuer() -> Pursuer:
	return get_tree().get_first_node_in_group("pursuer") as Pursuer


func _blow() -> void:
	w = W.DONE
	w_t = 0.0
	scale = Vector3.ONE
	_body_mat.emission_energy_multiplier = 0.0
	Juice.play("whistle_blow", -2.0)
	Juice.shake(0.35)
	Juice.flash(Color(1.0, 0.8, 0.4), 0.25)
	var p := _pursuer()
	if p:
		p.change(Pursuer.D_WHISTLE, "whistle")
	get_tree().call_group("run_level", "juice_event", "whistle")
	blew.emit()


# ------------------------------------------------------------------ gore-chaos: the modelled body
var body: JumperBody


func _own_death() -> bool:
	return body != null and Gore.active()


func _process(_dt: float) -> void:
	if body:
		body.scale = Vector3.ONE / scale.max(Vector3.ONE * 0.05)     # the inhale swell is drawn by the clip, not a balloon


func _die() -> void:
	if body:
		var p := get_tree().get_first_node_in_group("player") as PlayerController
		var d := last_info.direction if last_info else Vector3(0, 0, -1)
		body.scale = Vector3.ONE
		Gore.die(body, cause(), d, p.velocity if p else Vector3.ZERO, get_parent())
		body = null
	super._die()


func take_hit(info: DamageInfo) -> bool:
	if body and not dead:
		body.hit(info.direction, 1.0)
		Gore.hit(aim_point(), info.direction, info.heavy, body, info)
	var before := w
	var killed := super.take_hit(info)
	if before == W.INHALE and not killed:
		w = W.STOPPED
		_body_mat.emission_energy_multiplier = 0.0
		Juice.play("hit_weak", -6.0, 0.6)
		stopped.emit()
	elif killed and before in [W.IDLE, W.INHALE]:
		var p := _pursuer()
		if p:
			p.change(Pursuer.D_WHISTLE_KILL, "whistle_kill")
		stopped.emit()
	return killed


func inhaling() -> bool:
	return w == W.INHALE
