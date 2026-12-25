class_name DeskChanges
extends RefCounted
## H4: microsleeps and desk changes (docs/office/horror_direction.md, condition 4: rare, fair, non-disruptive).
##   microsleep  at your desk, idle (no input for 20 s): your eyes close (a sequence: seq.microsleep, the body held, control
##               always back). In the dark, ONE small thing on your desk changes, and sometimes a minute or two is gone
##               (only when no deadline, audit or meeting is within ten minutes: it never costs you a task).
##   desk diff   away from your desk for five minutes or more: one thing has changed when you come back (drawn only while
##               the desk is out of your sight).
## The changes are a fixed pool, each once a night, chosen with the shift RNG (deterministic, saved: WorldState.desk_edits).
## None touches the work: no item, task, policy or mail. Engine rule: no Node here.

const POOL := ["mug_moved", "lamp_off", "notepad_line", "card_down", "badge_down", "screen_app"]
const SAFE_WINDOW := 600           ## no time is lost if anything is due within this many game seconds

var ws: WorldState
var notes: Array = []
var trace_fn: Callable
var safe_fn: Callable              ## (secs) -> bool: may the clock jump this far now? (set by Shift)
var skip_fn: Callable              ## (secs) -> void: the jump itself (Clock.time_skip, set by Shift)


func setup(state: WorldState, effect_notes: Array, log_fn: Callable) -> void:
	ws = state
	notes = effect_notes
	trace_fn = log_fn
	if not ws.d.has("desk_edits"):
		ws.d["desk_edits"] = []


func edits() -> Array:
	if not ws.d.has("desk_edits"):
		ws.d["desk_edits"] = []
	return ws.d.desk_edits


func has(edit: String) -> bool:
	return edits().any(func(e: Dictionary) -> bool: return String(e.edit) == edit)


## The `desk_edit {via}` effect: the next change from the pool (none left = nothing happens).
func apply(via: String, forced := "") -> String:
	var left := POOL.filter(func(x: String) -> bool: return not has(x))
	if forced == "" and left.is_empty():
		return ""
	var pick: String = forced if forced != "" else left[ws.randi_range(0, left.size() - 1)]   # H5: an encounter names its change
	edits().append({"edit": pick, "t": ws.t(), "via": via})
	notes.append({"kind": "state", "path": "desk.edits"})
	trace_fn.call({"kind": "desk_edit", "t": ws.t(), "edit": pick, "via": via})
	return pick


## The `lose_time {secs}` effect (inside a microsleep only): the clock jumps, if nothing is due soon.
func lose(secs: int) -> bool:
	if secs <= 0 or not safe_fn.is_valid() or not bool(safe_fn.call(secs)):
		trace_fn.call({"kind": "lose_time", "t": ws.t(), "secs": secs, "skipped": true})
		return false
	ws.inc("microsleep_lost_s", secs)
	skip_fn.call(secs)
	trace_fn.call({"kind": "lose_time", "t": ws.t(), "secs": secs})
	return true
