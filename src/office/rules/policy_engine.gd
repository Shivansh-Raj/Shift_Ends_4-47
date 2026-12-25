class_name PolicyEngine
extends RefCounted
## THE POLICY ENGINE (docs/office/PLAN.md 3.3): every rule that constrains HOW the employee may act, resolved
## deterministically and explained. Policies are content (content/policies/*.json); nothing about a specific rule is
## coded anywhere else.
##
## PROVENANCE (WorldState.policies, per issued policy): issued_t, effective_t, expires_t, superseded_by/_t, revoked_by/_t,
## plus the definition's authority, channel, ref and title. state_at(t): not_issued | pending | active | expired |
## superseded | revoked, computed from those timestamps.
## TIMING: an action is judged ONCE, when it happens, against the states at that instant. Nothing is ever re-judged, so a
## policy can never punish an action taken before it was effective (requirement: no retroactivity).
##
## RESOLUTION of an action (verdict + trace):
##   1 normalise the action to facts: verb (+ derived verbs: a `place` into a receptacle that serves a room is also a
##     `deliver` to that room), the rooms involved, the target and its tags, doc / version / classification, printer...
##   2 candidates: rules of issued policies whose verb matches and whose scope contains one of the action's rooms
##   3 inactive policies are traced with their reason (pending, expired, superseded by X at t, revoked by X at t)
##   4 UNVERIFIED instructions never bind: if the action matches one, the verdict lists it in followed_unverified
##   5 a rule applies when its target matches, `when` holds and `unless` does not hold (else: no_match, with why)
##   6 PRECEDENCE, each key only breaking ties of the previous one:
##       authority rank (narrative.json) > scope specificity (meeting 5, room 4, zone 3, department 2, global 1)
##       > later effective time > `priority` > policy id (reaching this between conflicting effects is an authoring error:
##       the validator rejects it)
##   7 COMBINATION
##       prohibit  is a VIOLATION unless a permit of HIGHER precedence applies (equal precedence: the prohibit wins)
##       permit    only ever cancels lower prohibits
##       require   a constraint (via: {receptacle_tag | printer | speed_class}); among requires of the same verb and the
##                 same via key only the highest precedence one counts (the others are outranked); unmet = VIOLATION
##       enforce "lock" turns a violation into a REFUSAL: the action does not happen (a door stays shut), nothing is
##       recorded as a violation, and the reason names the policy
## The verdict: {allowed, refused?, violations [{policy, ref, rule, severity, enforce, text, authority}],
##   followed_unverified [ids], governing ["POL-0117 §a", ...], trace [{policy, ref, rule, status, why}]}.
## Trace status: applied (violated) · satisfied · permitted · outranked · no_match · pending · expired · superseded ·
## revoked · unverified (followed) · locked.
## Engine rule: no Node here.

const EFFECTS := ["prohibit", "require", "permit", "set_env"]
const ENFORCE := ["record", "notice", "inspect", "lock"]
const AUTHORITIES := ["company", "department", "facilities", "meeting", "colleague", "unverified"]
const SCOPES := {"meeting": 5, "room": 4, "zone": 3, "department": 2, "global": 1}
const VIA_KEYS := ["receptacle_tag", "printer", "speed_class", "lift_tag"]
const VERBS := ["enter", "exit", "move", "take", "place", "deliver", "print", "queue_print", "open", "submit", "read", "ride", "call_lift"]

var ws: WorldState
var defs: Dictionary = {}
var places: Dictionary
var docs: DocRegistry
var items: Items
var facts: Callable
var trace_fn: Callable
var notes: Array[Dictionary] = []     ## {kind: "policy", policy, state} for Shift


# ------------------------------------------------------------------------------------------------------------ validation

static func check_policy(id: String, p: Dictionary, content: Node) -> PackedStringArray:
	var out := PackedStringArray()
	var w := "policy %s" % id
	if not (id.begins_with("pol.") or id.begins_with("note.")):
		out.append("%s: policy ids start with 'pol.' (or 'note.' for unverified instructions)" % w)
	var verified := bool(p.get("verified", true))
	var auth := String(p.get("authority", "")).split(":")[0]
	if not (auth in AUTHORITIES):
		out.append("%s: authority must be one of %s" % [w, AUTHORITIES])
	if verified and String(p.get("ref", "")) == "":
		out.append("%s: a verified policy needs a ref (the player verifies by it)" % w)
	if not verified and (p.get("tells", []) as Array).is_empty():
		out.append("%s: an unverified instruction must list its tells (how a careful player can doubt it)" % w)
	if not verified and auth != "unverified":
		out.append("%s: an unverified instruction must have authority 'unverified'" % w)
	if p.has("effective") and content.time(String(p.effective), 0) < 0:
		out.append("%s: effective must be HH:MM or +HH:MM" % w)
	var ex: Variant = p.get("expires", null)
	if ex != null and not ((ex is Dictionary) and (ex.has("at") or ex.has("after"))):
		out.append("%s: expires must be null, {at} or {after}" % w)
	var sc: Dictionary = p.get("scope", {"kind": "global"})
	if not SCOPES.has(String(sc.get("kind", ""))):
		out.append("%s: scope kind must be one of %s" % [w, SCOPES.keys()])
	if sc.get("kind", "") == "room" and String(sc.get("room", "")) == "":
		out.append("%s: a room scope needs its room" % w)
	for key in ["supersedes", "revokes"]:
		for other: Variant in p.get(key, []):
			if not content.policies.has(String(other)):
				out.append("%s: %s unknown policy '%s'" % [w, key, other])
			if String(other) == id:
				out.append("%s: cannot %s itself" % [w, key])
	var rids := {}
	for r: Variant in p.get("rules", []):
		if not (r is Dictionary):
			out.append("%s: a rule must be an object" % w)
			continue
		var rw := "%s rule %s" % [w, r.get("id", "?")]
		if rids.has(r.get("id", "")):
			out.append("%s: rule id twice" % rw)
		rids[r.get("id", "")] = true
		var eff := String(r.get("effect", ""))
		if not (eff in EFFECTS):
			out.append("%s: effect must be one of %s" % [rw, EFFECTS])
			continue
		if eff == "set_env":
			for k in ["room", "key"]:
				if not r.has(k):
					out.append("%s: set_env needs '%s'" % [rw, k])
			continue
		if not (String(r.get("verb", "")) in VERBS):
			out.append("%s: verb must be one of %s" % [rw, VERBS])
		if verified and String(r.get("text", "")) == "":
			out.append("%s: needs the text the player reads" % rw)
		if not (String(r.get("enforce", "record")) in ENFORCE):
			out.append("%s: enforce must be one of %s" % [rw, ENFORCE])
		if eff == "require" and verified:          # an unverified instruction never binds: it needs no via
			var via: Dictionary = r.get("via", {})
			if via.is_empty() or via.keys().any(func(k: Variant) -> bool: return not (k in VIA_KEYS)):
				out.append("%s: require needs via with one of %s" % [rw, VIA_KEYS])
		for ck in ["when", "unless"]:
			if r.get(ck, null) != null:
				out.append_array(Conditions.check_shape(r[ck], "%s %s" % [rw, ck]))
	return out


## Equal-precedence contradictions between policies that could be in force together (neither supersedes or revokes the
## other): a prohibit and a permit on the same verb and target, or two requires on the same verb and via key that ask for
## different things. Real precedence would fall through to the policy id: that is an authoring error.
static func check_conflicts(defs_all: Dictionary, content: Node) -> PackedStringArray:
	var out := PackedStringArray()
	var ids := defs_all.keys()
	ids.sort()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var a: Dictionary = defs_all[ids[i]]
			var b: Dictionary = defs_all[ids[j]]
			if not bool(a.get("verified", true)) or not bool(b.get("verified", true)):
				continue
			if (a.get("supersedes", []) + a.get("revokes", [])).has(ids[j]) or (b.get("supersedes", []) + b.get("revokes", [])).has(ids[i]):
				continue
			if content.authority_rank(String(a.authority)) != content.authority_rank(String(b.authority)):
				continue
			if SCOPES[String(a.get("scope", {}).get("kind", "global"))] != SCOPES[String(b.get("scope", {}).get("kind", "global"))]:
				continue
			if int(a.get("priority", 0)) != int(b.get("priority", 0)):
				continue
			for ra: Dictionary in a.get("rules", []):
				for rb: Dictionary in b.get("rules", []):
					if ra.get("verb", "") != rb.get("verb", "") or JSON.stringify(ra.get("target", {})) != JSON.stringify(rb.get("target", {})):
						continue
					var pair := [String(ra.get("effect", "")), String(rb.get("effect", ""))]
					pair.sort()
					var clash := pair == ["permit", "prohibit"] and ra.get("unless", null) == null and rb.get("unless", null) == null
					if pair == ["require", "require"]:
						var va: Dictionary = ra.get("via", {})
						var vb: Dictionary = rb.get("via", {})
						for k in va:
							if vb.has(k) and str(va[k]) != str(vb[k]):
								clash = true
					if clash:
						out.append("policies %s §%s and %s §%s contradict at equal precedence (authority, scope, priority): resolve with supersedes, unless or priority" % [ids[i], ra.get("id", "?"), ids[j], rb.get("id", "?")])
	return out


# ------------------------------------------------------------------------------------------------------------ lifecycle

func setup(state: WorldState, policy_defs: Dictionary, place_table: Dictionary, doc_reg: DocRegistry, item_reg: Items,
		fact_fn: Callable, log_fn: Callable) -> void:
	ws = state
	defs = policy_defs
	places = place_table
	docs = doc_reg
	items = item_reg
	facts = fact_fn
	trace_fn = log_fn


## At the start of a shift: every `standing` policy (in force before the night began) is issued at the shift's start.
func issue_standing() -> void:
	for id: String in _sorted(defs.keys()):
		if bool(defs[id].get("standing", false)):
			issue(id)


func issue(id: String) -> void:
	if not defs.has(id) or ws.d.policies.has(id):
		return
	var p: Dictionary = defs[id]
	var eff := ws.t()
	if p.has("effective"):
		eff = maxi(ws.t(), Content.time(String(p.effective), ws.t()))
	var exp := -1
	var ex: Variant = p.get("expires", null)
	if ex is Dictionary:
		exp = Content.time(String(ex.at)) if ex.has("at") else Content.time(String(ex.after), eff)
	ws.d.policies[id] = {"issued_t": ws.t(), "effective_t": eff, "expires_t": exp, "superseded_by": "", "superseded_t": -1,
		"revoked_by": "", "revoked_t": -1, "last_state": "", "env_prev": {}}
	for other: Variant in p.get("supersedes", []):
		_end(String(other), "superseded", id, eff)
	for other: Variant in p.get("revokes", []):
		_end(String(other), "revoked", id, eff)
	trace_fn.call({"kind": "policy", "t": ws.t(), "policy": id, "what": "issued", "effective": eff})
	tick()


## Withdraw a policy (no replacement). `by` = the policy or authority that withdrew it.
func revoke(id: String, by: String) -> void:
	_end(id, "revoked", by, ws.t())
	tick()


func _end(id: String, how: String, by: String, at: int) -> void:
	var rec: Dictionary = ws.d.policies.get(id, {})
	if rec.is_empty():
		return
	if how == "superseded" and int(rec.superseded_t) < 0:
		rec.superseded_by = by
		rec.superseded_t = at
	elif how == "revoked" and int(rec.revoked_t) < 0:
		rec.revoked_by = by
		rec.revoked_t = at


func state_at(id: String, t: int) -> String:
	var rec: Dictionary = ws.d.policies.get(id, {})
	if rec.is_empty():
		return "not_issued"
	if int(rec.revoked_t) >= 0 and int(rec.revoked_t) <= t:
		return "revoked"
	if int(rec.superseded_t) >= 0 and int(rec.superseded_t) <= t:
		return "superseded"
	if int(rec.expires_t) >= 0 and int(rec.expires_t) <= t:
		return "expired"
	if int(rec.effective_t) <= t:
		return "active"
	return "pending"


## Apply state changes that time brought (pending -> active, active -> expired...): environment directives are applied
## on activation and reverted when the policy stops being active. Returns nothing; changes become notes.
func tick() -> void:
	for id: String in _sorted(ws.d.policies.keys()):
		var rec: Dictionary = ws.d.policies[id]
		var st := state_at(id, ws.t())
		if st == String(rec.last_state):
			continue
		var was_active := String(rec.last_state) == "active"
		rec.last_state = st
		if st == "active" and bool(defs[id].get("verified", true)):
			for r: Dictionary in defs[id].get("rules", []):
				if r.effect == "set_env":
					var room := ws.room(String(r.room))
					rec.env_prev["%s|%s" % [r.room, r.key]] = room.get(String(r.key), null)
					room[String(r.key)] = r.get("value", null)
		elif was_active:
			for key: String in rec.env_prev:
				var parts := key.split("|")
				ws.room(parts[0])[parts[1]] = rec.env_prev[key]
			rec.env_prev = {}
		trace_fn.call({"kind": "policy", "t": ws.t(), "policy": id, "what": st})
		notes.append({"kind": "policy", "policy": id, "state": st})


## The next moment a policy changes state on its own (becomes effective, expires, is superseded/revoked later). -1 = none.
func next_due() -> int:
	var best := -1
	for id: String in ws.d.policies:
		var rec: Dictionary = ws.d.policies[id]
		for k in ["effective_t", "expires_t", "superseded_t", "revoked_t"]:
			var at := int(rec[k])
			if at > ws.t() and (best < 0 or at < best):
				best = at
	return best


# ------------------------------------------------------------------------------------------------------------ evaluation

## Step 1: the action as facts the rules can match.
func normalise(a: Dictionary) -> Dictionary:
	var g: Dictionary = a.args
	var here := String(ws.d.player.room)
	var act := {"verb": a.verb, "derived": [], "room": here, "rooms": [here], "target": "", "target_tags": [], "dest": "",
		"dest_tags": [], "doc": "", "version": "", "classification": "", "job_ref": "", "printer": "", "speed_class": String(ws.d.player.speed_class)}
	match String(a.verb):
		"enter", "exit":
			act.target = String(g.get("room", ""))
			act.rooms = [act.target, here] if a.verb == "enter" else [act.target]
			act.target_tags = _tags(act.target)
		"open":
			act.target = String(g.get("room", ""))       # the room the door leads into
			act.rooms = [here, act.target]
			act.target_tags = _tags(act.target)
		"move":
			act.speed_class = String(g.get("speed_class", act.speed_class))
			act.target = here
			act.target_tags = _tags(here)
		"place":
			var to := String(g.get("to", ""))
			act.target = to
			act.target_tags = _tags(to)
			var info: Dictionary = places.get(to, {})
			var dest := String(info.get("serves_room", ""))
			if dest != "" and not (info.get("tags", []) as Array).has("shredder"):
				(act.derived as Array).append("deliver")
				act.dest = dest
				act.dest_tags = _tags(dest)
				act.rooms = [here, dest]
			var h := items.held()
			if h != "":
				var st := items.get_stack(h)
				act.doc = String(st.doc)
				act.version = String(st.version)
				act.job_ref = String(st.job_ref)
				act.classification = String(st.content.get("classification", ""))
		"print":
			act.printer = String(g.get("printer", ""))
			act.target = act.printer
			act.target_tags = _tags(act.printer)
			act.doc = String(g.get("doc", ""))
			act.version = str(g.get("version", ""))
			act.job_ref = String(g.get("job_ref", ""))
			act.classification = docs.classification(act.doc)
			var pr := String((places.get(act.printer, {}) as Dictionary).get("room", ""))
			if pr != "":
				act.rooms = [pr]
		"ride", "call_lift":
			# the lift is the target (tags: passenger | service); a ride's ROOMS include the lobby it goes to, so a rule scoped
			# to a floor's lobby (room or zone) governs who may go there; what you carry gives the classification
			var lid := String(g.get("lift", ""))
			act.target = lid
			act.target_tags = _tags(lid)
			if a.verb == "ride":
				var dest := String(((places.get(lid, {}) as Dictionary).get("lobbies", {}) as Dictionary).get(str(int(g.get("to", 0))), ""))
				act.dest = dest
				act.rooms = [here, dest]
				var hl := items.held()
				if hl != "":
					var hs := items.get_stack(hl)
					act.doc = String(hs.doc)
					act.version = String(hs.version)
					act.classification = String(hs.content.get("classification", ""))
		"take", "queue_print", "submit", "read":
			act.target = String(g.get("from", g.get("doc", g.get("task", g.get("notice", "")))))
			act.target_tags = _tags(act.target)
	return act


## The verdict for an action at this instant (see the header). Pure: it changes nothing.
func evaluate(a: Dictionary) -> Dictionary:
	var act := normalise(a)
	var t := ws.t()
	var trace: Array = []
	var candidates: Array = []          # [{policy, rule, prec}]
	var followed: Array = []
	for id: String in _sorted(defs.keys()):
		var p: Dictionary = defs[id]
		for r: Dictionary in p.get("rules", []):
			if r.effect == "set_env":
				continue
			var verb := String(r.get("verb", ""))
			if verb != act.verb and not (act.derived as Array).has(verb):
				continue
			var ref := _ref(id)
			var st := state_at(id, t)
			if st == "not_issued":
				continue
			if not _in_scope(p, act):
				continue
			if st != "active":
				trace.append({"policy": id, "ref": ref, "rule": r.id, "status": st, "why": _inactive_why(id, st)})
				continue
			var m := _matches(r, act)
			if not bool(p.get("verified", true)):
				if m.ok:
					followed.append(id)
					trace.append({"policy": id, "ref": ref, "rule": r.id, "status": "unverified", "why": "followed an unverified instruction: never binding (%s)" % ", ".join(p.get("tells", []))})
				continue
			if not m.ok:
				trace.append({"policy": id, "ref": ref, "rule": r.id, "status": "no_match", "why": m.why})
				continue
			candidates.append({"policy": id, "rule": r, "prec": _precedence(id), "why": m.why})
	var violations: Array = []
	var governing: Array = []
	var lock := {}
	# permits and prohibits
	for c: Dictionary in candidates:
		if c.rule.effect != "prohibit":
			continue
		var beaten_by := {}
		for o: Dictionary in candidates:
			if o.rule.effect == "permit" and o.rule.verb == c.rule.verb and _higher(o.prec, c.prec):
				beaten_by = o
				break
		if not beaten_by.is_empty():
			trace.append({"policy": c.policy, "ref": _ref(c.policy), "rule": c.rule.id, "status": "outranked",
				"why": "permitted by %s §%s (higher precedence)" % [_ref(beaten_by.policy), beaten_by.rule.id]})
			continue
		if String(c.rule.get("enforce", "record")) == "lock":
			lock = c
			trace.append({"policy": c.policy, "ref": _ref(c.policy), "rule": c.rule.id, "status": "locked", "why": c.why})
			governing.append("%s §%s" % [_ref(c.policy), c.rule.id])
			continue
		violations.append(_violation(c))
		governing.append("%s §%s" % [_ref(c.policy), c.rule.id])
		trace.append({"policy": c.policy, "ref": _ref(c.policy), "rule": c.rule.id, "status": "applied", "why": c.why})
	for c: Dictionary in candidates:
		if c.rule.effect == "permit":
			var cancels := candidates.any(func(o: Dictionary) -> bool: return o.rule.effect == "prohibit" and o.rule.verb == c.rule.verb and _higher(c.prec, o.prec))
			trace.append({"policy": c.policy, "ref": _ref(c.policy), "rule": c.rule.id, "status": "permitted", "why": c.why})
			if cancels:
				governing.append("%s §%s" % [_ref(c.policy), c.rule.id])
	# requires: per (verb, via key) only the highest precedence counts
	var groups := {}
	for c: Dictionary in candidates:
		if c.rule.effect != "require":
			continue
		for k: String in (c.rule.via as Dictionary):
			var g := "%s|%s" % [c.rule.verb, k]
			if not groups.has(g):
				groups[g] = []
			(groups[g] as Array).append(c)
	for g: String in _sorted(groups.keys()):
		var list: Array = groups[g]
		list.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return _higher(x.prec, y.prec))
		var top: Dictionary = list[0]
		var key := g.split("|")[1]
		var want: Variant = top.rule.via[key]
		var ok := _via_ok(key, want, act)
		governing.append("%s §%s" % [_ref(top.policy), top.rule.id])
		if ok:
			trace.append({"policy": top.policy, "ref": _ref(top.policy), "rule": top.rule.id, "status": "satisfied", "why": "%s %s: %s" % [key, want, _via_have(key, act)]})
		else:
			var v := _violation(top)
			v["why"] = "%s must be %s, was %s" % [key, want, _via_have(key, act)]
			violations.append(v)
			trace.append({"policy": top.policy, "ref": _ref(top.policy), "rule": top.rule.id, "status": "applied", "why": v.why})
		for i in range(1, list.size()):
			var o: Dictionary = list[i]
			trace.append({"policy": o.policy, "ref": _ref(o.policy), "rule": o.rule.id, "status": "outranked", "why": "%s §%s takes precedence for %s" % [_ref(top.policy), top.rule.id, key]})
	var verdict := {"allowed": lock.is_empty(), "violations": violations, "followed_unverified": followed, "governing": governing, "trace": trace}
	if not lock.is_empty():
		verdict["refused"] = "policy"
		verdict["refused_text"] = "%s: %s" % [_ref(lock.policy), String(lock.rule.text)]
		verdict.violations = []
	return verdict


func _violation(c: Dictionary) -> Dictionary:
	var p: Dictionary = defs[c.policy]
	return {"policy": c.policy, "ref": _ref(c.policy), "rule": String(c.rule.id), "severity": int(c.rule.get("severity", 1)),
		"enforce": String(c.rule.get("enforce", "record")), "text": String(c.rule.get("text", "")), "authority": String(p.authority),
		"why": String(c.get("why", ""))}


func _matches(r: Dictionary, act: Dictionary) -> Dictionary:
	var tgt: Dictionary = r.get("target", {})
	var deliver := String(r.verb) == "deliver"
	var t_id := String(act.dest if deliver else act.target)
	var t_tags: Array = act.dest_tags if deliver else act.target_tags
	if tgt.has("room") and t_id != String(tgt.room):
		return {"ok": false, "why": "target is %s, not %s" % [t_id, tgt.room]}
	if tgt.has("object") and t_id != String(tgt.object):
		return {"ok": false, "why": "target is %s, not %s" % [t_id, tgt.object]}
	if tgt.has("tag") and not t_tags.has(String(tgt.tag)):
		return {"ok": false, "why": "%s is not tagged %s" % [t_id, tgt.tag]}
	var vars := {"room": t_id if String(r.verb) in ["enter", "open", "deliver"] else String(act.room), "dest": act.dest,
		"target": act.target, "doc": act.doc, "printer": act.printer}
	var f := _facts_for(act)
	var why: Array = []
	if r.get("when", null) != null:
		if not Conditions.eval(r.when, f, vars):
			return {"ok": false, "why": "when false: " + Conditions.describe(r.when, f, vars)}
		why.append(Conditions.describe(r.when, f, vars))
	if r.get("unless", null) != null and Conditions.eval(r.unless, f, vars):
		return {"ok": false, "why": "unless true: " + Conditions.describe(r.unless, f, vars)}
	return {"ok": true, "why": ("%s · %s" % [String(r.get("text", "")), "; ".join(why)]) if not why.is_empty() else String(r.get("text", ""))}


## Conditions inside rules see the shift's facts plus action.<key> (the normalised action).
func _facts_for(act: Dictionary) -> Callable:
	return func(path: String) -> Variant:
		if path.begins_with("action."):
			return act.get(path.substr(7), null)
		return facts.call(path)


func _in_scope(p: Dictionary, act: Dictionary) -> bool:
	var sc: Dictionary = p.get("scope", {"kind": "global"})
	match String(sc.get("kind", "global")):
		"global":
			return true
		"department":
			return String(sc.get("department", "")) == String(Content.narrative.get("department", ""))
		"room":
			return (act.rooms as Array).has(String(sc.room))
		"zone":
			return (sc.get("rooms", []) as Array).any(func(r: Variant) -> bool: return (act.rooms as Array).has(String(r)))
		"meeting":
			return String((ws.d.get("meeting", {}) if ws.d.get("meeting", null) is Dictionary else {}).get("id", "")) == String(sc.get("meeting", ""))
	return false


func _via_ok(key: String, want: Variant, act: Dictionary) -> bool:
	match key:
		"receptacle_tag":
			return (act.target_tags as Array).has(String(want))
		"printer":
			return String(act.printer) == String(want)
		"speed_class":
			return String(act.speed_class) == String(want)
		"lift_tag":
			return (act.target_tags as Array).has(String(want))
	return false


func _via_have(key: String, act: Dictionary) -> String:
	match key:
		"receptacle_tag":
			return "%s %s" % [_label(String(act.target)), str(act.target_tags)]
		"printer":
			return _label(String(act.printer))
		"speed_class":
			return String(act.speed_class)
		"lift_tag":
			return "%s %s" % [_label(String(act.target)), str(act.target_tags)]
	return "?"


## [authority rank, scope specificity, effective time, priority, id]: compared left to right.
func _precedence(id: String) -> Array:
	var p: Dictionary = defs[id]
	return [Content.authority_rank(String(p.authority)), int(SCOPES[String(p.get("scope", {}).get("kind", "global"))]),
		int(ws.d.policies[id].effective_t), int(p.get("priority", 0)), id]


static func _higher(a: Array, b: Array) -> bool:
	for i in 4:
		if a[i] != b[i]:
			return a[i] > b[i]
	return String(a[4]) < String(b[4])


func _inactive_why(id: String, st: String) -> String:
	var rec: Dictionary = ws.d.policies[id]
	match st:
		"pending":
			return "not effective until %s" % ShiftTime.format(int(rec.effective_t))
		"expired":
			return "expired at %s" % ShiftTime.format(int(rec.expires_t))
		"superseded":
			return "superseded by %s at %s" % [_ref(String(rec.superseded_by)), ShiftTime.format(int(rec.superseded_t))]
		"revoked":
			return "revoked by %s at %s" % [_ref(String(rec.revoked_by)), ShiftTime.format(int(rec.revoked_t))]
	return st


# ------------------------------------------------------------------------------------------------------------ register

## The Policy Register's answer for a reference (what the player can check, desk or phone): {found, ...provenance}.
## Unverified instructions have no reference, so they are never found: that IS the verification.
func lookup(ref: String) -> Dictionary:
	for id: String in _sorted(defs.keys()):
		var p: Dictionary = defs[id]
		if bool(p.get("verified", true)) and String(p.get("ref", "")).to_upper() == ref.strip_edges().to_upper() and ws.d.policies.has(id):
			return provenance(id)
	return {"found": false, "ref": ref}


func provenance(id: String) -> Dictionary:
	var p: Dictionary = defs[id]
	var rec: Dictionary = ws.d.policies.get(id, {})
	var st := state_at(id, ws.t())
	return {"found": not rec.is_empty(), "policy": id, "ref": String(p.get("ref", "")), "title": String(p.get("title", "")),
		"authority": String(p.authority), "channel": String(p.get("channel", "")), "verified": bool(p.get("verified", true)),
		"state": st, "issued_t": int(rec.get("issued_t", -1)), "effective_t": int(rec.get("effective_t", -1)),
		"expires_t": int(rec.get("expires_t", -1)), "superseded_by": _ref(String(rec.get("superseded_by", ""))),
		"superseded_t": int(rec.get("superseded_t", -1)), "revoked_by": _ref(String(rec.get("revoked_by", ""))),
		"revoked_t": int(rec.get("revoked_t", -1)),
		"rules": (p.get("rules", []) as Array).filter(func(r: Dictionary) -> bool: return r.effect != "set_env").map(func(r: Dictionary) -> String: return "§%s %s" % [r.id, r.get("text", "")])}


func _ref(id: String) -> String:
	if id == "":
		return ""
	var p: Dictionary = defs.get(id, {})
	return String(p.get("ref", "")) if String(p.get("ref", "")) != "" else id


func _tags(id: String) -> Array:
	return (places.get(id, {}) as Dictionary).get("tags", [])


func _label(id: String) -> String:
	return String((places.get(id, {}) as Dictionary).get("label", id))


static func _sorted(a: Array) -> Array:
	var b := a.duplicate()
	b.sort()
	return b
