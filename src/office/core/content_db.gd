extends Node
## CONTENT (autoload): the read-only definitions of The Shift, loaded from res://content/ (docs/office/ADR-000 decision 5).
## Loaded: the narrative constants, the clock settings, and (Phase 2) EVENTS from content/events/*.json.
## Validated: JSON syntax, a `_doc` in every file, id prefixes and uniqueness, the rule that the employee ID and the ticket
## number stay different (design_refinement 1.1), clock fields, and every event's trigger, condition shape and effects.
## Tests load fixture trees with load_all("res://tests/fixtures/...") and restore with load_all().
## Later phases add typed definitions (tasks, policies, mail, meetings, anomalies) and their cross-reference checks HERE,
## so engines never read raw dictionaries.

const ROOT := "res://content"
const ID_PREFIXES := ["doc.", "task.", "pol.", "note.", "room.", "obj.", "rcpt.", "seat.", "mail.", "mtg.", "enc.", "anom.",
	"ev.", "npc.", "ch.", "end.", "thr."]

var root := ROOT
var narrative: Dictionary = {}
var clock: Dictionary = {}
var events: Dictionary = {}         ## ev.* id -> event definition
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
	errors = PackedStringArray()
	_scan(root)
	narrative = files.get(root + "/narrative.json", {})
	clock = files.get(root + "/clock.json", {})
	for path: String in files:
		if path.begins_with(root + "/events/") and files[path] is Dictionary:
			var ev: Dictionary = files[path]
			var id := String(ev.get("id", ""))
			if events.has(id):
				errors.append("%s: duplicate event id %s" % [path, id])
			events[id] = ev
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
		files[path] = parsed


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
			if e is Dictionary and e.get("type", "") in ["schedule", "trigger"] and not events.has(String(e.get("event", ""))):
				out.append("%s: %s refers to unknown event '%s'" % [w, e.type, e.get("event", "")])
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
