extends Node
## CONTENT (autoload): the read-only definitions of The Shift, loaded from res://content/ (docs/office/ADR-000 decision 5).
## Loaded: the narrative constants, the clock settings, EVENTS (content/events), and (Phase 3) DOCUMENTS (content/docs) and
## TASKS (content/tasks), and (Phase 4) POLICIES and unverified instructions (content/policies) plus the enforcement map
## (content/enforcement.json).
## Validated: JSON syntax, a `_doc` in every file, id prefixes and uniqueness, the rule that the employee ID and the ticket
## number stay different (design_refinement 1.1), clock fields, and every event's trigger, condition shape and effects.
## Tests load fixture trees with load_all("res://tests/fixtures/...") and restore with load_all().
## Later phases add typed definitions (tasks, policies, mail, meetings, anomalies) and their cross-reference checks HERE,
## so engines never read raw dictionaries.

const ROOT := "res://content"
const ID_PREFIXES := ["doc.", "task.", "pol.", "note.", "room.", "obj.", "rcpt.", "seat.", "mail.", "mtg.", "enc.", "anom.",
	"ev.", "npc.", "ch.", "end.", "thr.", "beat.", "seq.", "req.", "call."]

var root := ROOT
var narrative: Dictionary = {}
var clock: Dictionary = {}
var events: Dictionary = {}         ## ev.* id -> event definition
var docs: Dictionary = {}           ## doc.* id -> document definition (versions with frozen fields)
var tasks: Dictionary = {}          ## task.* id -> task definition
var policies: Dictionary = {}       ## pol.* (and note.*: unverified instructions) id -> policy definition
var mail: Dictionary = {}           ## mail.* id -> mail definition (Phase 5)
var meetings: Dictionary = {}       ## mtg.* id -> meeting definition (Phase 5: the calendar block; Phase 8: beats)
var enforcement: Dictionary = {}    ## enforce kind -> effects (content/enforcement.json)
var beats: Dictionary = {}          ## H1: beat.* id -> ambient horror beat (content/beats)
var sequences: Dictionary = {}      ## H1: seq.* id -> scripted moment (content/sequences)
var calls: Dictionary = {}          ## T3: call.* id -> a phone call to your desk (content/calls)
var horror: Dictionary = {}         ## H1: pacing (content/horror.json)
var exit_cfg: Dictionary = {}       ## H2: the exit checklist (content/exit.json)
var lifts: Dictionary = {}          ## expansion: lift anomalies (content/lifts.json; optional)
var files: Dictionary = {}          ## res path -> parsed JSON (everything under content/, templates excluded)
var errors: PackedStringArray = []  ## from the last load_all() + validate()
var _loaded := false


func _ready() -> void:
	ensure_loaded()
	if OS.is_debug_build() and not Game.is_test and not errors.is_empty():
		push_error("CONTENT: %d problem(s):\n  %s" % [errors.size(), "\n  ".join(errors)])


func ensure_loaded() -> void:
	if not _loaded:
		load_all()


func load_all(from := ROOT) -> void:
	_loaded = true
	root = from
	files.clear()
	events.clear()
	docs.clear()
	tasks.clear()
	policies.clear()
	mail.clear()
	meetings.clear()
	beats.clear()
	sequences.clear()
	calls.clear()
	errors = PackedStringArray()
	_scan(root)
	narrative = files.get(root + "/narrative.json", {})
	clock = files.get(root + "/clock.json", {})
	enforcement = files.get(root + "/enforcement.json", {})
	lifts = files.get(root + "/lifts.json", {})
	horror = files.get(root + "/horror.json", {})
	exit_cfg = files.get(root + "/exit.json", {})
	var paths := files.keys()
	paths.sort()
	for path: String in paths:
		if not (files[path] is Dictionary):
			continue
		var def: Dictionary = files[path]
		var id := String(def.get("id", ""))
		for kind: Array in [["/events/", events], ["/docs/", docs], ["/tasks/", tasks], ["/policies/", policies], ["/mail/", mail], ["/meetings/", meetings], ["/beats/", beats], ["/sequences/", sequences], ["/calls/", calls]]:
			if path.begins_with(root + kind[0]):
				if (kind[1] as Dictionary).has(id):
					errors.append("%s: duplicate id %s" % [path, id])
				kind[1][id] = def
	errors.append_array(validate())


## Phase 2 has no real events yet (the slice content arrives in Phase 6); fixtures live under tests/fixtures/.
func _scan(dir_path: String) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		errors.append("cannot open %s" % dir_path)
		return
	for sub in d.get_directories():
		if sub.begins_with("_"):
			continue                       # _templates: examples, not game data
		_scan(dir_path + "/" + sub)
	for f in d.get_files():
		if not f.ends_with(".json"):
			continue
		var path := dir_path + "/" + f
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed == null:
			errors.append("%s: not valid JSON" % path)
			continue
		files[path] = SaveIO.normalize(parsed)     # whole numbers as ints everywhere (JSON reads them as floats)


## Pure checks over what is loaded. Returns the problems (empty = valid).
func validate() -> PackedStringArray:
	var out := PackedStringArray()
	for path: String in files:
		var j: Variant = files[path]
		if not (j is Dictionary):
			out.append("%s: top level must be an object" % path)
			continue
		if not (j as Dictionary).has("_doc"):
			out.append("%s: missing _doc" % path)
		var id := String((j as Dictionary).get("id", ""))
		if id != "" and not _has_prefix(id):
			out.append("%s: id '%s' has no known prefix" % [path, id])
	for key in ["employee_id", "ticket_number"]:
		if String(narrative.get(key, "")) == "":
			out.append("narrative.json: missing %s" % key)
	if narrative.get("employee_id", "a") == narrative.get("ticket_number", "a"):
		out.append("narrative.json: employee_id and ticket_number must stay distinct (design_refinement 1.1)")
	for key in ["shift_start", "stall_at", "collapse_at"]:
		if ShiftTime.clock_seconds(String(clock.get(key, ""))) < 0:
			out.append("clock.json: %s must be HH:MM" % key)
	if float(clock.get("real_seconds_per_game_minute", 0.0)) <= 0.0:
		out.append("clock.json: real_seconds_per_game_minute must be > 0")
	for id: String in events:
		out.append_array(_validate_event(id, events[id]))
	for id: String in docs:
		out.append_array(_validate_doc(id, docs[id]))
	for id: String in tasks:
		out.append_array(_validate_task(id, tasks[id]))
	for id: String in policies:
		out.append_array(PolicyEngine.check_policy(id, policies[id], self))
	out.append_array(PolicyEngine.check_conflicts(policies, self))
	for id: String in mail:
		out.append_array(MailService.check_mail(id, mail[id], self))
	for id: String in meetings:
		out.append_array(Calendar.check_meeting(id, meetings[id], self))
		out.append_array(EncounterRunner.check_play(id, meetings[id], self))
	for id: String in beats:
		out.append_array(HorrorDirector.check_beat(id, beats[id], self))
	for id: String in sequences:
		out.append_array(SequenceRunner.check_sequence(id, sequences[id], self))
	for id: String in calls:
		out.append_array(CallService.check_call(id, calls[id], self))
	out.append_array(HorrorDirector.check_config(horror))
	if not exit_cfg.is_empty():
		out.append_array(ExitEngine.check_config(exit_cfg, self))
	for kind: String in enforcement:
		if kind.begins_with("_"):
			continue
		if not (kind in PolicyEngine.ENFORCE):
			out.append("enforcement.json: unknown enforce kind '%s'" % kind)
		for e: Variant in enforcement[kind]:
			out.append_array(Effects.check_shape(e, "enforcement.json %s" % kind))
	return out


const CLASSIFICATIONS := ["public", "internal", "confidential", "restricted"]


func _validate_doc(id: String, d: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var w := "doc %s" % id
	if not id.begins_with("doc."):
		out.append("%s: document ids start with 'doc.'" % w)
	if String(d.get("title", "")) == "":
		out.append("%s: needs a title" % w)
	if not (String(d.get("classification", "")) in CLASSIFICATIONS):
		out.append("%s: classification must be one of %s" % [w, CLASSIFICATIONS])
	var vs: Variant = d.get("versions", [])
	if not (vs is Array) or (vs as Array).is_empty():
		out.append("%s: needs at least one version" % w)
		return out
	var seen := {}
	for v: Variant in vs:
		if not (v is Dictionary) or String((v as Dictionary).get("v", "")) == "":
			out.append("%s: every version needs 'v'" % w)
			continue
		var vid := String(v.v)
		if seen.has(vid):
			out.append("%s: version %s twice" % [w, vid])
		seen[vid] = true
		if v.has("available_at") and v.available_at != null and time(String(v.available_at)) < 0:
			out.append("%s: version %s available_at is not HH:MM" % [w, vid])
		if not (v.get("fields", {}) is Dictionary):
			out.append("%s: version %s fields must be an object" % [w, vid])
		out.append_array(Paperwork.check_pages(id, v))          # H3: the pages' words
	return out


func _validate_task(id: String, t: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var w := "task %s" % id
	if not id.begins_with("task."):
		out.append("%s: task ids start with 'task.'" % w)
	if String(t.get("ref", "")) == "" or String(t.get("title", "")) == "":
		out.append("%s: needs ref and title" % w)
	if not (String(t.get("source", "mail")) in TaskEngine.SOURCES):
		out.append("%s: source must be one of %s" % [w, TaskEngine.SOURCES])
	if not (String(t.get("settle", "world")) in TaskEngine.SETTLES):
		out.append("%s: settle must be one of %s" % [w, TaskEngine.SETTLES])
	if not (t.get("settle_early", false) is bool):
		out.append("%s: settle_early must be true or false" % w)
	if not (t.get("review", false) is bool):
		out.append("%s: review must be true or false" % w)
	if String(t.get("settle", "world")) == "desk" and bool(t.get("settle_early", false)):
		out.append("%s: settle_early has no meaning for a desk task (it settles when submitted)" % w)
	for key in ["deadline", "audit_at"]:
		if not t.has(key) or time(String(t[key])) < 0:
			out.append("%s: %s must be HH:MM" % [w, key])
	if t.has("deadline") and t.has("audit_at") and time(String(t.audit_at)) < time(String(t.deadline)):
		out.append("%s: audit_at is before the deadline" % w)
	var objs: Variant = t.get("objectives", [])
	if not (objs is Array) or (objs as Array).is_empty():
		out.append("%s: needs at least one objective" % w)
	else:
		var ids := {}
		var has_desk_step := false
		for o: Variant in (objs as Array) + (t.get("optional", []) as Array):
			out.append_array(TaskEngine.check_objective(o, w, self))
			if o is Dictionary:
				if ids.has(o.get("id", "")):
					out.append("%s: objective id '%s' twice" % [w, o.get("id", "")])
				ids[o.get("id", "")] = true
				if o.get("type", "") in ["submit", "reply"]:
					has_desk_step = true
		if has_desk_step and String(t.get("settle", "world")) != "desk":
			out.append("%s: submit/reply objectives need settle: desk" % w)
	if t.get("fail_when", null) != null:
		out.append_array(Conditions.check_shape(t.fail_when, w + " fail_when"))
	var outcomes: Variant = t.get("outcomes", {})
	if not (outcomes is Dictionary):
		out.append("%s: outcomes must be an object" % w)
	else:
		for k: String in outcomes:
			if not (k in TaskEngine.OUTCOMES):
				out.append("%s: unknown outcome '%s'" % [w, k])
			for e: Variant in outcomes[k]:
				out.append_array(Effects.check_shape(e, "%s outcome %s" % [w, k]))
				out.append_array(_effect_refs(e, w))
	for p: Variant in t.get("prerequisites", []):
		if not tasks.has(String(p)):
			out.append("%s: prerequisite '%s' is not a task" % [w, p])
	return out


## Cross-references an effect makes into content (tasks, docs, events).
func _effect_refs(e: Variant, w: String) -> PackedStringArray:
	var out := PackedStringArray()
	if not (e is Dictionary):
		return out
	match String(e.get("type", "")):
		"assign_task", "amend_task", "cancel_task":
			if not tasks.has(String(e.get("task", ""))):
				out.append("%s: %s refers to unknown task '%s'" % [w, e.type, e.get("task", "")])
		"publish_version", "spawn_stack", "queue_print":
			if not docs.has(String(e.get("doc", ""))):
				out.append("%s: %s refers to unknown document '%s'" % [w, e.type, e.get("doc", "")])
		"issue_policy", "revoke_policy":
			if not policies.has(String(e.get("policy", ""))):
				out.append("%s: %s refers to unknown policy '%s'" % [w, e.type, e.get("policy", "")])
		"revise_mail":
			if not mail.has(String(e.get("mail", ""))):
				out.append("%s: revise_mail refers to unknown mail '%s'" % [w, e.get("mail", "")])
		"invite":
			if not meetings.has(String(e.get("meeting", ""))):
				out.append("%s: invite refers to unknown meeting '%s'" % [w, e.get("meeting", "")])
		"sequence":
			if not sequences.has(String(e.get("sequence", ""))):
				out.append("%s: sequence refers to unknown sequence '%s'" % [w, e.get("sequence", "")])
		"schedule", "trigger":
			if not events.has(String(e.get("event", ""))):
				out.append("%s: %s refers to unknown event '%s'" % [w, e.type, e.get("event", "")])
	return out


func _validate_event(id: String, ev: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var w := "event %s" % id
	if not id.begins_with("ev."):
		out.append("%s: event ids start with 'ev.'" % w)
	var tr: Variant = ev.get("trigger", null)
	if not (tr is Dictionary):
		out.append("%s: needs a trigger object" % w)
	else:
		var kinds := (tr as Dictionary).keys().filter(func(k: Variant) -> bool: return k in ["at", "after_beat", "when", "on_action", "on_signal"])
		if kinds.size() != 1 or (tr as Dictionary).size() != 1:
			out.append("%s: trigger needs exactly one of at / after_beat / when / on_action / on_signal (got %s)" % [w, str((tr as Dictionary).keys())])
		elif kinds[0] == "at" and time(String(tr.at)) < 0:
			out.append("%s: trigger time '%s' is not HH:MM" % [w, tr.at])
		elif kinds[0] == "after_beat" and not String(tr.after_beat).begins_with("+"):
			out.append("%s: after_beat must be relative (+HH:MM)" % w)
		elif kinds[0] == "when":
			out.append_array(Conditions.check_shape(tr.when, w))
		elif kinds[0] == "on_action" and String((tr.on_action as Dictionary).get("verb", "")) == "":
			out.append("%s: on_action needs a verb" % w)
	var effs: Variant = ev.get("effects", [])
	if not (effs is Array):
		out.append("%s: effects must be a list" % w)
	else:
		for e in effs:
			out.append_array(Effects.check_shape(e, w))
			out.append_array(_effect_refs(e, w))
			if e is Dictionary and e.get("type", "") == "schedule" and e.has("at") and time(String(e.at)) < 0:
				out.append("%s: schedule time '%s' is not HH:MM" % [w, e.at])
	return out


func _has_prefix(id: String) -> bool:
	for p: String in ID_PREFIXES:
		if id.begins_with(p) and id.length() > p.length():
			return true
	return false


# --- accessors (the only way game code reads these values) ------------------------------------------------------------

func employee_id() -> String:
	return String(narrative.get("employee_id", ""))


func ticket_number() -> String:
	return String(narrative.get("ticket_number", ""))


func authority_rank(authority: String) -> int:
	var a: Dictionary = narrative.get("authorities", {})
	return int(a.get(authority.split(":")[0], -1))


func shift_start_s() -> int:
	return ShiftTime.clock_seconds(String(clock.get("shift_start", "23:00")))


## "00:34" -> game seconds on this shift's timeline.
func time(text: String, now := 0) -> int:
	return ShiftTime.parse(text, shift_start_s(), now)
