class_name HorrorDirector
extends RefCounted
## H1: the HorrorDirector (docs/office/horror_direction.md). It decides WHEN a quiet wrongness may happen, never WHAT the
## player must do. Beats are content (content/beats/*.json): a condition, a window of the night, a weight, a cooldown and
## effects. Once a minute it asks "may anything happen now?" and, if so, picks one beat.
##
## The rules (condition 4 of the approved direction, applied to every beat from the start):
##   * never while the player is BUSY (workstation, printer panel, phone, an inspected paper: `Shift.busy`), while a
##     SEQUENCE plays, or while the player is in a meeting room;
##   * a minimum gap between beats, a cap per game hour, a per-beat cooldown, a per-group gap, `once` beats;
##   * `filler` beats (the ambient hum/light ones) are picked only when no authored beat is eligible;
##   * nothing before `first_after` (the player settles in first);
##   * deterministic: the only randomness is the shift RNG in WorldState, so the same night draws the same beats, and a
##     save taken at any moment replays the rest of the night identically.
## State lives in WorldState.horror (saved): history, hum, the playing sequence, light effects.
## Engine rule: no Node here. Effects change state; Shift turns the cues into signals for the presentation.

const SEQUENCE_GRACE := 2          ## seconds added to a sequence's max_secs before the director stops waiting for it

var ws: WorldState
var effects: Effects
var facts: Callable
var trace_fn: Callable
var busy_fn: Callable               ## () -> Array of reasons the player is busy right now (set by Shift)
var place_tags_fn: Callable         ## (room id) -> Array of tags
var cfg: Dictionary = {}
var defs: Dictionary = {}           ## beat.* id -> definition
var enabled := true
var last_blocked := ""              ## why the last tick did nothing (tests, the inspector)


func setup(state: WorldState, eff: Effects, fact_fn: Callable, log_fn: Callable, config: Dictionary, beats: Dictionary) -> void:
	ws = state
	effects = eff
	facts = fact_fn
	trace_fn = log_fn
	cfg = config
	defs = beats


## What the director reads and writes in WorldState.horror
static func fresh_state() -> Dictionary:
	return {"history": [], "last_t": -1, "hum": "normal", "hum_until": 0, "sequence": "", "seq_until": 0}


func state() -> Dictionary:
	if not ws.d.has("horror"):
		ws.d["horror"] = fresh_state()
	return ws.d.horror


# ------------------------------------------------------------------------------------------------------------ ticking

## Once per game minute (Shift._after_time). Returns the id of the beat that fired, or "".
func tick() -> String:
	expire()
	var why := blocked()
	last_blocked = why
	var only: Array = []
	if why.begins_with("busy: ") and _only_busy():
		only = busy_fn.call()                        # H4: busy with something a beat explicitly allows (idle at the workstation)
	elif why != "":
		return ""
	var picked := _pick(only)
	if picked == "":
		last_blocked = "nothing eligible"
		return ""
	fire(picked)
	return picked


## Why nothing may happen right now ("" = something may).
func blocked() -> String:
	if not enabled or not bool(cfg.get("enabled", true)):
		return "off"
	var t := ws.t()
	if t < Content.time(String(cfg.get("first_after", "23:30"))):
		return "too early"
	if bool(ws.d.stalled):
		return "stalled"
	if str(ws.flag("end.begun")) != "false":
		return "ending"                              # H9: nothing more happens over the ending
	var st := state()
	if String(st.sequence) != "" and int(ws.d.beat) < int(st.seq_until):
		return "sequence"
	if busy_fn.is_valid():
		var b: Array = busy_fn.call()
		if not b.is_empty():
			return "busy: %s" % ", ".join(b)
	if place_tags_fn.is_valid() and (place_tags_fn.call(String(ws.d.player.room)) as Array).has("meeting_room"):
		return "meeting"
	var last := int(st.last_t)
	if last >= 0 and t - last < int(cfg.get("min_gap_s", 600)):
		return "gap"
	if _count_since(t - 3600) >= int(cfg.get("max_per_hour", 4)):
		return "hour cap"
	return ""


## Beats that could fire now (id order).
func eligible() -> Array:
	var out := []
	var ids: Array = defs.keys()
	ids.sort()
	var t := ws.t()
	var st := state()
	for id: String in ids:
		var b: Dictionary = defs[id]
		if b.has("from") and t < Content.time(String(b.from)):
			continue
		if b.has("until") and t >= Content.time(String(b.until)):
			continue
		var n := _fired_count(id)
		if bool(b.get("once", false)) and n > 0:
			continue
		if _last_of(id) >= 0 and t - _last_of(id) < int(b.get("cooldown", 1800)):
			continue
		var g := String(b.get("group", ""))
		if g != "" and _last_of_group(g) >= 0 and t - _last_of_group(g) < int(b.get("group_gap", 1800)):
			continue
		if not Conditions.eval(b.get("when", null), facts):
			continue
		out.append(id)
	return out


## H4: was "busy" the only thing in the way? (then beats that allow those busy reasons may still be considered)
func _only_busy() -> bool:
	var saved := busy_fn
	busy_fn = Callable()
	var other := blocked()
	busy_fn = saved
	return other == ""


func _pick(allowed_busy: Array = []) -> String:
	var list := eligible()
	if not allowed_busy.is_empty():
		list = list.filter(func(id: String) -> bool:
			var allow: Array = (defs[id] as Dictionary).get("allow_busy", [])
			return allowed_busy.all(func(r: String) -> bool: return allow.has(r)))
	if list.is_empty():
		return ""
	var authored := list.filter(func(id: String) -> bool: return not bool((defs[id] as Dictionary).get("filler", false)))
	if not authored.is_empty():                        # tuning #2: ambient "filler" beats only take slots no authored beat can use
		list = authored
	var total := 0
	for id: String in list:
		total += maxi(int(defs[id].get("weight", 1)), 1)
	var r := ws.randi_range(1, total)
	for id: String in list:
		r -= maxi(int(defs[id].get("weight", 1)), 1)
		if r <= 0:
			return id
	return String(list.back())


## Fire a beat now (the director's choice, or a dev/test force). Runs its effects through the one pipeline.
func fire(id: String) -> void:
	var b: Dictionary = defs.get(id, {})
	if b.is_empty():
		return
	var st := state()
	(st.history as Array).append({"id": id, "t": ws.t()})
	if (st.history as Array).size() > 200:
		(st.history as Array).pop_front()
	st.last_t = ws.t()
	trace_fn.call({"kind": "beat", "t": ws.t(), "id": id})
	effects.apply(b.get("effects", []), {"source": id})


## Light effects and the missing hum come back by themselves; their expiry is state, so a save keeps it.
func expire() -> void:
	var now := int(ws.d.beat)
	for rid: String in ws.d.rooms:
		var r: Dictionary = ws.d.rooms[rid]
		if r.has("lightfx_until") and now >= int(r.lightfx_until):
			r.erase("lightfx")
			r.erase("lightfx_until")
			effects.notes.append({"kind": "state", "path": "%s.lightfx" % rid})
	var st := state()
	if String(st.hum) != "normal" and now >= int(st.hum_until):
		st.hum = "normal"
		effects.notes.append({"kind": "state", "path": "horror.hum"})
	if String(st.sequence) != "" and now >= int(st.seq_until):
		st.sequence = ""                               # a sequence that never reported back cannot hold the night forever


# ------------------------------------------------------------------------------------------------------------ history

func _fired_count(id: String) -> int:
	var n := 0
	for h: Dictionary in state().history:
		if h.id == id:
			n += 1
	return n


func _last_of(id: String) -> int:
	var best := -1
	for h: Dictionary in state().history:
		if h.id == id:
			best = maxi(best, int(h.t))
	return best


func _last_of_group(g: String) -> int:
	var best := -1
	for h: Dictionary in state().history:
		if String((defs.get(h.id, {}) as Dictionary).get("group", "")) == g:
			best = maxi(best, int(h.t))
	return best


func _count_since(t0: int) -> int:
	var n := 0
	for h: Dictionary in state().history:
		if int(h.t) > t0:
			n += 1
	return n


# ------------------------------------------------------------------------------------------------------------ content checks

const HEAR_KINDS := ["light_fx", "hum", "sequence"]


static func check_beat(id: String, b: Dictionary, db: Node) -> PackedStringArray:
	var out := PackedStringArray()
	var w := "beat %s" % id
	if not id.begins_with("beat."):
		out.append("%s: beat ids start with 'beat.'" % w)
	if int(b.get("weight", 1)) < 1:
		out.append("%s: weight must be at least 1" % w)
	if int(b.get("cooldown", 1800)) < 0:
		out.append("%s: cooldown cannot be negative" % w)
	for key in ["from", "until"]:
		if b.has(key) and db.time(String(b[key])) < 0:
			out.append("%s: %s is not HH:MM" % [w, key])
	if b.has("when"):
		out.append_array(Conditions.check_shape(b.when, w))
	var effs: Variant = b.get("effects", [])
	if not (effs is Array) or (effs as Array).is_empty():
		out.append("%s: needs at least one effect" % w)
	else:
		for e: Variant in effs:
			out.append_array(Effects.check_shape(e, w))
			out.append_array(db._effect_refs(e, w))
			if e is Dictionary and String(e.get("type", "")) in ["assign_task", "deliver_mail", "issue_policy", "time_skip", "serve_next", "lose_time"]:
				out.append("%s: an ambient beat may not change the work (%s)" % [w, e.type])     # beats are atmosphere, never obligations
	return out


static func check_config(c: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if c.is_empty():
		return out
	for k in ["min_gap_s", "max_per_hour"]:
		if c.has(k) and int(c[k]) < 1:
			out.append("horror.json: %s must be at least 1" % k)
	if c.has("min_gap_s") and int(c.min_gap_s) < 120:
		out.append("horror.json: min_gap_s under 120 s would make ambient beats frequent, not rare")
	return out
