extends Node
## SHIFT (autoload): the authoritative game state of The Shift and the only door into it (docs/office/ADR-000).
## A THIN facade: the logic lives in the engine classes it owns (Clock, Scheduler, Effects, EventEngine; later Policy,
## Task, Mail, Calendar, Composure, Awareness). Nodes read through fact()/signals and act through perform().
##
## THE ACTION PIPELINE (fixed order, PLAN 2.2):
##   1 normalise (verb, args, actor, t)
##   1b feasibility (Phase 3): physically impossible actions (empty hands, full tray, busy printer...) are REFUSED with a
##      reason before any policy sees them, so nothing impossible can ever be "a violation"
##   2 policy verdict (PolicyEngine: judged once, at this instant)   3 refused (feasibility or a policy LOCK) -> stop
##   4 apply to WorldState   5 violations into the PERMANENT compliance ledger + enforcement (content/enforcement.json)
##   6 tasks re-checked   7 events on this action, then WHEN events
##   8 signals
## TIME: advance_game() moves in steps that stop at every scheduled moment, so an event always sees its own time.
## TRACE: every action, event, effect and error is logged; trace_hash chains them all, so two runs of the same inputs can
## be compared exactly (the determinism test). Nothing here touches the runner.
## PLACES: static facts that the SCENE knows (a receptacle's serves_room, tags, label, capacity; a printer's output and
## timing; a room's name) are registered by the scene nodes into `places` (rebuilt on load, never saved). Headless tests
## register them directly. Engines read the table; they never touch the nodes.
## PHASE 3 VERBS: take {from} · place {to, n} · queue_print {doc, version} · print {printer, doc, version, copies, job_ref}
## · submit {task, ...values}. Moves of paper are logged factually in ledgers.work_log (never judging right or wrong).
## PHASE 5 VERBS: sit {seat} · stand {seat} · read_mail {mail} · pin {kind, id} · unpin {kind, id} · accept_invite {meeting}
## · photograph {notice, policy, text} · take_item {item} · drink {}. The RETURN BEAT: sitting back down at the assigned
## seat after being away counts desk.returns (counter desk_returns), so content can stage what changed meanwhile.

signal shift_started
signal shift_ended
signal clock_minute(t: int)
signal action_performed(action: Dictionary, verdict: Dictionary)
signal announced(text: String)
signal mail_received(mail_id: String)
signal state_changed(path: String)
signal state_restored
signal error_logged(text: String)
signal items_changed
signal task_updated(task_id: String, what: String)
signal violation_recorded(entry: Dictionary)
signal policy_changed(policy_id: String, state: String)
signal notice_issued(text: String)
signal mail_revised(mail_id: String)
signal calendar_note(kind: String, meeting_id: String, info: Dictionary)
signal app_installed(app: String)
## Work feedback (TaskStatus): one short line when the WORLD registered something about an assignment, derived from
## authoritative task state after every action and clock step. tone: received | wrong | not_counted | met | unmet |
## submitted | settled_ok | settled_bad. Never sent unless the state supports it.
signal task_feedback(text: String, tone: String, task_id: String)

const COMPLIANCE_SUBJECT := "Compliance record · no action needed"
## T1 Notification Center: every routine notice the player gets, saved (WorldState.notifications, newest last, capped).
## Categories: assignment | progress | accepted | correction | deadline | policy | record | outcome. Horror never uses it.
signal notified(entry: Dictionary)
signal cue(kind: String, args: Dictionary)         ## H1: presentation cues from effects ("sequence")
const NOTE_CAP := 80

const TRACE_KEEP := 400
const SAVE_PATH := "user://shift.json"

var active := false
var auto_clock := true             ## tests turn this off and drive time with advance_game()
var ws: WorldState
var clock: Clock
var scheduler: Scheduler
var effects: Effects
var events: EventEngine
var docs: DocRegistry
var items: Items
var printing: Printing
var tasks: TaskEngine
var policies: PolicyEngine
var horror: HorrorDirector         ## H1
var exit: ExitEngine               ## H2
var replay: ReplayEngine           ## R1: what the Replay remembers of your night
var desk_changes: DeskChanges      ## H4: microsleeps and desk changes
var idle_s := 0.0                  ## H4: real seconds since the player's last input (the presentation sets it; not saved)
var busy: Dictionary = {}          ## H1: key -> true while the player is using something (workstation, printer panel, phone): not saved
var _exit_res: Dictionary = {}     ## H2: the answer to this action's exit attempt (see _feasibility)
var locks := 0                     ## H1: how many sequences hold the player's body right now
var mail: MailService
var calls: CallService             ## T3: the desk phone
var encounters: EncounterRunner    ## H8: meetings, played
var present := {}                  ## room -> are its meeting's people shown (Occupancy reports it; not saved; absent = yes)
var calendar: Calendar
var last_verdict: Dictionary = {}  ## the most recent verdict with something in its trace (inspector)
var places: Dictionary = {}        ## id -> {kind: receptacle|printer|room|surface, ...}: scene facts, not saved
var trace: Array[Dictionary] = []  ## the last TRACE_KEEP entries (inspector)
var trace_hash := 0                ## chained hash of EVERY entry since begin/restore
var save_path := SAVE_PATH
var _minute := -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


# ------------------------------------------------------------------------------------------------------------ lifecycle

func begin(seed := 1, start := "") -> void:
	Content.ensure_loaded()
	var t0 := Content.time(start) if start != "" else Content.shift_start_s()
	_build(WorldState.fresh(seed, t0))
	active = true
	_log({"kind": "begin", "t": ws.t(), "seed": seed})
	events.schedule_timed()
	policies.issue_standing()
	mail.schedule_timed(scheduler)
	ws.d.drawer = (Content.narrative.get("drawer", []) as Array).duplicate()
	shift_started.emit()
	events.check_when()
	_after_time()


func end() -> void:
	if not active:
		return
	active = false
	shift_ended.emit()


func _build(state: WorldState) -> void:
	ws = state
	for dk: String in (Content.narrative.get("departments", {}) as Dictionary):   # T1: send destinations (no scene node)
		places[dk] = {"kind": "dept", "label": String(Content.narrative.departments[dk])}
	_fb = {}
	_fb_ready = false                                  # a start or a load: the first look is silent
	_warned = {}
	clock = Clock.new()
	var stall := String(Content.clock.get("stall_at", ""))
	clock.setup(ws, float(Content.clock.get("real_seconds_per_game_minute", 12.0)), Content.time(stall) if stall != "" else -1)
	scheduler = Scheduler.new(ws)
	effects = Effects.new()
	effects.ws = ws
	effects.clock = clock
	effects.scheduler = scheduler
	effects.trace_fn = _log
	events = EventEngine.new()
	effects.fire_event = func(id: String, ctx: Dictionary) -> void: events.fire(id, ctx)
	events.setup(ws, effects, scheduler, fact, _log, Content.events)
	docs = DocRegistry.new(ws, Content.docs)
	items = Items.new(ws)
	printing = Printing.new(ws, docs, items)
	tasks = TaskEngine.new()
	tasks.setup(ws, docs, items, printing, places, effects, fact, _log, Content.tasks)
	effects.tasks = tasks
	effects.docs = docs
	effects.items = items
	effects.printing = printing
	policies = PolicyEngine.new()
	policies.setup(ws, Content.policies, places, docs, items, fact, _log)
	effects.policies = policies
	mail = MailService.new()
	mail.setup(ws, Content.mail, effects, fact, _log, tasks, policies)
	mail.label_fn = _label
	calendar = Calendar.new()
	calendar.setup(ws, Content.meetings, effects, _log)
	effects.mail = mail
	effects.calendar = calendar
	calls = CallService.new()
	calls.setup(ws, Content.calls, effects, mail, _log)
	encounters = EncounterRunner.new()
	encounters.setup(ws, effects, fact, _log, Content.meetings)
	encounters.present_fn = func(room: String) -> bool: return bool(present.get(room, true))
	horror = HorrorDirector.new()
	horror.setup(ws, effects, fact, _log, Content.horror, Content.beats)
	horror.busy_fn = busy_reasons
	horror.place_tags_fn = func(rid: String) -> Array: return (places.get(rid, {}) as Dictionary).get("tags", [])
	horror.enabled = not (OS.get_cmdline_user_args().has("--nohorror") or OS.get_cmdline_args().has("--nohorror"))
	replay = ReplayEngine.new()
	replay.setup(ws, effects.notes, _log)
	replay.create_paper = func(doc: String, ver: String, ref: String, content: Dictionary, at: String) -> String:
		var sid := items.create(doc, ver, 1, ref, content, {"kind": "place", "id": at})
		effects.notes.append({"kind": "items"})
		return sid
	replay.docs_content = func(doc: String, ver: String, ref: String) -> Dictionary: return docs.content_of(doc, ver, {"job_ref": ref})
	replay.active_docs = func() -> Array:
		var out := []
		for id: String in ws.d.tasks:
			if String(ws.d.tasks[id].status) in ["active", "pending"]:
				for o: Dictionary in tasks.def_of(id).get("objectives", []):
					if o.has("doc"):
						out.append(String(o.doc))
		return out
	effects.replay = replay
	desk_changes = DeskChanges.new()
	desk_changes.setup(ws, effects.notes, _log)
	desk_changes.safe_fn = safe_to_lose
	desk_changes.skip_fn = func(secs: int) -> void: clock.time_skip(secs)
	effects.desk_changes = desk_changes
	exit = ExitEngine.new()
	exit.setup(ws, Content.exit_cfg, fact, _log, places)
	exit.status_fn = func(id: String) -> Dictionary: return task_status(id)
	trace.clear()
	trace_hash = 0
	_minute = ws.t() / 60


# ------------------------------------------------------------------------------------------------------------ time

func _physics_process(dt: float) -> void:
	if active and auto_clock:
		var whole := clock.take_real(dt)
		if whole > 0:
			advance_game(whole)


## Advance the game by `seconds`, stopping at every scheduled moment on the way (scheduled events, print jobs finishing,
## task audits): every engine's next due time is a stop.
func advance_game(seconds: int) -> void:
	var remaining := seconds
	var guard := 0
	while remaining > 0 and guard < 100000:
		guard += 1
		var step := mini(remaining, _gap_to_next())
		if step > 0:
			clock.advance_game(step)
			remaining -= step
		_after_time()


## Advance until the office clock reads `text` ("00:50"). Stops early if the clock stalls first.
func advance_to(text: String) -> void:
	var target := Content.time(text)
	while ws.t() < target and not bool(ws.d.stalled):
		advance_game(mini(target - ws.t(), 3600))


## A discrete time jump through an effect-like call (dev console, tests): same as the time_skip effect.
func time_skip(minutes: int) -> void:
	advance_game(minutes * 60)


func _gap_to_next() -> int:
	var best := 1 << 30
	for e: Dictionary in ws.d.scheduler:
		var now := ws.t() if e.on == "t" else int(ws.d.beat)
		if e.on == "t" and bool(ws.d.stalled) and int(e.at) > now:
			continue                                   # t is frozen: later t-entries never come due
		best = mini(best, maxi(int(e.at) - now, 0))
	if not bool(ws.d.stalled):
		for due: int in [printing.next_due(), tasks.next_due(), policies.next_due()]:
			if due >= 0:
				best = mini(best, maxi(due - ws.t(), 0))
	return best                                        # 0 = something is due right now: process it without advancing


func _after_time() -> void:
	for e in scheduler.pop_due():
		var sid := String(e.id)
		if sid.begins_with("mail:"):
			mail.deliver(sid.substr(5))
		elif not calendar.handle(sid):
			events.fire(sid, {"source": "scheduler"})
	mail.check_when()
	calls.tick()
	encounters.tick()
	for j in printing.tick():
		_work("Printed %d × %s v%s on %s%s" % [int(j.copies), docs.title(j.doc), j.version, _label(j.printer), _ref(j.job_ref)])
		effects.notes.append({"kind": "items"})
		_printer_strip(j)
	tasks.reevaluate()
	policies.tick()
	var m := ws.t() / 60
	horror.expire()
	replay.expire()
	if m != _minute:
		_minute = m
		events.check_when()
		horror.tick()
		clock_minute.emit(ws.t())
	_flush_notes()


# ------------------------------------------------------------------------------------------------------------ actions

## THE way anything that matters happens. Returns the verdict
## {allowed: bool, violations: [], followed_unverified: [], trace: []}.
func perform(action: Dictionary) -> Dictionary:
	if not active:
		return {"allowed": false, "violations": [], "followed_unverified": [], "trace": [{"why": "no shift is running"}]}
	var a := {"verb": String(action.get("verb", "")), "args": action.get("args", {}).duplicate(true),
		"actor": String(action.get("actor", "player")), "t": ws.t()}
	_exit_res = {}
	var refusal := _feasibility(a)
	var verdict := _policy_verdict(a) if refusal == "" else {"allowed": false, "refused": refusal, "violations": [],
		"followed_unverified": [], "trace": [{"why": refusal}]}
	if refusal == "exit":
		verdict["refused_text"] = String(_exit_res.get("text", ""))     # H2: the building's reason, in the tone this attempt earns
	_log({"kind": "action", "t": a.t, "verb": a.verb, "args": a.args, "actor": a.actor, "allowed": verdict.allowed,
		"refused": String(verdict.get("refused", ""))})
	if not verdict.allowed:
		action_performed.emit(a, verdict)
		return verdict
	var related := _related_tasks(a)                 # before the action changes anything (what was in hand, where)
	var placed := _placed_info(a)
	_apply_action(a)
	_record_violations(a, verdict, related)
	tasks.reevaluate()
	_not_counted(placed)
	_print_unreferenced(a)
	events.on_action(a)
	events.check_when()
	mail.check_when()
	_flush_notes()
	action_performed.emit(a, verdict)
	return verdict


## Step 2: the policy engine's verdict at this instant (never revisited later).
func _policy_verdict(a: Dictionary) -> Dictionary:
	var v := policies.evaluate(a)
	if not (v.trace as Array).is_empty():
		last_verdict = {"t": ws.t(), "verb": a.verb, "args": a.args, "verdict": v}
	return v


## Step 5: action-based violations are PERMANENT (fixing the work later never erases them). Each one runs its
## enforcement (content/enforcement.json) and is announced to the player with its reason.
func _record_violations(a: Dictionary, v: Dictionary, related: Array = []) -> void:
	for x: Dictionary in v.violations:
		var entry := {"t": ws.t(), "policy": x.policy, "ref": x.ref, "rule": x.rule, "severity": x.severity, "enforce": x.enforce,
			"text": x.text, "why": x.get("why", ""), "room": String(ws.d.player.room), "verb": String(a.verb),
			"target": _target_of(a), "tasks": related.duplicate()}
		(ws.d.ledgers.compliance as Array).append(entry)
		_log({"kind": "violation", "t": ws.t(), "ref": x.ref, "rule": x.rule, "severity": x.severity})
		violation_recorded.emit(entry)
		var vars := {"ref": String(x.ref), "rule": String(x.rule), "text": String(x.text), "room": entry.room,
			"severity": int(x.severity), "time": ShiftTime.format(ws.t())}
		effects.apply((Content.enforcement.get(String(x.enforce), []) as Array), {"source": String(x.policy), "vars": vars})


## The active assignments an action concerns, decided BEFORE it is applied: the document it handles (printed, queued,
## carried) is one an objective counts, or the room it enters / delivers to is one an objective delivers to. A violation is
## recorded against these (permanently, as it was at that moment), so a task's card and review can name its violations.
func _related_tasks(a: Dictionary) -> Array:
	var g: Dictionary = a.args
	var docs_: Array = []
	var rooms: Array = []
	match String(a.verb):
		"print", "queue_print":
			docs_.append(String(g.get("doc", "")))
		"place", "deliver":
			var h := items.held()
			if h != "":
				docs_.append(String(items.get_stack(h).doc))
			rooms.append(String((places.get(String(g.get("to", "")), {}) as Dictionary).get("serves_room", "")))
		"enter":
			rooms.append(String(g.get("room", "")))
		"ride":                                          # what you carry in the lift
			var hr := items.held()
			if hr != "":
				docs_.append(String(items.get_stack(hr).doc))
	var out: Array = []
	for id: String in _sorted_keys(ws.d.tasks):
		if String(ws.d.tasks[id].status) != "active":
			continue
		for o: Dictionary in tasks.def_of(id).get("objectives", []):
			if (o.has("doc") and docs_.has(String(o.doc))) or (o.has("dest") and rooms.has(String(o.dest)) and String(o.dest) != ""):
				out.append(id)
				break
	return out


static func _sorted_keys(d: Dictionary) -> Array:
	var k := d.keys()
	k.sort()
	return k


## For a place action: what was put where (to tell the player when it does not count for the assignment it belongs to).
func _placed_info(a: Dictionary) -> Dictionary:
	if String(a.verb) != "place":
		return {}
	var h := items.held()
	return {} if h == "" else {"doc": String(items.get_stack(h).doc), "to": String(a.args.get("to", ""))}


## Paper of an active assignment put somewhere none of its objectives counts: say so, and where it does count.
func _not_counted(placed: Dictionary) -> void:
	if placed.is_empty():
		return
	var to := String(placed.to)
	var info: Dictionary = places.get(to, {})
	if (info.get("tags", []) as Array).has("shredder"):
		return
	for id: String in _sorted_keys(ws.d.tasks):
		if String(ws.d.tasks[id].status) != "active":
			continue
		var d := tasks.def_of(id)
		var mine := false
		var counts := false
		var wanted: Array[String] = []
		for o: Dictionary in d.get("objectives", []):
			if not (String(o.type) in ["deliver", "file"]) or String(o.get("doc", "")) != String(placed.doc):
				continue
			mine = true
			if (o.has("target") and String(o.target) == to) or (o.has("dest") and String(info.get("serves_room", "")) == String(o.dest)):
				counts = true
			wanted.append(_label(String(o.dest)) if o.has("dest") else TaskStatus.place_name(String(o.target), _label))
		if mine and not counts:
			_feedback("%s — NOT PART OF %s. IT COUNTS: %s" % [TaskStatus.place_name(to, _label).to_upper(), String(d.get("ref", id)),
				", ".join(wanted).to_upper()], "not_counted", id)


## A print release of an active assignment's document under another (or no) job reference: those copies will not count
## for it. Said at once, at the printer (gate fix: it used to surface only at the audit).
func _print_unreferenced(a: Dictionary) -> void:
	if String(a.verb) != "print":
		return
	var g: Dictionary = a.args
	for id: String in _sorted_keys(ws.d.tasks):
		if String(ws.d.tasks[id].status) != "active":
			continue
		for o: Dictionary in tasks.def_of(id).get("objectives", []):
			if String(o.type) == "print" and String(o.doc) == String(g.get("doc", "")) and String(o.get("job_ref", "")) != String(g.get("job_ref", "")):
				var got := String(g.get("job_ref", ""))
				_feedback("%d COP%s RELEASED %s — NOT COUNTED FOR %s (IT NEEDS JOB REF %s)" % [int(g.get("copies", 0)),
					"Y" if int(g.get("copies", 0)) == 1 else "IES", "WITHOUT A JOB REFERENCE" if got == "" else "UNDER " + got,
					String(tasks.def_of(id).get("ref", id)), String(o.job_ref)], "not_counted", id)


## Where an action was aimed (the receptacle, the printer or the room), for the audit's words.
static func _target_of(a: Dictionary) -> String:
	var g: Dictionary = a.args
	for k in ["lift", "to", "printer", "from", "door", "room"]:
		if str(g.get(k, "")) != "":
			return str(g[k])
	return ""


## Step 1b: is it physically possible? "" = yes, otherwise the reason (shown to the player, logged in the trace).
func _feasibility(a: Dictionary) -> String:
	var g: Dictionary = a.args
	match a.verb:
		"take":
			var here := items.at_place(String(g.get("from", "")))
			if here.is_empty():
				return "nothing_there"
			var h := items.held()
			if h != "" and Items.identity(items.get_stack(h)) != Items.identity(here.back()):
				return "hands_full"
		"place":
			var h2 := items.held()
			var n := int(g.get("n", 0))
			var info: Dictionary = places.get(String(g.get("to", "")), {})
			if h2 == "":
				return "hands_empty"
			if info.is_empty() or info.get("kind", "") != "receptacle":
				return "not_a_place"
			if not bool(info.get("accepts", true)):
				return "does_not_accept"
			if n < 1 or n > int(items.get_stack(h2).copies):
				return "bad_count"
			if not (info.get("tags", []) as Array).has("shredder") and items.copies_at(String(g.to)) + n > int(info.get("capacity", 99)):
				return "full"
		"queue_print":
			if not docs.exists(String(g.get("doc", "")), str(g.get("version", ""))):
				return "no_such_document"
			if not docs.available(String(g.doc), str(g.version), ws.t()):
				return "version_not_available"
		"print":
			var pinfo: Dictionary = places.get(String(g.get("printer", "")), {})
			if pinfo.get("kind", "") != "printer":
				return "not_a_printer"
			if String(printing.pstate(String(g.printer)).state) != "ready":
				return "printer_error"
			if not printing.queued(String(g.get("doc", "")), str(g.get("version", ""))):
				return "not_in_queue"
			if not printing.busy(String(g.printer)).is_empty():
				return "printer_busy"
			if int(g.get("copies", 0)) < 1 or int(g.copies) > 50:
				return "bad_count"
		"submit":
			if String((ws.d.tasks.get(String(g.get("task", "")), {}) as Dictionary).get("status", "")) != "active":
				return "no_active_task"
		"sit":
			if String(ws.d.player.seat) != "":
				return "already_seated"
		"stand":
			if String(ws.d.player.seat) == "":
				return "not_seated"
		"read_mail":
			if not ws.d.mail.has(String(g.get("mail", ""))):
				return "no_such_mail"
		"take_item":
			if not (ws.d.drawer as Array).has(String(g.get("item", ""))):
				return "nothing_there"
		"inspect":
			if String(g.get("target", "")) == "":
				return "nothing_there"
		"switch":
			if String(g.get("room", "")) == "" or String(g.get("key", "")) == "":
				return "nothing_there"
		"send_file":
			if not Content.docs.has(String(g.get("doc", ""))):
				return "no_such_document"
			if docs.resolve(String(g.doc), str(g.get("version", "latest")), ws.t()) == "" or String(g.get("to", "")) == "":
				return "version_not_available"
		"decline_invite":
			if not ws.d.calendar.has(String(g.get("meeting", ""))):
				return "no_such_meeting"
		"punch_out", "leave":                          # H2: the exit checklist answers (an attempt is counted either way)
			_exit_res = exit.attempt(String(a.verb))
			if not bool(_exit_res.ok) and not (a.verb == "leave" and bool(_exit_turn_back(String(_exit_res.req)))):
				return "exit"
		"service":                                     # T3: a printer repaired by the manual's steps, in order
			if (places.get(String(g.get("printer", "")), {}) as Dictionary).get("kind", "") != "printer":
				return "not_a_printer"
			return printing.service_refusal(String(g.printer), String(g.get("step", "")))
		"print_test":
			if (places.get(String(g.get("printer", "")), {}) as Dictionary).get("kind", "") != "printer":
				return "not_a_printer"
			if String(printing.pstate(String(g.printer)).state) != "ready":
				return "printer_error"
			if not printing.busy(String(g.printer)).is_empty():
				return "printer_busy"
		"answer_call":
			if calls.ringing() == "":
				return "no_call"
		"answer":                                      # H8: a reply in a meeting you are playing
			if encounters.running() == "":
				return "no_meeting"
		"file_statement":                              # H7: the exit statement (its scene files it, once)
			if ws.flag("stm.filed"):
				return "already_filed"
		"sign":                                        # H3: your signature, drawn once (the timesheet)
			if not bool((Content.docs.get(String(g.get("doc", "")), {}) as Dictionary).get("signature", false)):
				return "not_signable"
			if (ws.d.get("signed", {}) as Dictionary).has(String(g.doc)):
				return "already_signed"
			if (ws.d.get("signature", []) as Array).is_empty() and Signature.normalize(g.get("strokes", [])).is_empty():
				return "no_signature"
		"stamp":                                       # T3: initials in the procedure's order
			var hs := items.held()
			if hs == "":
				return "hands_empty"
			var order: Array = (Content.docs.get(String(items.get_stack(hs).doc), {}) as Dictionary).get("stamps", [])
			var office := String(g.get("office", ""))
			if not order.has(office):
				return "not_stampable"
			var have: Array = (items.get_stack(hs).content as Dictionary).get("stamps", []).map(func(x: Dictionary) -> String: return String(x.office))
			if have.has(office):
				return "already_stamped"
			for prev: String in order.slice(0, order.find(office)):
				if not have.has(prev):
					return "stamp_order"
		"request_departure":
			if ws.flag("exit.requested"):
				return "already_requested"
		"call_lift", "ride":
			var info: Dictionary = places.get(String(g.get("lift", "")), {})
			if info.get("kind", "") != "lift":
				return "not_a_lift"
			if bool(lift(String(g.lift)).out_of_service):
				return "out_of_service"
			if a.verb == "ride":
				var to := int(g.get("to", 0))
				if not (info.get("lobbies", {}) as Dictionary).has(str(to)):
					return "no_such_floor"
				if to == int(lift(String(g.lift)).floor):
					return "already_there"
	return ""


func _exit_turn_back(req_id: String) -> bool:
	for r: Dictionary in exit.requirements():
		if String(r.id) == req_id:
			return bool(r.get("turn_back", false))
	return false


## Step 4: the state change an action itself makes. Verbs without one only matter to policies, tasks and events.
func _apply_action(a: Dictionary) -> void:
	var g: Dictionary = a.args
	match a.verb:
		"enter":
			ws.d.player.room = String(g.get("room", ""))
			encounters.on_enter(String(g.get("room", "")))  # H8: leaving a meeting you are playing
			if ws.flag("enc.coat_pile") and not ws.flag("enc.coat_gone") and String(g.get("room", "")) != "room.kitchenette":
				ws.set_flag("enc.coat_gone")               # H5: you left the room after the Coat Pile: the chair is empty, your coat on it
				effects.notes.append({"kind": "state", "path": "flag.enc.coat_gone"})
		"make_coffee":                                     # H5: the Kitchenette machine (the brew's click)
			ws.inc("coffee_made")
			_work("Made a coffee")
			if horror.enabled and ws.t() >= Content.time("01:30") and not ws.flag("enc.coat_pile") and String(ws.d.player.room) == "room.kitchenette":
				ws.set_flag("enc.coat_pile", ws.t())         # the Coat Pile: once, the moment the brew clicks
				_log({"kind": "encounter", "t": ws.t(), "id": "coat_pile"})
				effects.notes.append({"kind": "cue", "cue": "encounter", "id": "coat_pile"})
		"move":
			ws.d.player.speed_class = String(g.get("speed_class", "walk"))
		"take":
			var top: Dictionary = items.at_place(String(g.from)).back()
			var n := int(top.copies)
			items.move(String(top.id), n, {"kind": "held"})
			_work("Took %d × %s v%s from %s%s" % [n, docs.title(top.doc), top.version, _label(String(g.from)), _ref(top.job_ref)])
			effects.notes.append({"kind": "items"})
		"place":
			var st := items.get_stack(items.held())
			var info: Dictionary = places[String(g.to)]
			var shred := (info.get("tags", []) as Array).has("shredder")
			items.move(String(st.id), int(g.n), {"kind": "shredded"} if shred else {"kind": "place", "id": String(g.to)})
			_work("%s %d × %s v%s %s %s%s" % ["Shredded" if shred else "Placed", int(g.n), docs.title(st.doc), st.version,
				"in" if not shred else "using", _label(String(g.to)), _ref(st.job_ref)])
			effects.notes.append({"kind": "items"})
		"queue_print":
			printing.queue(String(g.doc), str(g.version))
			_work("Sent %s v%s to the print queue" % [docs.title(String(g.doc)), str(g.version)])
			effects.notes.append({"kind": "items"})
		"print":
			var j := printing.release(String(g.printer), places[String(g.printer)], String(g.doc), str(g.version), int(g.copies), String(g.get("job_ref", "")))
			_work("Released %d × %s v%s on %s%s" % [int(j.copies), docs.title(j.doc), j.version, _label(j.printer), _ref(j.job_ref)])
			replay.note_print(j)
			effects.notes.append({"kind": "items"})
		"read":
			ws.d.read[String(g.get("notice", ""))] = ws.t()
		"sit":
			ws.d.player.seat = String(g.seat)
			if ws.flag("end.begun") and not ws.flag("end.path") and String(g.seat) == String(Content.narrative.get("assigned_seat", "")):
				_end("sit")                                # H9: you sat down at your desk
			encounters.on_sit(String(g.seat))              # H8: a meeting's seat starts its play
			if String(g.seat) == String(Content.narrative.get("assigned_seat", "")) and int(ws.d.desk.left_t) >= 0:
				ws.d.desk.returns = int(ws.d.desk.returns) + 1
				ws.inc("desk_returns")
		"stand":
			if String(ws.d.player.seat) == String(Content.narrative.get("assigned_seat", "")):
				ws.d.desk.left_t = ws.t()
			ws.d.player.seat = ""
		"read_mail":
			mail.mark_read(String(g.mail))
			for tid: String in ws.d.tasks:                  # T1: an assignment is NEW until the mail it came in is opened
				if String(ws.d.tasks[tid].get("source_mail", "")) == String(g.mail):
					ws.d.tasks[tid]["opened"] = true
		"pin":
			effects.apply([{"type": "pin", "kind": String(g.kind), "id": String(g.id)}], {"source": "player"})
		"unpin":
			(ws.d.pins as Array).erase({"kind": String(g.kind), "id": String(g.id)})
		"accept_invite":
			calendar.accept(String(g.meeting))
		"decline_invite":
			calendar.decline(String(g.meeting))
			_work("Declined %s" % String(calendar.block(String(g.meeting)).get("title", g.meeting)))
		"switch":                                          # T1: a switch in the world (room lights, a projector)
			ws.room(String(g.room))[String(g.key)] = bool(g.get("on", true))
			effects.notes.append({"kind": "state", "path": "%s.%s" % [g.room, g.key]})
			_work("Switched %s %s in %s" % [String(g.key), "on" if bool(g.get("on", true)) else "off", _label(String(g.room))])
		"inspect":
			ws.d.inspected[String(g.target)] = ws.t()
			_work("Checked %s" % _label(String(g.target)))
		"send_file":
			var ver := docs.resolve(String(g.doc), str(g.get("version", "latest")), ws.t())
			(ws.d.sent as Array).append({"t": ws.t(), "doc": String(g.doc), "version": ver, "to": String(g.to)})
			_work("Sent %s v%s to %s" % [docs.title(String(g.doc)), ver, _label(String(g.to))])
		"photograph":
			var ph := {"id": "photo.%d" % (ws.d.photos.size() + 1), "t": ws.t(), "notice": String(g.get("notice", "")),
				"policy": String(g.get("policy", "")), "text": String(g.get("text", ""))}
			var pdef: Dictionary = Content.policies.get(ph.policy, {})
			ph["ref"] = String(pdef.get("ref", "")) if bool(pdef.get("verified", true)) else ""
			(ws.d.photos as Array).append(ph)
			_work("Photographed %s" % ph.notice)
		"take_item":
			(ws.d.drawer as Array).erase(String(g.item))
			(ws.d.player.pockets as Array).append(String(g.item))
		"drink":
			ws.inc("coffee")
		"service":
			printing.service(String(g.printer), String(g.step))
			effects.notes.append({"kind": "state", "path": "printer.%s" % g.printer})
			_work("%s: %s" % [_label(String(g.printer)), {"open_cover": "opened cover A", "clear_jam": "pulled out the jammed sheet",
				"close_cover": "closed cover A", "reset": "pressed RESET — READY"}.get(String(g.step), String(g.step))])
		"print_test":
			printing.print_test(String(g.printer), places[String(g.printer)])
			_work("Printing a test page on %s" % _label(String(g.printer)))
		"file_statement":
			ws.d["statement"] = String(g.get("text", ""))
			ws.set_flag("stm.filed")
			ws.set_flag("stm.no_predict")                  # suggestions never come back
			ws.set_flag("stm.done")
			g.erase("text")                                # kept once in the state, not in the log
			effects.notes.append({"kind": "state", "path": "flag.stm.filed"})
			_work("Exit statement filed (in your name)")
		"sign":
			if (ws.d.get("signature", []) as Array).is_empty():
				ws.d["signature"] = Signature.normalize(g.get("strokes", []))
			if not ws.d.has("signed"):
				ws.d["signed"] = {}
			ws.d.signed[String(g.doc)] = ws.t()
			g.erase("strokes")                             # kept once in the state, not in every log line
			_work("Signed %s" % docs.title(String(g.doc)))
		"answer":
			encounters.answer(encounters.running(), String(g.get("option", "")))
		"answer_call":
			var cid := calls.ringing()
			g["call"] = cid
			calls.answer(cid)
			_work("Answered the desk phone (%s)" % String((Content.calls.get(cid, {}) as Dictionary).get("from", "")))
		"stamp":
			var sk := items.get_stack(items.held())
			var stamps: Array = (sk.content as Dictionary).get("stamps", [])
			stamps.append({"office": String(g.office), "t": ws.t()})
			sk.content["stamps"] = stamps
			ws.set_flag("stamp.%s.%s" % [String(sk.doc).trim_prefix("doc."), String(g.office)])
			effects.notes.append({"kind": "items"})
			_work("Initialled by %s (duty stamp)" % String(g.get("office_name", g.office)))
		"request_departure":                               # H2: lodged at Security; the supervisor's reply comes later
			ws.set_flag("exit.requested")
			ws.set_flag("exit.requested_t", ws.t())
			var reply_at := ws.t() + int(Content.exit_cfg.get("reply_minutes", 10)) * 60
			if clock.stall_at >= 0:                        # tuning #1: the reply always lands before the clocks stop (04:44)
				reply_at = maxi(ws.t(), mini(reply_at, clock.stall_at - 60))
			scheduler.add(reply_at, "ev.exit_reply", "t")
			_work("Lodged an early departure request with Security")
			notify("progress", "DEPARTURE REQUEST", "Lodged with Security at %s. Your supervisor usually replies within %d minutes." % [ShiftTime.format(ws.t()), int(Content.exit_cfg.get("reply_minutes", 10))])
		"punch_out":
			ws.set_flag("exit.punched")
			ws.set_flag("exit.punched_t", ws.t())
			_work("Clocked out at %s" % ShiftTime.format(ws.t()))
		"leave":                                           # the door: turned back; or (H9) the ending
			if ws.flag("end.begun"):
				if not ws.flag("end.path"):
					ws.inc("end.pushes")                   # H9: you keep pushing the door
					if ws.counter("end.pushes") >= Ending.PUSHES:
						_end("door")
					else:
						effects.apply([{"type": "sequence", "sequence": "seq.ending_turn"}, {"type": "announce", "text": "Good evening. Your shift begins in a moment."}], {"source": "ending"})
			elif bool(_exit_res.ok) or (String(_exit_res.get("req", "")) == "req.processing" and ws.t() >= Content.time(Ending.FROM)):
				ws.set_flag("exit.cleared")                # every requirement you can meet is met
				_begin_end()
			else:
				ws.inc("exit.turned")
				effects.apply([{"type": "sequence", "sequence": "seq.revolving_turn"}, {"type": "announce", "text": String(_exit_res.text)}], {"source": "exit"})
		"call_lift":
			lift(String(g.lift)).called = int(g.get("floor", 1))
		"ride":
			var lr := lift(String(g.lift))
			lr.floor = int(g.to)                       # registered at the press; the car's travel animates it
			lr.rides = int(lr.rides) + 1
			replay.note_ride(String(g.lift), int(g.to))
			_work("Took %s to Floor %d" % [_label(String(g.lift)), int(g.to)])
		"submit":
			var vals: Dictionary = g.duplicate()
			vals.erase("task")
			_work("Reported %s as done" % String((Content.tasks.get(String(g.task), {}) as Dictionary).get("ref", g.task)))
			tasks.submit(String(g.task), vals)


## Scene nodes register their static facts here (Room, Receptacle, Printer). Not saved; rebuilt by the scene.
## The Policy Register's answer for a reference (desk and phone in Phase 5; the console's `verify` now).
func lookup_ref(ref: String) -> Dictionary:
	return policies.lookup(ref) if policies else {"found": false, "ref": ref}


func register_place(id: String, info: Dictionary) -> void:
	places[id] = info


## Progressive apps (design_refinement 5.7): IT installs the Policy Viewer with the first policy mail and Assignments with
## the first assignment mail. The Calendar arrives with the first invite (see the calendar notes).
func _auto_install(mail_id: String) -> void:
	var cat := String((Content.mail.get(mail_id, {}) as Dictionary).get("category", ""))
	var app := "policies" if cat == "policy" else ("assignments" if mail.task_of(mail_id) != "" else "")
	if app != "" and not (ws.d.apps as Array).has(app):
		(ws.d.apps as Array).append(app)
		app_installed.emit(app)


func _label(id: String) -> String:
	return String((places.get(id, {}) as Dictionary).get("label", id))


static func _ref(job_ref: String) -> String:
	return " (%s)" % job_ref if job_ref != "" else ""


## The factual work log: what the employee did, never whether it was right (PLAN 3.2).
func _work(text: String) -> void:
	(ws.d.ledgers.work_log as Array).append({"t": ws.t(), "severity": 0, "text": text, "source": "action"})


## Apply effects directly (dev console, tests, later: meeting outcomes).
func apply_effects(list: Array, source := "direct") -> void:
	effects.apply(list, {"source": source})
	tasks.reevaluate()
	events.check_when()
	_flush_notes()


# ------------------------------------------------------------------------------------------------------------ facts

## The single fact resolver behind every condition (PLAN 2.8). Paths:
##   time · beat · stalled · flag.<name> · counter.<name> · fired.<event id> · player.<key> (player.employee_id from content)
##   narrative.<key> · held (stack id) · held.<key> (doc, version, copies, job_ref) · <entity id>.<key>, where an entity id is
##   "<prefix>.<name>" (room.conf_204.occupied, mail.x.read, task.ops_1215.outcome)
func fact(path: String) -> Variant:
	if ws == null:
		return null
	var seg := path.split(".")
	match seg[0]:
		"time":
			return ws.t()
		"beat":
			return int(ws.d.beat)
		"stalled":
			return bool(ws.d.stalled)
		"flag":
			return ws.flag(path.substr(5))
		"counter":
			return ws.counter(path.substr(8))
		"fired":
			return int(ws.d.fired.get(path.substr(6), 0))
		"player":
			if seg.size() > 1 and seg[1] == "employee_id":
				return Content.employee_id()
			if seg.size() > 1 and seg[1] == "idle_s":                # H4: how long since you last touched anything (presentation)
				return idle_s
			if seg.size() > 1 and seg[1] == "floor":                 # derived: the floor of the room you are in
				return int((places.get(String(ws.d.player.room), {}) as Dictionary).get("floor", 1))
			return ws.d.player.get(seg[1], null) if seg.size() > 1 else null
		"narrative":
			return ws.d.narrative.get(seg[1], null) if seg.size() > 1 else null
		"room":
			if seg.size() > 2 and seg[seg.size() - 1] == "floor":      # static: from the scene (places)
				return int((places.get(".".join(seg.slice(0, seg.size() - 1)), {}) as Dictionary).get("floor", 1))
			return _entity(ws.d.rooms, seg)
		"lift":
			return _entity(ws.d.get("lifts", {}), seg)
		"place":                                           # T1: paper at a receptacle (place.<id>.copies, any document)
			if seg.size() > 2 and seg[seg.size() - 1] == "copies":
				return items.copies_at(".".join(seg.slice(1, seg.size() - 1)))
			return null
		"mail":
			return _entity(ws.d.mail, seg)
		"task":
			return _entity(ws.d.tasks, seg)
		"mtg":
			return _entity(ws.d.calendar, seg)
		"pol", "note":
			if seg.size() < 3:
				return null
			var pid := seg[0] + "." + seg[1]
			if seg[2] == "state":
				return policies.state_at(pid, ws.t())
			return policies.provenance(pid).get(seg[2], null)
		"exit":
			return exit.fact(seg[1]) if seg.size() > 1 else null
		"replay":
			return replay.fact(seg[1], desk_room()) if seg.size() > 1 else null
		"printer":                                         # T3: printer.<id>.state|code|cover|jam|tested
			if seg.size() < 3:
				return null
			return printing.pstate(seg[1] + "." + seg[2] if seg.size() > 3 else seg[1]).get(seg[seg.size() - 1], null)
		"desk":                                            # H4: desk.edits (count) · desk.edit.<name> (has it happened)
			if seg.size() == 2 and seg[1] == "edits":
				return desk_changes.edits().size()
			if seg.size() == 3 and seg[1] == "edit":
				return desk_changes.has(seg[2])
			return null
		"shift":                                           # T3 (the handover): the night as the records stand
			if seg.size() < 2:
				return null
			return _shift_fact(seg[1])
		"held":
			var h := items.held()
			if h == "":
				return null
			if seg.size() < 2:
				return h
			return items.get_stack(h).get(seg[1], null)
	return null


func _entity(table: Dictionary, seg: PackedStringArray) -> Variant:
	if seg.size() < 3:
		return null
	var rec: Variant = table.get(seg[0] + "." + seg[1], null)
	if not (rec is Dictionary):
		return null
	return (rec as Dictionary).get(".".join(seg.slice(2)), null)


# ------------------------------------------------------------------------------------------------------------ waiting

## Gate fix (part 1 had nothing to do between the tutorial and 00:12): the next scheduled mail's time (-1 = none).
func next_mail_at() -> int:
	var best := -1
	for e: Dictionary in ws.d.scheduler:
		if String(e.get("id", "")).begins_with("mail:") and String(e.get("on", "t")) == "t" and int(e.at) > ws.t():
			best = int(e.at) if best < 0 else mini(best, int(e.at))
	return best


## Nothing assigned and nothing in progress: you may wait at the desk until the next mail (time passes; logged).
func can_wait() -> bool:
	return active and next_mail_at() > 0 and not ws.d.tasks.values().any(func(t: Dictionary) -> bool: return String(t.status) in ["active", "pending"])


func wait_for_mail() -> void:
	if not can_wait():
		return
	_work("Waited at the desk")
	advance_game(next_mail_at() - ws.t())


# ------------------------------------------------------------------------------------------------------------ lifts

## A lift's state (created on first use): {floor, rides, called, out_of_service, anomalies: [ids already seen]}.
func lift(id: String) -> Dictionary:
	if not ws.d.has("lifts"):
		ws.d["lifts"] = {}
	if not (ws.d.lifts as Dictionary).has(id):
		ws.d.lifts[id] = {"floor": 1, "rides": 0, "called": 0, "out_of_service": false, "anomalies": []}
	return ws.d.lifts[id]


## The lift moved without a ride (answering a call): the world state follows the car.
func lift_arrived(id: String, floor_no: int) -> void:
	lift(id).floor = floor_no


## The anomaly this ride shows, if any (content/lifts.json): each at most once a shift, only when its condition holds and
## from its ride number on, at most one per ride. Deterministic (the shift seed). Logged in the trace, nothing else.
func lift_anomaly(id: String, phase := "ride") -> Dictionary:
	var lr := lift(id)
	for an: Dictionary in Content.lifts.get("anomalies", []):
		if String(an.get("phase", "ride")) != phase:     # T3: "board" anomalies happen as you step in (the overload)
			continue
		if (lr.anomalies as Array).has(String(an.id)) or int(lr.rides) < int(an.get("ride_min", 1)):
			continue
		if not (an.get("lifts", []) as Array).is_empty() and not (an.lifts as Array).has(id):
			continue
		if an.get("when", null) != null and not Conditions.eval(an.when, fact):
			continue
		var roll := float(hash("%d|%s|%d" % [int(ws.d.seed), String(an.id), int(lr.rides)]) % 1000) / 1000.0
		if roll >= float(an.get("chance", 1.0)):
			continue
		(lr.anomalies as Array).append(String(an.id))
		_log({"kind": "anomaly", "t": ws.t(), "lift": id, "anomaly": String(an.id)})
		return an
	return {}


# ------------------------------------------------------------------------------------------------------------ save

## Checkpoint saves only (design decision D13). Phase 8 adds: never during a meeting or an inspection.
func safe_to_save() -> bool:
	return active and ws != null and (encounters == null or encounters.running() == "")    # H8: never mid-meeting (D13)


## Presentation -> state, right before a save (the player's body is the only thing the scene owns).
func note_player(pos: Vector3, yaw: float, pitch: float) -> void:
	if ws:
		ws.d.player.pos = [pos.x, pos.y, pos.z]
		ws.d.player.yaw = yaw
		ws.d.player.pitch = pitch


func save(path := "") -> bool:
	if not safe_to_save():
		return false
	var ok := SaveIO.save(ws.to_dict(), path if path != "" else save_path)
	_log({"kind": "save", "t": ws.t(), "ok": ok})
	return ok


func load_from(path := "") -> bool:
	var r := SaveIO.load_file(path if path != "" else save_path, WorldState.VERSION)
	if not r.ok or (r.data as Dictionary).is_empty():
		error_logged.emit("load failed: %s" % (r.error if r.error != "" else "no save"))
		return false
	restore(r.data)
	return true


func restore(data: Dictionary) -> void:
	_build(WorldState.from_dict(data))
	active = true
	_log({"kind": "restore", "t": ws.t()})
	state_restored.emit()


# ------------------------------------------------------------------------------------------------------------ trace

## H1: the presentation says what the player is busy with; the HorrorDirector never fires over it.
## H5 encounter, the Printer Strip (once, armed by ev.strip_arm at 01:50, until 04:00): the next job of yours that finishes while
## you are in the printer's room comes out with a long warm sheet: camera frames of your own walk to it (your breadcrumbs,
## with their times), the last one taken from inside the output slot, of your face, now. Real paper that counts for nothing.
func _printer_strip(job: Dictionary) -> void:
	if not ws.flag("enc.strip_armed") or ws.flag("enc.strip") or bool(job.get("test", false)) or ws.t() >= Content.time("04:00"):
		return
	var room := String((places.get(String(job.printer), {}) as Dictionary).get("room", ""))
	if room == "" or String(ws.d.player.room) != room:
		return
	var track: Array = replay.st().track
	var mine := track.filter(func(p: Array) -> bool: return int(p[0]) >= ws.t() - 1200)
	if mine.size() < 3:
		mine = track.slice(maxi(0, track.size() - 8))
	var frames := []
	var step := maxi(1, int(ceil(float(mine.size()) / 7.0)))
	var n := 0
	for i in range(0, mine.size(), step):
		var pt: Array = mine[i]
		n += 1
		frames.append({"n": n, "title": "Frame %d · %s" % [n, ShiftTime.format_12h(int(pt[0]))],
			"body": "%s, from above and behind.\nSomeone walking, head down. Grey jacket. %s" % [_label(String(pt[5])), "Carrying paper." if i % 2 == 0 else "Hands empty."]})
	n += 1
	frames.append({"n": n, "title": "Frame %d · %s" % [n, ShiftTime.format_12h(ws.t())],
		"body": "%s, from inside the output slot, looking out.\nA face, very close, bent over the paper. Reading this." % _label(room)})
	var content := docs.content_of("doc.print_strip", "1", {"job_ref": ""})
	content["text"] = frames
	content["strip"] = true
	content["fields"]["pages"] = frames.size()
	items.create("doc.print_strip", "1", 1, "", content, {"kind": "place", "id": String(job.output)})
	if ws.d.items.has(String(job.get("stack", ""))):        # your copies stay on TOP (you take yours; the strip is under them)
		ws.d.items[String(job.stack)].seq = items._next_seq()
	ws.set_flag("enc.strip")
	ws.set_flag("enc.strip_armed", false)
	_log({"kind": "encounter", "t": ws.t(), "id": "printer_strip"})


## H9: the door turns you back for good. Night air, the lobby again, a fresh card (IN · 23:00), the PA, the building dark but
## the way to your desk, your coat on your chair.
func _begin_end() -> void:
	ws.set_flag("end.begun", ws.t())
	_log({"kind": "ending", "t": ws.t(), "what": "begun"})
	for rid: String in places:
		if String((places[rid] as Dictionary).get("kind", "")) == "room" and not Ending.LIT.has(rid):
			ws.room(rid)["lights"] = false
			effects.notes.append({"kind": "state", "path": "%s.lights" % rid})
	effects.notes.append({"kind": "state", "path": "flag.end.begun"})
	effects.apply([{"type": "sequence", "sequence": "seq.ending_turn"}, {"type": "announce", "text": "Good evening. Your shift begins in a moment."}], {"source": "ending"})


## H9: the last choice. sit (your desk) or door (you kept pushing). The game ends on a card (EndingView); what it says
## depends on what you read (Ending.text). On the door path the clock prints your card: PRESENT · 04:47.
func _end(path: String) -> void:
	ws.set_flag("end.path", path)
	if path == "door" and items.held() == "":
		items.create("doc.attendance_0447", "1", 1, "", docs.content_of("doc.attendance_0447", "1"), {"kind": "held"})
		effects.notes.append({"kind": "items"})
	ws.d["ending"] = {"path": path, "t": ws.t(), "text": Ending.text(path, ws.d.get("reads", {}))}
	_log({"kind": "ending", "t": ws.t(), "what": path})
	effects.notes.append({"kind": "cue", "cue": "ending", "path": path})


## H9: the reader saw a document's pages (past its cover): the ending knows what you read.
func note_read(doc: String) -> void:
	if ws == null or doc == "":
		return
	if not ws.d.has("reads"):
		ws.d["reads"] = {}
	ws.d.reads[doc] = ws.t()


## H5 (Lights Out prototype): caught. Black; you wake at your desk a quarter of an hour later; what you carried is in your
## desk tray (not lost); the night records it. A sequence covers it (control always comes back).
func lights_out_capture() -> void:
	if ws == null:
		return
	var held := items.held()
	if held != "":
		items.move(held, int(items.get_stack(held).copies), {"kind": "place", "id": "rcpt.desk_tray"})
		effects.notes.append({"kind": "items"})
	ws.inc("lights_out_caught")
	_log({"kind": "encounter", "t": ws.t(), "id": "lights_out_caught"})
	effects.apply([{"type": "sequence", "sequence": "seq.lights_out_caught"}, {"type": "record", "ledger": "performance", "severity": 0,
		"text": "Found asleep at your desk after the Floor 2 energy-saving period."}], {"source": "lights_out"})
	clock.time_skip(900)
	_flush_notes()


## H5: an encounter was seen (the strip read to its last frame, ...): a flag, for the record (never a requirement).
func encounter_seen(id: String) -> void:
	if ws:
		ws.set_flag("enc.%s_seen" % id)


## H4: may a microsleep take `secs` off the clock now? Not if any deadline, audit or meeting falls within the next ten
## minutes (or the jump), and never across the stall. A lost minute must never cost a task.
func safe_to_lose(secs: int) -> bool:
	var horizon := ws.t() + secs + DeskChanges.SAFE_WINDOW
	for id: String in ws.d.tasks:
		var inst: Dictionary = ws.d.tasks[id]
		if not (String(inst.status) in ["active", "pending"]):
			continue
		var d := tasks.def_of(id)
		for k in ["deadline", "audit_at"]:
			if d.has(k) and Content.time(String(d[k])) <= horizon:
				return false
	for mid: String in ws.d.calendar:
		if String(ws.d.calendar[mid].state) == "scheduled" and Content.time(String(calendar.block(mid).get("start", "23:59"))) <= horizon:
			return false
	if Content.time(String(Content.clock.get("stall_at", "04:44"))) <= horizon:
		return false
	return true


## T3: what the handover form is checked against. completed = assignments settled as completed (on time or late);
## open = active assignments other than the handover itself; records = compliance records issued tonight.
func _shift_fact(key: String) -> Variant:
	match key:
		"completed":
			var n := 0
			for id: String in ws.d.tasks:
				var inst: Dictionary = ws.d.tasks[id]
				if String(inst.status) == "settled" and String(inst.outcome) in ["complete", "late"]:
					n += 1
			return n
		"open":
			var n := 0
			for id: String in ws.d.tasks:
				if String(ws.d.tasks[id].status) in ["active", "pending"] and not bool(tasks.def_of(id).get("handover", false)):
					n += 1
			return n
		"records":
			return (ws.d.compliance_notices as Array).size()
		"copies_204":                                      # H8: what you actually delivered to Room 204 (tray + table)
			return items.copies_at("rcpt.tray_204_ext") + items.copies_at("rcpt.table_204")
	return null


## R1: the room of the player's own desk (narrative.desk_room; the desk pod by default).
func desk_room() -> String:
	return String(Content.narrative.get("desk_room", "room.desk_pod"))


## R1: a room's lights flicker for a moment (the dark covers the Replay leaving). Atmosphere only.
func horror_cover(room: String) -> void:
	if ws == null:
		return
	effects.apply([{"type": "light_fx", "room": room, "fx": "flicker", "secs": 3}], {"source": "replay"})
	_flush_notes()


## R1: the presentation reports how a Replay sighting ended (seen = the player looked at it).
func replay_report(stage: String, seen: bool, ref := "") -> void:
	if ws:
		replay.report(stage, seen, ref)


func set_busy(key: String, on: bool) -> void:
	if on:
		busy[key] = true
	else:
		busy.erase(key)


func busy_reasons() -> Array:
	var out := busy.keys()
	out.sort()
	return out


func sequence_started(id: String, max_secs: float) -> void:
	if ws:
		ws.d.horror.sequence = id
		ws.d.horror.seq_until = int(ws.d.beat) + int(max_secs) + HorrorDirector.SEQUENCE_GRACE


func sequence_ended(_id: String) -> void:
	if ws:
		ws.d.horror.sequence = ""


func _log(entry: Dictionary) -> void:
	trace.append(entry)
	if trace.size() > TRACE_KEEP:
		trace.pop_front()
	trace_hash = ("%d|%s" % [trace_hash, JSON.stringify(SaveIO.normalize(entry), "", true)]).hash()


func _flush_notes() -> void:
	var notes := effects.notes.duplicate()
	effects.notes.clear()
	for n: Dictionary in notes:
		match n.kind:
			"announce":
				announced.emit(String(n.text))
			"mail":
				mail_received.emit(String(n.mail))
			"state":
				state_changed.emit(String(n.path))
			"error":
				push_warning("SHIFT: " + String(n.text))
				error_logged.emit(String(n.text))
			"items":
				items_changed.emit()
			"compliance":
				# gate fix (play 4): a record, plainly not an assignment
				mail.deliver_generated(COMPLIANCE_SUBJECT, String(n.text) + "\n\nThis is a record for your file. No action is needed; it will appear in your audit.", "Compliance")
				notice_issued.emit(String(n.text))
				notify("record", "Compliance record · no action needed", String(n.text))
			"app":
				app_installed.emit(String(n.app))
			"cue":
				if String(n.cue) == "phone" and not bool((Content.calls.get(String(n.call), {}) as Dictionary).get("quiet", false)):   # T3: routine work information (never a horror cue; H5's quiet calls say nothing)
					var cfrom := String((Content.calls.get(String(n.call), {}) as Dictionary).get("from", ""))
					if String(n.state) == "ringing":
						notify("progress", "DESK PHONE", "Your desk phone is ringing (%s)." % cfrom)
					elif String(n.state) == "voicemail":
						notify("progress", "MISSED CALL", "%s left a voicemail. It is in Mail." % cfrom)
				cue.emit(String(n.cue), n)
	for n: Dictionary in mail.notes.duplicate():
		match n.kind:
			"mail":
				_auto_install(String(n.mail))
				mail_received.emit(String(n.mail))
			"mail_revised":
				mail_revised.emit(String(n.mail))
	mail.notes.clear()
	for n: Dictionary in calendar.notes.duplicate():
		if n.kind == "invite" and not (ws.d.apps as Array).has("calendar"):
			(ws.d.apps as Array).append("calendar")
			app_installed.emit("calendar")
		calendar_note.emit(String(n.kind), String(n.meeting), n)
	calendar.notes.clear()
	for n: Dictionary in policies.notes.duplicate():
		policy_changed.emit(String(n.policy), String(n.state))
		var pd: Dictionary = Content.policies.get(String(n.policy), {})
		if bool(pd.get("verified", true)) and String(n.state) in ["active", "superseded", "revoked", "expired"]:
			var word: String = {"active": "IN FORCE", "superseded": "SUPERSEDED", "revoked": "REVOKED", "expired": "EXPIRED"}[String(n.state)]
			notify("policy", "POLICY UPDATE", "%s · %s: %s" % [String(pd.get("ref", n.policy)), String(pd.get("title", "")), word])
	policies.notes.clear()
	for n: Dictionary in tasks.notes.duplicate():
		task_updated.emit(String(n.task), String(n.what))
		var tdef := tasks.def_of(String(n.task))
		if String(n.what) == "assigned":
			notify("assignment", "NEW ASSIGNMENT", "%s · %s" % [String(tdef.get("ref", n.task)), String(tdef.get("title", ""))], String(n.task))
		elif String(n.what) == "rejected":
			var rej: Dictionary = ws.d.tasks[String(n.task)].get("rejection", {})
			_feedback("%s — CORRECTION REQUIRED: %s" % [String(tdef.get("ref", n.task)), "; ".join(rej.get("lines", []))], "correction", String(n.task))
		if String(n.what) == "settled" and bool(tasks.def_of(String(n.task)).get("review", false)):
			mail.deliver_review(String(n.task))
			_flush_mail_notes()
	tasks.notes.clear()
	_task_feedback()


func _flush_mail_notes() -> void:
	for n: Dictionary in mail.notes.duplicate():
		if n.kind == "mail":
			mail_received.emit(String(n.mail))
	mail.notes.clear()


# ------------------------------------------------------------------------------------------------------------ notifications

const TONE_CATEGORY := {"received": "progress", "met": "progress", "submitted": "progress", "settled_ok": "accepted",
	"settled_bad": "outcome", "wrong": "warning", "not_counted": "warning", "unmet": "warning", "deadline": "deadline",
	"correction": "correction"}


## Record one notice and tell the HUD/desk/phone. Routine work only (never a horror cue).
func notify(category: String, title: String, body: String, task_id := "") -> void:
	if ws == null:
		return
	var e := {"t": ws.t(), "cat": category, "title": title, "body": body, "task": task_id}
	var n: Array = ws.d.get("notifications", [])
	n.append(e)
	while n.size() > NOTE_CAP:
		n.pop_front()
	ws.d["notifications"] = n
	notified.emit(e)


## A work line: shown at once (task_feedback) and kept in the Notification Center.
func _feedback(text: String, tone: String, task_id: String) -> void:
	task_feedback.emit(text, tone, task_id)
	notify(String(TONE_CATEGORY.get(tone, "progress")), String(tasks.def_of(task_id).get("ref", "")) if task_id != "" and ws.d.tasks.has(task_id) else "", text, task_id)


# ------------------------------------------------------------------------------------------------------------ work feedback

var _fb := {}                      ## id -> {code, lines: {key: [have, wrong]}}: what the player was last told about
var _fb_ready := false


func task_status(id: String) -> Dictionary:
	return TaskStatus.of(id, ws, tasks, _label)


## Compare every assignment with the last snapshot and say what the world registered (see the signal). Silent the first
## time after a start or a load (nothing new happened, the state was just restored).
func _task_feedback() -> void:
	if ws == null:
		return
	var now := {}
	for id: String in _sorted_keys(ws.d.tasks):
		var s := task_status(id)
		var lines := {}
		for l: Dictionary in s.lines:
			lines[l.key] = [int(l.have), int(l.wrong)]
		now[id] = {"code": s.code, "lines": lines}
		if not _fb_ready or not _fb.has(id):
			continue
		var prev: Dictionary = _fb[id]
		for l: Dictionary in s.lines:
			var was: Array = (prev.lines as Dictionary).get(l.key, [0, 0])
			if not (l.type in ["print", "deliver", "file", "send"]):
				continue
			var nm := String(l.name).to_upper()
			if int(l.have) > int(was[0]):
				var what := "PRINTED" if l.type == "print" else ("DELIVERY RECEIVED" if l.type == "deliver" else ("RECEIVED BY EMAIL" if l.type == "send" else ("DOCUMENT RECEIVED" if int(l.want) == 1 else "DOCUMENTS RECEIVED")))
				var extra := (" — %d TOO MANY" % (int(l.have) - int(l.want))) if int(l.have) > int(l.want) else ""
				_feedback(("%s: %d/%d%s" % [nm, int(l.have), int(l.want), extra]) if l.type == "print" else ("%s — %s: %d/%d%s" % [nm, what, int(l.have), int(l.want), extra]),
					"wrong" if extra != "" else "received", id)
			elif int(l.have) < int(was[0]):
				_feedback("%s — NOW %d/%d" % [nm, int(l.have), int(l.want)], "unmet", id)
			if int(l.wrong) > int(was[1]):
				_feedback("%s — %d COP%s NOT COUNTED: WRONG VERSION OR JOB REFERENCE" % [nm, int(l.wrong) - int(was[1]), "Y" if int(l.wrong) - int(was[1]) == 1 else "IES"], "wrong", id)
		if String(prev.code) != String(s.code):
			var msg := _status_message(id, s, String(prev.code))
			if msg[0] != "":
				_feedback(msg[0], msg[1], id)
		_deadline_warning(id, s)
	_fb = now
	_fb_ready = true


var _warned := {}                  ## task -> minutes already warned (10, 2): not saved; a load may repeat one warning


## 10 and 2 minutes before an active assignment's deadline, if it is not yet met: say so, and what is still missing.
func _deadline_warning(id: String, s: Dictionary) -> void:
	if not (String(s.code) in ["new", "not_started", "in_progress", "requires_correction"]):
		return
	var left := (Content.time(String(tasks.def_of(id).get("deadline", "00:00"))) - ws.t()) / 60
	for m in [10, 2]:
		if left <= m and left > 0 and not (_warned.get(id, []) as Array).has(m):
			if not _warned.has(id):
				_warned[id] = []
			(_warned[id] as Array).append(m)
			var missing := (s.lines as Array).filter(func(l: Dictionary) -> bool: return not l.ok).map(func(l: Dictionary) -> String: return String(l.text))
			_feedback("%s — %d MINUTES TO THE DEADLINE. STILL NEEDED: %s" % [String(s.ref), left, "; ".join(missing)], "deadline", id)
			return


## [text, tone] for a status change ("" = nothing worth saying).
func _status_message(id: String, s: Dictionary, was: String) -> Array:
	var ref := String(s.ref)
	var d := tasks.def_of(id)
	var inst: Dictionary = ws.d.tasks[id]
	var audit := ShiftTime.format_12h(Content.time(String(d.get("audit_at", d.get("deadline", "00:00")))))
	match String(s.code):
		"requirements_met":
			if String(d.get("settle", "world")) == "desk":
				return ["%s — REQUIREMENTS MET. REPORT IT AT YOUR DESK BEFORE %s." % [ref, audit], "met"]
			return ["%s — REQUIREMENTS MET. AWAITING FINAL AUDIT AT %s." % [ref, audit], "met"]
		"submitted":
			return ["%s — SUBMITTED. AUDIT AT %s." % [ref, audit], "submitted"]
		"in_progress":
			if was in ["requirements_met", "submitted"]:
				return ["%s — REQUIREMENTS NO LONGER MET." % ref, "unmet"]
		"completed":
			return ["%s — ASSIGNMENT COMPLETED." % ref, "settled_ok"]
		"completed_late":
			var dl := Content.time(String(d.deadline))
			var done := int(inst.submitted_t) if String(d.get("settle", "world")) == "desk" else int(inst.all_ok_since)
			return ["%s — COMPLETED LATE (done %s, deadline %s)." % [ref, ShiftTime.format_12h(done), ShiftTime.format_12h(dl)], "settled_bad"]
		"incorrect":
			var bad := (s.lines as Array).filter(func(l: Dictionary) -> bool: return not l.ok).map(func(l: Dictionary) -> String: return String(l.text))
			return ["%s — INCORRECT: %s." % [ref, "; ".join(bad)], "settled_bad"]
		"failed":
			var why := "not reported at the desk" if String(d.get("settle", "world")) == "desk" and int(inst.submitted_t) < 0 else "nothing was done"
			return ["%s — FAILED: %s." % [ref, why], "settled_bad"]
	return ["", ""]
