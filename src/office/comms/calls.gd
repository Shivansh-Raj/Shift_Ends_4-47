class_name CallService
extends RefCounted
## T3: phone calls to your desk phone (content/calls/*.json). At its time a call RINGS (WorldState.calls[id] = {state:
## ringing, t}). Answering it (answer_call {call}) shows what the caller says and runs the call's effects (usually
## assign_task). Unanswered for ring_secs it goes to VOICEMAIL: the same words arrive in Mail and the effects run anyway,
## so missing a call never makes the work impossible. Either way a note of the call is in Mail, to read again.
## Routine work: calls are never a horror cue. Engine rule: no Node here.

const DEFAULT_RING := 180          ## game seconds (36 real seconds)

var ws: WorldState
var defs: Dictionary = {}
var effects: Effects
var mail: MailService
var trace_fn: Callable
var notes: Array = []              ## shared with Effects (Shift flushes them)


func setup(state: WorldState, call_defs: Dictionary, eff: Effects, mail_svc: MailService, log_fn: Callable) -> void:
	ws = state
	defs = call_defs
	effects = eff
	mail = mail_svc
	trace_fn = log_fn
	notes = eff.notes
	if not ws.d.has("calls"):
		ws.d["calls"] = {}


func tick() -> void:
	var ids: Array = defs.keys()
	ids.sort()
	for id: String in ids:
		var d: Dictionary = defs[id]
		var c: Dictionary = ws.d.calls.get(id, {})
		if c.is_empty():
			if ws.t() >= Content.time(String(d.at)):
				c = {"state": "ringing", "t": Content.time(String(d.at))}      # it rang at its time (a jump past it still counts)
				ws.d.calls[id] = c
				notes.append({"kind": "cue", "cue": "phone", "call": id, "state": "ringing"})
				trace_fn.call({"kind": "call", "t": ws.t(), "call": id, "state": "ringing"})
		if not c.is_empty() and c.state == "ringing" and ws.t() - int(c.t) >= int(d.get("ring_secs", DEFAULT_RING)):
			_to_voicemail(id)
		elif not c.is_empty() and c.state == "on_hold" and int(ws.d.beat) >= int(c.connect_at):
			_connect(id)


## The call ringing now ("" = none).
func ringing() -> String:
	var ids: Array = ws.d.calls.keys()
	ids.sort()
	for id: String in ids:
		if String(ws.d.calls[id].state) == "ringing":
			return id
	return ""


func answer(id: String) -> void:
	var c: Dictionary = ws.d.calls[id]
	var d: Dictionary = defs[id]
	c.answered_t = ws.t()
	if d.has("hold_secs"):                       # H5 (Hold Music): on hold first; the line connects later (_connect)
		c.state = "on_hold"
		c.connect_at = int(ws.d.beat) + int(d.hold_secs)
		notes.append({"kind": "cue", "cue": "phone", "call": id, "state": "on_hold"})
		trace_fn.call({"kind": "call", "t": ws.t(), "call": id, "state": "on_hold"})
		return
	c.state = "answered"
	mail.deliver_generated("Call note · %s · %s" % [String(d.from), ShiftTime.format_12h(int(c.t))], transcript(id), "Desk phone (your note)", "notice", "phone")
	notes.append({"kind": "cue", "cue": "phone", "call": id, "state": "answered"})
	trace_fn.call({"kind": "call", "t": ws.t(), "call": id, "state": "answered"})
	effects.apply(d.get("effects", []), {"source": id})


## H5: the held line connects: what is on the other end (`connected_lines`) and its effects (the lamp going off).
func _connect(id: String) -> void:
	var c: Dictionary = ws.d.calls[id]
	c.state = "connected"
	var d: Dictionary = defs[id]
	notes.append({"kind": "cue", "cue": "phone", "call": id, "state": "connected"})
	trace_fn.call({"kind": "call", "t": ws.t(), "call": id, "state": "connected"})
	effects.apply(d.get("effects", []), {"source": id})


func _to_voicemail(id: String) -> void:
	var c: Dictionary = ws.d.calls[id]
	c.state = "voicemail"
	var d: Dictionary = defs[id]
	if d.has("voicemail"):                       # H5: what the voicemail holds instead of the words (Hold Music)
		mail.deliver_generated("Voicemail · %s · %s" % [String(d.from), ShiftTime.format_12h(int(c.t))], String(d.voicemail), "Voicemail", "notice", "phone")
		trace_fn.call({"kind": "call", "t": ws.t(), "call": id, "state": "voicemail"})
		return
	mail.deliver_generated("Voicemail · %s · %s" % [String(d.from), ShiftTime.format_12h(int(c.t))], "A missed call went to voicemail.\n\n" + transcript(id), "Voicemail", "notice", "phone")
	notes.append({"kind": "cue", "cue": "phone", "call": id, "state": "voicemail"})
	trace_fn.call({"kind": "call", "t": ws.t(), "call": id, "state": "voicemail"})
	effects.apply(d.get("effects", []), {"source": id})


## What the caller said, word for word.
func transcript(id: String) -> String:
	var d: Dictionary = defs.get(id, {})
	var out := "%s\n" % String(d.get("from", ""))
	for l: Variant in d.get("lines", []):
		out += "\n“%s”" % str(l)
	return out


static func check_call(id: String, c: Dictionary, db: Node) -> PackedStringArray:
	var out := PackedStringArray()
	var w := "call %s" % id
	if not id.begins_with("call."):
		out.append("%s: call ids start with 'call.'" % w)
	if db.time(String(c.get("at", ""))) < 0:
		out.append("%s: at must be HH:MM" % w)
	if String(c.get("from", "")) == "":
		out.append("%s: needs 'from' (who is calling)" % w)
	if not (c.get("lines", null) is Array) or (c.lines as Array).is_empty():
		out.append("%s: needs the caller's lines" % w)
	for e: Variant in c.get("effects", []):
		out.append_array(Effects.check_shape(e, w))
		out.append_array(db._effect_refs(e, w))
	return out
