class_name EventEngine
extends RefCounted
## Content events (docs/office/PLAN.md 3.12): something happens AT a time, WHEN a condition becomes true, or ON an action.
##   {"id": "ev.x", "trigger": {"at": "00:20"} | {"after_beat": "+00:02"} | {"when": Condition} | {"on_action": {"verb": "enter", "args": {...}}},
##    "once": true, "effects": [...]}
## on_signal: reserved for engine signals (Phase 3+); today such an event fires only through a trigger or schedule effect.
## WHEN is EDGE-triggered: it fires when its condition turns true (false -> true), not on every check while it stays true;
## the last value is kept in WorldState.when_last so a save does not re-fire it. Checks run in id order and repeat while
## something fired, at most MAX_PASSES times per check (a content loop is reported, never hangs).
## Engine rule: no Node here.

const MAX_PASSES := 8

var ws: WorldState
var effects: Effects
var scheduler: Scheduler
var facts: Callable
var trace_fn: Callable
var defs: Dictionary = {}          ## id -> event definition (from Content)
var _ids: Array = []               ## sorted


func setup(state: WorldState, eff: Effects, sched: Scheduler, fact_fn: Callable, log_fn: Callable, event_defs: Dictionary) -> void:
	ws = state
	effects = eff
	scheduler = sched
	facts = fact_fn
	trace_fn = log_fn
	defs = event_defs
	_ids = defs.keys()
	_ids.sort()


## At the start of a shift: put every timed event on the scheduler (later times than now only).
func schedule_timed() -> void:
	for id: String in _ids:
		var tr: Dictionary = defs[id].trigger
		if tr.has("at"):
			var at := Content.time(String(tr.at))
			if at >= ws.t():
				scheduler.add(at, id, "t")
		elif tr.has("after_beat"):
			scheduler.add(Content.time(String(tr.after_beat), int(ws.d.beat)), id, "beat")


## Fire an event by id (scheduled, triggered by an effect, or by a match). Respects `once`.
func fire(id: String, ctx := {}) -> bool:
	var def: Dictionary = defs.get(id, {})
	if def.is_empty():
		trace_fn.call({"kind": "error", "t": ws.t(), "text": "unknown event '%s'" % id})
		return false
	if bool(def.get("once", true)) and int(ws.d.fired.get(id, 0)) > 0:
		return false
	ws.d.fired[id] = int(ws.d.fired.get(id, 0)) + 1
	trace_fn.call({"kind": "event", "t": ws.t(), "id": id})
	var c := ctx.duplicate()
	c["source"] = id
	effects.apply(def.get("effects", []), c)
	return true


## Events listening for this action (verb, and every listed arg equal). In id order.
func on_action(action: Dictionary) -> void:
	for id: String in _ids:
		var tr: Dictionary = defs[id].trigger
		if not tr.has("on_action"):
			continue
		var want: Dictionary = tr.on_action
		if String(want.get("verb", "")) != String(action.verb):
			continue
		var ok := true
		var args: Dictionary = action.get("args", {})
		for k in want.get("args", {}):
			if str(args.get(k, null)) != str(want.args[k]):
				ok = false
				break
		if ok:
			fire(id, {"action": action})


## Edge-triggered WHEN events. Repeats while something fired (cascades), bounded.
func check_when() -> void:
	for pass_i in MAX_PASSES + 1:
		if pass_i == MAX_PASSES:
			trace_fn.call({"kind": "error", "t": ws.t(), "text": "when-event cascade did not settle after %d passes (content loop?)" % MAX_PASSES})
			effects.notes.append({"kind": "error", "text": "when-event cascade did not settle"})
			return
		var fired_any := false
		for id: String in _ids:
			var tr: Dictionary = defs[id].trigger
			if not tr.has("when"):
				continue
			var now := Conditions.eval(tr.when, facts)
			var before := bool(ws.d.when_last.get(id, false))
			ws.d.when_last[id] = now
			if now and not before and fire(id):
				fired_any = true
		if not fired_any:
			return
