class_name MailService
extends RefCounted
## The company's voice (docs/office/PLAN.md 3.4, design_refinement 5.1/5.5). Mail is CONTENT (content/mail/*.json); this
## engine delivers it, tracks what the employee did with it, and answers what the inbox must show.
##   delivery   {"at": "00:15"} (scheduled) · {"when": Condition} (edge-triggered) · {"by_event": true} (deliver_mail effect)
##   receive    effects_on_receive run once (assign_task, issue_policy, invite...): the mail is the message, the rule or the
##              assignment is what those effects create
##   open       effects_on_open run once, the first time it is read
##   state      WorldState.mail[id] = {received_t, read, read_t, revisions: [{t, subject?, body?, prev_subject, prev_body}]}
##   revisions  the revise_mail effect edits a received mail IN THE OPEN: every revision is logged with what it replaced,
##              shown with an "Edited HH:MM" marker and an "earlier version" view (design_refinement 5.5: the desk may become
##              unreliable, never unfair)
##   badges     computed, never stored: AMENDED HH:MM (an assignment it created was amended), SUPERSEDED by REF / REVOKED by
##              REF (a policy it issued), EDITED HH:MM (revised)
## GENERATED mail (compliance notices, delivery confirmations written by the system): deliver_generated() stores the text in
## WorldState.mail_gen, so it is saved, revisable and listed like any other mail.
## Only verified senders' task mails create assignments (their effects do); a suspicious mail never does.
## Engine rule: no Node here.

const CATEGORIES := ["task", "policy", "amendment", "reminder", "narrative", "suspicious", "review", "audit", "notice"]
const PRIORITIES := ["low", "normal", "high", "urgent"]

var ws: WorldState
var defs: Dictionary = {}
var effects: Effects
var facts: Callable
var trace_fn: Callable
var tasks: TaskEngine
var policies: PolicyEngine
var notes: Array[Dictionary] = []
var label_fn: Callable             ## (place id) -> its display name (Shift._label); the id itself when nothing registered it


static func check_mail(id: String, m: Dictionary, content: Node) -> PackedStringArray:
	var out := PackedStringArray()
	var w := "mail %s" % id
	if not id.begins_with("mail."):
		out.append("%s: mail ids start with 'mail.'" % w)
	for k in ["subject", "body"]:
		if String(m.get(k, "")) == "":
			out.append("%s: needs a %s" % [w, k])
	if not (m.get("from", null) is Dictionary) or String((m.get("from", {}) as Dictionary).get("name", "")) == "":
		out.append("%s: needs from.name" % w)
	if not (String(m.get("category", "")) in CATEGORIES):
		out.append("%s: category must be one of %s" % [w, CATEGORIES])
	if not (String(m.get("priority", "normal")) in PRIORITIES):
		out.append("%s: priority must be one of %s" % [w, PRIORITIES])
	var dl: Variant = m.get("deliver", null)
	if not (dl is Dictionary) or (dl as Dictionary).size() != 1 or not ((dl as Dictionary).has("at") or (dl as Dictionary).has("when") or (dl as Dictionary).has("by_event")):
		out.append("%s: deliver needs exactly one of at / when / by_event" % w)
	elif dl.has("at") and content.time(String(dl.at)) < 0:
		out.append("%s: deliver.at is not HH:MM" % w)
	elif dl.has("when"):
		out.append_array(Conditions.check_shape(dl.when, w + " deliver.when"))
	for key in ["effects_on_receive", "effects_on_open"]:
		for e: Variant in m.get(key, []):
			out.append_array(Effects.check_shape(e, "%s %s" % [w, key]))
			out.append_array(content._effect_refs(e, w))
	if String(m.get("category", "")) == "suspicious":
		for e: Variant in m.get("effects_on_receive", []):
			if e is Dictionary and e.get("type", "") in ["assign_task", "issue_policy"]:
				out.append("%s: a suspicious mail must never create an assignment or a policy" % w)
	return out


func setup(state: WorldState, mail_defs: Dictionary, eff: Effects, fact_fn: Callable, log_fn: Callable, task_eng: TaskEngine, pol_eng: PolicyEngine) -> void:
	ws = state
	defs = mail_defs
	effects = eff
	facts = fact_fn
	trace_fn = log_fn
	tasks = task_eng
	policies = pol_eng


## At the start of a shift: every timed mail goes on the scheduler as "mail:<id>".
func schedule_timed(scheduler: Scheduler) -> void:
	for id: String in _sorted(defs.keys()):
		var dl: Dictionary = defs[id].get("deliver", {})
		if dl.has("at"):
			var at := Content.time(String(dl.at))
			if at >= ws.t():
				scheduler.add(at, "mail:" + id, "t")


func deliver(id: String) -> void:
	if not defs.has(id) or ws.d.mail.has(id):
		return
	var pre := bool(defs[id].get("pre_read", false))        # mail that was already there, read, before the shift began
	ws.d.mail[id] = {"received_t": ws.t(), "read": pre, "read_t": ws.t() if pre else -1, "revisions": []}
	trace_fn.call({"kind": "mail", "t": ws.t(), "mail": id, "what": "received"})
	notes.append({"kind": "mail", "mail": id})
	effects.apply(defs[id].get("effects_on_receive", []), {"source": id})


## Edge-triggered `when` deliveries (like WHEN events): checked after every action and clock step.
## System mail without a content definition (a compliance notice). Returns its id.
func deliver_generated(subject: String, body: String, from_name: String, category := "notice", department := "compliance") -> String:
	var id := "mail.gen_%d" % (ws.d.mail_gen.size() + 1)
	ws.d.mail_gen[id] = {"subject": subject, "body": body, "from": {"name": from_name, "address": "noreply@company.internal",
		"department": department}, "category": category, "priority": "high"}
	ws.d.mail[id] = {"received_t": ws.t(), "read": false, "read_t": -1, "revisions": []}
	notes.append({"kind": "mail", "mail": id})
	return id


## THE AUDIT (Phase 6 gate): a generated mail composed from the ledgers, every line in plain words so the employee can
## understand it without help: WORK (the performance ledger) and COMPLIANCE (the permanent compliance ledger, each line
## saying what you did, where, and the rule it broke). Pure: the golden playthroughs compare this text exactly.
func audit_text() -> String:
	var lines: Array[String] = ["Audit of your shift to %s." % ShiftTime.format_12h(ws.t()), "Employee %s · %s" % [
		String(Content.narrative.get("employee_id", "")), String(Content.narrative.get("department", "")).capitalize()], "", "WORK"]
	var perf: Array = ws.d.ledgers.performance
	if perf.is_empty():
		lines.append("· Nothing to report.")
	for e: Dictionary in perf:
		lines.append("· %s  %s" % [ShiftTime.format_12h(int(e.t)), String(e.text)])
	lines.append_array(["", "COMPLIANCE"])
	var comp: Array = ws.d.ledgers.compliance
	if comp.is_empty():
		lines.append("· No findings.")
	for e: Dictionary in comp:
		lines.append("· %s  %s. %s §%s: %s" % [ShiftTime.format_12h(int(e.t)), _did(e), String(e.ref), String(e.rule), String(e.text)])
	var findings := perf.filter(func(e: Dictionary) -> bool: return int(e.severity) > 0).size() + comp.size()
	lines.append_array(["", "Findings: %d." % findings if findings > 0 else "Findings: none. Thank you for your diligence.",
		"These records are permanent. No reply is necessary."])
	return "\n".join(lines)


## What the employee did, in words, for an audit line (from the compliance entry's verb and target).
func _did(e: Dictionary) -> String:
	var where := _name(String(e.get("target", ""))) if String(e.get("target", "")) != "" else _name(String(e.get("room", "")))
	match String(e.get("verb", "")):
		"enter":
			return "Entered %s" % where
		"place", "deliver":
			return "Left documents in %s" % where
		"print":
			return "Printed on %s" % where
		"move":
			return "Hurried in %s" % where
		"take":
			return "Took documents from %s" % where
		"open":
			return "Opened %s" % where
		_:
			return "%s in %s" % [String(e.get("verb", "")).capitalize(), where]


func _name(id: String) -> String:
	var n := String(label_fn.call(id)) if label_fn.is_valid() else id
	if n != n.to_upper():
		return n
	var words := PackedStringArray()                 # signage ("PRINTER 01") reads as a name in a sentence ("Printer 01")
	for w in n.split(" "):
		words.append(w.substr(0, 1) + w.substr(1).to_lower())
	return " ".join(words)


## PERFORMANCE REVIEW — <REF>: sent when an assignment with "review": true settles. What was asked, what the world showed at
## the audit, the deadline, the policy record and the outcome, all from TaskStatus (the same words as the phone and desk).
func review_text(id: String) -> String:
	var s := TaskStatus.of(id, ws, tasks, label_fn if label_fn.is_valid() else func(x: String) -> String: return x)
	var d := tasks.def_of(id)
	var inst: Dictionary = ws.d.tasks[id]
	var out: Array[String] = ["%s · %s" % [s.ref, s.title], "", "REQUESTED"]
	var req: Array = d.get("requirements", [])
	for r in req:
		out.append("· " + String(r))
	out.append_array(["", "RECORDED AT %s" % ShiftTime.format_12h(int(inst.settled_t))])
	for l: Dictionary in s.lines:
		out.append("%s %s" % ["✓" if l.ok else "✗", l.text])
	out.append_array(["", "DEADLINE", String(s.deadline).trim_prefix("Deadline ").replace(" — ", ": ")])
	out.append_array(["", "POLICY"])
	var v: Array = s.violations
	if v.is_empty():
		out.append("No violations recorded during this assignment.")
	for e: Dictionary in v:
		out.append("· %s  %s. %s §%s: %s" % [ShiftTime.format_12h(int(e.t)), _did(e), String(e.ref), String(e.rule), String(e.text)])
	var why := {"completed": "Everything requested was in place by the deadline and still in place at the audit.",
		"completed_late": "Everything requested was in place, but only after the deadline.",
		"incorrect": "The audit found the work not as requested (marked ✗ above).",
		"failed": "Nothing requested was done." if String(d.get("settle", "world")) != "desk" or int(inst.submitted_t) >= 0 else "It was not reported at the desk."}
	out.append_array(["", "OUTCOME: %s" % s.label, String(why.get(String(s.code), "")),
		"Policy findings are recorded separately and do not change this outcome." if not v.is_empty() else ""])
	return "\n".join(out).strip_edges()


func deliver_review(id: String) -> String:
	return deliver_generated("PERFORMANCE REVIEW — %s" % String(tasks.def_of(id).get("ref", id)), review_text(id), "Performance Office (automated)", "review")


func deliver_audit(subject: String, from_name: String) -> String:
	return deliver_generated(subject, audit_text(), from_name, "audit")


func check_when() -> void:
	for id: String in _sorted(defs.keys()):
		var dl: Dictionary = defs[id].get("deliver", {})
		if dl.has("when") and not ws.d.mail.has(id) and Conditions.eval(dl.when, facts):
			deliver(id)


func mark_read(id: String) -> void:
	var m: Dictionary = ws.d.mail.get(id, {})
	if m.is_empty() or bool(m.read):
		return
	m.read = true
	m.read_t = ws.t()
	# generated mail (compliance notices, the audit) lives in WorldState.mail_gen and has no content file, so no effects
	effects.apply((defs.get(id, {}) as Dictionary).get("effects_on_open", []), {"source": id})


func revise(id: String, subject: Variant, body: Variant) -> void:
	var m: Dictionary = ws.d.mail.get(id, {})
	if m.is_empty():
		return
	var cur := current(id)
	(m.revisions as Array).append({"t": ws.t(), "subject": subject, "body": body, "prev_subject": cur.subject, "prev_body": cur.body})
	m.read = false
	notes.append({"kind": "mail_revised", "mail": id})


## The text the inbox shows NOW (the latest revision), plus its sender and header.
func current(id: String) -> Dictionary:
	var d: Dictionary = defs.get(id, ws.d.mail_gen.get(id, {}))
	var subject := String(d.get("subject", ""))
	var body := String(d.get("body", ""))
	for r: Dictionary in (ws.d.mail.get(id, {}) as Dictionary).get("revisions", []):
		if r.subject != null:
			subject = String(r.subject)
		if r.body != null:
			body = String(r.body)
	var rec: Dictionary = ws.d.mail.get(id, {})
	var stamp := int(rec.get("received_t", 0))
	if d.has("stamp"):
		stamp = Content.time(String(d.stamp))             # a displayed time that is not when it arrived (the desk going wrong)
	return {"subject": subject, "body": body, "from": d.get("from", {}), "priority": String(d.get("priority", "normal")),
		"category": String(d.get("category", "")), "attachments": d.get("attachments", []), "stamp": stamp}


## Received mail, newest first (ties by id): the inbox order.
func inbox() -> Array[String]:
	var ids: Array[String] = []
	for id: String in ws.d.mail:
		ids.append(id)
	ids.sort_custom(func(a: String, b: String) -> bool:
		var ta := int(ws.d.mail[a].received_t)
		var tb := int(ws.d.mail[b].received_t)
		return ta > tb if ta != tb else a < b)
	return ids


func unread() -> int:
	var n := 0
	for id: String in ws.d.mail:
		if not bool(ws.d.mail[id].read):
			n += 1
	return n


## Computed badges (never stored): what has happened since to what this mail announced.
func badges(id: String) -> Array[String]:
	var out: Array[String] = []
	var d: Dictionary = defs.get(id, {})
	for e: Dictionary in d.get("effects_on_receive", []):
		match String(e.get("type", "")):
			"assign_task":
				var inst: Dictionary = ws.d.tasks.get(String(e.task), {})
				if not (inst.get("amendments", []) as Array).is_empty():
					out.append("AMENDED %s" % ShiftTime.format(int((inst.amendments as Array).back().t)))
			"issue_policy":
				var pid := String(e.policy)
				var st := policies.state_at(pid, ws.t())
				var rec: Dictionary = ws.d.policies.get(pid, {})
				if st == "superseded":
					out.append("SUPERSEDED by %s" % policies._ref(String(rec.superseded_by)))
				elif st == "revoked":
					out.append("REVOKED by %s" % policies._ref(String(rec.revoked_by)))
	var revs: Array = (ws.d.mail.get(id, {}) as Dictionary).get("revisions", [])
	if not revs.is_empty():
		out.append("EDITED %s" % ShiftTime.format(int(revs.back().t)))
	return out


## The assignment a mail created (for "Pin" and the Assignments link), or "".
func task_of(id: String) -> String:
	for e: Dictionary in (defs.get(id, {}) as Dictionary).get("effects_on_receive", []):
		if e.get("type", "") == "assign_task":
			return String(e.task)
	return ""


static func _sorted(a: Array) -> Array:
	var b := a.duplicate()
	b.sort()
	return b
