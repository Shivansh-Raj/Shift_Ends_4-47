class_name EventDirector
extends Node
## gore-chaos section 4: short, spectacular, TELEGRAPHED events, so no two runs feel the same.
##  PACING  events replace or amplify a COMBO stretch (heat >= 2), never a breather (heat 0), never the glyph hall, never the
##          tutorial. The chance rises with heat. At most MAX_ACTIVE at once (never three), MIN_GAP_S between starts.
##  BIG     the "event of the run": once per ZONE_M, a bigger version of one event.
##  REWARD  survive it (still running when it ends) -> Gap + Stubs; Malice comments on the credit.
##  CAPS    MAX_LIGHTS event lights, MAX_CROWD crowd bodies in total.
##  DEV     F4 forces the next event in the list (Shift+F4: the big version). Dev builds only (F6 is the Gap readout).
## Each event is a RunEvent living in the chunk it happens in (see run_event.gd for the fairness rules).

const IDS := ["power_failure", "ceiling_collapse", "stampede", "shutter_cascade", "flood", "gravity_storm", "pa_number",
	"burning_corridor", "evacuation_alarm", "walls_closing", "mass_echo"]
const SCRIPTS := {
	"power_failure": preload("res://src/run/events/ev_power_failure.gd"), "ceiling_collapse": preload("res://src/run/events/ev_ceiling_collapse.gd"),
	"stampede": preload("res://src/run/events/ev_stampede.gd"), "shutter_cascade": preload("res://src/run/events/ev_shutter_cascade.gd"),
	"flood": preload("res://src/run/events/ev_flood.gd"), "gravity_storm": preload("res://src/run/events/ev_gravity_storm.gd"),
	"pa_number": preload("res://src/run/events/ev_pa_number.gd"), "burning_corridor": preload("res://src/run/events/ev_burning_corridor.gd"),
	"evacuation_alarm": preload("res://src/run/events/ev_evacuation_alarm.gd"), "walls_closing": preload("res://src/run/events/ev_walls_closing.gd"),
	"mass_echo": preload("res://src/run/events/ev_mass_echo.gd"),
}
const MAX_ACTIVE := 2
const MAX_LIGHTS := 6
const MAX_CROWD := 10
const MIN_GAP_S := 14.0
const ZONE_M := 1000.0
const REWARD_GAP := 0.5
const REWARD_GAP_BIG := 1.0
const STUBS := 2
const STUBS_BIG := 5

signal started(id: String, big: bool)
signal ended(id: String, big: bool, survived: bool)

var level: RunLevel
var enabled := true                    ## tests and the tutorial switch it off
var active: Array[RunEvent] = []
var history: Array = []                ## [{id, big, at_m, survived, hurt}]
var survived := 0
var survived_big := 0
var peak_active := 0
var crowd := 0                         ## crowd bodies alive (stampede, echo)
var _since := 0.0
var _last_chunk: Dictionary = {}
var _zone := 0
var _big_due := false
var guarantee := false                 ## variety-4: Malice's door: the next eligible chunk gets an event
var _force_i := 0
var _recent: Array[String] = []


func begin_run() -> void:
	for e in active.duplicate():
		if is_instance_valid(e):
			e.finish()
	active.clear()
	history.clear()
	survived = 0
	survived_big = 0
	crowd = 0
	_since = 0.0
	_zone = 0
	_big_due = false
	guarantee = false
	_last_chunk = {}
	_recent.clear()
	level.dark_from_z = -INF
	level.dark_to_z = INF
	level.event_dim = 1.0


## behind the loading screen: draw one of every material the events use, so the first event never hitches
func prewarm(at: Vector3) -> void:
	var root := Node3D.new()
	add_child(root)
	root.global_position = at
	var mats: Array[Material] = []
	var m1 := RunEvent.flat_mat(Color(0.45, 0.95, 1.0), 2.5)
	m1.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mats.append(m1)
	mats.append(RunEvent.flat_mat(Color(0.78, 0.76, 0.66)))
	mats.append(RunEvent.flat_mat(Color(1.0, 0.5, 0.15), 2.5))
	var m4 := RunEvent.flat_mat(Color(1.0, 0.45, 0.1), 3.0)
	m4.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m4.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mats.append(m4)
	var m5 := RunEvent.flat_mat(Color(0.02, 0.03, 0.05))
	m5.metallic = 0.6
	m5.roughness = 0.05
	mats.append(m5)
	var x := -1.0
	for m in mats:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3.ONE * 0.2
		mi.mesh = bm
		mi.material_override = m
		root.add_child(mi)
		mi.position = Vector3(x, 0, 0)
		x += 0.4
	var lb := Label3D.new()
	lb.text = "0"
	root.add_child(lb)
	var w := WetFloor.new()
	root.add_child(w)
	var l := OmniLight3D.new()
	root.add_child(l)
	await get_tree().create_timer(0.3).timeout
	root.queue_free()


## a decision window: the end of a tell, or a hazard in play (LineDirector stays quiet)
func busy() -> bool:
	for e in active:
		if is_instance_valid(e) and ((e.ph == RunEvent.Ph.TELL and e.t > e.tell_time - 1.2) or e.ph == RunEvent.Ph.ACTIVE):
			return true
	return false


func light_count() -> int:
	var n := 0
	for e in active:
		if is_instance_valid(e):
			n += e._lights.filter(func(l: OmniLight3D) -> bool: return is_instance_valid(l)).size()
	return n


func _physics_process(dt: float) -> void:
	_since += dt
	if level == null or level.player == null or level.seated:
		return
	var dist := -level.player.global_position.z + level.origin_shift
	var z := int(dist / ZONE_M)
	if z > _zone:
		_zone = z
		_big_due = true
	if not enabled or level.tutorial.active:
		return
	# decide once per chunk: when you are 30-40 m from the start of the chunk after this one
	var nxt := _chunk_ahead(36.0)
	if nxt.is_empty() or nxt == _last_chunk:
		return
	_last_chunk = nxt
	if active.size() >= MAX_ACTIVE or (_since < MIN_GAP_S and not guarantee):
		return
	var heat := int(ChunkLib.META.get(nxt.id, {"heat": 0}).heat)
	if heat < 2:
		return                                       # never a breather (or an easy stretch)
	if ChunkLib.META.get(nxt.id, {}).has("mechanic"):
		return                                       # variety: a mechanic chunk is already the moment (doc 19)
	var p := 0.10 + 0.12 * heat + 0.04 * minf(dist / 1000.0, 3.0)
	if _big_due or guarantee:
		p = 1.0
	if randf() > p:
		return
	var id := pick(nxt)
	if id != "":
		start(id, nxt, _big_due)
		guarantee = false


func _chunk_ahead(lead: float) -> Dictionary:
	var pz := level.player.global_position.z
	for ch in level.chunks:
		if ch.z0 < pz and ch.z0 > pz - lead and ch.id != "start":
			return ch
	return {}


## an event that can happen in this chunk, avoiding the last three
func pick(ch: Dictionary) -> String:
	var ok := []
	for id: String in IDS:
		if id in _recent:
			continue
		if make(id).can_run(ch.builder, ch.flip) == "":
			ok.append(id)
	if ok.is_empty():
		return ""
	return ok[randi() % ok.size()]


static func make(id: String) -> RunEvent:
	var e: RunEvent = SCRIPTS[id].new()
	e.id = id
	e.name = "Event_" + id
	return e


func start(id: String, ch: Dictionary, big := false) -> RunEvent:
	var e := make(id)
	var why := e.can_run(ch.builder, ch.flip)
	if why != "":
		push_warning("event %s refused in %s: %s" % [id, ch.id, why])
		e.free()
		return null
	if active.size() >= MAX_ACTIVE:
		e.free()
		return null
	e.setup(level, ch, big)
	active.append(e)
	peak_active = maxi(peak_active, active.size())
	_since = 0.0
	if big:
		_big_due = false
	_recent.append(id)
	if _recent.size() > 3:
		_recent.pop_front()
	level.voice.event("ev_" + id)
	level.telemetry.juice("event")
	started.emit(id, big)
	return e


## dev: force the next event (in order) in the first chunk ahead where it can run
func force_next(big := false) -> String:
	for k in IDS.size():
		var id: String = IDS[(_force_i + k) % IDS.size()]
		for ch in level.chunks:
			if ch.z0 < level.player.global_position.z - 8.0 and ch.id not in ["start", "rewrite_hall", "records_threshold"]:
				if make(id).can_run(ch.builder, ch.flip) == "":
					_force_i = (_force_i + k + 1) % IDS.size()
					if active.size() >= MAX_ACTIVE:
						active[0].finish()
					start(id, ch, big)
					return id
	return ""


func force(id: String, big := false) -> RunEvent:
	for ch in level.chunks:
		if ch.z0 < level.player.global_position.z - 8.0 and ch.id not in ["start", "rewrite_hall", "records_threshold"]:
			if make(id).can_run(ch.builder, ch.flip) == "":
				return start(id, ch, big)
	return null


func on_finished(e: RunEvent) -> void:
	active.erase(e)
	var ok := not level.seated
	history.append({"id": e.id, "big": e.big, "at_m": int(-level.player.global_position.z + level.origin_shift), "survived": ok, "hurt": e.hurt})
	if ok:
		survived += 1
		if e.big:
			survived_big += 1
		level.pursuer.change(REWARD_GAP_BIG if e.big else REWARD_GAP, "event")
		level.voice.run_ctx["big_event"] = e.big
		level.voice.event("event_survived", {"big": e.big})
	ended.emit(e.id, e.big, ok)


func stubs() -> int:
	return survived * STUBS + survived_big * (STUBS_BIG - STUBS)


func _unhandled_input(ev: InputEvent) -> void:
	if Game.dev and ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_F4:
		var id := force_next(ev.shift_pressed)
		if level.look:
			level.look.toast("EVENT: %s%s" % [id.to_upper().replace("_", " "), " (BIG)" if ev.shift_pressed else ""] if id != "" else "NO CHUNK AHEAD FITS AN EVENT")
