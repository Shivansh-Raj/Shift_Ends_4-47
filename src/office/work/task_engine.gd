class_name TaskEngine
extends RefCounted
## Assignments as data, checked against what actually happened (docs/office/PLAN.md 3.2, design_refinement 5.2-5.3).
## The task engine judges PERFORMANCE (was the work right?); the policy engine (Phase 4) judges COMPLIANCE (was it done in
## a permitted way?). Objectives are pure checks over WorldState, re-run after every action and every clock step, so
## nothing here depends on the order things happened in, and a loaded save re-evaluates to the same answer.
##
## FIELDS (rev 2):
##   source        mail | meeting | colleague | device | environment   where the assignment came from (shown on its card)
##   settle        world (default) | desk
##     world       settles at audit_at on the world's facts; until then the player can fix mistakes
##     desk        settles ONLY when the player submits it (the submit action, from the desk in Phase 5). Not submitted by
##                 audit_at = FAILED ("not reported"). submit/reply objectives require settle: desk.
##   settle_early  (world only) settle the moment every objective holds, instead of waiting for audit_at.
## OUTCOMES (in this order):
##   failed     fail_when held at any check; or a desk task was not submitted by audit_at; or nothing was done at all
##   complete   every objective holds, and it first held (world) / was submitted (desk) at or before the deadline
##   late       every objective holds, but only after the deadline
##   incorrect  anything else (some work done, not right)
## Optional objectives are reported, never decide the outcome. A settled task is final.
## OBJECTIVES (pure; "version: latest" resolved when checked):
##   print   {doc, version, copies, exact, job_ref, printer?}  done jobs under job_ref; any other copy under that ref fails it
##   deliver {doc, version, copies, exact, dest, job_ref?}     copies in receptacles that SERVE room `dest`; wrong versions fail it
##   file    {doc, version, copies, exact, target, job_ref?}   copies in one receptacle
##   submit  {}                                                 the task was submitted (desk)
##   reply   {field, equals: value | {"fact": path}}            the submitted value equals the expectation (desk)
##   attend  {meeting}                                          the meeting's state is attended (calendar: Phase 5)
##   custom  {check, args}                                      named checks in CUSTOM (escape hatch; keep rare)
## T1 (2026-12-25):
##   state   {when: Condition, label}                           a world fact holds (lights off, projector on, seats laid)
##   inspect {target, label}                                    the employee checked that object (the inspect action)
##   send    {doc, version, to}                                 sent through the Files app (send_file); the LAST version sent counts
## CORRECTION LOOP (desk tasks; "correctable": false to opt out): a submission that does not pass is REJECTED with the
## failing lines (inst.rejection) and stays active; fix and submit again until audit_at. Still rejected at audit_at =
## INCORRECT. Accepted the moment a submission passes.
## Engine rule: no Node here.

const SOURCES := ["mail", "meeting", "colleague", "device", "environment", "call"]
const SETTLES := ["world", "desk"]
const OUTCOMES := ["complete", "late", "incorrect", "failed"]
const TYPES := {
	"print": ["doc", "version", "copies", "job_ref"], "deliver": ["doc", "version", "copies", "dest"],
	"file": ["doc", "version", "copies", "target"], "submit": [], "reply": ["field", "equals"], "attend": ["meeting"],
	"custom": ["check"], "state": ["when", "label"], "inspect": ["target", "label"], "send": ["doc", "version", "to"],
}
const CUSTOM := ["completed_before"]

var ws: WorldState
var docs: DocRegistry
var items: Items
var printing: Printing
var places: Dictionary            ## Shift.places (scene-registered facts: serves_room, label...), read only
var effects: Effects
var facts: Callable
var trace_fn: Callable
var defs: Dictionary = {}
var notes: Array[Dictionary] = []    ## {kind: "task", task, what} for Shift to emit


static func check_objective(o: Variant, w: String, content: Node) -> PackedStringArray:
	var out := PackedStringArray()
	if not (o is Dictionary) or String((o as Dictionary).get("id", "")) == "":
		out.append("%s: every objective needs an id" % w)
		return out
	var t := String(o.get("type", ""))
	if not TYPES.has(t):
		out.append("%s: objective %s has unknown type '%s'" % [w, o.id, t])
		return out
	for f: String in TYPES[t]:
		if not (o as Dictionary).has(f):
			out.append("%s: objective %s (%s) needs '%s'" % [w, o.id, t, f])
	if o.has("doc") and not content.docs.has(String(o.doc)):
		out.append("%s: objective %s refers to unknown document '%s'" % [w, o.id, o.doc])
	if o.has("copies") and int(o.copies) <= 0:
		out.append("%s: objective %s needs copies > 0" % [w, o.id])
	if t == "custom" and not (String(o.get("check", "")) in CUSTOM):
		out.append("%s: objective %s: unknown custom check '%s'" % [w, o.id, o.get("check", "")])
	if t == "state" and o.has("when"):
		out.append_array(Conditions.check_shape(o.when, "%s objective %s" % [w, o.id]))
	return out


func setup(state: WorldState, doc_reg: DocRegistry, item_reg: Items, print_reg: Printing, place_table: Dictionary,
		eff: Effects, fact_fn: Callable, log_fn: Callable, task_defs: Dictionary) -> void:
	ws = state
	docs = doc_reg
	items = item_reg
	printing = print_reg
	places = place_table
	effects = eff
	facts = fact_fn
	trace_fn = log_fn
	defs = task_defs


# ------------------------------------------------------------------------------------------------------------ lifecycle

func assign(id: String) -> void:
	if not defs.has(id) or ws.d.tasks.has(id):
		return
	ws.d.tasks[id] = {"status": "pending", "source": String(defs[id].get("source", "mail")), "assigned_t": ws.t(), "overrides": {}, "amendments": [], "objectives": {},
		"all_ok_since": -1, "submitted_t": -1, "claims": [], "outcome": "", "settled_t": -1, "result": []}
	var pre := {}                                   # T3: a form pre-filled from the records AS THEY STOOD when it was issued
	for o: Dictionary in defs[id].get("objectives", []):
		if o.has("prefill"):
			pre[String(o.field)] = str(facts.call(String(o.prefill.fact))) if o.prefill is Dictionary else str(o.prefill)
	if not pre.is_empty():
		ws.d.tasks[id]["prefill"] = pre
	_activate_ready()
	_note(id, "assigned")


func cancel(id: String) -> void:
	var inst: Dictionary = ws.d.tasks.get(id, {})
	if inst.is_empty() or inst.status in ["settled", "cancelled"]:
		return
	inst.status = "cancelled"
	_note(id, "cancelled")


## patch: {"deadline": "00:55"} or {"objectives.deliver.copies": 3} (any objective field). Logged with old -> new.
func amend(id: String, patch: Dictionary) -> void:
	var inst: Dictionary = ws.d.tasks.get(id, {})
	if inst.is_empty() or inst.status == "settled":
		return
	var cur := def_of(id)
	for path: String in patch:
		var old: Variant = _get_path(cur, path)
		inst.overrides[path] = patch[path]
		(inst.amendments as Array).append({"t": ws.t(), "path": path, "old": old, "new": patch[path]})
	_note(id, "amended")


## The task definition with this instance's amendments applied.
func def_of(id: String) -> Dictionary:
	var d: Dictionary = (defs.get(id, {}) as Dictionary).duplicate(true)
	var inst: Dictionary = ws.d.tasks.get(id, {})
	for path: String in inst.get("overrides", {}):
		_set_path(d, path, inst.overrides[path])
	return d


## A claim from the desk. Desk tasks settle on it; for world tasks it is only recorded (the audit compares it with facts).
func submit(id: String, values: Dictionary) -> void:
	var inst: Dictionary = ws.d.tasks.get(id, {})
	if inst.is_empty() or inst.status != "active":
		return
	(inst.claims as Array).append({"t": ws.t(), "values": values.duplicate(true)})
	if String(def_of(id).get("settle", "world")) == "desk":
		inst.submitted_t = ws.t()
		var all_ok := _evaluate(id)
		if all_ok or not bool(def_of(id).get("correctable", true)):
			inst.erase("rejection")
			settle(id)
		else:
			var d := def_of(id)
			var lines: Array = []
			for o: Dictionary in d.get("objectives", []):
				var r: Dictionary = inst.objectives[o.id]
				if not r.ok and String(o.type) != "submit":
					lines.append(String(r.detail))
			inst.rejection = {"t": ws.t(), "lines": lines}
			_note(id, "rejected")
	else:
		_note(id, "claimed")


# ------------------------------------------------------------------------------------------------------------ checking

## After every action and clock step: re-check every active task; settle what is due.
func reevaluate() -> void:
	for id: String in _sorted(ws.d.tasks.keys()):
		var inst: Dictionary = ws.d.tasks[id]
		if inst.status != "active":
			continue
		var d := def_of(id)
		if d.get("fail_when", null) != null and Conditions.eval(d.fail_when, facts, {"task": id}):
			settle(id, "fail_when")
			continue
		var all_ok := _evaluate(id)
		if all_ok and int(inst.all_ok_since) < 0:
			inst.all_ok_since = ws.t()
		elif not all_ok:
			inst.all_ok_since = -1
		var settle_kind := String(d.get("settle", "world"))
		if settle_kind == "world" and all_ok and bool(d.get("settle_early", false)):
			settle(id)
		elif ws.t() >= Content.time(String(d.audit_at)):
			settle(id, "audit")


## The next audit of an active task (Shift stops the clock there, so it settles at its own time). -1 = none.
func next_due() -> int:
	var best := -1
	for id: String in ws.d.tasks:
		if ws.d.tasks[id].status == "active":
			var at := Content.time(String(def_of(id).audit_at))
			if best < 0 or at < best:
				best = at
	return best


func _evaluate(id: String) -> bool:
	var inst: Dictionary = ws.d.tasks[id]
	var d := def_of(id)
	var all_ok := true
	var res := {}
	for o: Dictionary in d.get("objectives", []):
		var r := eval_objective(o, id)
		res[o.id] = r
		all_ok = all_ok and bool(r.ok)
	for o: Dictionary in d.get("optional", []):
		var r := eval_objective(o, id)
		r["optional"] = true
		res[o.id] = r
	inst.objectives = res
	return all_ok


## One objective -> {ok, have, want, wrong, progress, detail}. Pure.
func eval_objective(o: Dictionary, task_id: String) -> Dictionary:
	var t := String(o.type)
	var inst: Dictionary = ws.d.tasks.get(task_id, {})
	match t:
		"print", "deliver", "file":
			var doc := String(o.doc)
			var ver := docs.resolve(doc, String(o.version), ws.t())
			var want := int(o.copies)
			var exact := bool(o.get("exact", true))
			var have := 0
			var wrong := 0
			var where := ""
			if t == "print":
				var p := printing.printed_under(String(o.job_ref), doc, ver, String(o.get("printer", "")))
				have = p.match
				wrong = p.other
				where = "printed under %s" % o.job_ref
			else:
				var rcpts := _receptacles_for(o)
				for rid in rcpts:
					for st in items.at_place(rid):
						if st.doc != doc:
							continue
						if String(st.version) == ver and (not o.has("job_ref") or st.job_ref == String(o.job_ref)):
							have += int(st.copies)
						else:
							wrong += int(st.copies)
				where = "at %s" % _place_label(String(o.get("dest", o.get("target", ""))))
			var count_ok := (have == want) if exact else (have >= want)
			var ok := count_ok and wrong == 0
			var detail := "%d/%d %s v%s %s" % [have, want, docs.title(doc), ver, where]
			if wrong > 0:
				detail += " (+%d wrong copies)" % wrong
			return {"ok": ok, "have": have, "want": want, "wrong": wrong, "progress": have + wrong > 0, "detail": detail}
		"submit":
			var sub := int(inst.get("submitted_t", -1)) >= 0
			return {"ok": sub, "progress": sub, "detail": "submitted" if sub else "not submitted"}
		"reply":
			var claims: Array = inst.get("claims", [])
			var got: Variant = null if claims.is_empty() else (claims.back().values as Dictionary).get(String(o.field), null)
			var want_v: Variant = facts.call(String(o.equals.fact)) if o.equals is Dictionary else o.equals
			var ok2 := got != null and str(got) == str(want_v)
			if bool(o.get("any", false)):                     # T3: any answer is accepted (what was written is on file)
				ok2 = got != null and str(got).strip_edges() != ""
			return {"ok": ok2, "progress": got != null, "detail": "%s: answered %s" % [String(o.get("label", o.field)), "nothing" if got == null else str(got)]}
		"attend":
			var st2: Variant = facts.call("%s.state" % o.meeting)
			return {"ok": st2 == "attended", "progress": st2 != null, "detail": "meeting %s: %s" % [o.meeting, str(st2)]}
		"state":
			var ok4 := Conditions.eval(o.when, facts, {"task": task_id})
			return {"ok": ok4, "progress": ok4, "detail": "%s: %s" % [String(o.label), "done" if ok4 else "not yet"]}
		"inspect":
			var seen := (ws.d.get("inspected", {}) as Dictionary).has(String(o.target))
			return {"ok": seen, "progress": seen, "detail": "%s: %s" % [String(o.label), "checked" if seen else "not checked"]}
		"send":
			# what the recipient holds is the LAST version sent to them (a wrong one can be put right by sending the right one;
			# earlier wrong sends are shown, not counted against you)
			var docv := String(o.doc)
			var ver2 := docs.resolve(docv, String(o.version), ws.t())
			var last := ""
			var wrong2 := 0
			for e: Dictionary in ws.d.get("sent", []):
				if String(e.doc) == docv and String(e.to) == String(o.to):
					last = String(e.version)
					if String(e.version) != ver2:
						wrong2 += 1
			var ok5 := last == ver2
			var det := "%s v%s at %s" % [docs.title(docv), last if last != "" else "-", _place_label(String(o.to))]
			if last != "" and not ok5:
				det += " (needs v%s)" % ver2
			return {"ok": ok5, "have": 1 if ok5 else 0, "want": 1, "wrong": 0 if ok5 else (1 if last != "" else 0), "progress": last != "", "detail": det}
		"custom":
			if o.check == "completed_before":
				var since := int(inst.get("all_ok_since", -1))
				var by := Content.time(String((o.get("args", {}) as Dictionary).get("time", "00:00")))
				var ok3 := since >= 0 and since <= by
				return {"ok": ok3, "progress": since >= 0, "detail": "done by %s" % ShiftTime.format(by)}
	return {"ok": false, "progress": false, "detail": "unknown objective type %s" % t}


func _receptacles_for(o: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if o.has("target"):
		out.append(String(o.target))
		return out
	var ids := places.keys()
	ids.sort()
	for pid: String in ids:
		var info: Dictionary = places[pid]
		if info.get("kind", "") == "receptacle" and String(info.get("serves_room", "")) == String(o.dest):
			out.append(pid)
	return out


func _place_label(id: String) -> String:
	return String((places.get(id, {}) as Dictionary).get("label", id))


# ------------------------------------------------------------------------------------------------------------ settling

## Decide the outcome (rules in the header), record the result lines, apply the outcome's effects. Final.
func settle(id: String, why := "") -> void:
	var inst: Dictionary = ws.d.tasks[id]
	if inst.status != "active":
		return
	var d := def_of(id)
	_evaluate(id)
	var required := (d.get("objectives", []) as Array).map(func(o: Dictionary) -> Dictionary: return inst.objectives[o.id])
	var all_ok := required.all(func(r: Dictionary) -> bool: return r.ok)
	var any_progress := required.any(func(r: Dictionary) -> bool: return r.progress)
	var deadline := Content.time(String(d.deadline))
	var desk := String(d.get("settle", "world")) == "desk"
	var done_t := int(inst.submitted_t) if desk else int(inst.all_ok_since)
	var outcome := ""
	if why == "fail_when":
		outcome = "failed"
	elif desk and int(inst.submitted_t) < 0:
		outcome = "failed"
	elif all_ok:
		outcome = "complete" if done_t <= deadline else "late"
	elif not any_progress:
		outcome = "failed"
	else:
		outcome = "incorrect"
	inst.status = "settled"
	inst.outcome = outcome
	inst.settled_t = ws.t()
	var lines: Array = []
	for oid: String in _sorted(inst.objectives.keys()):
		var r: Dictionary = inst.objectives[oid]
		lines.append("%s %s: %s%s" % ["OK " if r.ok else "NO ", oid, r.detail, " (optional)" if r.get("optional", false) else ""])
	inst.result = lines
	var failures := required.filter(func(r: Dictionary) -> bool: return not r.ok).map(func(r: Dictionary) -> String: return r.detail)
	trace_fn.call({"kind": "settle", "t": ws.t(), "task": id, "outcome": outcome, "why": why if why != "" else "early"})
	(ws.d.ledgers.work_log as Array).append({"t": ws.t(), "severity": 0, "text": "%s settled: %s" % [d.get("ref", id), outcome.to_upper()], "source": id})
	_note(id, "settled")
	var vars := {"ref": String(d.get("ref", "")), "title": String(d.get("title", "")), "outcome": outcome,
		"objective_failures": "; ".join(failures) if not failures.is_empty() else "none"}
	effects.apply((d.get("outcomes", {}) as Dictionary).get(outcome, []), {"source": id, "vars": vars})
	_activate_ready()


## Pending tasks whose prerequisites are all settled become active.
func _activate_ready() -> void:
	for id: String in _sorted(ws.d.tasks.keys()):
		var inst: Dictionary = ws.d.tasks[id]
		if inst.status != "pending":
			continue
		var ready := true
		for p: Variant in defs[id].get("prerequisites", []):
			if String((ws.d.tasks.get(String(p), {}) as Dictionary).get("status", "")) != "settled":
				ready = false
		if ready:
			inst.status = "active"
			inst.deadline_t = Content.time(String(def_of(id).deadline))


func _note(id: String, what: String) -> void:
	notes.append({"kind": "task", "task": id, "what": what})


static func _sorted(a: Array) -> Array:
	var b := a.duplicate()
	b.sort()
	return b


# "objectives.deliver.copies" addresses the objective with id "deliver"; anything else is a top-level key.
static func _get_path(d: Dictionary, path: String) -> Variant:
	var seg := path.split(".")
	if seg[0] == "objectives" and seg.size() == 3:
		for o: Dictionary in d.get("objectives", []) + d.get("optional", []):
			if o.id == seg[1]:
				return o.get(seg[2], null)
		return null
	return d.get(path, null)


static func _set_path(d: Dictionary, path: String, v: Variant) -> void:
	var seg := path.split(".")
	if seg[0] == "objectives" and seg.size() == 3:
		for o: Dictionary in d.get("objectives", []) + d.get("optional", []):
			if o.id == seg[1]:
				o[seg[2]] = v
		return
	d[path] = v
