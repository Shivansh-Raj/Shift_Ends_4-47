extends RunEvent
## POWER FAILURE. Tell: the hum drops out (sound), the room flickers (light), the panels sputter (motion).
## Then the ceiling lights die one panel at a time, running ahead of you; only the Usher's beam and the cool emergency
## strips along the skirting remain. Threats stay readable: they carry their own warm rim and bib glow.
## Story: the Dreamer stops paying for the light. No hazard of its own.

var _strips: Array[MeshInstance3D] = []
var _from := 0.0


func _init() -> void:
	tell_time = 2.0


func _plan() -> void:
	duration = 10.0 if big else 7.0


func _tell_tick(_dt: float) -> void:
	if not channels.has("audio"):
		tell_audio("g_ev_powerdown", -3.0)
		tell_light(Vector3(0, 6.5, -float(chunk.len) * 0.5), Color(0.55, 0.85, 1.0), 2.0, 16.0)
		tell_anim()
	level.event_dim = 0.75 + 0.25 * (1.0 if fmod(t * 9.0 + sin(t * 31.0), 1.0) > 0.35 else -1.0)


func _begin() -> void:
	_from = world(Vector3(0, 0, 6.0)).z
	level.dark_from_z = _from
	level.dark_to_z = _from
	level.event_dim = 0.3
	var m := RunEvent.flat_mat(Color(0.45, 0.95, 1.0), 2.5)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for s: float in [-1.0, 1.0]:
		_strips.append(mesh_box(Vector3(0.08, 0.05, float(chunk.len) + 60.0), m, Vector3(s * 5.9, 0.06, -float(chunk.len) * 0.5 - 30.0)))
	Juice.play("g_thud", -4.0, 0.6)


func _active_tick(dt: float) -> void:
	level.dark_to_z = _from - minf(t * 16.0, float(chunk.len) + 96.0)     # one panel at a time, outrunning you
	level.event_dim = move_toward(level.event_dim, 0.22, dt)


func _end() -> void:
	level.dark_from_z = -INF
	level.dark_to_z = INF
	level.event_dim = 1.0
	Juice.play("g_thud", -6.0, 0.8)
