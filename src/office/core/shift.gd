extends Node
## SHIFT (autoload): the authoritative game state of The Shift and the only door into it (docs/office/ADR-000).
## A THIN facade: the logic lives in the engine classes it owns (Clock, Scheduler, Effects, EventEngine; later Policy,
## Task, Mail, Calendar, Composure, Awareness). Nodes read through fact()/signals and act through perform().
##
## THE ACTION PIPELINE (fixed order, PLAN 2.2):
##   1 normalise (verb, args, actor, t)   2 policy verdict (Phase 4; Phase 2 allows everything)   3 refused -> stop
##   4 apply to WorldState                5 ledgers (Phase 4)   6 tasks (Phase 3)   7 events on this action, then WHEN events
##   8 signals
## TIME: advance_game() moves in steps that stop at every scheduled moment, so an event always sees its own time.
## TRACE: every action, event, effect and error is logged; trace_hash chains them all, so two runs of the same inputs can
## be compared exactly (the determinism test). Nothing here touches the runner.

signal shift_started
signal shift_ended
signal clock_minute(t: int)
signal action_performed(action: Dictionary, verdict: Dictionary)
signal announced(text: String)
signal mail_received(mail_id: String)
signal state_changed(path: String)
signal state_restored
signal error_logged(text: String)

const TRACE_KEEP := 400
const SAVE_PATH := "user://shift.json"

var active := false
var auto_clock := true             ## tests turn this off and drive time with advance_game()
var ws: WorldState
var clock: Clock
var scheduler: Scheduler
var effects: Effects
var events: EventEngine
var trace: Array[Dictionary] = []  ## the last TRACE_KEEP entries (inspector)
var trace_hash := 0                ## chained hash of EVERY entry since begin/restore
var save_path := SAVE_PATH
var _minute := -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


# ------------------------------------------------------------------------------------------------------------ lifecycle

func begin(seed := 1, start := "") -> void:
	Content.ensure_loaded()
	var t0 := Content.time(start) if start != "" else Content.shift_start_s()
	_build(WorldState.fresh(seed, t0))
	active = true
	_log({"kind": "begin", "t": ws.t(), "seed": seed})
	events.schedule_timed()
	shift_started.emit()
	events.check_when()
	_after_time()


func end() -> void:
	if not active:
		return
	active = false
	shift_ended.emit()


func _build(state: WorldState) -> void:
	ws = state
	clock = Clock.new()
	var stall := String(Content.clock.get("stall_at", ""))
	clock.setup(ws, float(Content.clock.get("real_seconds_per_game_minute", 12.0)), Content.time(stall) if stall != "" else -1)
	scheduler = Scheduler.new(ws)
	effects = Effects.new()
	effects.ws = ws
	effects.clock = clock
	effects.scheduler = scheduler
	effects.trace_fn = _log
	events = EventEngine.new()
	effects.fire_event = func(id: String, ctx: Dictionary) -> void: events.fire(id, ctx)
	events.setup(ws, effects, scheduler, fact, _log, Content.events)
	trace.clear()
	trace_hash = 0
	_minute = ws.t() / 60


# ------------------------------------------------------------------------------------------------------------ time

func _physics_process(dt: float) -> void:
	if active and auto_clock:
		var whole := clock.take_real(dt)
		if whole > 0:
			advance_game(whole)


## Advance the game by `seconds`, stopping at every scheduled moment on the way.
func advance_game(seconds: int) -> void:
	var remaining := seconds
	var guard := 0
	while remaining > 0 and guard < 100000:
		guard += 1
		var step := mini(remaining, _gap_to_next())
		if step > 0:
			clock.advance_game(step)
			remaining -= step
		_after_time()


## Advance until the office clock reads `text` ("00:50"). Stops early if the clock stalls first.
func advance_to(text: String) -> void:
	var target := Content.time(text)
	while ws.t() < target and not bool(ws.d.stalled):
		advance_game(mini(target - ws.t(), 3600))


## A discrete time jump through an effect-like call (dev console, tests): same as the time_skip effect.
func time_skip(minutes: int) -> void:
	advance_game(minutes * 60)


func _gap_to_next() -> int:
	var best := 1 << 30
	for e: Dictionary in ws.d.scheduler:
		var now := ws.t() if e.on == "t" else int(ws.d.beat)
		if e.on == "t" and bool(ws.d.stalled) and int(e.at) > now:
			continue                                   # t is frozen: later t-entries never come due
		best = mini(best, maxi(int(e.at) - now, 0))
	return best                                        # 0 = something is due right now: process it without advancing


func _after_time() -> void:
	for e in scheduler.pop_due():
		events.fire(String(e.id), {"source": "scheduler"})
	var m := ws.t() / 60
	if m != _minute:
		_minute = m
		events.check_when()
		clock_minute.emit(ws.t())
	_flush_notes()


# ------------------------------------------------------------------------------------------------------------ actions

## THE way anything that matters happens. Returns the verdict
## {allowed: bool, violations: [], followed_unverified: [], trace: []}.
func perform(action: Dictionary) -> Dictionary:
	if not active:
		return {"allowed": false, "violations": [], "followed_unverified": [], "trace": [{"why": "no shift is running"}]}
	var a := {"verb": String(action.get("verb", "")), "args": action.get("args", {}).duplicate(true),
		"actor": String(action.get("actor", "player")), "t": ws.t()}
	var verdict := _policy_verdict(a)
	_log({"kind": "action", "t": a.t, "verb": a.verb, "args": a.args, "actor": a.actor, "allowed": verdict.allowed})
	if not verdict.allowed:
		action_performed.emit(a, verdict)
		return verdict
	_apply_action(a)
	events.on_action(a)
	events.check_when()
	_flush_notes()
	action_performed.emit(a, verdict)
	return verdict


## Phase 4 replaces this with PolicyEngine.evaluate(). Until then every action is allowed and judged by nothing.
func _policy_verdict(_a: Dictionary) -> Dictionary:
	return {"allowed": true, "violations": [], "followed_unverified": [], "trace": []}


## Step 4: the state change an action itself makes. Verbs without one only matter to policies, tasks and events.
func _apply_action(a: Dictionary) -> void:
	match a.verb:
		"enter":
			ws.d.player.room = String(a.args.get("room", ""))
		"move":
			ws.d.player.speed_class = String(a.args.get("speed_class", "walk"))


## Apply effects directly (dev console, tests, later: meeting outcomes).
func apply_effects(list: Array, source := "direct") -> void:
	effects.apply(list, {"source": source})
	events.check_when()
	_flush_notes()


# ------------------------------------------------------------------------------------------------------------ facts

## The single fact resolver behind every condition (PLAN 2.8). Paths:
##   time · beat · stalled · flag.<name> · counter.<name> · fired.<event id> · player.<key> (player.employee_id from content)
##   narrative.<key> · <entity id>.<key>, where an entity id is "<prefix>.<name>" (room.conf_204.occupied, mail.x.read)
func fact(path: String) -> Variant:
	if ws == null:
		return null
	var seg := path.split(".")
	match seg[0]:
		"time":
			return ws.t()
		"beat":
			return int(ws.d.beat)
		"stalled":
			return bool(ws.d.stalled)
		"flag":
			return ws.flag(path.substr(5))
		"counter":
			return ws.counter(path.substr(8))
		"fired":
			return int(ws.d.fired.get(path.substr(6), 0))
		"player":
			if seg.size() > 1 and seg[1] == "employee_id":
				return Content.employee_id()
			return ws.d.player.get(seg[1], null) if seg.size() > 1 else null
		"narrative":
			return ws.d.narrative.get(seg[1], null) if seg.size() > 1 else null
		"room":
			return _entity(ws.d.rooms, seg)
		"mail":
			return _entity(ws.d.mail, seg)
	return null


func _entity(table: Dictionary, seg: PackedStringArray) -> Variant:
	if seg.size() < 3:
		return null
	var rec: Variant = table.get(seg[0] + "." + seg[1], null)
	if not (rec is Dictionary):
		return null
	return (rec as Dictionary).get(".".join(seg.slice(2)), null)


# ------------------------------------------------------------------------------------------------------------ save

## Checkpoint saves only (design decision D13). Phase 8 adds: never during a meeting or an inspection.
func safe_to_save() -> bool:
	return active and ws != null


## Presentation -> state, right before a save (the player's body is the only thing the scene owns).
func note_player(pos: Vector3, yaw: float, pitch: float) -> void:
	if ws:
		ws.d.player.pos = [pos.x, pos.y, pos.z]
		ws.d.player.yaw = yaw
		ws.d.player.pitch = pitch


func save(path := "") -> bool:
	if not safe_to_save():
		return false
	var ok := SaveIO.save(ws.to_dict(), path if path != "" else save_path)
	_log({"kind": "save", "t": ws.t(), "ok": ok})
	return ok


func load_from(path := "") -> bool:
	var r := SaveIO.load_file(path if path != "" else save_path, WorldState.VERSION)
	if not r.ok or (r.data as Dictionary).is_empty():
		error_logged.emit("load failed: %s" % (r.error if r.error != "" else "no save"))
		return false
	restore(r.data)
	return true


func restore(data: Dictionary) -> void:
	_build(WorldState.from_dict(data))
	active = true
	_log({"kind": "restore", "t": ws.t()})
	state_restored.emit()


# ------------------------------------------------------------------------------------------------------------ trace

func _log(entry: Dictionary) -> void:
	trace.append(entry)
	if trace.size() > TRACE_KEEP:
		trace.pop_front()
	trace_hash = ("%d|%s" % [trace_hash, JSON.stringify(SaveIO.normalize(entry), "", true)]).hash()


func _flush_notes() -> void:
	var notes := effects.notes.duplicate()
	effects.notes.clear()
	for n: Dictionary in notes:
		match n.kind:
			"announce":
				announced.emit(String(n.text))
			"mail":
				mail_received.emit(String(n.mail))
			"state":
				state_changed.emit(String(n.path))
			"error":
				push_warning("SHIFT: " + String(n.text))
				error_logged.emit(String(n.text))
