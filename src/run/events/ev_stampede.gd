extends RunEvent
## STAMPEDE. Tell: a growing thunder of feet (sound), the doors on one wall flash warm (light), a row of Queue Jumpers
## stands up against that wall, heads turning (motion). Then they surge across the corridor in a staggered wave,
## diagonally ahead of you. Touching one SHOVES you (a little Gap); each dies to a single hit (gore).
## Story: everyone's number was called at once.

var runners: Array = []                ## {n: CrowdRunner, from, to, t0, shoved}
var side := 1.0
const N := 6
const N_BIG := 10
const SPEED := 6.5


func can_run(b: ChunkBuilder, _flip: bool) -> String:
	return "" if _lanes(b).size() >= 4 else "no clear crossing for the crowd"


## z values where a runner can stand at either wall AND cross the whole corridor (6 m diagonal) through clear space
static func _lanes(b: ChunkBuilder) -> Array[float]:
	var out: Array[float] = []
	for z in quiet_zs(b, 1.5, 2.0):
		if clear(b, AABB(Vector3(-5.8, 0.05, z - 6.5), Vector3(11.6, 1.9, 7.0))):
			out.append(z)
	return out


func spawns(b: ChunkBuilder) -> Array:
	var out := []
	for z in _lanes(b).slice(0, N_BIG):
		out.append({"pos": Vector3(5.3, 1.0, z), "size": Vector3(0.8, 1.9, 0.8)})
		out.append({"pos": Vector3(-5.3, 1.0, z), "size": Vector3(0.8, 1.9, 0.8)})
	return out


func _init() -> void:
	tell_time = 2.0


func _plan() -> void:
	duration = 5.0
	side = 1.0 if randf() < 0.5 else -1.0
	var zs := _lanes(builder)
	var n := mini(N_BIG if big else N, EventDirector.MAX_CROWD - level.events.crowd)
	for i in mini(n, zs.size()):
		var z := zs[zs.size() - 1 - i]               # near first: the wave reaches you in order
		var r := CrowdRunner.new()
		add_child(r)
		r.position = Vector3(side * 5.3, 0.0, z)
		r.look_at(world(Vector3(-side * 5.3, 0.0, z - 5.0)), level.player.up, true)
		runners.append({"n": r, "from": Vector3(side * 5.3, 0.0, z), "to": Vector3(-side * 5.3, 0.0, z - 6.0), "t0": i * 0.3, "shoved": false})
		level.events.crowd += 1


func _tell_tick(_dt: float) -> void:
	if not channels.has("audio"):
		tell_audio("g_ev_stampede", -2.0)
		var zm: float = runners[runners.size() / 2].from.z if not runners.is_empty() else -20.0
		tell_light(Vector3(side * 5.0, 2.4, zm), Color(1.0, 0.45, 0.15), 3.5, 10.0)
		tell_anim()
	for r: Dictionary in runners:
		if not is_instance_valid(r.n):
			continue                              # (a runner you killed and the game has freed)
		var n: CrowdRunner = r.n
		if is_instance_valid(n) and n.body:
			n.body.play("dormant", 0.0)


func _active_tick(_dt: float) -> void:
	var pl := player_local()
	for r: Dictionary in runners:
		if not is_instance_valid(r.n):
			continue                              # (a runner you killed and the game has freed)
		var n: CrowdRunner = r.n
		if not is_instance_valid(n) or n.dead:
			continue
		var k := clampf((t - float(r.t0)) * SPEED / (r.from as Vector3).distance_to(r.to), 0.0, 1.0)
		if k <= 0.0:
			continue
		if n.body:
			n.body.play("run", 0.0)
		n.position = (r.from as Vector3).lerp(r.to, k)
		if k >= 1.0:
			n.visible = false
			continue
		if not r.shoved and Vector2(pl.x - n.position.x, pl.z - n.position.z).length() < 0.95 and pl.y < 1.6:
			r.shoved = true
			var away := world(pl) - world(n.position)
			level.player.add_impulse(away.slide(level.player.up).normalized() * 5.0)
			level.pursuer.change(-0.3, "shove")
			hurt += 1
			Juice.shake(0.3)
			Juice.play("g_thud", -5.0)


func _end() -> void:
	for r: Dictionary in runners:
		if is_instance_valid(r.n):
			(r.n as Node).queue_free()
		level.events.crowd = maxi(0, level.events.crowd - 1)
