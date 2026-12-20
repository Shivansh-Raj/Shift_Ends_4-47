class_name Fx
extends RefCounted
## One-shot visual effects, POOLED. Creating nodes/materials/lights at runtime
## caused multi-hundred-ms shader-compile hitches in the Compatibility renderer,
## so every effect instance is created once (Fx.attach), pre-warmed on screen
## (Fx.prewarm) and then only recycled. Nothing is allocated per hit.

const BURSTS_SMALL := 8
const BURSTS_BIG := 4
const LIGHTS := 5
const TRACERS := 6
const POPUPS := 10
const RINGS := 3
const SMALL := 10
const BIG := 26

static var _root: Node3D
static var _small: Array[CPUParticles3D] = []
static var _big: Array[CPUParticles3D] = []
static var _lights: Array[OmniLight3D] = []
static var _light_until: Array[float] = []
static var _tracers: Array[MeshInstance3D] = []
static var _popups: Array[Label3D] = []
static var _rings: Array[MeshInstance3D] = []
static var _i_ring := 0
static var _i_small := 0
static var _i_big := 0
static var _i_light := 0
static var _i_tracer := 0
static var _i_popup := 0
static var _updater: _Updater


class _Updater extends Node:
	func _process(_dt: float) -> void:
		var now := Time.get_ticks_msec() / 1000.0
		for i in Fx._lights.size():
			if Fx._light_until[i] > 0.0 and now >= Fx._light_until[i]:
				Fx._light_until[i] = 0.0
				Fx._lights[i].light_energy = 0.01   # stays in the scene: constant light count => no shader variant churn


## Call once from the level after it enters the tree.
static func attach(level: Node3D) -> void:
	_root = Node3D.new()
	_root.name = "FxPool"
	level.add_child(_root)
	_updater = _Updater.new()
	_root.add_child(_updater)
	_small.clear(); _big.clear(); _lights.clear(); _light_until.clear(); _tracers.clear(); _popups.clear(); _rings.clear(); _i_ring = 0
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 0.08
	for i in BURSTS_SMALL:
		_small.append(_make_burst(SMALL, box))
	for i in BURSTS_BIG:
		_big.append(_make_burst(BIG, box))
	for i in LIGHTS:
		var l := OmniLight3D.new()
		l.light_energy = 0.01
		l.omni_range = 6.0
		_root.add_child(l)
		_lights.append(l)
		_light_until.append(0.0)
	var unit := BoxMesh.new()
	unit.size = Vector3.ONE
	for i in TRACERS:
		var mi := MeshInstance3D.new()
		mi.mesh = unit
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0.85, 0.75, 1.0, 0.0)
		mi.material_override = m
		mi.visible = false
		_root.add_child(mi)
		_tracers.append(mi)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 0.5
	cyl.cap_top = false
	cyl.cap_bottom = false
	cyl.radial_segments = 32
	cyl.rings = 1
	for i in RINGS:
		var ri := MeshInstance3D.new()
		ri.mesh = cyl
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.cull_mode = BaseMaterial3D.CULL_DISABLED
		rm.albedo_color = Color(1, 1, 1, 0.0)
		ri.material_override = rm
		ri.visible = false
		ri.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_root.add_child(ri)
		_rings.append(ri)
	for i in POPUPS:
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.shaded = false
		l.outline_size = 8
		l.pixel_size = 0.006
		l.font_size = 64
		l.text = "0123456789"   # warm the glyph cache
		l.visible = false
		_root.add_child(l)
		_popups.append(l)


static func _make_burst(amount: int, mesh: Mesh) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = amount
	p.lifetime = 0.4
	p.direction = Vector3.UP
	p.spread = 180.0
	p.gravity = Vector3(0, -9.0, 0)
	var m := mesh.duplicate() as BoxMesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color.WHITE
	m.material = mat
	p.mesh = m
	p.emitting = false
	_root.add_child(p)
	return p


static func burst(parent: Node, pos: Vector3, color: Color, count := 12, speed := 5.0, life := 0.35, size := 0.08) -> void:
	if _root == null:
		return
	if Gore.active():                      # art spike: torn paper instead of coloured cubes
		Gore.spray("paper", pos, Vector3.ZERO, speed * 0.7, color.lerp(Color(0.92, 0.84, 0.66), 0.45), clampf(count / 40.0, 0.12, 0.7))
		return
	var p: CPUParticles3D
	if count > 14:
		p = _big[_i_big]
		_i_big = (_i_big + 1) % _big.size()
	else:
		p = _small[_i_small]
		_i_small = (_i_small + 1) % _small.size()
	p.global_position = pos
	p.lifetime = life
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.scale_amount_min = 0.6 * size / 0.08
	p.scale_amount_max = 1.2 * size / 0.08
	((p.mesh as BoxMesh).material as StandardMaterial3D).albedo_color = color
	p.restart()
	p.emitting = true


## Brief point light flash (muzzle flash, impacts) using a pooled light.
static func light_flash(parent: Node, pos: Vector3, color: Color, energy := 3.0, rng := 6.0, dur := 0.07) -> void:
	if _root == null:
		return
	var l := _lights[_i_light]
	_light_until[_i_light] = Time.get_ticks_msec() / 1000.0 + dur
	_i_light = (_i_light + 1) % _lights.size()
	l.global_position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng


static func tracer(from: Vector3, to: Vector3) -> void:
	var len := from.distance_to(to)
	if _root == null or len < 0.1:
		return
	var mi := _tracers[_i_tracer]
	_i_tracer = (_i_tracer + 1) % _tracers.size()
	var m := mi.material_override as StandardMaterial3D
	mi.visible = true
	mi.scale = Vector3(0.035, 0.035, len)
	mi.global_position = (from + to) * 0.5
	var up_hint := Vector3.UP if absf((to - from).normalized().dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	mi.look_at(to, up_hint)
	mi.scale = Vector3(0.035, 0.035, len)   # look_at resets scale
	m.albedo_color = Color(0.85, 0.75, 1.0, 1.0)
	var tw := mi.create_tween()
	tw.tween_property(m, "albedo_color:a", 0.0, 0.14)
	tw.tween_callback(func() -> void: mi.visible = false)


## Expanding ring (parry shockwave, bell, kill pop). Pooled; nothing is allocated.
static func shockwave(pos: Vector3, color: Color, radius := 10.0, dur := 0.4) -> void:
	if _root == null:
		return
	var ri := _rings[_i_ring]
	_i_ring = (_i_ring + 1) % _rings.size()
	var m := ri.material_override as StandardMaterial3D
	ri.visible = true
	ri.global_position = pos
	ri.scale = Vector3(0.3, 1.0, 0.3)
	m.albedo_color = Color(color.r, color.g, color.b, 0.75)
	var tw := ri.create_tween()
	tw.tween_property(ri, "scale", Vector3(radius, 1.0, radius), dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.parallel().tween_property(m, "albedo_color:a", 0.0, dur)
	tw.tween_callback(func() -> void: ri.visible = false)


static func popup(text: String, pos: Vector3, color: Color, big := false) -> void:
	if _root == null or (Gore.active() and not Game.damage_numbers):
		return
	var l := _popups[_i_popup]
	_i_popup = (_i_popup + 1) % _popups.size()
	l.text = text
	l.font_size = 88 if big else 60
	l.modulate = color
	l.global_position = pos
	l.visible = true
	var tw := l.create_tween()
	tw.tween_property(l, "global_position:y", pos.y + 1.0, 0.6)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.6).set_delay(0.25)
	tw.tween_callback(func() -> void: l.visible = false)


## Draw every pooled effect once, right in front of the camera, so their shaders
## compile now (behind the click-to-start screen) instead of mid-fight.
static func prewarm(cam: Camera3D) -> void:
	if _root == null:
		return
	var f := -cam.global_basis.z
	var p := cam.global_position + f * 1.2
	for i in 2:
		burst(_root, p, Color(1, 0.5, 0.3), 8, 1.0, 0.2)
		burst(_root, p, Color(0.6, 1, 1), 24, 1.0, 0.2)
	for i in LIGHTS:
		light_flash(_root, p, Color(1, 0.9, 0.7), 1.0, 4.0, 0.15)
	for i in TRACERS:
		tracer(p + Vector3(0, -0.2, 0), p + f * 3.0)
	for i in RINGS:
		shockwave(p, Color(1, 0.9, 0.5), 1.0, 0.2)
	popup("0123456789", p + Vector3(0, 0.3, 0), Color.WHITE, true)
	popup("0", p, Color.RED, false)
