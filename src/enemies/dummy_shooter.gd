class_name DummyShooter
extends TrainingDummy
## Test turret for the parry: telegraphs (red pulse + rising tone) then fires a
## slow orb at the player. Parry it back at the turret to kill it.

@export var fire_interval := 2.8
@export var telegraph_time := 0.8
@export var projectile_speed := 15.0
@export var projectile_damage := 12.0
@export var active_range := 55.0
@export var enabled := true

var _timer := 1.5
var _telegraphing := false
var _tele_t := 0.0


func _ready() -> void:
	immobile = true
	body_color = Color(0.35, 0.18, 0.25)
	super._ready()


func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	if dead or not enabled:
		return
	if frozen_t > 0.0:
		_telegraphing = false
		return
	var pl := get_tree().get_first_node_in_group("player") as PlayerController
	if pl == null or pl.global_position.distance_to(global_position) > active_range:
		return
	if _telegraphing:
		_tele_t += dt
		var pulse := 0.5 + 0.5 * sin(_tele_t * 28.0)
		_body_mat.emission = Color(1.0, 0.1, 0.1)
		_body_mat.emission_energy_multiplier = 0.8 + 2.5 * pulse * (_tele_t / telegraph_time)
		if _tele_t >= telegraph_time:
			_fire(pl)
	else:
		_timer -= dt
		if _timer <= 0.0:
			_telegraphing = true
			_tele_t = 0.0
			Juice.play("telegraph", -8.0)


func _fire(pl: PlayerController) -> void:
	_telegraphing = false
	_timer = fire_interval
	_body_mat.emission_energy_multiplier = 0.0
	var origin := global_position + Vector3(0, 1.5, 0)
	var target := pl.global_position + pl.up * 1.1
	var p := Projectile.new()
	p.damage = projectile_damage
	p.velocity = (target - origin).normalized() * projectile_speed
	get_parent().add_child(p)
	p.global_position = origin
	Juice.play("enemy_shot", -8.0)
