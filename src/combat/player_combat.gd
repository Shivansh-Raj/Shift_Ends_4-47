class_name PlayerCombat
extends Node
## Player combat: 3-hit sword combo, launcher (hold attack), parry, revolver.
## Movement is never locked: you can dash/jump/slide out of recovery, and the
## swing's lunge is just a small impulse. Tuning: config/combat.tres.
##
##   LMB tap  : combo hit 1 -> 2 -> 3 (finisher)     LMB hold : launcher
##   RMB      : revolver                              V        : parry (reflects projectiles)

signal hit_landed(kind: String, weak: bool, killed: bool)
signal parried
signal detonated(count: int, kills: int)
signal swing_started(index: int)

enum S { IDLE, WINDUP, ACTIVE, RECOVER, H_WINDUP, H_ACTIVE, H_RECOVER, P_ACTIVE, P_RECOVER }

var player: PlayerController
var cfg: CombatConfig
var viewmodel: Viewmodel
var revolver: Revolver
var powers: Powers

var state := S.IDLE
var _timer := 0.0
var _swing := 0                  ## index (0..2) of the current swing
var _next_combo := 0             ## index the next tap will use
var _combo_expire := 0.0
var _now := 0.0
var _hit_set := {}
var _hold := 0.0
var _heavy_done := false         ## one launcher per hold
var _weave_until := -1.0
var _riposte_until := -1.0
var _swing_hit := false
const PARRY_WAVE_RADIUS := 11.0


func _ready() -> void:
	if cfg == null:
		cfg = load("res://config/combat.tres")
	viewmodel = HandsView.new() if Game.new_art else Viewmodel.new()
	viewmodel.name = "Viewmodel"
	viewmodel.player = player
	player.camera.add_child(viewmodel)
	revolver = Revolver.new()
	revolver.name = "Revolver"
	revolver.combat = self
	add_child(revolver)
	powers = Powers.new()
	powers.name = "Powers"
	powers.combat = self
	add_child(powers)


# ------------------------------------------------------------------ queries

func is_swinging() -> bool:
	return state in [S.WINDUP, S.ACTIVE, S.H_WINDUP, S.H_ACTIVE]


func can_shoot() -> bool:
	return not is_swinging()


func weave_active() -> bool:
	return _now < _weave_until


func parry_active() -> bool:
	return state == S.P_ACTIVE


# -------------------------------------------------------------------- tick

func _physics_process(dt: float) -> void:
	_now += dt
	if InputRouter.held("attack"):
		_hold += dt
	else:
		_hold = 0.0
		_heavy_done = false
	_advance(dt)
	_try_actions()
	revolver.tick(dt)
	powers.tick(dt)


func _advance(dt: float) -> void:
	_timer += dt
	match state:
		S.WINDUP:
			if _timer >= cfg.per_hit("windup", _swing):
				_enter(S.ACTIVE)
				_apply_lunge()
		S.ACTIVE:
			_scan_light()
			if _timer >= cfg.per_hit("active", _swing):
				_enter(S.RECOVER)
		S.RECOVER:
			if _timer >= cfg.per_hit("recover", _swing):
				_enter(S.IDLE)
				_combo_expire = _now + cfg.combo_window
				if _swing == 2:
					_next_combo = 0
		S.H_WINDUP:
			if _timer >= cfg.heavy_windup:
				_enter(S.H_ACTIVE)
				Juice.play("launch", -6.0)
		S.H_ACTIVE:
			_scan_heavy()
			if _timer >= cfg.heavy_active:
				_enter(S.H_RECOVER)
		S.H_RECOVER:
			if _timer >= cfg.heavy_recover:
				_enter(S.IDLE)
				_next_combo = 0
		S.P_ACTIVE:
			_scan_parry()
			if _timer >= cfg.parry_window:
				_enter(S.P_RECOVER)
		S.P_RECOVER:
			if _timer >= cfg.parry_recover:
				_enter(S.IDLE)
		S.IDLE:
			if _now > _combo_expire:
				_next_combo = 0


func _enter(s: S) -> void:
	state = s
	_timer = 0.0


func _can_start_action() -> bool:
	if state == S.IDLE:
		return true
	if state == S.RECOVER:
		return _timer >= cfg.per_hit("recover", _swing) * cfg.cancel_fraction
	return false


func _try_actions() -> void:
	# parry: highest priority, can interrupt recoveries
	if InputRouter.buffered("parry", 0.1) and (_can_start_action() or state in [S.RECOVER, S.H_RECOVER]):
		InputRouter.consume("parry")
		_start_parry()
		return
	# launcher: attack held long enough
	if Rules.mod("melee_on") < 0.5:
		return
	if InputRouter.held("attack") and _hold >= cfg.heavy_hold_time and not _heavy_done and _can_start_action():
		_heavy_done = true
		InputRouter.consume("attack")
		_start_heavy()
		return
	if InputRouter.buffered("attack", cfg.attack_buffer) and _can_start_action():
		InputRouter.consume("attack")
		var idx := _next_combo if (_now <= _combo_expire or state == S.RECOVER) else 0
		_start_swing(idx)


# ------------------------------------------------------------------- actions

func _start_swing(idx: int) -> void:
	_swing = idx
	_next_combo = (idx + 1) % 3
	_hit_set.clear()
	_swing_hit = false
	_enter(S.WINDUP)
	viewmodel.play_melee(idx, cfg.per_hit("windup", idx), cfg.per_hit("active", idx), cfg.per_hit("recover", idx))
	Juice.play("swing", -9.0, 1.0 + idx * 0.12)
	swing_started.emit(idx)


func _apply_lunge() -> void:
	var d := _flat_look()
	player.add_impulse(d * cfg.per_hit("lunge", _swing))


func _start_heavy() -> void:
	_hit_set.clear()
	_swing_hit = false
	_enter(S.H_WINDUP)
	viewmodel.play_heavy(cfg.heavy_windup, cfg.heavy_active, cfg.heavy_recover)
	Juice.play("swing", -9.0, 0.7)


func _start_parry() -> void:
	_enter(S.P_ACTIVE)
	viewmodel.play_parry(cfg.parry_window, cfg.parry_recover)
	Juice.play("parry_ready", -8.0)
	Juice.flash(Color(0.5, 1.0, 1.0), 0.12)   # visible tell: you are in the parry window


func _flat_look() -> Vector3:
	var f := -player.camera.global_basis.z
	f -= player.up * f.dot(player.up)
	return f.normalized() if f.length() > 0.01 else -player.basis.z


# ------------------------------------------------------------------- scanning

func _targets(reach: float, radius: float) -> Array:
	var cone := cfg.cone_dot
	if Game.run_mode:
		reach *= cfg.run_reach_mult      # at speed the sword passes through: longer reach, much wider cone
		cone = minf(cone, cfg.run_cone_dot)
	var cam := player.camera
	var eye := cam.global_position
	var look := -cam.global_basis.z
	var space := player.get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = radius
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY, eye + look * (reach - radius * 0.6))
	q.collision_mask = PlayerController.LAYER_ENEMY
	q.exclude = [player.get_rid()]
	var out := []
	for r in space.intersect_shape(q, 16):
		var c: Object = r.collider
		if c == null or _hit_set.has(c) or not c.has_method("take_hit"):
			continue
		var p: Vector3 = c.call("aim_point") if c.has_method("aim_point") else (c as Node3D).global_position
		var to := p - eye
		if to.length() > reach + radius + 0.6:
			continue
		if look.dot(to.normalized()) < cone and to.length() > 1.2:
			continue
		out.append(c)
	return out


func _scan_light() -> void:
	for c in _targets(cfg.reach, cfg.radius):
		_hit_set[c] = true
		var dmg := cfg.per_hit("dmg", _swing)
		if _now < _riposte_until:
			dmg *= cfg.riposte_mult
			_riposte_until = -1.0
		var info := DamageInfo.new()
		info.amount = dmg
		info.kind = "melee"
		info.heavy = _swing == 2
		info.source_pos = player.global_position
		info.direction = _flat_look()
		info.knockback = cfg.per_hit("knock", _swing)
		var killed: bool = c.take_hit(info)
		_on_melee_hit(c, killed, _swing == 2, cfg.per_hit("hitstop", _swing))


func _scan_heavy() -> void:
	var hit_any := false
	for c in _targets(cfg.reach * cfg.heavy_reach_mult, cfg.radius * 1.15):
		_hit_set[c] = true
		var dmg := cfg.heavy_damage
		if _now < _riposte_until:
			dmg *= cfg.riposte_mult
			_riposte_until = -1.0
		var info := DamageInfo.new()
		info.amount = dmg
		info.kind = "heavy"
		info.heavy = true
		info.source_pos = player.global_position
		info.direction = _flat_look()
		info.knockback = 2.0
		info.launch = cfg.heavy_launch
		var killed: bool = c.take_hit(info)
		_on_melee_hit(c, killed, true, cfg.heavy_hitstop)
		hit_any = true
	if hit_any:
		player.add_impulse(player.up * cfg.heavy_player_hop)
		Juice.pulse(0.35, 0.01)


func _on_melee_hit(c: Object, killed: bool, big: bool, stop: float) -> void:
	_swing_hit = true
	viewmodel.contact(big)
	if killed and Game.run_mode:
		viewmodel.finisher()
	_weave_until = _now + cfg.weave_window
	Juice.hitstop_on(c, stop * (1.4 if killed else 1.0))
	Juice.shake(0.35 if big else 0.18)
	Juice.play("hit_heavy" if big else "hit", -4.0)
	if big:
		Juice.flash(Color.WHITE, 0.22)
	var pos: Vector3 = c.call("aim_point") if c.has_method("aim_point") else (c as Node3D).global_position
	Fx.burst(player.get_parent(), pos, Color(0.85, 0.7, 1.0), 14 if big else 8, 6.0)
	hit_landed.emit("heavy" if big else "melee", false, killed)


# ---------------------------------------------------------------------- parry

func _scan_parry() -> void:
	var eye := player.camera.global_position
	var look := -player.camera.global_basis.z
	for n in get_tree().get_nodes_in_group("projectile"):
		var pr := n as Projectile
		if pr == null or pr.owner_kind != "enemy":
			continue
		var to := pr.global_position - eye
		if to.length() > cfg.parry_radius or look.dot(to.normalized()) < -0.1:
			continue
		_parry_success(pr)
		return
	# Run Mode: a parry also rings a Parry Bell in front of you
	if Game.run_mode:
		for b in get_tree().get_nodes_in_group("bell"):
			var to2: Vector3 = (b as Node3D).global_position - eye
			if to2.length() <= cfg.parry_radius * 2.2 and look.dot(to2.normalized()) > 0.3 and b.has_method("ring") and b.ring("parry"):
				_parry_effects((b as Node3D).global_position)
				return


## Called by melee attackers at the moment their hit would land. True = parried.
func intercept(attacker_pos: Vector3) -> bool:
	if state != S.P_ACTIVE:
		return false
	_parry_effects(attacker_pos)
	return true


func _parry_effects(at: Vector3) -> void:
	viewmodel.parry_success()
	_riposte_until = _now + cfg.riposte_window
	player.refund_dash()
	_enter(S.IDLE)
	_next_combo = 0
	Juice.hitstop(cfg.parry_hitstop)
	if Game.run_mode:
		_lane_shockwave(at)
	Juice.shake(0.45)
	Juice.flash(Color(0.6, 1.0, 1.0), 0.35)
	Juice.pulse(0.5, 0.02)
	Juice.play("parry", -3.0)
	Juice.play("reflect", -8.0)
	Fx.burst(player.get_parent(), at, Color(0.6, 1.0, 1.0), 18, 7.0)
	Fx.light_flash(player.get_parent(), at, Color(0.6, 1.0, 1.0), 4.0, 9.0, 0.12)
	parried.emit()


## Run Mode: a successful parry sends a shockwave down the lane: it STUNS rushers and damages everything else in front of you.
func _lane_shockwave(at: Vector3) -> void:
	var eye := player.camera.global_position
	var fwd := _flat_look()
	Fx.shockwave(player.global_position + Vector3(0, 0.3, 0), Color(0.6, 1.0, 1.0), PARRY_WAVE_RADIUS, 0.45)
	for e in get_tree().get_nodes_in_group("enemy"):
		if not (e is TrainingDummy) or e.dead:
			continue
		var to: Vector3 = (e as Node3D).global_position - player.global_position
		if to.length() > PARRY_WAVE_RADIUS or fwd.dot(to.normalized()) < -0.2:
			continue
		if e.has_method("stun"):
			e.call("stun")
		var info := DamageInfo.new()
		info.amount = 20.0
		info.kind = "shock"
		info.direction = to.normalized()
		info.knockback = 7.0
		info.source_pos = at
		var killed: bool = e.take_hit(info)
		if killed:
			hit_landed.emit("shock", false, true)


func _parry_success(pr: Projectile) -> void:
	var eye := player.camera.global_position
	var look := -player.camera.global_basis.z
	# reflect toward the enemy nearest the crosshair, else straight ahead
	var best_dir := look
	var best_dot := 0.85
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is TrainingDummy and e.dead:
			continue
		var p: Vector3 = e.call("aim_point")
		var d := (p - eye).normalized()
		if look.dot(d) > best_dot:
			best_dot = look.dot(d)
			best_dir = d
	pr.reflect(best_dir, cfg.reflect_speed_mult, cfg.reflect_damage)
	_parry_effects(pr.global_position)
