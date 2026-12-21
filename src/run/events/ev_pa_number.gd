extends RunEvent
## THE PA CALLS A NUMBER. Tell: a three-note chime and the board above the corridor starts counting (sound + motion),
## the number boards light (light). When it reaches the number it announced, everyone holding that number stands up AT
## ONCE: three (five) Queue Jumpers wake together, each with its own normal tell. The last number is yours.
## Story: the Dreamer's appointment. The PA has been calling it for years.

var board: Label3D
var spots: Array[Vector3] = []
var called := 0
const N := 3
const N_BIG := 5


func can_run(b: ChunkBuilder, _flip: bool) -> String:
	return "" if _spots(b, 5).size() >= 3 else "no clear spots for them to stand"


func spawns(b: ChunkBuilder) -> Array:
	return _spots(b, N_BIG).map(func(p: Vector3) -> Dictionary: return {"pos": p + Vector3(0, 1.0, 0), "size": Vector3(0.8, 1.9, 0.8)})


func _init() -> void:
	tell_time = 2.4


func _plan() -> void:
	duration = 3.0
	called = 400 + Progress.count("runs") % 600
	spots = _spots(builder, N_BIG if big else N)
	board = Label3D.new()
	board.font_size = 96
	board.pixel_size = 0.01
	board.modulate = Color(1.0, 0.9, 0.7)
	board.outline_size = 16
	board.text = "NOW SERVING\n%04d" % (called - 6)
	add_child(board)
	board.position = Vector3(0, 5.6, -6.0)
	board.rotation.y = 0.0


func _tell_tick(_dt: float) -> void:
	if not channels.has("audio"):
		tell_audio("g_ev_chime", -2.0)
		tell_light(Vector3(0, 5.6, -5.0), Color(1.0, 0.9, 0.7), 2.0, 8.0)
		tell_anim()
	var shown := called - 6 + int(clampf(t / tell_time, 0.0, 1.0) * 6.0)
	board.text = "NOW SERVING\n%04d" % shown + ("\nTHAT'S YOU." if shown >= called else "")


func _begin() -> void:
	board.text = "NOW SERVING\n%04d\nTHAT'S YOU." % called
	for p in spots:
		if level.events.crowd >= EventDirector.MAX_CROWD:
			break
		var q := QueueJumper.new()
		(chunk.node as Node3D).add_child(q)
		if chunk.flip:
			q.surface_gravity = Vector3.UP
			q.basis = Basis.IDENTITY
		q.position = p
		q.dormant = false
	Juice.play("g_ev_chime", -6.0, 1.5)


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
