class_name Echo
extends TrainingDummy
## ECHO - remembers the last way you hurt it and shrugs that off.
## Categories: MELEE, GUN, FREEZE, IGNITE.  Hit it with the same category twice in a row and the
## second hit does only 25%.  Switch categories and you do full damage again.  It glows the colour
## of the category it currently resists, with a label.  A DETONATION is never resisted (the combo
## is the answer to everything).  It keeps its distance, strafes and fires parry-able orbs.

const CATS := ["melee", "gun", "freeze", "ignite"]
const COLORS := {
	"melee": Color(1.0, 0.85, 0.3), "gun": Color(0.75, 0.5, 1.0),
	"freeze": Color(0.4, 0.9, 1.0), "ignite": Color(1.0, 0.5, 0.15), "": Color(0.6, 0.6, 0.65),
}

static var cfg: EnemyConfig

var countering := ""
var _fire_t := 1.5
var _tele := -1.0
var _strafe := 1.0
var _tag: Label3D
var _player: PlayerController


func _ready() -> void:
	if cfg == null:
		cfg = load("res://config/enemies.tres")
	max_hp = cfg.echo_hp
	respawns = false
	body_color = Color(0.3, 0.3, 0.38)
	super._ready()
	_strafe = 1.0 if randf() < 0.5 else -1.0
	_tag = Label3D.new()
	_tag.font_size = 40
	_tag.pixel_size = 0.008
	_tag.outline_size = 10
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.no_depth_test = true
	_tag.shaded = false
	_tag.position = Vector3(0, 2.75, 0)
	add_child(_tag)
	_hp_label.position.y = 2.35
	_update_tag()


static func category_of(info: DamageInfo) -> String:
	match info.kind:
		"melee", "heavy": return "melee"
		"gun", "reflect": return "gun"
		"burn", "ignite": return "ignite"
		"freeze": return "freeze"
	return ""


func _update_tag() -> void:
	_tag.text = "RESISTS %s" % countering.to_upper() if countering != "" else "..."
	_tag.modulate = COLORS[countering]


func _hit_mult(info: DamageInfo) -> float:
	if info.kind == "blast":
		return 1.0          # the combo ignores resistance (and does not teach it anything)
	var cat := category_of(info)
	if cat == "":
		return 1.0
	var m := cfg.echo_resist if cat == countering else 1.0
	if cat != countering:
		countering = cat    # it learns the new category AFTER this hit lands
		_update_tag()
	return m


func apply_freeze(dur: float) -> void:
	var resisted := countering == "freeze"
	super.apply_freeze(dur * (cfg.echo_resist if resisted else 1.0))
	if not resisted:
		countering = "freeze"
		_update_tag()
		Fx.popup("FREEZE", global_position + Vector3(0, 2.2, 0), COLORS["freeze"])
	else:
		Fx.popup("RESISTED", global_position + Vector3(0, 2.2, 0), COLORS["freeze"])


func apply_ignite(dur: float, dps: float) -> void:
	var resisted := countering == "ignite"
	super.apply_ignite(dur, dps * (cfg.echo_resist if resisted else 1.0))
	if not resisted:
		countering = "ignite"
		_update_tag()
	else:
		Fx.popup("RESISTED", global_position + Vector3(0, 2.2, 0), COLORS["ignite"])


func _on_frozen() -> void:
	_tele = -1.0
	_fire_t = cfg.echo_fire_interval


func _flash_tick(dt: float) -> void:
	super._flash_tick(dt)
	if _flash > 0.0 or frozen_t > 0.0 or burn_t > 0.0:
		return
	if _tele >= 0.0:
		var pulse := 0.5 + 0.5 * sin(_tele * 30.0)
		_body_mat.emission = Color(1.0, 0.1, 0.1)
		_body_mat.emission_energy_multiplier = 1.0 + 2.5 * pulse
	else:
		_body_mat.emission = COLORS[countering]
		_body_mat.emission_energy_multiplier = 0.9 if countering != "" else 0.0


func _move_tick(dt: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as PlayerController
	var up := -Game.gravity_dir
	up_direction = up
	var airborne := launched or not is_on_floor()
	var want := Vector3.ZERO
	if _player and not airborne:
		var to := _player.global_position - global_position
		to -= up * to.dot(up)
		var dist := to.length()
		var dir := to / dist if dist > 0.01 else Vector3.FORWARD
		var sc := basis.get_scale()
		basis = basis.orthonormalized().slerp(Basis.looking_at(-dir, up), clampf(8.0 * dt, 0.0, 1.0)).scaled(sc)
		if _tele < 0.0:
			var tang := up.cross(dir) * _strafe
			var radial := 0.0
			if dist < cfg.echo_keep_distance - 2.0:
				radial = -1.0
			elif dist > cfg.echo_keep_distance + 2.0:
				radial = 1.0
			want = (tang * 0.7 + dir * radial).normalized() * cfg.echo_speed * Rules.mod("enemy_speed")
			_fire_t -= dt
			if _fire_t <= 0.0:
				_tele = 0.0
				Juice.play("telegraph", -8.0, 0.8)
		else:
			_tele += dt
			if _tele >= cfg.echo_telegraph:
				_fire()
				_tele = -1.0
				_fire_t = cfg.echo_fire_interval
				_strafe = -_strafe
	velocity += Game.gravity_dir * 30.0 * Rules.mod("gravity_scale") * (launch_gravity_scale if launched else 1.0) * dt
	var v_up := velocity.dot(up)
	var h := velocity - up * v_up
	h = h * exp(-1.0 * dt) if airborne else h.move_toward(want, 40.0 * dt)
	velocity = h + up * v_up
	move_and_slide()
	if is_on_floor() and velocity.dot(up) <= 0.1:
		launched = false


func _fire() -> void:
	var origin := global_position + Vector3(0, 1.5, 0)
	var target := _player.global_position + _player.up * 1.1
	var p := Projectile.new()
	p.damage = cfg.echo_damage
	p.velocity = (target - origin).normalized() * cfg.echo_orb_speed
	get_parent().add_child(p)
	p.global_position = origin
	Juice.play("enemy_shot", -8.0, 0.8)
