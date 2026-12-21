extends RunEvent
## EVACUATION ALARM. Tell: the alarm (sound), red beacons spin up on the walls (light), the EXIT signs start flipping
## their arrows the wrong way (motion). Then: beacons, sprinklers (the floor goes slick), arrows that lie, and two
## (three) people bolting out of side doors in a panic, as Queue Jumpers, with their own normal tells.
## PHOTOSENSITIVITY: the beacons pulse at 1.5 Hz (never faster than 3 Hz), are local lights, not full-screen flashes;
## with the comfort setting they glow steadily. Story: a fire drill the Dreamer slept through.

var beacons: Array[OmniLight3D] = []
var signs: Array[Label3D] = []
var spots: Array[Vector3] = []
const PULSE_HZ := 1.5


func can_run(b: ChunkBuilder, _flip: bool) -> String:
	return "" if _spots(b, 3).size() >= 2 else "no clear spots"


func _init() -> void:
	tell_time = 1.8


func _plan() -> void:
	duration = 9.0 if big else 6.0
	spots = _spots(builder, 3 if big else 2)
	for k in 3:
		var l := Label3D.new()
		l.text = "EXIT  →"
		l.font_size = 64
		l.pixel_size = 0.008
		l.modulate = Color(0.4, 1.0, 0.6)
		add_child(l)
		l.position = Vector3(-5.9 if k % 2 == 0 else 5.9, 3.2, -10.0 - k * 12.0)
		l.rotation.y = PI * 0.5 if k % 2 == 0 else -PI * 0.5
		signs.append(l)


func _tell_tick(_dt: float) -> void:
	if not channels.has("audio"):
		tell_audio("g_ev_alarm", -5.0)
		for z: float in [-8.0, -float(chunk.len) * 0.6]:
			var b := tell_light(Vector3(0, 5.5, z), Color(1.0, 0.15, 0.1), 0.0, 12.0)
			if b:
				beacons.append(b)
		tell_anim()
	_pulse()
	for i in signs.size():
		signs[i].text = "EXIT  →" if int(t * 2.0 + i) % 2 == 0 else "←  EXIT"


func _pulse() -> void:
	var e := 2.5 if Game.comfort_roll else 2.5 * (0.5 + 0.5 * sin(TAU * PULSE_HZ * (t + tell_time)))
	for b in beacons:
		if is_instance_valid(b):
			b.light_energy = e


func _begin() -> void:
	for p in spots:
		if level.events.crowd >= EventDirector.MAX_CROWD:
			break
		var q := QueueJumper.new()
		(chunk.node as Node3D).add_child(q)
		if chunk.flip:
			q.surface_gravity = Vector3.UP
		q.position = p
		q.dormant = false
	var w := WetFloor.new()
	w.size = Vector3(11.6, 3.0, 20.0)
	add_child(w)
	w.position = Vector3(0, 0, -float(chunk.len) * 0.5)


func _active_tick(dt: float) -> void:
	_pulse()
	if fmod(t, 0.15) < dt:
		Gore.spray("paper", world(Vector3(randf_range(-5, 5), ChunkBuilder.CEIL_Y - 0.3, player_local().z - randf_range(4, 14))), Vector3.ZERO, 0.5, Color(0.75, 0.85, 0.95), 0.15)
	for i in signs.size():
		signs[i].text = "EXIT  →" if int(t * 3.0 + i * 1.7) % 3 != 0 else "←  EXIT"


## standing spots by the walls, clear of everything (alternating sides)
static func _spots(b: ChunkBuilder, n: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var i := 0
	for z in quiet_zs(b, 2.0, 2.0):
		var x := 4.6 if i % 2 == 0 else -4.6
		if clear(b, AABB(Vector3(x - 0.6, 0.05, z - 0.6), Vector3(1.2, 1.9, 1.2))):
			out.append(Vector3(x, 0.0, z))
			i += 1
		if out.size() >= n:
			break
	return out


func spawns(b: ChunkBuilder) -> Array:
	return _spots(b, 3).map(func(p: Vector3) -> Dictionary: return {"pos": p + Vector3(0, 1.0, 0), "size": Vector3(0.8, 1.9, 0.8)})
