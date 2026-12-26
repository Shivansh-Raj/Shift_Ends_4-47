class_name EncounterRunner
extends RefCounted
## H8 (PLAN Phase 8, 3.6): a meeting, played. A meeting's `play` block is a list of BEATS run in order on GAME time:
##   say    {speaker, text, secs}                         a subtitled line (secs: how long it holds)
##   wait   {secs} | {until: "HH:MM"}                     a silence (or until the meeting's start)
##   ask    {id, speaker, text, options[{id, text, value}], right_fact?: fact, on_correct, on_wrong, on_timeout, secs}
##          a question you answer (1-4); `correct` checks facts from your night ("How many copies went to 204?")
##   choose {id, speaker, text, options[{id, text, effects, outcome?}], on_timeout, secs}   a free decision
##   moment {what}                                        a group moment in the room (the head-turn), presentation only
##   outcome {id}                                         ends the meeting with that outcome's effects
## It starts only when you SIT in the meeting's seat (`seat`) during its window; if you never sit, the meeting is what it
## was (attendance only), so the golden hour's audits are untouched. Leave the room once seated: the `left_early` outcome.
## Saving is refused while it runs (D13). State: WorldState.meetings_play[mtg] (saved). Engine rule: no Node here.

const BEATS := ["say", "wait", "ask", "choose", "moment", "outcome"]

var ws: WorldState
var effects: Effects
var facts: Callable
var trace_fn: Callable
var notes: Array = []
var defs: Dictionary = {}           ## mtg.* -> meeting definition (only those with a `play` block run)
var present_fn: Callable            ## (room) -> bool: are the meeting's people in the room yet? (presentation; default yes)


func setup(state: WorldState, eff: Effects, fact_fn: Callable, log_fn: Callable, meetings: Dictionary) -> void:
	ws = state
	effects = eff
	notes = eff.notes
	facts = fact_fn
	trace_fn = log_fn
	defs = meetings
	if not ws.d.has("meetings_play"):
		ws.d["meetings_play"] = {}


func st(id: String) -> Dictionary:
	if not ws.d.has("meetings_play"):
		ws.d["meetings_play"] = {}
	if not ws.d.meetings_play.has(id):
		ws.d.meetings_play[id] = {"state": "idle", "beat": -1, "beat_t": 0, "answers": {}, "outcome": ""}
	return ws.d.meetings_play[id]


func play(id: String) -> Dictionary:
	return (defs.get(id, {}) as Dictionary).get("play", {})


## The meeting being played right now ("" = none): saving is refused while it is.
func running() -> String:
	for id: String in ws.d.get("meetings_play", {}):
		if String(ws.d.meetings_play[id].state) == "running":
			return id
	return ""


## The player sat down (Shift: sit). In a meeting's seat, in its window, while it has not been played: it begins.
func on_sit(seat: String) -> void:
	for id: String in defs:
		var pl := play(id)
		if pl.is_empty() or String(pl.get("seat", "")) != seat or String(st(id).state) != "idle":
			continue
		var t := ws.t()
		if t < Content.time(String(pl.get("from", "00:00"))) or t > Content.time(String(pl.get("until", "23:59"))):
			continue
		st(id).state = "running"
		trace_fn.call({"kind": "meeting_play", "t": t, "meeting": id, "what": "begun"})
		_enter(id, 0)


## The player went somewhere else while it was running: left early.
func on_enter(room: String) -> void:
	var id := running()
	if id == "" or room == String((defs[id] as Dictionary).get("calendar", {}).get("room", "")):
		return
	_finish(id, "left_early")


## An answer to the current ask / choose beat (Shift: the answer verb). Returns false if there is nothing to answer.
func answer(id: String, option: String) -> bool:
	var s := st(id)
	if String(s.state) != "running":
		return false
	var b: Dictionary = _beat(id, int(s.beat))
	if not (String(b.get("type", "")) in ["ask", "choose"]):
		return false
	var opt: Dictionary = {}
	for o: Dictionary in b.get("options", []):
		if String(o.id) == option:
			opt = o
	if opt.is_empty():
		return false
	s.answers[String(b.id)] = option
	notes.append({"kind": "cue", "cue": "meeting", "what": "answered", "meeting": id, "text": String(opt.text)})
	if String(b.type) == "ask" and b.has("right_fact"):     # right if the option's value is what your night says
		var ok := str(facts.call(String(b.right_fact))) == str(opt.get("value", ""))
		s.answers[String(b.id) + ".ok"] = ok
		effects.apply(b.get("on_correct" if ok else "on_wrong", []), {"source": id})
	effects.apply(opt.get("effects", []), {"source": id})
	if opt.has("outcome"):
		_finish(id, String(opt.outcome))
		return true
	_enter(id, int(s.beat) + 1)
	return true


## Game time passes (Shift): a beat that has held long enough moves on; a question nobody answered times out.
func tick() -> void:
	var id := running()
	if id == "":
		_nudge()
		return
	var s := st(id)
	var b: Dictionary = _beat(id, int(s.beat))
	if b.is_empty():
		return
	var room := String(((defs.get(id, {}) as Dictionary).get("calendar", {}) as Dictionary).get("room", ""))
	if present_fn.is_valid() and room != "" and not bool(present_fn.call(room)):
		s.beat_t = ws.t()                            # playtest 2026-12-26: nobody speaks from an empty chair; it holds
		return                                       # until the people are there, and each line then gets its full time
	if b.has("until") and ws.t() < Content.time(String(b.until)):
		return                                       # wait {until}: the meeting starts at its time, not when you sit
	if ws.t() - int(s.beat_t) < int(b.get("secs", 0)):
		return
	if String(b.get("type", "")) in ["ask", "choose"]:
		effects.apply(b.get("on_timeout", []), {"source": id})
		s.answers[String(b.id)] = "(no answer)"
		if b.has("timeout_outcome"):
			_finish(id, String(b.timeout_outcome))
			return
	_enter(id, int(s.beat) + 1)


## Playtest 2026-12-26: standing in the room once the meeting has started, nobody tells you it needs you to sit. Its
## `nudge` line ({speaker, text}) is said once, when its people are there and you are in the room, standing. It records
## nothing (the golden hour's audits are untouched); only the free chair starts the meeting.
func _nudge() -> void:
	for id: String in defs:
		var pl := play(id)
		var n: Dictionary = pl.get("nudge", {})
		var s := st(id)
		if n.is_empty() or String(s.state) != "idle" or bool(s.get("nudged", false)):
			continue
		var cal: Dictionary = (defs[id] as Dictionary).get("calendar", {})
		var room := String(cal.get("room", ""))
		var t := ws.t()
		if t < Content.time(String(cal.get("start", "00:00"))) or t > Content.time(String(pl.get("until", "23:59"))):
			continue
		if String(ws.d.player.room) != room or String(ws.d.player.get("seat", "")) != "":
			continue
		if present_fn.is_valid() and not bool(present_fn.call(room)):
			continue
		s["nudged"] = true
		notes.append({"kind": "cue", "cue": "meeting", "what": "nudge", "meeting": id, "speaker": String(n.get("speaker", "")), "text": String(n.get("text", ""))})


func _beat(id: String, i: int) -> Dictionary:
	var beats: Array = play(id).get("beats", [])
	return beats[i] if i >= 0 and i < beats.size() else {}


func _enter(id: String, i: int) -> void:
	var s := st(id)
	var beats: Array = play(id).get("beats", [])
	while i < beats.size():
		var b: Dictionary = beats[i]
		s.beat = i
		s.beat_t = ws.t()
		match String(b.type):
			"outcome":
				_finish(id, String(b.id))
				return
			"moment":
				notes.append({"kind": "cue", "cue": "meeting", "what": "moment", "meeting": id, "moment": String(b.get("what", ""))})
				i += 1
				continue
			_:
				notes.append({"kind": "cue", "cue": "meeting", "what": String(b.type), "meeting": id, "speaker": String(b.get("speaker", "")),
					"text": String(b.get("text", "")), "options": (b.get("options", []) as Array).map(func(o: Dictionary) -> String: return String(o.text)),
					"ids": (b.get("options", []) as Array).map(func(o: Dictionary) -> String: return String(o.id))})
				return
	_finish(id, String(play(id).get("default_outcome", "")))


func _finish(id: String, outcome: String) -> void:
	var s := st(id)
	if String(s.state) == "done":
		return
	s.state = "done"
	s.outcome = outcome
	trace_fn.call({"kind": "meeting_play", "t": ws.t(), "meeting": id, "what": "outcome", "outcome": outcome})
	notes.append({"kind": "cue", "cue": "meeting", "what": "end", "meeting": id, "outcome": outcome})
	effects.apply((play(id).get("outcomes", {}) as Dictionary).get(outcome, []), {"source": id})


static func check_play(id: String, m: Dictionary, db: Node) -> PackedStringArray:
	var out := PackedStringArray()
	var pl: Dictionary = m.get("play", {})
	if pl.is_empty():
		return out
	var w := "meeting %s play" % id
	if String(pl.get("seat", "")) == "":
		out.append("%s: needs the seat that starts it" % w)
	var outcomes: Dictionary = pl.get("outcomes", {})
	if not outcomes.has("left_early"):
		out.append("%s: needs a left_early outcome" % w)
	for b: Variant in pl.get("beats", []):
		if not (b is Dictionary) or not (String((b as Dictionary).get("type", "")) in BEATS):
			out.append("%s: unknown beat %s" % [w, str(b)])
			continue
		var t := String(b.type)
		if t in ["ask", "choose"]:
			if String(b.get("id", "")) == "" or (b.get("options", []) as Array).size() < 2 or (b.get("options", []) as Array).size() > 4:
				out.append("%s: %s needs an id and 2-4 options" % [w, t])
			for o: Variant in b.get("options", []):
				if o is Dictionary and o.has("outcome") and not outcomes.has(String(o.outcome)):
					out.append("%s: option outcome %s is not defined" % [w, o.outcome])
		if t == "outcome" and not outcomes.has(String(b.get("id", ""))):
			out.append("%s: outcome %s is not defined" % [w, b.get("id", "")])
		for k in ["on_correct", "on_wrong", "on_timeout"]:
			for e: Variant in b.get(k, []):
				out.append_array(Effects.check_shape(e, w))
	for k: String in outcomes:
		for e: Variant in outcomes[k]:
			out.append_array(Effects.check_shape(e, w))
	return out
