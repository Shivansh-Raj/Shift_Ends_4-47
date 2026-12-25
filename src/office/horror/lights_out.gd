class_name LightsOut
extends Node
## H5: LIGHTS OUT, a THROWAWAY PROTOTYPE (docs/office/horror_direction.md, condition 2: it must not turn the game into
## stealth or a chase; built only to be playtested, and NOT part of the night unless launched with `-- --lightsout`).
## Floor 2 goes on motion sensors ("Energy-saving mode is now in effect."): every room is dark; a room's lights come on
## while you move in it and click off four seconds after you stop. Something else is on the floor: you never see it, only
## its light, a room lit with nobody in it. The rule, readable from what you see: IT GOES TO THE MOST RECENT LIGHT (not
## to you). Stand still and your light times out. If it reaches you while you are moving in the light: the lights snap off,
## a hand on your shoulder (the view jolts), black; you wake at your desk a quarter of an hour later, and what you carried
## is in your desk tray. It ends when you leave Floor 2, or after twelve game minutes.
## Prototype rules: presentation only, except the capture's fallout (Shift.lights_out_capture).

const SENSOR_SECS := 4.0
const SPEED := 1.0                  ## metres per second: slower than your walk; it is not chasing you
const CATCH := 2.2
const FLOOR := 2
const LAST_GAME_S := 720

var world: OfficeWorld
var active := false
var presence := Vector3.ZERO
var presence_room := ""
var target_room := ""
var _lit_until := {}                ## room id -> real time (s) its sensor stays on
var _last_lit := ""
var _moved_t := 0.0
var _start_t := 0
var _t := 0.0
var _rustle := 0.0
var _done := false                  ## once a night


func rooms() -> Array[Room]:
	var out: Array[Room] = []
	for r: Room in world.rooms.values():
		if r.floor_no == FLOOR and not String(r.room_id).begins_with("room.lobby"):
			out.append(r)
	return out


func start() -> void:
	if active or _done:
		return
	active = true
	_done = true
	_start_t = Shift.ws.t()
	for r in rooms():
		r.set_sensor(true, false)
	var far := rooms()
	far.sort_custom(func(a: Room, b: Room) -> bool: return a.global_position.distance_to(world.player.global_position) > b.global_position.distance_to(world.player.global_position))
	presence_room = String(far[0].room_id)
	presence = far[0].global_position
	target_room = presence_room
	Shift.announced.emit("Facilities: Energy-saving mode is now in effect on Floor 2. Lights respond to movement.")
	Juice.play("pr_detune", -12.0, 0.7)


func stop() -> void:
	if not active:
		return
	active = false
	for r in rooms():
		r.set_sensor(false)


func _process(dt: float) -> void:
	if world == null or not Shift.active:
		return
	if not active:
		if not _done and Shift.ws.t() >= Content.time("03:00") and int(Shift.fact("player.floor")) == FLOOR:
			start()                                   # once: the first time you are on Floor 2 at 03:00 or later
		return
	_t += dt
	var p := world.player
	var here := String(Shift.ws.d.player.room)
	if int(Shift.fact("player.floor")) != FLOOR or Shift.ws.t() - _start_t > LAST_GAME_S:
		stop()
		return
	var moving := p.horizontal_speed() > 0.4
	if moving:
		_moved_t = _t
		if _lit(here, SENSOR_SECS):
			_last_lit = here
	_walk(dt)
	_lit(presence_room, 0.5)                          # its own pool, where it is
	for r in rooms():
		var on := float(_lit_until.get(String(r.room_id), 0.0)) > _t
		if on != r.sensor_lit:
			r.set_sensor(true, on)
			Juice.play("pr_coin", -26.0 if on else -22.0, 0.45 if on else 0.35)     # the sensor's click (off is the worse one)
	_rustle -= dt
	if presence_room == here and _rustle <= 0.0:
		_rustle = 2.5
		Juice.play("pr_paper", -14.0, 0.8)            # paper: it is looking through files
	if presence_room == here and Vector2(presence.x - p.global_position.x, presence.z - p.global_position.z).length() < CATCH and _t - _moved_t < 0.3:
		_capture()


## Light a room for `secs` (returns true if it was dark before).
func _lit(room: String, secs: float) -> bool:
	if room == "":
		return false
	var was := float(_lit_until.get(room, 0.0)) > _t
	_lit_until[room] = maxf(float(_lit_until.get(room, 0.0)), _t + secs)
	return not was


## Toward the most recent light (yours, or none: it stays), room centre to room centre, never toward you directly.
func _walk(dt: float) -> void:
	if _last_lit != "":
		target_room = _last_lit
	var goal: Vector3 = world.rooms[StringName(target_room)].global_position if world.rooms.has(StringName(target_room)) else presence
	var step := goal - presence
	step.y = 0.0
	if step.length() > 0.2:
		presence += step.normalized() * minf(SPEED * dt, step.length())
	for r in rooms():
		if r.contains(presence + Vector3(0, 1.0, 0)):
			presence_room = String(r.room_id)


func _capture() -> void:
	stop()
	Juice.play("pr_detune", -4.0, 0.5)
	var cam := world.player.camera
	if cam:
		var t := create_tween()
		t.tween_property(cam, "rotation:z", 0.12, 0.08)
		t.tween_property(cam, "rotation:z", 0.0, 0.2)
	Shift.lights_out_capture()


func presence_point() -> Vector3:
	return presence
