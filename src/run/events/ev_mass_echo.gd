extends RunEvent
## THE MASS ECHO. Tell: a swelling, slightly wrong choir (sound), a pale light behind you (light), pale figures fading in
## around you (motion). Then the Understudies run with you, copying you: each follows your own path a beat late, and
## when you swing, they swing too, a beat later, where YOU were. Keep moving and their blades cut air; slow down and
## you meet yourself. One hit each kills them. Story: the Dreamer's rehearsals, all the versions that went on instead.

var ups: Array = []                    ## {n: CrowdRunner, delay, off}
var trail: Array = []                  ## [t, world position, basis] of the player, newest last
var swings: Array = []                 ## times you swung
const N := 5
const N_BIG := 8
const REACH := 1.5


func _init() -> void:
	tell_time = 2.0


func _plan() -> void:
	duration = 7.0 if big else 5.5
	var n := mini(N_BIG if big else N, EventDirector.MAX_CROWD - level.events.crowd)
	for i in n:
		var r := CrowdRunner.new()
		r.face = "doll"
		r.pale = 0.55
		level.add_child(r)                 # they follow YOU, not the chunk
		r.global_position = level.player.global_position - level.player.global_basis.z * -3.0
		ups.append({"n": r, "delay": 0.45 + 0.11 * i, "off": (float(i) - (n - 1) * 0.5) * 1.15, "cut": -9.0})
		level.events.crowd += 1
		if r.body:
			r.body._param("dissolve", 1.0)
	level.player.combat.swing_started.connect(_on_swing)


func _on_swing(_i: int) -> void:
	swings.append(_clock())


var _ck := 0.0
func _clock() -> float:
	return _ck


func _physics_process(dt: float) -> void:
	_ck += dt
	var p := level.player
	trail.append([_ck, p.global_position, p.global_basis])
	while trail.size() > 2 and _ck - float(trail[1][0]) > 2.0:
		trail.pop_front()
	super._physics_process(dt)
	for u: Dictionary in ups:
		if not is_instance_valid(u.n):
			continue                              # (a runner you killed and the game has freed)
		var n: CrowdRunner = u.n
		if not is_instance_valid(n) or n.dead:
			continue
		var past := _at(_ck - float(u.delay))
		var bas: Basis = past[1]
		n.global_position = (past[0] as Vector3) + bas.x * float(u.off)
		n.global_basis = Basis(bas.x, bas.y, bas.z) * Basis(Vector3.UP, PI)
		if n.body and ph == Ph.TELL:
			n.body._param("dissolve", clampf(1.0 - t / tell_time, 0.0, 1.0))


func _at(when: float) -> Array:
	for i in range(trail.size() - 1, -1, -1):
		if float(trail[i][0]) <= when:
			return [trail[i][1], trail[i][2]]
	return [trail[0][1], trail[0][2]] if not trail.is_empty() else [level.player.global_position, level.player.global_basis]


func _tell_tick(_dt: float) -> void:
	if not channels.has("audio"):
		tell_audio("g_ev_choir", -4.0)
		var l := tell_light(Vector3.ZERO, Color(0.8, 0.9, 1.0), 2.0, 9.0)
		if l:
			l.reparent(level)
			l.global_position = level.player.global_position - level.player.global_basis.z * -4.0 + level.player.up * 2.0
		tell_anim()


func _active_tick(_dt: float) -> void:
	for sw: float in swings.duplicate():
		for u: Dictionary in ups:
			if not is_instance_valid(u.n):
				continue                              # (a runner you killed and the game has freed)
			var n: CrowdRunner = u.n
			if not is_instance_valid(n) or n.dead or float(u.cut) >= sw:
				continue
			if _ck >= sw + float(u.delay):
				u.cut = sw
				if n.body:
					n.body.play("lunge", 0.0, 0.25, true)
				Juice.play("swing", -12.0, 0.8)
				var to := level.player.global_position - n.global_position
				if to.slide(level.player.up).length() < REACH:
					hurt += 1
					punish("echo", (chunk.node as Node3D).to_local(n.global_position), 6.0)
		if _ck > sw + 2.0:
			swings.erase(sw)


func _end() -> void:
	if level.player.combat.swing_started.is_connected(_on_swing):
		level.player.combat.swing_started.disconnect(_on_swing)
	for u: Dictionary in ups:
		if is_instance_valid(u.n):
			(u.n as Node).queue_free()
		level.events.crowd = maxi(0, level.events.crowd - 1)
