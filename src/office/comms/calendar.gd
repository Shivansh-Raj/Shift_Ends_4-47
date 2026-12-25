class_name Calendar
extends RefCounted
## Meetings in the employee's calendar (docs/office/PLAN.md 3.4, design_refinement 5.5). A meeting's calendar block is
## content (content/meetings/*.json, its "calendar" object); the beats that make it playable arrive in Phase 8.
##   invite {meeting, accepted_by}   puts it in the calendar: WorldState.calendar[mtg] = {state, invited_t, accepted_by}.
##                                   accepted_by "system" or any text ("you · 04:47") = accepted WITHOUT the employee: the
##                                   desk going wrong, shown openly, never hidden
##   accept {meeting}                the employee accepts it (an action)
##   reminders                       minutes before the start (calendar.reminders, e.g. [-10, -3]): a "reminder" note
##   attendance (Phase 5 stub of the EncounterRunner): at start + grace the employee is either in the room (attended) or
##                                   not (missed: on_missed effects). Leaving early arrives with the beats in Phase 8.
## States: scheduled -> attended | missed. Facts: mtg.<id>.state (the `attend` objective reads it).
## Engine rule: no Node here.

var ws: WorldState
var defs: Dictionary = {}
var effects: Effects
var trace_fn: Callable
var notes: Array[Dictionary] = []


static func check_meeting(id: String, m: Dictionary, content: Node) -> PackedStringArray:
	var out := PackedStringArray()
	var w := "meeting %s" % id
	if not id.begins_with("mtg."):
		out.append("%s: meeting ids start with 'mtg.'" % w)
	var c: Variant = m.get("calendar", null)
	if not (c is Dictionary):
		out.append("%s: needs a calendar block" % w)
		return out
	for k in ["title", "start", "end", "room"]:
		if String((c as Dictionary).get(k, "")) == "":
			out.append("%s: calendar needs %s" % [w, k])
	for k in ["start", "end"]:
		if c.has(k) and content.time(String(c[k])) < 0:
			out.append("%s: calendar.%s is not HH:MM" % [w, k])
	if c.has("start") and c.has("end") and content.time(String(c.end)) <= content.time(String(c.start)):
		out.append("%s: ends before it starts" % w)
	for r: Variant in c.get("reminders", []):
		if int(r) >= 0:
			out.append("%s: reminders are minutes BEFORE the start (negative numbers)" % w)
	for e: Variant in c.get("on_missed", []):
		out.append_array(Effects.check_shape(e, w + " on_missed"))
	return out


func setup(state: WorldState, meeting_defs: Dictionary, eff: Effects, log_fn: Callable) -> void:
	ws = state
	defs = meeting_defs
	effects = eff
	trace_fn = log_fn


func block(id: String) -> Dictionary:
	return (defs.get(id, {}) as Dictionary).get("calendar", {})


func invite(id: String, accepted_by: String, scheduler: Scheduler) -> void:
	if not defs.has(id) or ws.d.calendar.has(id):
		return
	var c := block(id)
	ws.d.calendar[id] = {"state": "scheduled", "invited_t": ws.t(), "accepted_by": accepted_by, "reminded": []}
	var start := Content.time(String(c.start))
	for r: Variant in c.get("reminders", []):
		var at := start + int(r) * 60
		if at >= ws.t():
			scheduler.add(at, "remind:%s:%d" % [id, int(r)], "t")
	scheduler.add(start + int(c.get("grace_min", 2)) * 60, "attend:" + id, "t")
	trace_fn.call({"kind": "calendar", "t": ws.t(), "meeting": id, "what": "invited", "accepted_by": accepted_by})
	notes.append({"kind": "invite", "meeting": id})


func accept(id: String) -> void:
	var e: Dictionary = ws.d.calendar.get(id, {})
	if not e.is_empty() and String(e.accepted_by) == "":
		e.accepted_by = "you"
	if not e.is_empty():
		e.response = "accepted"                     # T1: the fact mtg.<id>.response (accepted | declined)


## T1: decline an invitation. A declined meeting is never recorded as missed.
func decline(id: String) -> void:
	var e: Dictionary = ws.d.calendar.get(id, {})
	if e.is_empty() or String(e.state) != "scheduled":
		return
	e.response = "declined"
	e.accepted_by = ""


func remind(id: String, minutes: int) -> void:
	var e: Dictionary = ws.d.calendar.get(id, {})
	if e.is_empty() or e.state != "scheduled":
		return
	(e.reminded as Array).append(minutes)
	notes.append({"kind": "reminder", "meeting": id, "minutes": minutes})


## At start + grace: in the room = attended, else missed (on_missed effects).
func check_attendance(id: String) -> void:
	var e: Dictionary = ws.d.calendar.get(id, {})
	if e.is_empty() or e.state != "scheduled":
		return
	var c := block(id)
	if String(e.get("response", "")) == "declined":
		e.state = "declined"
		trace_fn.call({"kind": "calendar", "t": ws.t(), "meeting": id, "what": "declined"})
		return
	if not bool(c.get("track", true)):
		return                                      # T1: a scheduling-only entry (no attendance)
	if String(ws.d.player.room) == String(c.room):
		e.state = "attended"
	else:
		e.state = "missed"
		effects.apply(c.get("on_missed", []), {"source": id, "vars": {"title": String(c.title)}})
	trace_fn.call({"kind": "calendar", "t": ws.t(), "meeting": id, "what": e.state})
	notes.append({"kind": "attendance", "meeting": id, "state": e.state})


## Scheduled entries this engine owns ("remind:<id>:<min>", "attend:<id>"). True if it handled one.
func handle(entry_id: String) -> bool:
	if entry_id.begins_with("remind:"):
		var p := entry_id.split(":")
		remind(p[1], int(p[2]))
		return true
	if entry_id.begins_with("attend:"):
		check_attendance(entry_id.substr(7))
		return true
	return false


## Today's entries, by start time.
func entries() -> Array[String]:
	var ids: Array[String] = []
	for id: String in ws.d.calendar:
		ids.append(id)
	ids.sort_custom(func(a: String, b: String) -> bool: return Content.time(String(block(a).start)) < Content.time(String(block(b).start)))
	return ids
