extends RunEvent
## GRAVITY STORM. Gravity flips on a rhythm: 2 flips (big: 4), always an EVEN number, so it ends the way it began.
## EVERY flip has its own tell, FLIP_TELL (1.5 s) ahead: a rising tone (sound), the ceiling pulses cold (light), loose
## papers lift off the floor (motion). Only in chunks with nothing hanging, no pits and no shutters, so the other surface
## is a clear run. Enemies caught in it fall the length of the room (gravity deaths). Story: the world editing itself.

const FLIP_TELL := 1.5
const EVERY := 2.6
const BAN := ["shutter_high", "shutter_low", "rail", "wet", "mattress", "bell", "whistle", "crawler", "glyph", "turnstile"]

var flips := 0
var done := 0
var _next_tell := 0.0
var _told := -1
var _start_flipped := false


func can_run(b: ChunkBuilder, _flip: bool) -> String:
	if not b.pits.is_empty():
		return "pits"
	for k in kinds(b):
		if k in BAN:
			return "has a %s (not clear on both surfaces)" % k
	return ""


func _init() -> void:
	tell_time = FLIP_TELL + 0.1


func _plan() -> void:
	flips = 4 if big else 2
	duration = EVERY * (flips - 1) + 1.2
	_start_flipped = level.dial.flipped


func _tell_tick(dt: float) -> void:
	_flip_tell(0, dt)


func _flip_tell(i: int, dt: float) -> void:
	if _told != i:
		_told = i
		tell_audio("g_ev_rise", -4.0, 1.0 + 0.1 * i)
		tell_light(Vector3(0, ChunkBuilder.CEIL_Y - 0.5, player_local().z - 10.0), Color(0.5, 1.0, 0.9), 3.0, 14.0)
		tell_anim()
	if fmod(t, 0.2) < dt:
		Gore.spray("paper", level.player.global_position - level.player.global_basis.z * 6.0, -Game.gravity_dir * 4.0, 1.0, Color(0.9, 0.86, 0.75), 0.3)


func _begin() -> void:
	_flip()


func _active_tick(dt: float) -> void:
	if done < flips:
		var next_at := done * EVERY
		if t >= next_at - FLIP_TELL and t < next_at:
			_flip_tell(done, dt)
		if t >= next_at:
			_flip()


func _flip() -> void:
	done += 1
	var now_flipped := Game.gravity_dir.y > 0.5
	if now_flipped:
		Rules.clear()
	else:
		Rules.activate("inversion")
	Juice.play("rule_inversion", -6.0, 1.2)
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is TrainingDummy and not e.dead and (chunk.node as Node3D).is_ancestor_of(e) and (e as TrainingDummy).surface_gravity == Vector3.ZERO:
			e.env_kill("gravity", Game.gravity_dir)


func _end() -> void:
	# whatever happened, leave gravity as the Dial says it is
	if level.dial.flipped:
		Rules.activate("inversion")
	else:
		Rules.clear()
