class_name LineDirector
extends Node
## RUN DIALOGUE (doc 03 3.8). Lines live in config/lines.json. Never covers a critical moment:
##  priority 4 critical (never interrupted, may interrupt) | 3 danger callout (interrupts <= 2) | 2 reaction (only if no P>=3 is on)
##  | 1 banter (calm only) | 0 ambient (breathers)
##  BLACKOUT: no P<=2 line STARTS within 1.2 s before a telegraphed threat ahead, while something is telegraphing near you,
##            during a parry window, or while an armed glyph waits ahead (the decision window).
##  RATE: one P<=2 line per 3.5 s; two speakers per exchange; a reply fires within 1.8 s or is dropped.
##  STALENESS: anything queued for more than 2.5 s is dropped. An interrupted line is cut with a clipped "-".
##  MEMORY: counters/flags in Progress; 'once', 'cooldown_runs' and 'callback' (needs 3+ unrelated lines since) gate repeats.

signal spoke(who: String, text: String, priority: int)
signal clipped(who: String, text: String)

const RATE := 3.5
const REPLY_WINDOW := 1.8
const STALE := 2.5
const BLACKOUT_LEAD := 1.2

var lines: Array = []
var level: RunLevel
var say_cb: Callable                  ## (who, text) -> shows the bubble (Companions); tests record instead
var clock := 0.0
var current := {}                     ## {who, text, priority, until}
var queue: Array = []                 ## {line, t, reply_of}
var last_start := -99.0
var last_who := ""
var since_callback := 99
var recent: Array[String] = []        ## line ids, newest last
var run_ctx := {}                     ## per-run flags (pb_this_run, sword_used...)
var log: Array = []                   ## [t, who, text, priority, event] (tests, telemetry)
var force_blackout := false           ## tests
var _edges := {}
var _rewrite_t := -1.0
var _hurt_since_rewrite := false
var _speed_t := 0.0
var _speed_acc := 0.0
var _speed_n := 0
var _last_chunk := ""
var _seen_glyph: Object = null
var _seen_enemies := {}


func _ready() -> void:
	var f := FileAccess.open("res://config/lines.json", FileAccess.READ)
	if f:
		var j: Variant = JSON.parse_string(f.get_as_text())
		if j is Dictionary:
			lines = j.lines
	Progress.ensure()


# ------------------------------------------------------------------ events in

func begin_run() -> void:
	queue.clear()
	current = {}
	run_ctx = {"distance_pb_announced": false, "sword_used": false, "first_kill": true}
	_edges = {}
	_seen_enemies = {}
	_seen_glyph = null
	_rewrite_t = -1.0
	Progress.inc("runs")
	event("run_start")


func event(name: String, ctx := {}) -> bool:
	var cands := []
	for l in lines:
		if l.when.event == name and _eligible(l, ctx):
			cands.append(l)
	if cands.is_empty():
		return false
	# freshest first, and prefer the speaker who did not talk last
	var best: Dictionary = cands[0]
	var best_r := -1e9
	for c in cands:
		var r := _rank(c)                  # ranked once each (it has a random term: never inside a sort comparator)
		if r > best_r:
			best_r = r
			best = c
	var line: Dictionary = best.duplicate(true)
	for k: String in ctx:
		line.text = String(line.text).replace("$" + k, str(ctx[k]))        # $hazard, $number (variety-2)
	queue.append({"line": line, "t": clock, "reply_of": "", "event": name})
	return true


func _rank(l: Dictionary) -> float:
	var r := randf() * 0.5
	var i := recent.rfind(l.id)
	r += 3.0 if i < 0 else float(recent.size() - i) * 0.3
	if l.who != last_who:
		r += 0.8
	if l.get("callback", false):
		r += 2.0                                   # memory lines win when they are allowed at all
	return r


func _eligible(l: Dictionary, ctx: Dictionary) -> bool:
	var w: Dictionary = l.when
	var played: Dictionary = Progress.data.lines.played
	if l.get("once", false) and played.has(l.id):
		return false
	if l.has("cooldown_runs") and Progress.data.lines.last_run.has(l.id) and Progress.count("runs") - int(Progress.data.lines.last_run[l.id]) < int(l.cooldown_runs):
		return false
	if l.get("callback", false) and since_callback < 3:
		return false
	if w.has("flag") and not (run_ctx.get(w.flag, false) or Progress.flag(w.flag)):
		return false
	if w.has("min_distance") and float(ctx.get("distance", 0.0)) < float(w.min_distance):
		return false
	if w.has("max_distance") and float(ctx.get("distance", 1e9)) > float(w.max_distance):
		return false
	for k: String in w.get("counter", {}):
		var key := k.replace("$hazard", ctx.get("hazard", "?"))
		var cond: String = w.counter[k]
		var v := Progress.count(key)
		var n := int(cond.substr(2))
		if cond.begins_with(">=") and v < n: return false
		if cond.begins_with("<=") and v > n: return false
	return true


# ------------------------------------------------------------------ the director

func blackout() -> bool:
	if force_blackout:
		return true
	if level == null or level.player == null:
		return false
	var p := level.player
	if p.combat and p.combat.parry_active():
		return true
	var pz := p.global_position.z
	var v := maxf(p.horizontal_speed(), 6.0)
	for th in level.telemetry.threats:
		var dt: float = (pz - float(th.z)) / v
		if dt > 0.0 and dt < BLACKOUT_LEAD:
			return true
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is Rusher and e.st == Rusher.St.TELEGRAPH and (e as Node3D).global_position.distance_to(p.global_position) < 25.0:
			return true
	var g := level.waiting_glyph
	if g and is_instance_valid(g) and g.armed and not g.resolved:
		return true
	if level.events and level.events.busy():
		return true                              # gore-chaos: an event's hazard (or the end of its tell) is a decision window
	return false


func _process(dt: float) -> void:
	clock += dt
	if level:
		_watch(dt)
	if not current.is_empty() and clock >= current.until:
		current = {}
	# drop stale lines; replies have their own, shorter window
	for q in queue.duplicate():
		var limit := REPLY_WINDOW if q.reply_of != "" else STALE
		if clock - q.t > limit:
			queue.erase(q)
	if queue.is_empty():
		return
	queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.line.priority) > int(b.line.priority))
	var q: Dictionary = queue[0]
	var pr := int(q.line.priority)
	var cur_pr := int(current.get("priority", -1))
	if not current.is_empty():
		if pr >= 3 and pr > cur_pr and cur_pr < 4:
			_clip()                                    # danger or critical cuts in
		elif q.reply_of != "" and q.reply_of == current.get("id", "") and clock >= current.until - 0.05:
			pass
		else:
			return
	if pr <= 2:
		if blackout():
			return
		if q.reply_of == "" and clock - last_start < RATE:
			return
		if pr <= 1 and _calm() == false:
			return
	queue.erase(q)
	_start(q)


func _calm() -> bool:
	## banter waits for a quiet stretch: no damage in the last 3 s and the Gap not closing hard
	return level == null or level.pursuer.gap > 3.0


func _start(q: Dictionary) -> void:
	var l: Dictionary = q.line
	var words := String(l.text).split(" ").size()
	current = {"id": l.id, "who": l.who, "text": l.text, "priority": int(l.priority), "until": clock + 0.35 + 0.28 * words}
	if q.reply_of == "":
		last_start = clock
	last_who = l.who
	recent.append(l.id)
	if recent.size() > 24:
		recent.remove_at(0)
	since_callback = 0 if l.get("callback", false) else since_callback + 1
	Progress.data.lines.played[l.id] = int(Progress.data.lines.played.get(l.id, 0)) + 1
	Progress.data.lines.last_run[l.id] = Progress.count("runs")
	log.append([snappedf(clock, 0.01), l.who, l.text, int(l.priority), q.get("event", "")])
	if say_cb.is_valid():
		say_cb.call(l.who, l.text)
	spoke.emit(l.who, l.text, int(l.priority))
	if l.has("reply") and q.reply_of == "":
		var r: Dictionary = l.reply
		var rl := {"id": l.id + ":reply", "who": r.who, "text": r.text, "priority": l.priority}
		queue.append({"line": rl, "t": current.until, "reply_of": l.id, "event": q.get("event", "")})


func _clip() -> void:
	var words: PackedStringArray = String(current.text).split(" ")
	var cut := " ".join(words.slice(0, maxi(1, words.size() / 2))) + "-"
	log.append([snappedf(clock, 0.01), current.who, cut, int(current.priority), "clipped"])
	if say_cb.is_valid():
		say_cb.call(current.who, cut)
	clipped.emit(current.who, cut)
	current = {}


# ------------------------------------------------------------------ watching the run for situations

func _edge(key: String, on: bool) -> bool:
	var was: bool = _edges.get(key, false)
	_edges[key] = on
	return on and not was


func _watch(dt: float) -> void:
	if level.seated:
		return
	var p := level.player
	var gap := level.pursuer.gap
	if gap < 3.0 and _edge("gap_low", true):
		event("gap_low")
	elif gap > 4.5:
		_edges["gap_low"] = false
	if _edge("glare", Juice.glare > 0.45):
		event("glare")
	# slow: averaged over 3 s
	_speed_t += dt
	_speed_acc += p.horizontal_speed()
	_speed_n += 1
	if _speed_t >= 3.0:
		if _speed_acc / _speed_n < 8.0 and level.telemetry.t > 6.0:
			event("slow")
		_speed_t = 0.0; _speed_acc = 0.0; _speed_n = 0
	var dist := -p.global_position.z + level.origin_shift
	if _edge("m1000", dist > 1000.0):
		event("milestone_1000")
	var best := int(Progress.data.best.distance)
	if best > 200 and dist > best and not run_ctx.distance_pb_announced:
		run_ctx.distance_pb_announced = true
		run_ctx.pb_this_run = true
		event("personal_best")
	var ch: String = level.current_chunk().get("id", "")
	if ch != _last_chunk:
		_last_chunk = ch
		if ch == "records_threshold":
			event("zone_change")
		elif int(ChunkLib.META.get(ch, {"heat": 1}).heat) == 0 and ch != "start":
			event("breather")
	var g := level.waiting_glyph
	if g and is_instance_valid(g) and g != _seen_glyph and absf(g.global_position.z - p.global_position.z) < 40.0:
		_seen_glyph = g
		event("glyph_ahead")
	for e in get_tree().get_nodes_in_group("enemy"):
		var ahead: float = p.global_position.z - (e as Node3D).global_position.z
		if ahead < 0.0 or ahead > 30.0 or _seen_enemies.has(e):
			continue
		if e is QueueJumper and not e.dormant:
			_seen_enemies[e] = true
			event("danger_jumper")
		elif e is Crawler and e.c != Crawler.C.CEIL:
			_seen_enemies[e] = true
			event("danger_crawler")
		elif e is WhistleBlower and e.inhaling():
			_seen_enemies[e] = true
			event("danger_whistle")
	if _rewrite_t >= 0.0 and clock - _rewrite_t > 3.0:
		event("rewrite_bad" if _hurt_since_rewrite else "rewrite_good")
		_rewrite_t = -1.0


func on_rewrite() -> void:
	Progress.inc("rewrites_total")
	_rewrite_t = clock
	_hurt_since_rewrite = false


func on_hurt() -> void:
	_hurt_since_rewrite = true
	event("hit")


func on_kill(kind: String) -> void:
	Progress.inc("kills_total")
	Progress.inc("kills_by_type." + kind)
	if run_ctx.get("first_kill", false):
		run_ctx.first_kill = false
		event("first_kill")
	else:
		event("kill")


## a seated line chosen for the Incident Report (not spoken): [who, text]
func quip(ctx: Dictionary) -> Array:
	var c := []
	for l in lines:
		if l.when.event == "seated" and _eligible(l, ctx):
			c.append(l)
	if c.is_empty():
		return []
	var l: Dictionary = c[randi() % c.size()]
	return [l.who, String(l.text).replace("$hazard", ctx.get("hazard", ""))]


func on_seated(distance: float, hazard: String, pb := false) -> void:
	if hazard != "":
		Progress.inc("deaths_by." + hazard)
	if not run_ctx.get("sword_used", false):
		Progress.inc("sword_unused_runs")
	else:
		Progress.set_count("sword_unused_runs", 0)
	Progress.set_flag("last_was_pb", pb)
	if pb:
		run_ctx.pb_this_run = true          # (Meta.close_run already recorded the new best)
	queue.clear()
	current = {}
	event("seated", {"distance": distance, "hazard": hazard})
	Progress.save()
