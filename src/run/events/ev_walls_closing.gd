extends RunEvent
## THE WALLS CLOSE IN. Tell: stone grinding (sound), warm warning strips light along both wall edges (light), the walls
## shudder (motion). Then both walls slide in until the corridor is 3.7 m wide (big: 3.1 m), hold, and slide back. They
## push you (never into anything: the validator only allows a stretch with nothing at the sides). Stay in the middle.
## Story: the Dreamer's memory of being very small in a very narrow hallway... as an adult, remembering it.

var walls: Array[AnimatableBody3D] = []
var span := []
var _w := 1.85
const IN_T := 1.4
const OUT_T := 1.2


func can_run(b: ChunkBuilder, _flip: bool) -> String:
	return "" if not quiet_span(b, 9.0, 2.0, 1.3).is_empty() else "no 9 m stretch clear at the sides"


func spawns(b: ChunkBuilder) -> Array:
	var sp := quiet_span(b, 9.0, 2.0, 1.3)
	if sp.is_empty():
		return []
	var zc := (float(sp[0]) + float(sp[1])) * 0.5
	var ln := absf(float(sp[0]) - float(sp[1]))
	# the volume each wall sweeps through: from the wall in to the narrowest point
	return [{"pos": Vector3(3.6, 3.5, zc), "size": Vector3(4.4, 6.0, ln), "kind": "sweep"}, {"pos": Vector3(-3.6, 3.5, zc), "size": Vector3(4.4, 6.0, ln), "kind": "sweep"}]


func _init() -> void:
	tell_time = 1.8


func _plan() -> void:
	duration = 6.5 if big else 5.0
	_w = 1.55 if big else 1.85
	span = quiet_span(builder, 9.0, 2.0, 1.3)
	var a: float = span[0]
	var b: float = span[1]
	var ln := absf(a - b)
	var mat := RunEvent.flat_mat(Color(0.32, 0.36, 0.30))
	for s: float in [-1.0, 1.0]:
		var w := AnimatableBody3D.new()
		w.collision_layer = PlayerController.LAYER_WORLD
		w.sync_to_physics = true
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(0.5, 6.8, ln)
		cs.shape = bs
		w.add_child(cs)
		mesh_box(Vector3(0.5, 6.8, ln), mat, Vector3.ZERO, w)
		var strip := mesh_box(Vector3(0.06, 0.12, ln), RunEvent.flat_mat(Color(1.0, 0.5, 0.15), 2.5), Vector3(-s * 0.27, 1.0, 0.0), w)
		strip.name = "Strip"
		add_child(w)
		w.position = Vector3(s * 6.25, 3.4, (a + b) * 0.5)
		walls.append(w)
	for z: float in [a + 1.0, (a + b) * 0.5, b - 1.0]:
		lane(z, 0.0)


func _tell_tick(_dt: float) -> void:
	if not channels.has("audio"):
		tell_audio("g_ev_grind", -3.0)
		tell_light(Vector3(5.0, 1.2, (float(span[0]) + float(span[1])) * 0.5), Color(1.0, 0.5, 0.15), 2.5, 9.0)
		tell_light(Vector3(-5.0, 1.2, (float(span[0]) + float(span[1])) * 0.5), Color(1.0, 0.5, 0.15), 2.5, 9.0)
		tell_anim()
	for i in walls.size():
		var s := -1.0 if i == 0 else 1.0
		walls[i].position.x = s * 6.25 - s * absf(sin(t * 37.0)) * 0.04


func _active_tick(_dt: float) -> void:
	var k := 0.0
	if t < IN_T:
		k = smoothstep(0.0, 1.0, t / IN_T)
	elif t < duration - OUT_T:
		k = 1.0
	else:
		k = 1.0 - smoothstep(0.0, 1.0, (t - (duration - OUT_T)) / OUT_T)
	for i in walls.size():
		var s := -1.0 if i == 0 else 1.0
		walls[i].position.x = s * lerpf(6.25, _w + 0.25, k)
