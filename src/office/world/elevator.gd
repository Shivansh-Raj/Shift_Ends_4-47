class_name Elevator
extends Node3D
## A lift between the floors (docs/office/expansion_floors.md §4). Physical, not a teleport: a shaft, a CAR that really
## travels between the floors (carrying the player), centre-opening car doors and landing doors on every floor, a call
## button and an indicator on each landing, a button panel, indicator and occupancy display in the car, a cabin light.
## Local frame: the shaft's centre on the lowest floor; the doors face +z (the lobby).
## Game state goes through Shift: call_lift {lift, floor} and ride {lift, to} (the ride is POLICY-JUDGED: FAC-031 access,
## SEC-014 service lift for confidential paper, ELV-002 hours). The car's floor is world state (saved); the travel is
## presentation. Anomalies (content/lifts.json) are rare, one per ride at most, and change nothing.
##   timing  doors 1.1 s · travel |dy| / 0.9 m/s eased (4 m: about 5.5 s) · doors stay open 6 s, longer while you stand in them

@export var object_id: StringName = &"obj.lift_a"
@export var display_name := "LIFT A"
@export var kind := "passenger"                         ## passenger | service (a policy tag)
@export var floor_heights: PackedFloat32Array = [0.0, 4.0]
@export var floor_names: PackedStringArray = ["1 · OPERATIONS", "2 · ADMINISTRATION"]
@export var lobbies: PackedStringArray = ["room.lobby_1", "room.lobby_2"]

const W := 1.3                       ## car interior width
const D := 1.4                       ## car interior depth
const H := 2.3                       ## car interior height
const DOOR_W := 0.9
const DOOR_H := 2.1
const DOOR_T := 1.1                  ## seconds to open or close
const SPEED := 0.9

var car: AnimatableBody3D
var car_doors: Array[Node3D] = []    ## [left, right] on the car
var landing_doors := []              ## per floor: [left, right]
var landing_ind: Array[Label3D] = []
var car_ind: Label3D
var occupancy: Label3D
var cabin_light: OmniLight3D
var panel: LiftControl
var calls: Array[LiftControl] = []
var hum: AudioStreamPlayer3D

var floor_i := 0                     ## where the car is (or last was)
var target_i := -1                   ## where it is going (-1 = nowhere)
var doors := 0.0                     ## 0 shut .. 1 open
var door_goal := 0.0
var state := "idle"                  ## idle | opening | open | closing | moving
var selected := 1                    ## the panel's chosen floor index
var _open_t := 0.0
var _move_from := 0.0
var _move_t := 0.0
var _move_len := 1.0
var _anomaly := {}
var _refused := ""                   ## playtest F9: why the last ride was refused (shown on the panel)
var _idle_in := 0.0
var buttons: Array[MeshInstance3D] = []   ## the car panel's floor buttons (R1: one may already be lit)
var _echo_lit := -1
var _echo_in := 0.0
var _echo_prev: Material
var _was_inside := false
var overload := 0.0                  ## T3: >0 while the car "counts" passengers that are not there (seconds since it began)
var _over_n := 1
var _over_full := 0.0
var crowded := false                 ## H5: you stayed in the overloaded car: dim light and breathing until you arrive
var _breath: AudioStreamPlayer3D
var _anom_shown := false


func _ready() -> void:
	_build_shaft()
	_build_car()
	for i in floor_heights.size():
		_build_landing(i)
	Shift.state_restored.connect(_restore)
	Shift.shift_started.connect(_restore)
	_register.call_deferred()
	_place_car(0)


func _register() -> void:
	var lob := {}
	for i in lobbies.size():
		lob[str(i + 1)] = String(lobbies[i])
	Shift.register_place(String(object_id), {"kind": "lift", "label": display_name, "tags": ["lift", kind], "lobbies": lob})


# ------------------------------------------------------------------------------------------------ building

func _mat(col: Color, metal := 0.0, rough := 0.8, emit := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metal
	m.roughness = rough
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emit
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, collide := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	if collide:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		cs.position = pos
		parent.add_child(cs)                       # (parents given a collision are bodies)
	return mi


func _build_shaft() -> void:
	var top := floor_heights[floor_heights.size() - 1] + 3.4
	var body := StaticBody3D.new()
	body.collision_layer = OfficePlayer.LAYER_WORLD
	add_child(body)
	var conc := _mat(Color(0.28, 0.29, 0.27), 0.0, 0.95)
	_box(body, Vector3(W + 0.3, top, 0.12), Vector3(0, top * 0.5, -D * 0.5 - 0.12), conc)            # back
	for s in [-1.0, 1.0]:
		_box(body, Vector3(0.12, top, D + 0.4), Vector3(s * (W * 0.5 + 0.12), top * 0.5, 0.0), conc)   # sides


func _build_car() -> void:
	car = AnimatableBody3D.new()
	car.name = "Car"
	car.collision_layer = OfficePlayer.LAYER_WORLD
	car.sync_to_physics = false
	add_child(car)
	var steel := _mat(Color(0.55, 0.56, 0.55), 0.75, 0.42)
	var panelm := _mat(Color(0.42, 0.38, 0.30), 0.0, 0.7)
	var floor_m := _mat(Color(0.09, 0.09, 0.09), 0.0, 0.9)
	_box(car, Vector3(W, 0.08, D), Vector3(0, -0.04, 0), floor_m)
	_box(car, Vector3(W, 0.06, D), Vector3(0, H + 0.03, 0), steel)
	_box(car, Vector3(W, H, 0.05), Vector3(0, H * 0.5, -D * 0.5), panelm)
	for s in [-1.0, 1.0]:
		_box(car, Vector3(0.05, H, D), Vector3(s * W * 0.5, H * 0.5, 0), panelm)
		_box(car, Vector3((W - DOOR_W) * 0.5, H, 0.05), Vector3(s * (DOOR_W * 0.5 + (W - DOOR_W) * 0.25), H * 0.5, D * 0.5), steel)
		_box(car, Vector3(0.03, 0.03, D - 0.2), Vector3(s * (W * 0.5 - 0.06), 0.92, 0), steel, false)          # handrails
	_box(car, Vector3(DOOR_W, H - DOOR_H, 0.05), Vector3(0, DOOR_H + (H - DOOR_H) * 0.5, D * 0.5), steel)
	_box(car, Vector3(W - 0.2, 0.02, D - 0.2), Vector3(0, H - 0.005, 0), _mat(Color(1.0, 0.97, 0.88), 0.0, 0.5, 1.4), false)   # light panel
	cabin_light = OmniLight3D.new()
	cabin_light.light_color = Color(1.0, 0.95, 0.85)
	cabin_light.light_energy = 0.9
	cabin_light.omni_range = 2.6
	cabin_light.position = Vector3(0, H - 0.3, 0)
	car.add_child(cabin_light)
	for s in [-1.0, 1.0]:
		var dn := AnimatableBody3D.new()
		dn.collision_layer = OfficePlayer.LAYER_WORLD
		dn.sync_to_physics = false
		car.add_child(dn)
		_box(dn, Vector3(DOOR_W * 0.5, DOOR_H, 0.03), Vector3(s * DOOR_W * 0.25, DOOR_H * 0.5, D * 0.5 + 0.035), steel)
		car_doors.append(dn)
	car_ind = _label(car, "1", Vector3(0, DOOR_H + 0.11, D * 0.5 - 0.03), 0.0022, Color(1.0, 0.55, 0.25), PI)
	occupancy = _label(car, "OCCUPANCY 1", Vector3(W * 0.5 - 0.04, 1.62, D * 0.5 - 0.3), 0.0010, Color(0.6, 0.95, 0.65), -PI * 0.5)
	panel = LiftControl.new()
	panel.name = "Panel"
	panel.object_id = StringName(String(object_id) + "_panel")
	panel.size = Vector3(0.12, 0.4, 0.3)
	car.add_child(panel)
	panel.position = Vector3(W * 0.5 - 0.06, 1.2, D * 0.5 - 0.3)
	_box(car, Vector3(0.02, 0.5, 0.22), Vector3(W * 0.5 - 0.035, 1.25, D * 0.5 - 0.3), steel, false)
	for i in floor_heights.size():
		buttons.append(_box(car, Vector3(0.012, 0.045, 0.045), Vector3(W * 0.5 - 0.05, 1.12 + i * 0.1, D * 0.5 - 0.3), _mat(Color(0.95, 0.85, 0.5), 0.0, 0.4, 0.6), false))
		_label(car, str(i + 1), Vector3(W * 0.5 - 0.058, 1.12 + i * 0.1, D * 0.5 - 0.36), 0.0012, Color(0.1, 0.1, 0.1), -PI * 0.5)
	panel.prompt_fn = _panel_prompt
	panel.primary_fn = _panel_press
	panel.wheel_fn = func(_c: Dictionary, dir: int) -> void: selected = wrapi(selected + dir, 0, floor_heights.size())
	panel.secondary_fn = func(_c: Dictionary) -> void:      # playtest F9: the door-open button (never trapped)
		if state != "moving":
			_open()
	hum = AudioStreamPlayer3D.new()
	hum.stream = SfxSynth.get_sfx("pr_lift")
	hum.volume_db = -12.0
	car.add_child(hum)


func _build_landing(i: int) -> void:
	var y := floor_heights[i]
	var steel := _mat(Color(0.5, 0.51, 0.5), 0.7, 0.45)
	var pair := []
	for s in [-1.0, 1.0]:
		var dn := AnimatableBody3D.new()
		dn.collision_layer = OfficePlayer.LAYER_WORLD
		dn.sync_to_physics = false
		add_child(dn)
		dn.position = Vector3(0, y, 0)
		_box(dn, Vector3(DOOR_W * 0.5, DOOR_H, 0.03), Vector3(s * DOOR_W * 0.25, DOOR_H * 0.5, D * 0.5 + 0.13), steel)
		pair.append(dn)
	landing_doors.append(pair)
	var frame := OfficeProps.put(self, "DoorFrame")
	frame.position = Vector3(0, y, D * 0.5 + 0.13)
	frame.scale = Vector3(DOOR_W / 1.1, DOOR_H / 2.2, 1.0)
	landing_ind.append(_label(self, "1", Vector3(0, y + DOOR_H + 0.28, D * 0.5 + 0.22), 0.0028, Color(1.0, 0.55, 0.25), 0.0))
	_label(self, "%s · %s" % [display_name, floor_names[i]], Vector3(0, y + DOOR_H + 0.52, D * 0.5 + 0.22), 0.0017, Color(0.92, 0.9, 0.82), 0.0)
	var call := LiftControl.new()
	call.name = "Call%d" % (i + 1)
	call.object_id = StringName("%s_call_%d" % [object_id, i + 1])
	call.size = Vector3(0.18, 0.25, 0.15)
	add_child(call)
	call.position = Vector3(DOOR_W * 0.5 + 0.22, y + 1.1, D * 0.5 + 0.24)
	_box(self, Vector3(0.09, 0.16, 0.02), call.position, steel, false)
	var lamp := _box(self, Vector3(0.04, 0.04, 0.012), call.position + Vector3(0, 0, 0.012), _mat(Color(0.25, 0.22, 0.18), 0.0, 0.5), false)
	call.set_meta("lamp", lamp)
	call.prompt_fn = func(_c: Dictionary) -> Dictionary: return _call_prompt(i)
	call.primary_fn = func(_c: Dictionary) -> void: _call_press(i, call)
	calls.append(call)


func _label(parent: Node3D, text: String, pos: Vector3, px: float, col: Color, yaw: float) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.pixel_size = px
	l.modulate = col
	l.outline_size = 0
	l.position = pos
	l.rotation.y = yaw
	parent.add_child(l)
	return l


# ------------------------------------------------------------------------------------------------ interaction

func _call_prompt(i: int) -> Dictionary:
	if Shift.active and bool(Shift.lift(String(object_id)).out_of_service):
		return {"info": "%s · OUT OF SERVICE" % display_name}
	if state != "moving" and floor_i == i and doors > 0.5:
		return {"info": "%s is here" % display_name}
	return {"primary": "Call %s" % display_name}


func _call_press(i: int, btn: LiftControl) -> void:
	var v := Shift.perform({"verb": "call_lift", "args": {"lift": String(object_id), "floor": i + 1}})
	if not bool(v.allowed):
		return
	Juice.play("pr_coin", -22.0, 2.4)
	((btn.get_meta("lamp") as MeshInstance3D).material_override as StandardMaterial3D).emission_enabled = true
	((btn.get_meta("lamp") as MeshInstance3D).material_override as StandardMaterial3D).emission = Color(1.0, 0.7, 0.3)
	request(i)


func _panel_prompt(_c: Dictionary) -> Dictionary:
	if state == "moving":
		return {"info": "Going to %s" % floor_names[target_i]}
	if overload > 0.0:
		return {"info": "OVERLOAD — the car will not move. %s" % ("Please, someone step out." if _over_n >= 5 else ""), "secondary": "Open the doors"}
	if selected == floor_i:
		selected = (floor_i + 1) % floor_heights.size()
	return {"primary": "Press %d (%s)" % [selected + 1, floor_names[selected]], "secondary": "Open the doors",
		"info": ("Refused: %s" % _refused) if _refused != "" else "Wheel: choose a floor"}


func _panel_press(c: Dictionary) -> void:
	if state == "moving":
		return
	if overload > 0.0:                                     # T3: it will not move until someone steps out
		Juice.play("pr_detune", -14.0, 1.6)
		return
	var p: OfficePlayer = c.get("player", null)
	if p:
		p.hands.reach(panel.global_position, "press")
	Juice.play("pr_coin", -22.0, 2.6)
	var v := Shift.perform({"verb": "ride", "args": {"lift": String(object_id), "to": selected + 1}})
	if bool(v.allowed):
		_go(selected)
		_refused = ""
	else:                                                  # playtest F9: refused -> the doors open, and the panel says why
		_refused = String(v.get("refused_text", "")) if String(v.get("refused_text", "")) != "" else "The lift will not go there now."
		_open()


## A call: come to floor i (or open, if it is already here).
func request(i: int) -> void:
	if state == "moving":
		return
	if floor_i == i:
		_open()
	else:
		_go(i)


func _go(i: int) -> void:
	target_i = i
	if doors > 0.0:
		door_goal = 0.0
		state = "closing"
	else:
		_depart()


func _open() -> void:
	door_goal = 1.0
	state = "opening"
	_open_t = 0.0


func _depart() -> void:
	state = "moving"
	_move_from = car.position.y
	_move_t = 0.0
	_move_len = absf(floor_heights[target_i] - _move_from) / SPEED + 0.8
	_anomaly = Shift.lift_anomaly(String(object_id)) if Shift.active else {}
	_anom_shown = false
	if hum:
		hum.play()
	var t := create_tween()
	t.tween_property(cabin_light, "light_energy", 0.55, 0.25)          # the light dips as the motor takes the load
	t.tween_property(cabin_light, "light_energy", 0.85, 0.6)


func _arrive() -> void:
	floor_i = target_i
	target_i = -1
	if Shift.active:
		Shift.lift_arrived(String(object_id), floor_i + 1)
	if hum:
		hum.stop()
	Juice.play("pr_ding", -12.0, 1.0)
	occupancy.text = "OCCUPANCY %d" % (1 if _player_inside() else 0)
	_uncrowd()
	for c in calls:
		((c.get_meta("lamp") as MeshInstance3D).material_override as StandardMaterial3D).emission_enabled = false
	_open()
	_show_floor(car.position.y)                    # arrived: the number without the arrow


# ------------------------------------------------------------------------------------------------ running

func _physics_process(dt: float) -> void:
	_replay_echo(dt)
	_overload(dt)
	if state == "idle" and _player_inside():              # playtest F9: someone inside a shut, still car: open up
		_idle_in += dt
		if _idle_in > 3.0:
			_idle_in = 0.0
			_open()
	else:
		_idle_in = 0.0
	match state:
		"opening":
			doors = move_toward(doors, 1.0, dt / DOOR_T)
			if doors >= 1.0:
				state = "open"
				_open_t = 0.0
		"open":
			_open_t += dt
			if _open_t > 6.0 and not _doorway_blocked():
				door_goal = 0.0
				state = "closing"
		"closing":
			if _doorway_blocked():                         # never close on someone: open again
				_open()
			else:
				doors = move_toward(doors, 0.0, dt / DOOR_T)
				if doors <= 0.0:
					if target_i >= 0:
						_depart()
					else:
						state = "idle"
		"moving":
			_move_t += dt
			var k := clampf(_move_t / _move_len, 0.0, 1.0)
			var e := k * k * (3.0 - 2.0 * k)
			var y := lerpf(_move_from, floor_heights[target_i], e)
			var dy := y - car.position.y
			car.position.y = y
			car.position.x = sin(_move_t * 23.0) * 0.0012 * sin(k * PI)           # a little sway from the rails
			var p := _player()
			if p and _player_inside():
				p.global_position.y += dy                 # the car carries you: nothing teleports
			_show_floor(lerpf(_move_from, floor_heights[target_i], e))
			if not _anomaly.is_empty() and not _anom_shown and k > 0.45:
				_play_anomaly()
			if k >= 1.0:
				car.position.x = 0.0
				_arrive()
	_apply_doors()


func _apply_doors() -> void:
	var off := doors * DOOR_W * 0.48
	if car_doors.size() == 2:
		car_doors[0].position.x = -off
		car_doors[1].position.x = off
	for i in landing_doors.size():
		var here := state != "moving" and i == floor_i
		var o := off if here else 0.0
		landing_doors[i][0].position.x = -o
		landing_doors[i][1].position.x = o


func _show_floor(y: float) -> void:
	var best := 0
	for i in floor_heights.size():
		if absf(floor_heights[i] - y) < absf(floor_heights[best] - y):
			best = i
	var arrow := "" if state != "moving" else ("▲" if floor_heights[target_i] > _move_from else "▼")
	var txt := "%s%d" % [arrow, best + 1]
	if _anomaly.get("kind", "") == "indicator" and _anom_shown and _move_t < _anom_until:
		txt = String(_anomaly.get("text", "3"))
	car_ind.text = txt
	for l in landing_ind:
		l.text = txt


var _anom_until := 0.0


func _play_anomaly() -> void:
	_anom_shown = true
	match String(_anomaly.get("kind", "")):
		"indicator":
			_anom_until = _move_t + 1.2                     # an unlisted floor, for a moment
		"occupancy":
			occupancy.text = String(_anomaly.get("text", "OCCUPANCY 2"))
		"announce":
			Shift.announced.emit(String(_anomaly.get("text", "")))


## T3 (lift encounter): step in and the occupancy display counts more people than there are: 2, 3, 4, then OVERLOAD, a
## buzzer and "Please, someone step out." The doors stay open and the car will not move until you step out; step back in
## and it is an ordinary lift again. Rare (content/lifts.json, phase "board", once a shift). It changes nothing.
func _overload(dt: float) -> void:
	var inside := _player_inside()
	if inside and not _was_inside and state in ["idle", "open", "opening"] and Shift.active and overload <= 0.0:
		var an := Shift.lift_anomaly(String(object_id), "board")
		if String(an.get("kind", "")) == "overload":
			overload = 0.001
			_over_n = 1
			_over_full = 0.0
		elif String(an.get("kind", "")) == "double":
			_double_begin()
	_was_inside = inside
	_double_tick(dt, inside)
	if overload <= 0.0:
		return
	if not inside:                                     # someone stepped out: it was you
		overload = 0.0
		occupancy.text = "OCCUPANCY 6"                 # H5: the car closes on the rest of them and leaves without you
		occupancy.modulate = Color(0.6, 0.95, 0.65)
		_left_without_you()
		return
	if _over_n >= 5:
		_over_full += dt
		if _over_full > 10.0:                          # H5: you stayed: the doors finally close, the light dims, breathing
			_stay_crowded()
			return
	overload += dt
	_open_t = 0.0                                      # the doors stay open
	if state in ["closing", "idle"]:
		_open()
	var n := mini(1 + int(overload / 0.9), 5)
	if n != _over_n:
		_over_n = n
		if n < 5:
			occupancy.text = "OCCUPANCY %d" % n
		else:
			occupancy.text = "OVERLOAD"
			occupancy.modulate = Color(1.0, 0.35, 0.3)
			Juice.play("pr_detune", -10.0, 1.4)
			Shift.announced.emit("Lift: Please, someone step out.")


## H5: you stepped out of the overloaded car. The doors close in your face; the landing indicator shows it going up, empty.
func _left_without_you() -> void:
	door_goal = 0.0
	if state in ["open", "opening"]:
		state = "closing"
	var ind: Label3D = landing_ind[floor_i] if floor_i < landing_ind.size() else null
	if ind:
		ind.text = "▲"
		get_tree().create_timer(6.0).timeout.connect(func() -> void:
			if is_instance_valid(ind):
				ind.text = str(floor_i + 1)
			occupancy.text = "OCCUPANCY 0")


## H5: you stayed. The overload clears by itself, the doors close, the light drops and someone is breathing, close. The
## panel works again (ride anywhere); it is like this until you arrive.
func _stay_crowded() -> void:
	overload = 0.0
	crowded = true
	occupancy.text = "OCCUPANCY 7"
	occupancy.modulate = Color(1.0, 0.75, 0.5)
	door_goal = 0.0
	state = "closing"
	var t := create_tween()
	t.tween_property(cabin_light, "light_energy", 0.3, 1.2)
	if _breath == null:
		_breath = AudioStreamPlayer3D.new()
		_breath.stream = SfxSynth.get_sfx("pr_breath")
		_breath.volume_db = -10.0
		car.add_child(_breath)
	_breath.play()


func _uncrowd() -> void:
	if not crowded:
		return
	crowded = false
	if _breath:
		_breath.stop()
	create_tween().tween_property(cabin_light, "light_energy", 0.9, 0.6)
	occupancy.text = "OCCUPANCY %d" % (1 if _player_inside() else 0)
	occupancy.modulate = Color(0.6, 0.95, 0.65)


## R1 (the Replay, imitation): step into the car and the button for the floor you were about to choose is already lit.
## It rode there before you. The light goes out when the car leaves or you step out; it changes nothing.
func _replay_echo(dt: float) -> void:
	if not Shift.active or Shift.ws == null:
		return
	var e: Dictionary = (Shift.ws.d.get("replay", {}) as Dictionary).get("lift_echo", {})
	var armed := not e.is_empty() and bool(e.get("armed", false)) and String(e.get("lift", "")) == String(object_id)
	var inside := armed and _player_inside() and state != "moving"
	if inside and _echo_lit < 0:
		_echo_lit = (floor_i + 1) % floor_heights.size()
		selected = _echo_lit
		_echo_prev = buttons[_echo_lit].material_override
		buttons[_echo_lit].material_override = _mat(Color(1.0, 0.75, 0.35), 0.0, 0.4, 3.0)
		_echo_in = 0.0
	elif _echo_lit >= 0 and (not armed or not _player_inside() or state == "moving"):
		buttons[_echo_lit].material_override = _echo_prev
		var seen := _echo_in >= 0.8 or state == "moving"
		_echo_lit = -1
		if armed:
			Shift.replay_report("lift", seen)
	if _echo_lit >= 0:
		_echo_in += dt


## Playtest F10 (the player's idea): you step into an empty car and someone is standing behind you: you, in your grey jacket,
## head down. Only at the edge of your view; look straight at it and it is gone (for good, this ride). Once a shift, never in
## the same boarding as the overload (content/lifts.json, phase "board"). It changes nothing.
var double: Attendee
var _double_t := 0.0
var _double_shown := false


func _double_begin() -> void:
	if double:
		return
	double = Attendee.new()
	double.who = "self"
	double.standing = true
	double.name = "Double"
	car.add_child(double)
	double.position = Vector3(-W * 0.25, 0.0, -D * 0.5 + 0.3)        # by the back wall, behind someone facing the doors
	double.visible = false
	double.focus = double.global_position + Vector3(0, 0.6, 2.0)
	_double_t = 0.0
	_double_shown = false


func _double_tick(dt: float, inside: bool) -> void:
	if double == null:
		return
	_double_t += dt
	var cam := get_viewport().get_camera_3d()
	if not inside or _double_t > 25.0 or cam == null:
		_double_end()
		return
	var head := double.global_position + Vector3(0, 1.5, 0)
	var ang := rad_to_deg((-cam.global_basis.z).angle_to((head - cam.global_position).normalized()))
	if ang < 28.0 and _double_shown:                  # looked at straight (after you glimpsed it): gone
		_double_end()
		return
	double.visible = ang >= 28.0 and ang <= 115.0     # the edge of the view, or not at all
	_double_shown = _double_shown or double.visible


func _double_end() -> void:
	if double:
		double.queue_free()
	double = null


func _player() -> OfficePlayer:
	var w := OfficeWorld.of(self)
	return w.player if w else null


## Is the player standing in the car?
func _player_inside() -> bool:
	var p := _player()
	if p == null:
		return false
	var l := car.global_transform.affine_inverse() * p.global_position
	return absf(l.x) < W * 0.5 and l.z > -D * 0.5 and l.z < D * 0.5 + 0.05 and l.y > -0.4 and l.y < H


func player_inside() -> bool:
	return _player_inside()


## Someone standing in the doorway (between the car and the landing).
func _doorway_blocked() -> bool:
	var p := _player()
	if p == null:
		return false
	var l := car.global_transform.affine_inverse() * p.global_position
	return absf(l.x) < DOOR_W * 0.5 + 0.1 and l.z > D * 0.5 - 0.35 and l.z < D * 0.5 + 0.55 and l.y > -0.4 and l.y < H


func _place_car(i: int) -> void:
	floor_i = i
	target_i = -1
	car.position = Vector3(0, floor_heights[i], 0)
	_show_floor(floor_heights[i])


## After a start or a load: the car stands at its saved floor, doors shut; a player inside rides along to it.
func _restore() -> void:
	if not Shift.active:
		return
	var f := clampi(int(Shift.lift(String(object_id)).floor) - 1, 0, floor_heights.size() - 1)
	var inside := _player_inside()
	_place_car(f)
	state = "idle"
	doors = 0.0
	door_goal = 0.0
	if inside:
		var p := _player()
		p.global_position.y = car.global_position.y + 0.05
		_open()
	_apply_doors()


func is_moving() -> bool:
	return state == "moving"
