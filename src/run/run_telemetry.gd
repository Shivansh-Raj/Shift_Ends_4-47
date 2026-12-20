class_name RunTelemetry
extends Node
## Measures what the run FEELS like, in numbers: speed (avg/peak), and the chaos check per 10 s
## window: threat events, juice events, longest stretch with nothing threatening on screen.
## Floors (milestone plan): >= 4 threats and >= 5 juice events per window, <= 1.5 s of nothing on screen.
## Written to user://run_log.jsonl at the end of every run so a human playtest leaves data behind.

const WINDOW := 10.0
const FLOOR_THREATS := 4
const FLOOR_JUICE := 5
const FLOOR_EMPTY := 1.5
const SEE_AHEAD := 30.0

var player: PlayerController
var level: Node3D
var threats: Array[Dictionary] = []     # {z (world), kind, w, seen}
var windows: Array[Dictionary] = []
var t := 0.0
var speed_sum := 0.0
var speed_n := 0
var peak := 0.0
var distance := 0.0
var _w_t := 0.0
var _w_threats := 0.0
var _w_juice := 0
var _w_empty := 0.0
var _w_empty_max := 0.0
var _w_speed := 0.0
var _w_n := 0
var _last_z := 0.0
var running := false


func begin(p: PlayerController) -> void:
	player = p
	threats.clear()
	windows.clear()
	t = 0.0; speed_sum = 0.0; speed_n = 0; peak = 0.0; distance = 0.0
	_w_t = 0.0; _w_threats = 0.0; _w_juice = 0; _w_empty = 0.0; _w_empty_max = 0.0; _w_speed = 0.0; _w_n = 0
	_last_z = p.global_position.z
	running = true


func register_threat(world_z: float, kind: String, w: float) -> void:
	threats.append({"z": world_z, "kind": kind, "w": w, "seen": false})


func shift(dz: float) -> void:
	for th in threats:
		th.z += dz
	_last_z += dz


func juice(_what := "") -> void:
	if running:
		_w_juice += 1


func avg_speed() -> float:
	return speed_sum / maxf(speed_n, 1)


func _physics_process(dt: float) -> void:
	if not running or player == null:
		return
	t += dt
	var v := player.horizontal_speed()
	speed_sum += v
	speed_n += 1
	peak = maxf(peak, v)
	_w_speed += v
	_w_n += 1
	var pz := player.global_position.z
	distance += maxf(_last_z - pz, 0.0)
	_last_z = pz
	var on_screen := false
	for th in threats:
		var tz: float = th.z
		if tz < pz + 3.0 and tz > pz - SEE_AHEAD:
			on_screen = true
		if not th.seen and pz <= tz + SEE_AHEAD:
			th.seen = true
			_w_threats += th.w
	# drop passed threats so the list stays small
	while threats.size() > 0 and threats[0].z > pz + 40.0:
		threats.pop_front()
	if on_screen:
		_w_empty = 0.0
	else:
		_w_empty += dt
		_w_empty_max = maxf(_w_empty_max, _w_empty)
	_w_t += dt
	if _w_t >= WINDOW:
		_close_window(WINDOW)


func _close_window(len: float) -> void:
	windows.append({
		"t0": snappedf(t - len, 0.1), "len": snappedf(len, 0.1),
		"avg_speed": snappedf(_w_speed / maxf(_w_n, 1), 0.1),
		"threats": snappedf(_w_threats, 0.1), "juice": _w_juice, "max_empty_s": snappedf(_w_empty_max, 0.1),
	})
	_w_t = 0.0; _w_threats = 0.0; _w_juice = 0; _w_empty_max = 0.0; _w_speed = 0.0; _w_n = 0


func finish(reason: String, extra := {}) -> Dictionary:
	if not running:
		return {}
	if _w_t >= 4.0:
		_close_window(_w_t)
	running = false
	var flagged: Array[String] = []
	for w in windows:
		var f: Array[String] = []
		if w.len >= WINDOW * 0.9:
			if w.threats < FLOOR_THREATS: f.append("threats %.0f<%d" % [w.threats, FLOOR_THREATS])
			if w.juice < FLOOR_JUICE: f.append("juice %d<%d" % [w.juice, FLOOR_JUICE])
		if w.max_empty_s > FLOOR_EMPTY: f.append("empty %.1fs>%.1fs" % [w.max_empty_s, FLOOR_EMPTY])
		if not f.is_empty():
			flagged.append("t=%.0fs: %s" % [w.t0, ", ".join(f)])
	var rec := {
		"reason": reason, "time_s": snappedf(t, 0.1), "distance_m": snappedf(distance, 1.0),
		"avg_speed": snappedf(avg_speed(), 0.1), "peak_speed": snappedf(peak, 0.1),
		"assist": Game.assist_speed, "windows": windows.duplicate(true), "flagged": flagged,
	}
	rec.merge(extra)
	var f := FileAccess.open("user://run_log.jsonl", FileAccess.READ_WRITE if FileAccess.file_exists("user://run_log.jsonl") else FileAccess.WRITE)
	if f:
		f.seek_end()
		f.store_line(JSON.stringify(rec))
	return rec
