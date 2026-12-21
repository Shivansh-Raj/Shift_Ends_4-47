extends RunEvent
## SHUTTER CASCADE. Tell: the klaxon (sound), every slot strip in the chunk lights red-orange and the ghosts of the
## shutters show where they will fall (light + motion, the shutters' own warning). Then they slam in sequence, one after
## another down the corridor, alternating HIGH (slide under) and LOW (vault over), and STAY shut until it is over.
## Story: closing time. The building does not want you to leave.

var shutters: Array[Shutter] = []
const N := 2
const N_BIG := 3


func can_run(b: ChunkBuilder, _flip: bool) -> String:
	return "" if _zs(b, N).size() >= N else "no room for %d shutters" % N


func _zs(b: ChunkBuilder, n: int) -> Array[float]:
	var out: Array[float] = []
	for z in quiet_zs(b, 2.0, 1.0):                # far end first (most negative)
		if (out.is_empty() or z - out[out.size() - 1] >= 5.0) and _landed(b, z) and clear(b, AABB(Vector3(-6.0, 0.0, z - 0.6), Vector3(12.0, 6.9, 1.2))):
			out.append(z)
	out.reverse()                                  # near first
	return out.slice(0, n)


func spawns(b: ChunkBuilder) -> Array:
	return _zs(b, N_BIG).map(func(z: float) -> Dictionary: return {"pos": Vector3(0, 3.5, z), "size": Vector3(11.0, 0.1, 0.5), "kind": "shutter"})


func _init() -> void:
	tell_time = 1.8


func _plan() -> void:
	var zs := _zs(builder, N_BIG if big else N)
	var i := 0
	for z in zs:
		var sh := Shutter.new()
		sh.high = i % 2 == 0
		sh.event_mode = true
		sh.event_delay = maxf(0.0, tell_time - Shutter.WARN_T) + i * 0.45      # its own red warning ends as the tell ends
		add_child(sh)
		sh.position = Vector3(0, 0, z)
		sh.slammed.connect(func(high: bool, _feet: float, _spd: float) -> void:
			level.pursuer.change(Pursuer.D_SLAM, "slam_high" if high else "slam_low")
			hurt += 1
			Juice.shake(0.45))
		builder.threats.append({"z": z, "kind": "shutter_high" if sh.high else "shutter_low", "w": 1.5, "event": id})
		lane(z, route_x(builder, z), "slide" if sh.high else "jump")
		shutters.append(sh)
		i += 1
	duration = 3.5 + zs.size() * 0.45 + (2.0 if big else 0.0)


func _tell_tick(_dt: float) -> void:
	if not channels.has("audio"):
		tell_audio("g_ev_klaxon", -4.0)
		if not shutters.is_empty():
			tell_light(Vector3(0, 3.0, shutters[0].position.z), Color(1.0, 0.25, 0.1), 3.0, 10.0)
		tell_anim()                                     # the shutters' own blinking ghosts (Shutter WARN)


func _end() -> void:
	for sh in shutters:
		if is_instance_valid(sh):
			sh.event_hold = false
	for th in builder.threats.duplicate():
		if th.get("event", "") == id:
			builder.threats.erase(th)


## a vault at speed keeps you in the air for ~9 m: a shutter must be AFTER_CLEAR m past any obstacle (you have landed and
## can slide) and BEFORE_CLEAR m before the next one
const AFTER_CLEAR := 10.0
const BEFORE_CLEAR := 4.0

static func _landed(b: ChunkBuilder, z: float) -> bool:
	for th in b.threats:
		var tz := float(th.z)
		if z < tz and tz - z < AFTER_CLEAR:
			return false
		if z >= tz and z - tz < BEFORE_CLEAR:
			return false
	for p in b.pits:
		if z < maxf(p.x, p.y) + BEFORE_CLEAR and z > minf(p.x, p.y) - AFTER_CLEAR:
			return false
	return true
