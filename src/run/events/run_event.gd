class_name RunEvent
extends Node3D
## One chaotic event (gore-chaos section 4). Lives INSIDE the chunk it happens in (as a child of that chunk's holder), in
## the chunk's own local frame: "down" is local -y, the floor is local y = 0, and the run goes along local -z. A chunk
## built upside down is the same chunk rotated, so every event works in both gravity states without a special case.
##
## FAIRNESS (doc 1, doc 11): every event TELLS for at least MIN_TELL seconds before anything can hurt you, on all three
## channels (sound, light and something moving): see tell_audio / tell_light / tell_anim, recorded in `channels`.
## Nothing is ever placed inside geometry (EventValidator checks every event against every chunk in both states), and
## each hazard leaves a lane that the route (and the bot) knows about (lane()).

enum Ph { TELL, ACTIVE, DONE }

const MIN_TELL := 1.5

var id := ""
var big := false                       ## "event of the run": once per zone, bigger
var level: RunLevel
var chunk: Dictionary                  ## the level's chunk record (node, z0, len, builder, flip, id)
var builder: ChunkBuilder
var ph := Ph.TELL
var t := 0.0
var tell_time := 1.8
var duration := 6.0
var channels := {}                     ## audio / light / anim -> true once used in the tell
var hurt := 0                          ## hits the player took during it (stats)
var _route_added: Array = []
var _lights: Array[OmniLight3D] = []


## "" if this event can happen in this chunk (in this gravity state), else why not. Static data only: the validator
## calls it on chunks that are not in a level.
func can_run(_b: ChunkBuilder, _flip: bool) -> String:
	return ""


## the hazards this event will make in this chunk: [{box: AABB (chunk-local), from: s, to: s, kind}] (validator)
func hazards(_b: ChunkBuilder) -> Array:
	return []


## things it spawns (bodies, slabs): [{pos: Vector3, size: Vector3}] chunk-local, checked against the chunk's geometry
func spawns(_b: ChunkBuilder) -> Array:
	return []


func setup(lv: RunLevel, ch: Dictionary, is_big: bool) -> void:
	level = lv
	chunk = ch
	builder = ch.builder
	big = is_big
	(ch.node as Node3D).add_child(self)
	position = Vector3.ZERO
	_plan()


func _plan() -> void:
	pass


## validator: set the timing fields (tell_time, duration) without a level
func _plan_probe(_b: ChunkBuilder) -> void:
	pass


func _physics_process(dt: float) -> void:
	t += dt
	match ph:
		Ph.TELL:
			_tell_tick(dt)
			if t >= tell_time:
				ph = Ph.ACTIVE
				t = 0.0
				_begin()
		Ph.ACTIVE:
			_active_tick(dt)
			if t >= duration:
				finish()


func _tell_tick(_dt: float) -> void:
	pass


func _begin() -> void:
	pass


func _active_tick(_dt: float) -> void:
	pass


func _end() -> void:
	pass


func finish() -> void:
	if ph == Ph.DONE:
		return
	ph = Ph.DONE
	_end()
	for s in _route_added:
		builder.route.erase(s)
	_route_added.clear()
	for l in _lights:
		if is_instance_valid(l):
			l.queue_free()
	if level and level.events:
		level.events.on_finished(self)
	queue_free()


# ------------------------------------------------------------------ tell channels

func tell_audio(sfx: String, db := -6.0, pitch := 1.0) -> void:
	channels["audio"] = true
	Juice.play(sfx, db, pitch)


## a warning light in the chunk (capped: EventDirector.MAX_LIGHTS in total). Cool or warm by what it warns of.
func tell_light(local_pos: Vector3, col: Color, energy := 3.0, rng := 9.0) -> OmniLight3D:
	channels["light"] = true
	if level.events.light_count() >= EventDirector.MAX_LIGHTS:
		return null
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.shadow_enabled = false
	add_child(l)
	l.position = local_pos
	_lights.append(l)
	return l


func tell_anim() -> void:
	channels["anim"] = true


func fair() -> bool:
	return tell_time >= MIN_TELL and channels.size() >= 3


# ------------------------------------------------------------------ helpers

## the chunk was freed under a running event (you outran it): it still counts as finished
func _exit_tree() -> void:
	if ph != Ph.DONE:
		ph = Ph.DONE
		_end()
		if level and level.events:
			level.events.on_finished(self)


## chunk-local z values with no authored threat within `margin` and no pit (sockets excluded), far end first
static func quiet_zs(b: ChunkBuilder, margin := 3.0, step := 2.0) -> Array[float]:
	var out: Array[float] = []
	var z := -8.0
	while z > -b.length + 5.0:
		var ok := true
		for th in b.threats:
			if absf(float(th.z) - z) < margin + float(th.get("span", 0.0)) * 0.5:
				ok = false
		for p in b.pits:
			if z <= maxf(p.x, p.y) + margin and z >= minf(p.x, p.y) - margin:
				ok = false
		if ok:
			out.append(z)
		z -= step
	out.reverse()
	return out


## the longest run of consecutive quiet z values: [z_near, z_far] (chunk-local, z_near > z_far), or [] if shorter than min_len
static func quiet_span(b: ChunkBuilder, min_len: float, margin := 3.0, clear_x := 99.0) -> Array:
	var zs := quiet_zs(b, margin, 1.0)
	if clear_x < 50.0:              # also nothing at |x| > clear_x (walls sweeping in)
		zs = zs.filter(func(z: float) -> bool: return clear(b, AABB(Vector3(clear_x, 0.0, z - 0.5), Vector3(6.0 - clear_x, 6.9, 1.0))) and clear(b, AABB(Vector3(-6.0, 0.0, z - 0.5), Vector3(6.0 - clear_x, 6.9, 1.0))))
	zs.reverse()                                   # near first
	var best := []
	var run_a := 0.0
	var prev := 1e9
	for z in zs:
		if prev - z > 1.01:
			run_a = z
		prev = z
		if run_a - z >= min_len and (best.is_empty() or run_a - z > best[0] - best[1]):
			best = [run_a, z]
	return best


## is this chunk-local box clear of every solid in the chunk (benches, cover, pews, rails...)?
static func clear(b: ChunkBuilder, box: AABB) -> bool:
	for s in b.solids:
		if s.intersects(box):
			return false
	for e: Variant in b.enemies:                        # (the chunk keeps listing enemies you have killed: freed ones are skipped)
		if is_instance_valid(e) and e is Node3D and e.has_meta("local_pos"):
			var lp: Vector3 = e.get_meta("local_pos")
			if box.grow(0.4).has_point(lp + Vector3(0, 0.9, 0)):
				return false
	return true


## the authored route's x nearest to z (builder space), 0 if none
static func route_x(b: ChunkBuilder, z: float) -> float:
	var best := 0.0
	var bd := 1e9
	for s in b.route:
		var d := absf(float(s.z) - z)
		if d < bd:
			bd = d
			best = float(s.x)
	return clampf(best, -4.0, 4.0)


func kinds(b: ChunkBuilder) -> Array:
	return b.threats.map(func(th: Dictionary) -> String: return String(th.kind))

## chunk-local z (0 .. -len) -> world point at height y on the walkable surface side
func world(local: Vector3) -> Vector3:
	return (chunk.node as Node3D).to_global(local)


func player_local() -> Vector3:
	return (chunk.node as Node3D).to_local(level.player.global_position)


## the player is inside this chunk's length (local)
func player_inside() -> bool:
	var z := player_local().z
	return z <= 0.0 and z > -float(chunk.len)


## add a route step (chunk-local, BUILDER space: the bot reads it like an authored one); removed when the event ends
func lane(z: float, x: float, act := "lane", extra := {}) -> void:
	var d := {"z": z, "x": x, "act": act, "event": id}
	d.merge(extra)
	builder.route.append(d)
	_route_added.append(d)


## the player got hurt by this event (Gap, like the enemy that would have done it). Never kills outright.
func punish(reason: String, from_local: Vector3, dmg := 8.0) -> void:
	if level.player.take_damage(dmg, world(from_local)):
		hurt += 1
		level.voice.on_hurt()
		level.telemetry.juice("event_" + reason)


func mesh_box(size: Vector3, mat: Material, local_pos: Vector3, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	(parent if parent else self).add_child(mi)
	mi.position = local_pos
	return mi


static func flat_mat(col: Color, emit := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emit
	return m
