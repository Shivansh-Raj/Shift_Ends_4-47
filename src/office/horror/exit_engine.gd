class_name ExitEngine
extends RefCounted
## H2: CLOCKING OUT (docs/office/horror_direction.md). The player may try to go home at any moment; the building always has a
## reasonable reason why not yet. This is the EXIT CHECKLIST, and it is content (content/exit.json): an ordered list of
## requirements, each a Condition over facts plus the words the building says while it is unmet. Nothing here knows a room or
## a task by name.
##
##   * every requirement is a believable office procedure (condition 1: "procedure, not padding"): finish your open work,
##     leave company paper behind, lodge a departure request at Security, wait for the supervisor's reply, clock out, and
##     (the last one) exit processing, which is only staffed from 04:47, a minute the stalled clock never reaches;
##   * `applies_to` says which attempts a requirement gates: the clock (punch_out) and the door (leave);
##   * the reason you are given is the FIRST unmet requirement for that verb, in a TONE that escalates with the number of
##     attempts (polite, procedural, concerned); each tone has a few variants, picked deterministically;
##   * an attempt is an event: it is counted and logged (WorldState.exit) and the audit can quote it.
## Facts it adds (Shift.fact "exit.*"): open_tasks (count), holding (is anything in hand), attempts, requested, approved, punched.
## Engine rule: no Node here.

const TONES := ["polite", "procedural", "concerned"]
const OPEN_CODES := ["new", "requires_correction", "waiting", "not_started", "in_progress"]

var ws: WorldState
var cfg: Dictionary = {}
var facts: Callable
var trace_fn: Callable
var places: Dictionary
var status_fn: Callable                ## (task id) -> TaskStatus dictionary (set by Shift)
var verb_text: Dictionary = {}         ## last text per verb (the HUD reads it from the verdict)


func setup(state: WorldState, config: Dictionary, fact_fn: Callable, log_fn: Callable, place_table: Dictionary) -> void:
	ws = state
	cfg = config
	facts = fact_fn
	trace_fn = log_fn
	places = place_table


func state() -> Dictionary:
	if not ws.d.has("exit"):
		ws.d["exit"] = {"attempts": 0, "punched": false, "log": []}
	return ws.d.exit


func requirements() -> Array:
	return cfg.get("requirements", [])


# ------------------------------------------------------------------------------------------------------------ facts

## Refs of the assignments still open (what the checklist tells you to finish), sorted.
func open_refs() -> PackedStringArray:
	var out := PackedStringArray()
	var ids: Array = ws.d.tasks.keys()
	ids.sort()
	for id: String in ids:
		var inst: Dictionary = ws.d.tasks[id]
		if not (String(inst.status) in ["active", "pending"]):
			continue
		var def: Dictionary = Content.tasks.get(id, {})
		if bool(def.get("exit_exempt", false)):
			continue
		var code := String(status_fn.call(id).get("code", "")) if status_fn.is_valid() else "in_progress"
		if code in OPEN_CODES or (code == "requirements_met" and String(def.get("settle", "world")) == "desk"):
			out.append(String(def.get("ref", id)))
	return out


func fact(key: String) -> Variant:
	match key:
		"open_tasks":
			return open_refs().size()
		"attempts":
			return int(state().attempts)
		"holding":
			return facts.call("held") != null
		"requested":
			return ws.flag("exit.requested")
		"approved":
			return ws.flag("exit.approved")
		"punched":
			return ws.flag("exit.punched")
	return null


# ------------------------------------------------------------------------------------------------------------ the checklist

## Is requirement `r` met right now?
func met(r: Dictionary) -> bool:
	return Conditions.eval(r.get("when", null), facts)


## The first unmet requirement that gates `verb` ("punch_out" | "leave"), or {} when none does.
func first_unmet(verb: String) -> Dictionary:
	for r: Dictionary in requirements():
		if (r.get("applies_to", ["leave"]) as Array).has(verb) and not met(r):
			return r
	return {}


func tone_for(attempts: int) -> String:
	var tiers: Array = cfg.get("tones", [])
	var best := "polite"
	for t: Dictionary in tiers:
		if attempts >= int(t.from):
			best = String(t.tone)
	return best


## An attempt: counted, logged, and answered. {ok, req, tone, text}. When ok, nothing blocks `verb`.
## Pure on the checklist; the only state it writes is the attempt counter and its log.
func attempt(verb: String) -> Dictionary:
	var st := state()
	st.attempts = int(st.attempts) + 1
	var r := first_unmet(verb)
	var res := {"ok": r.is_empty(), "req": String(r.get("id", "")), "tone": tone_for(int(st.attempts)), "text": ""}
	if not r.is_empty():
		res.text = text_for(r, String(res.tone), int(st.attempts))
	(st.log as Array).append({"t": ws.t(), "verb": verb, "attempt": st.attempts, "req": res.req, "ok": res.ok})
	if (st.log as Array).size() > 100:
		(st.log as Array).pop_front()
	verb_text[verb] = res.text
	trace_fn.call({"kind": "exit", "t": ws.t(), "verb": verb, "attempt": st.attempts, "req": res.req, "tone": res.tone})
	return res


## The words for a requirement in a tone: variants rotate by the attempt number, so the same step does not repeat itself.
func text_for(r: Dictionary, tone: String, attempts: int) -> String:
	var by: Dictionary = r.get("reason", {})
	var variants: Array = by.get(tone, by.get("polite", []))
	if variants.is_empty():
		return String(r.get("id", ""))
	return fill(String(variants[attempts % variants.size()]))


func fill(text: String) -> String:
	var vars := {
		"open": ", ".join(open_refs()),
		"now": ShiftTime.format(ws.t()),
		"lodged": ShiftTime.format(int(ws.d.flags.get("exit.requested_t", ws.t()))),
		"employee": Content.employee_id(),
	}
	for k in vars:
		text = text.replace("{{%s}}" % k, str(vars[k]))
	return text


# ------------------------------------------------------------------------------------------------------------ content checks

static func check_config(c: Dictionary, db: Node) -> PackedStringArray:
	var out := PackedStringArray()
	var reqs: Variant = c.get("requirements", [])
	if not (reqs is Array) or (reqs as Array).is_empty():
		out.append("exit.json: needs requirements")
		return out
	var seen := {}
	for r: Variant in reqs:
		if not (r is Dictionary):
			out.append("exit.json: a requirement must be an object")
			continue
		var id := String(r.get("id", ""))
		var w := "exit %s" % id
		if not id.begins_with("req."):
			out.append("%s: requirement ids start with 'req.'" % w)
		if seen.has(id):
			out.append("%s: twice" % w)
		seen[id] = true
		out.append_array(Conditions.check_shape(r.get("when", null), w))
		for v: Variant in r.get("applies_to", ["leave"]):
			if not (String(v) in ["punch_out", "leave"]):
				out.append("%s: applies_to must be punch_out and/or leave" % w)
		if String(r.get("why", "")) == "":
			out.append("%s: needs a 'why': the real-world reason this procedure exists (condition 1: procedure, not padding)" % w)
		var by: Variant = r.get("reason", {})
		if not (by is Dictionary):
			out.append("%s: reason must be an object of tones" % w)
			continue
		for tone: String in TONES:
			if not (by as Dictionary).has(tone) or not ((by as Dictionary)[tone] is Array) or ((by as Dictionary)[tone] as Array).is_empty():
				out.append("%s: needs at least one %s line" % [w, tone])
	var last := 0
	for t: Dictionary in c.get("tones", []):
		if int(t.from) < last or not (String(t.tone) in TONES):
			out.append("exit.json: tones must be in order, from the list %s" % [TONES])
		last = int(t.from)
	return out
