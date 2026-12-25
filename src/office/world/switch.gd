class_name Switch
extends Interactable
## A wall switch (T2): room lights, a projector. Flipping it is an ACTION (switch {room, key, on}), so its state is world
## state (room.<id>.<key>), saved, and what assignments check (the security walk, preparing a room). Default: on.

@export var room: StringName
@export var key := "lights"
@export var what := "lights"                  ## how the prompt names it ("lights", "projector")
@export var default_on := true
var _plate: MeshInstance3D
var _led: MeshInstance3D


func _ready() -> void:
	super._ready()
	if Engine.is_editor_hint():
		return
	var plate := BoxMesh.new()
	plate.size = Vector3(0.08, 0.12, 0.015)
	_plate = MeshInstance3D.new()
	_plate.mesh = plate
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.82, 0.8, 0.72)
	_plate.material_override = pm
	add_child(_plate)
	var led := BoxMesh.new()
	led.size = Vector3(0.012, 0.012, 0.004)
	_led = MeshInstance3D.new()
	_led.mesh = led
	_led.position = Vector3(0, 0.035, 0.009)
	add_child(_led)
	Shift.state_changed.connect(func(_p: String) -> void: _sync())
	Shift.state_restored.connect(_sync)
	Shift.shift_started.connect(_sync)
	_sync()


func aim_size() -> Vector3:
	return Vector3(0.22, 0.26, 0.2)


func is_on() -> bool:
	if not Shift.active:
		return default_on
	var v: Variant = Shift.fact("%s.%s" % [room, key])
	return default_on if v == null else bool(v)


func prompt(_ctx: Dictionary) -> Dictionary:
	return {"primary": "Turn the %s %s" % [what, "off" if is_on() else "on"]}


func primary(ctx: Dictionary) -> void:
	var p: OfficePlayer = ctx.get("player", null)
	if p:
		p.hands.reach(global_position, "press")
	Juice.play("pr_coin", -24.0, 2.8)
	Shift.perform({"verb": "switch", "args": {"room": String(room), "key": key, "on": not is_on()}})


func _sync() -> void:
	if _led == null:
		return
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.4, 0.95, 0.5) if is_on() else Color(0.15, 0.12, 0.1)
	m.emission_enabled = is_on()
	m.emission = Color(0.4, 0.95, 0.5)
	_led.material_override = m
