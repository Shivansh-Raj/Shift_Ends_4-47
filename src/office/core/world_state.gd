class_name WorldState
extends RefCounted
## THE authoritative game state of a shift (docs/office/ADR-000 decision 2, PLAN 2.8). Every mutable fact of the night lives
## in `d`, a plain dictionary with the schema below, so a save is just `d` serialised and no system can keep a conflicting
## private copy. Engines change it; nodes only display it. Later phases ADD keys (items, print_jobs, tasks, policies,
## calendar, composure, ...) through fresh(), and from_dict() fills keys an older save lacks.
##
## Schema (Phase 2):
##   version, shift_id, seed, rng_state (String: 64-bit exact)
##   t        game seconds since 00:00 of the first day (the clocks, deadlines)
##   beat     game seconds that ALWAYS advance (keeps running through the 04:44 stall, when t is frozen)
##   stalled  the clock has reached stall_at (design_refinement 1.4)
##   player   {room, pos [x,y,z], yaw, pitch, speed_class}
##   rooms    {room_id: {key: value}}           (occupied, lights, flags...)
##   flags    {name: value} · counters {name: int}
##   ledgers  {compliance: [], performance: [], work_log: []}   entries {t, severity, text, ...}
##   scheduler [{at, on: "t"|"beat", id}] sorted · fired {event_id: count} · when_last {event_id: bool}
##   narrative {now_serving: "0445", chapter: ""}
##   mail     {mail_id: {received_t, read}}       (Phase 5 fills in the rest)
##   announcements [{t, text}]
## Phase 3:
##   items    {stack_id: {id, doc, version, copies, job_ref, content (FROZEN), loc {kind, id}, seq}}   (Items)
##   next_stack, item_seq, created_copies (conservation: total copies == created_copies, always)
##   print_queue [{doc, version, t}] · print_jobs [{id, printer, output, doc, version, copies, job_ref, status, t_sent, t_done, content}]
##   published {doc: [versions released by effect]}
##   tasks    {task_id: {status: pending|active|settled|cancelled, assigned_t, overrides, amendments, objectives,
##             all_ok_since, submitted_t, claims, outcome, settled_t, result}}
## Phase 4:
##   policies {policy_id: {issued_t, effective_t, expires_t, superseded_by, superseded_t, revoked_by, revoked_t,
##             last_state, env_prev}}   (provenance; the state at any t is computed from these, see PolicyEngine)
##   ledgers.compliance entries {t, policy, ref, rule, severity, enforce, text, why, room, verb, target}: PERMANENT
##   compliance_notices [{t, text}] (Phase 5 shows them as mail) · usher_dispatches [{t, room, reason}] (Phase 10)
##   read {notice_id: t} (notices the employee has read)
## Phase 5:
##   mail[id] also {read_t, revisions [{t, subject, body, prev_subject, prev_body}]}
##   calendar {mtg_id: {state: scheduled|attended|missed, invited_t, accepted_by, reminded}}
##   pins [{kind: task|mail|photo, id}] (the phone's pinned cards) · photos [{id, t, notice, ref, text}] (FROZEN, like paper)
##   player.seat ("" = standing), player.pockets [item ids] · drawer [item ids] · desk {left_t, returns}
##   apps [installed workstation apps] (progressive: Mail and Files at first)

const VERSION := 1

var d: Dictionary = {}


static func fresh(seed: int, t0: int) -> WorldState:
	var w := WorldState.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	w.d = {
		"version": VERSION, "shift_id": "shift_%d" % seed, "seed": seed, "rng_state": str(rng.state),
		"t": t0, "beat": t0, "stalled": false,
		"player": {"room": "", "pos": [0.0, 0.0, 0.0], "yaw": 0.0, "pitch": 0.0, "speed_class": "still", "seat": "", "pockets": []},
		"rooms": {}, "flags": {}, "counters": {},
		"ledgers": {"compliance": [], "performance": [], "work_log": []}, "lifts": {}, "inspected": {}, "sent": [], "notifications": [],
		"scheduler": [], "fired": {}, "when_last": {},
		"narrative": {"now_serving": Content.ticket_number(), "chapter": ""},
		"mail": {}, "announcements": [],
		"items": {}, "next_stack": 1, "item_seq": 0, "created_copies": 0,
		"print_queue": [], "print_jobs": [], "published": {}, "tasks": {},
		"policies": {}, "compliance_notices": [], "usher_dispatches": [], "read": {},
		"horror": HorrorDirector.fresh_state(), "replay": ReplayEngine.fresh_state(), "calls": {}, "printer_state": {}, "signature": [], "signed": {}, "desk_edits": [], "exit": {"attempts": 0, "punched": false, "log": []},
		"calendar": {}, "pins": [], "photos": [], "mail_gen": {}, "drawer": [], "desk": {"left_t": -1, "returns": 0}, "apps": ["mail", "files"],
	}
	return w


## From a loaded save (already normalised). Keys missing in an older save come from fresh().
static func from_dict(x: Dictionary) -> WorldState:
	var w := fresh(int(x.get("seed", 0)), int(x.get("t", 0)))
	for k in x:
		w.d[k] = x[k]
	for k in ["player", "ledgers", "narrative"]:
		var base: Dictionary = fresh(0, 0).d[k]
		for sub in base:
			if not (w.d[k] as Dictionary).has(sub):
				w.d[k][sub] = base[sub]
	return w


func to_dict() -> Dictionary:
	return SaveIO.normalize(d.duplicate(true))


# --- small typed helpers (engines use these instead of poking the dictionary) -----------------------------------------

func t() -> int:
	return int(d.t)


func flag(name: String) -> Variant:
	return d.flags.get(name, false)


func set_flag(name: String, value: Variant = true) -> void:
	d.flags[name] = value


func counter(name: String) -> int:
	return int(d.counters.get(name, 0))


func inc(name: String, n := 1) -> int:
	d.counters[name] = counter(name) + n
	return d.counters[name]


func room(id: String) -> Dictionary:
	if not d.rooms.has(id):
		d.rooms[id] = {}
	return d.rooms[id]


func rng() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = int(d.seed)
	r.state = int(String(d.rng_state))
	return r


## Draw from the shift's RNG and store its new state (determinism: randomness only ever comes from here).
func randi_range(lo: int, hi: int) -> int:
	var r := rng()
	var v := r.randi_range(lo, hi)
	d.rng_state = str(r.state)
	return v
