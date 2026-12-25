class_name TaskStatus
extends RefCounted
## What the player is told about an assignment (the brief "Task completion feedback", 2026-12-24): one STATUS derived only
## from authoritative task state, never stored, never guessed. The phone's pinned card, the desk's Assignments app and the
## work notifications all read it, so they can never disagree with each other or with the audit.
##   waiting           assigned, but waiting for another assignment first (prerequisites)
##   not_started       active; nothing toward it yet
##   in_progress       at least one required thing is still missing or wrong
##   requirements_met  every required objective holds now, but nothing is settled yet:
##                       settle: world  -> "awaiting the audit at HH:MM" (fixable until then)
##                       settle: desk   -> "report it at your desk" (the physical work is done; submission is not)
##   submitted         a world task with a claim from the desk, not yet audited
##   completed / completed_late / incorrect / failed   settled (final): the task engine's own outcome
##   cancelled
## A desk task's "physical" objectives are all but submit/reply: those are what can be met before reporting.
## UI-facing: reads Shift.places (labels) and the clock; changes nothing.

const LABELS := {"new": "NEW", "requires_correction": "REQUIRES CORRECTION", "waiting": "WAITING", "not_started": "NOT STARTED", "in_progress": "IN PROGRESS", "requirements_met": "REQUIREMENTS MET",
	"submitted": "SUBMITTED", "completed": "COMPLETED", "completed_late": "COMPLETED LATE", "incorrect": "INCORRECT", "failed": "FAILED",
	"cancelled": "CANCELLED"}
const DESK_ONLY := ["submit", "reply"]


## {code, label, next, lines: [{text, ok, have, want, wrong, key}], deadline, violations, ref, title}
static func of(id: String, ws: WorldState, eng: TaskEngine, label_fn: Callable) -> Dictionary:
	var inst: Dictionary = ws.d.tasks.get(id, {})
	if inst.is_empty():
		return {}
	var d := eng.def_of(id)
	var desk := String(d.get("settle", "world")) == "desk"
	var lines: Array = []
	var phys_ok := true
	var any := false
	for o: Dictionary in d.get("objectives", []):
		var r: Dictionary = (inst.objectives as Dictionary).get(o.id, {})
		if r.is_empty():
			r = eng.eval_objective(o, id)
		lines.append(_line(o, r, label_fn))
		any = any or bool(r.get("progress", false))
		if not DESK_ONLY.has(String(o.type)):
			phys_ok = phys_ok and bool(r.get("ok", false))
	var all_ok := (lines as Array).all(func(l: Dictionary) -> bool: return l.ok)
	var code := ""
	var next := ""
	var audit_t := Content.time(String(d.get("audit_at", d.get("deadline", "00:00"))))
	match String(inst.status):
		"pending":
			code = "waiting"
			next = "Starts when the assignment before it is settled."
		"cancelled":
			code = "cancelled"
		"settled":
			code = {"complete": "completed", "late": "completed_late", "incorrect": "incorrect", "failed": "failed"}.get(String(inst.outcome), "failed")
			next = "Settled at %s. Final." % ShiftTime.format_12h(int(inst.settled_t))
		_:
			var rej: Dictionary = inst.get("rejection", {})
			if not rej.is_empty():
				code = "requires_correction"
				next = "Rejected at %s: %s. Fix it and submit again before %s." % [ShiftTime.format_12h(int(rej.t)), "; ".join(rej.get("lines", [])),
					ShiftTime.format_12h(audit_t)]
			elif String(inst.get("source_mail", "")) != "" and not bool(inst.get("opened", false)) and not any:
				code = "new"
				next = "Open the assignment's mail to read what is needed."
			elif desk and phys_ok:
				code = "requirements_met"
				next = "Report it at your desk (Assignments) before %s." % ShiftTime.format_12h(audit_t)
			elif not desk and all_ok:
				code = "submitted" if not (inst.claims as Array).is_empty() else "requirements_met"
				next = "Final audit at %s. Until then it still counts what is there." % ShiftTime.format_12h(audit_t)
			elif any:
				code = "in_progress"
				next = "%d of %d requirements met." % [(lines as Array).filter(func(l: Dictionary) -> bool: return l.ok).size(), lines.size()]
			else:
				code = "not_started"
	return {"id": id, "code": code, "label": LABELS.get(code, code.to_upper()), "next": next, "lines": lines,
		"deadline": deadline_text(inst, d), "violations": violations(id, ws), "ref": String(d.get("ref", id)), "title": String(d.get("title", ""))}


## One objective as the player reads it: "Conference Room 204: 4/4", "Printed under OPS-1215: 5/5 (+2 wrong version)".
static func _line(o: Dictionary, r: Dictionary, label_fn: Callable) -> Dictionary:
	var t := String(o.type)
	var text := ""
	match t:
		"print": text = "Printed under %s" % String(o.get("job_ref", ""))
		"deliver": text = String(label_fn.call(String(o.dest)))
		"file": text = place_name(String(o.target), label_fn)
		"submit": text = "Reported at the desk"
		"state", "inspect": text = String(o.get("label", o.get("id", t)))
		"send": text = "Sent to %s" % String(label_fn.call(String(o.to)))
		"reply": text = "Answer: %s" % String(o.field).capitalize()
		"attend": text = "Meeting"
		_: text = String(o.get("id", t))
	var have := int(r.get("have", 0))
	var want := int(r.get("want", 0))
	var wrong := int(r.get("wrong", 0))
	if t in ["print", "deliver", "file", "send"]:
		text += ": %d/%d" % [have, want]
		if wrong > 0:
			text += " (+%d wrong copy%s: another version or job%s)" % [wrong, "" if wrong == 1 else "ies", "; shred them" if t == "print" else ""]
		elif have > want:
			text += " (%d too many%s)" % [have - want, " — shred the extras" if t == "print" else ""]
	elif t == "submit":
		text += ": " + ("yes" if r.get("ok", false) else "not yet")
	elif t == "attend":
		text += ": " + String(r.get("detail", "")).get_slice(": ", 1)
	elif t == "state":
		text += ": " + ("done" if r.get("ok", false) else "not yet")
	elif t == "inspect":
		text += ": " + ("checked" if r.get("ok", false) else "not checked")
	else:
		text += ": " + ("given" if r.get("progress", false) else "not yet")
	return {"text": text, "ok": bool(r.get("ok", false)), "have": have, "want": want, "wrong": wrong, "key": String(o.get("id", "")),
		"type": t, "name": text.get_slice(":", 0)}


## "TRAY B" in the Archive -> "Archive · Tray B": a receptacle with the room it stands in (signage read as a name). A label
## that already says where it is ("DESK 3B · MANAGER") is not prefixed.
static func place_name(rid: String, label_fn: Callable) -> String:
	var lab := title(String(label_fn.call(rid)))
	if lab.contains("·"):
		return lab
	var room := ""
	if Engine.get_main_loop() and Shift.places.has(rid):
		room = String(label_fn.call(String((Shift.places[rid] as Dictionary).get("room", ""))))
	return (room + " · " + lab) if room != "" and room != lab and not lab.to_lower().contains(room.to_lower()) else lab


## ALL-CAPS signage as a name ("TRAY B" -> "Tray B"); anything already in mixed case is left alone.
static func title(s: String) -> String:
	if s != s.to_upper():
		return s
	var w := PackedStringArray()
	for part in s.split(" "):
		w.append(part.substr(0, 1) + part.substr(1).to_lower())
	return " ".join(w)


static func deadline_text(inst: Dictionary, d: Dictionary) -> String:
	var dl := Content.time(String(d.get("deadline", "00:00")))
	var desk := String(d.get("settle", "world")) == "desk"
	var done := int(inst.get("submitted_t", -1)) if desk else int(inst.get("all_ok_since", -1))
	var s := "Deadline %s" % ShiftTime.format_12h(dl)
	if done >= 0:
		return s + (" — met (done %s)" % ShiftTime.format_12h(done) if done <= dl else " — missed (done %s)" % ShiftTime.format_12h(done))
	if String(inst.get("status", "")) == "settled":
		return s
	var now := Shift.ws.t() if Shift.ws else 0
	return s + (" — %d min left" % ((dl - now) / 60) if now < dl else " — passed")


## Violations recorded against this assignment (Shift links each violation to the tasks its action concerned, at the time).
static func violations(id: String, ws: WorldState) -> Array:
	return (ws.d.ledgers.compliance as Array).filter(func(e: Dictionary) -> bool: return (e.get("tasks", []) as Array).has(id))


## The card text (phone PINNED, desk Assignments): the same words in both places.
static func card(s: Dictionary) -> String:
	var out: Array[String] = []
	for l: Dictionary in s.lines:
		out.append("%s %s" % ["✓" if l.ok else "·", l.text])
	out.append(String(s.deadline))
	var v: Array = s.violations
	out.append("Policy violations: %d%s" % [v.size(), (" (" + ", ".join(v.map(func(e: Dictionary) -> String: return "%s §%s" % [e.ref, e.rule])) + ")") if not v.is_empty() else ""])
	out.append("STATUS: %s" % s.label)
	if String(s.next) != "":
		out.append(String(s.next))
	return "\n".join(out)
