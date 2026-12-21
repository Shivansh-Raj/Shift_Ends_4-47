extends RunEvent
## FLOOD. Tell: a gurgle under the floor (sound), a cold light from low down at the far end (light), black water seeping out
## from under the far doors and spreading toward you (motion). The floor goes slick: SLIDE on it and you are thrown
## forward (the wet-floor boost). Paper and a lost slipper float past. No hazard: a gift, if you take it.
## Story: the Dreamer's memory of a burst pipe in a long corridor, years ago.

var zones: Array[WetFloor] = []
var _sheets: Array[MeshInstance3D] = []
var span := []


func can_run(b: ChunkBuilder, _flip: bool) -> String:
	return "" if not quiet_span(b, 8.0, 2.5).is_empty() else "no 8 m quiet stretch"


func _init() -> void:
	tell_time = 2.0


func _plan() -> void:
	duration = 7.0 if big else 5.0
	span = quiet_span(builder, 8.0, 2.5)
	var a: float = span[0]
	var b: float = span[1]
	var mat := RunEvent.flat_mat(Color(0.02, 0.03, 0.05))
	mat.metallic = 0.6
	mat.roughness = 0.05
	var mi := mesh_box(Vector3(11.8, 0.02, absf(a - b)), mat, Vector3(0, 0.02, (a + b) * 0.5))
	mi.scale.z = 0.01
	_sheets.append(mi)


func _tell_tick(_dt: float) -> void:
	if not channels.has("audio"):
		tell_audio("g_ev_gurgle", -3.0)
		tell_light(Vector3(0, 0.4, float(span[1])), Color(0.35, 0.65, 1.0), 2.5, 10.0)
		tell_anim()
	var k := clampf(t / tell_time, 0.01, 1.0)
	var mi := _sheets[0]
	mi.scale.z = k
	mi.position.z = float(span[1]) + absf(float(span[0]) - float(span[1])) * k * 0.5


func _begin() -> void:
	var a: float = span[0]
	var b: float = span[1]
	UsherMirror.floor_sheen(self, 0.0, a, b, 11.6)          # the same glossy sheen as every wet floor: reads as WATER
	var w := WetFloor.new()
	w.size = Vector3(11.6, 3.0, absf(a - b))
	add_child(w)
	w.position = Vector3(0, 0, (a + b) * 0.5)
	for c in w.get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).visible = false          # our black water instead of the blue sheen
	zones.append(w)
	lane(a - 0.5, route_x(builder, a), "slide_hold", {"until": b + 1.0})


func _active_tick(dt: float) -> void:
	if fmod(t, 0.5) < dt:
		Gore.spray("paper", world(Vector3(randf_range(-4, 4), 0.1, randf_range(float(span[1]), float(span[0])))), Vector3.ZERO, 0.6, Color(0.85, 0.82, 0.72), 0.2)
