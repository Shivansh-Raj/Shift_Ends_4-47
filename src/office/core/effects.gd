class_name Effects
extends RefCounted
## The one effect vocabulary of The Shift (docs/office/PLAN.md 2.9): task outcomes, policy violations, scheduled events,
## meeting outcomes and anomaly responses all produce effects, applied HERE, in order, and logged. FIFO: an effect that
## causes more effects (trigger, an event firing) queues them behind the current list, never recursively. A run is capped
## (MAX_PER_RUN) so cyclic content cannot hang the game; the cap is reported as an error in the trace.
## Engine rule: no Node here. Effects change WorldState and return NOTES (announce, error...) that Shift turns into signals.
##
## Phase 2 types (each line: required fields):
##   set_flag {flag, value=true} · inc {counter, n=1} · record {ledger, text, severity=0}
##   schedule {event, at "HH:MM" | after "+HH:MM", on="t"} · trigger {event}
##   room_state {room, key, value} · announce {text} · serve_next {} · time_skip {minutes} · deliver_mail {mail}
## Phase 3 types:
##   assign_task {task} · amend_task {task, patch} · cancel_task {task} · publish_version {doc, version}
##   spawn_stack {doc, version, copies, at, job_ref=""} (a scripted stack at a place: content frozen now) · queue_print {doc, version}
## Phase 4 types:
##   issue_policy {policy} · revoke_policy {policy, by=""} · compliance_notice {text} · dispatch_usher {room, reason}
##   (dispatch_usher is recorded now; the Usher answers it in Phase 10)
## Phase 5 types:
##   deliver_mail {mail} (through the mail service: effects_on_receive run) · revise_mail {mail, subject?, body?} (logged,
##   shown as EDITED) · invite {meeting, accepted_by=""} · pin {kind: task|mail|photo, id}
## Phase 6 types:
##   audit_mail {subject="Shift audit", from="Internal Audit (automated)"}: the generated audit from the ledgers
## H1 types (the horror channel: atmosphere only, never a task or a rule):
##   light_fx {room, fx: "dim"|"flicker", secs} (the room's lights ease, then come back by themselves; the switch is untouched)
##   hum {state: "missing", secs} (the building's hum drops out, then returns) · sequence {sequence} (a scripted moment)
## R1: replay {stage: distant|desk|printer|lift} (a Replay sighting; see ReplayEngine)
## Text fields (record, announce, compliance_notice, dispatch_usher) take {{name}} templates from ctx.vars (task outcomes pass ref, title, outcome,
## objective_failures). Later phases add theirs to TYPES (the validator rejects anything unknown).

const MAX_PER_RUN := 256
const TYPES := {
	"set_flag": ["flag"], "inc": ["counter"], "record": ["ledger", "text"], "schedule": ["event"], "trigger": ["event"],
	"room_state": ["room", "key"], "announce": ["text"], "serve_next": [], "time_skip": ["minutes"], "deliver_mail": ["mail"],
	"assign_task": ["task"], "amend_task": ["task", "patch"], "cancel_task": ["task"], "publish_version": ["doc", "version"],
	"spawn_stack": ["doc", "version", "copies", "at"], "queue_print": ["doc", "version"],
	"issue_policy": ["policy"], "revoke_policy": ["policy"], "compliance_notice": ["text"], "dispatch_usher": ["room", "reason"],
	"revise_mail": ["mail"], "invite": ["meeting"], "pin": ["kind", "id"], "install_app": ["app"],
	"audit_mail": [], "replay": ["stage"], "printer_fault": ["printer", "code"], "desk_edit": ["via"], "lose_time": ["secs"], "light_fx": ["room", "fx", "secs"], "hum": ["state", "secs"], "sequence": ["sequence"],
}

var ws: WorldState
var replay: ReplayEngine           ## R1 (set by Shift)
var desk_changes: DeskChanges      ## H4 (set by Shift)
var clock: Clock
var scheduler: Scheduler
var fire_event: Callable           ## (event_id, ctx) -> void: set by Shift (EventEngine.fire)
var tasks: TaskEngine              ## Phase 3 (set by Shift)
var docs: DocRegistry
var items: Items
var printing: Printing
var policies: PolicyEngine
var mail: MailService
var calendar: Calendar
var trace_fn: Callable             ## (entry: Dictionary) -> void: the trace
var notes: Array[Dictionary] = []  ## for Shift to emit: {kind: "announce"|"error"|"state", ...}
var _queue: Array = []
var _running := false


static func check_shape(e: Variant, where: String) -> PackedStringArray:
	var out := PackedStringArray()
	if not (e is Dictionary) or not (e as Dictionary).has("type"):
		out.append("%s: an effect needs a type" % where)
		return out
	var t := String(e.type)
	if not TYPES.has(t):
		out.append("%s: unknown effect type '%s'" % [where, t])
		return out
	for f: String in TYPES[t]:
		if not (e as Dictionary).has(f):
			out.append("%s: effect %s needs '%s'" % [where, t, f])
	if t == "schedule" and not (e.has("at") or e.has("after")):
		out.append("%s: schedule needs 'at' or 'after'" % where)
	if t == "light_fx" and not (String((e as Dictionary).get("fx", "")) in ["dim", "flicker"]):
		out.append("%s: light_fx fx must be dim or flicker" % where)
	if t == "light_fx" and (int((e as Dictionary).get("secs", 0)) < 1 or int((e as Dictionary).get("secs", 0)) > 60):
		out.append("%s: light_fx secs must be 1..60 (effects come back by themselves)" % where)
	if t == "hum" and (String((e as Dictionary).get("state", "")) != "missing" or int((e as Dictionary).get("secs", 0)) < 1 or int((e as Dictionary).get("secs", 0)) > 60):
		out.append("%s: hum needs state 'missing' and secs 1..60" % where)
	if t == "replay":
		out.append_array(ReplayEngine.check_effect(e as Dictionary, where))
	if t == "desk_edit" and not (String((e as Dictionary).get("via", "")) in ["blink", "away", "call"]):
		out.append("%s: desk_edit via must be blink, away or call" % where)
	if t == "lose_time" and (int((e as Dictionary).get("secs", 0)) < 1 or int((e as Dictionary).get("secs", 0)) > 180):
		out.append("%s: lose_time secs must be 1..180 (a microsleep, not a jump)" % where)
	if t == "printer_fault" and not Printing.FAULTS.has(String((e as Dictionary).get("code", ""))):
		out.append("%s: printer_fault code must be one of %s" % [where, ", ".join(Printing.FAULTS.keys())])
	if t == "amend_task" and not ((e as Dictionary).get("patch", null) is Dictionary):
		out.append("%s: amend_task patch must be an object" % where)
	return out


## Queue effects; if nothing is running, run the queue to the end.
func apply(list: Array, ctx := {}) -> void:
	for e in list:
		_queue.append([e, ctx])
	if _running:
		return
	_running = true
	var n := 0
	while not _queue.is_empty():
		n += 1
		if n > MAX_PER_RUN:
			_error("effect cascade exceeded %d in one run: dropped %d queued effects (content loop?)" % [MAX_PER_RUN, _queue.size()])
			_queue.clear()
			break
		var item: Array = _queue.pop_front()
		_apply_one(item[0], item[1])
	_running = false


func _apply_one(e: Dictionary, ctx: Dictionary) -> void:
	var t := String(e.get("type", ""))
	match t:
		"set_flag":
			ws.set_flag(String(e.flag), e.get("value", true))
		"inc":
			ws.inc(String(e.counter), int(e.get("n", 1)))
		"record":
			var led: Dictionary = ws.d.ledgers
			var name := String(e.ledger)
			if not led.has(name):
				led[name] = []
			(led[name] as Array).append({"t": ws.t(), "severity": int(e.get("severity", 0)), "text": _fill(String(e.text), ctx),
				"source": String(ctx.get("source", ""))})
		"schedule":
			var at := Content.time(String(e.at)) if e.has("at") else Content.time(String(e.after), _now(String(e.get("on", "t"))))
			scheduler.add(at, String(e.event), String(e.get("on", "t")))
		"trigger":
			fire_event.call(String(e.event), ctx)
		"room_state":
			ws.room(String(e.room))[String(e.key)] = e.get("value", null)
		"announce":
			var said := _fill(String(e.text), ctx)
			(ws.d.announcements as Array).append({"t": ws.t(), "text": said})
			notes.append({"kind": "announce", "text": said})
		"serve_next":
			var n := String(ws.d.narrative.now_serving)
			ws.d.narrative.now_serving = "%04d" % (int(n) + 1)
			notes.append({"kind": "state", "path": "narrative.now_serving"})
		"time_skip":
			clock.time_skip(int(e.minutes) * 60)
		"deliver_mail":
			if mail and mail.defs.has(String(e.mail)):
				mail.deliver(String(e.mail))
			else:                                    # a mail with no definition (Phase 2 fixtures): state only
				ws.d.mail[String(e.mail)] = {"received_t": ws.t(), "read": false, "read_t": -1, "revisions": []}
				notes.append({"kind": "mail", "mail": String(e.mail)})
		"revise_mail":
			mail.revise(String(e.mail), e.get("subject", null), e.get("body", null))
		"invite":
			calendar.invite(String(e.meeting), String(e.get("accepted_by", "")), scheduler)
		"install_app":
			if not (ws.d.apps as Array).has(String(e.app)):
				(ws.d.apps as Array).append(String(e.app))
				notes.append({"kind": "app", "app": String(e.app)})
		"pin":
			var pin := {"kind": String(e.kind), "id": String(e.id)}
			if not (ws.d.pins as Array).has(pin):
				(ws.d.pins as Array).append(pin)
		"assign_task":
			tasks.assign(String(e.task))
			var src := String(ctx.get("source", ""))
			if src.begins_with("mail.") and ws.d.tasks.has(String(e.task)):
				ws.d.tasks[String(e.task)]["source_mail"] = src     # T1: NEW until this mail is opened
		"amend_task":
			if not (e.patch is Dictionary):
				_error("amend_task %s: patch must be an object, got %s" % [e.task, str(e.patch)])
				return
			tasks.amend(String(e.task), e.patch)
		"cancel_task":
			tasks.cancel(String(e.task))
		"publish_version":
			docs.publish(String(e.doc), str(e.version))
		"spawn_stack":
			var c := docs.content_of(String(e.doc), str(e.version), {"job_ref": String(e.get("job_ref", ""))})
			items.create(String(e.doc), str(e.version), int(e.copies), String(e.get("job_ref", "")), c, {"kind": "place", "id": String(e.at)})
			notes.append({"kind": "items"})
		"queue_print":
			printing.queue(String(e.doc), str(e.version))
			notes.append({"kind": "items"})
		"issue_policy":
			policies.issue(String(e.policy))
		"revoke_policy":
			policies.revoke(String(e.policy), String(e.get("by", ctx.get("source", ""))))
		"audit_mail":
			if mail:
				mail.deliver_audit(String(e.get("subject", "Shift audit")), String(e.get("from", "Internal Audit (automated)")))
		"compliance_notice":
			(ws.d.compliance_notices as Array).append({"t": ws.t(), "text": _fill(String(e.text), ctx)})
			notes.append({"kind": "compliance", "text": _fill(String(e.text), ctx)})
		"desk_edit":                                       # H4: one small change on your desk (DeskChanges.POOL)
			if desk_changes:
				desk_changes.apply(String(e.via), String(e.get("edit", "")))
		"lose_time":                                       # H4: a microsleep's lost minute (only if nothing is due soon)
			if desk_changes:
				desk_changes.lose(int(e.secs))
		"printer_fault":                                   # T3: a printer stops with an error code (Printing.FAULTS)
			if printing:
				printing.fault(String(e.printer), String(e.code))
				notes.append({"kind": "state", "path": "printer.%s" % e.printer})
		"replay":                                          # R1: a Replay sighting (ReplayEngine decides what of yours it echoes)
			if replay:
				replay.start(String(e.stage), String(ctx.get("source", "")))
		"light_fx":
			var lr: Dictionary = ws.room(String(e.room))
			lr["lightfx"] = String(e.fx)
			lr["lightfx_until"] = int(ws.d.beat) + int(e.secs)
			notes.append({"kind": "state", "path": "%s.lightfx" % e.room})
		"hum":
			var hs: Dictionary = ws.d.horror
			hs["hum"] = String(e.state)
			hs["hum_until"] = int(ws.d.beat) + int(e.secs)
			notes.append({"kind": "state", "path": "horror.hum"})
		"sequence":
			var sdef: Dictionary = Content.sequences.get(String(e.sequence), {})
			var hz: Dictionary = ws.d.horror
			hz["sequence"] = String(e.sequence)
			hz["seq_until"] = int(ws.d.beat) + int(sdef.get("max_secs", 20)) + HorrorDirector.SEQUENCE_GRACE
			notes.append({"kind": "cue", "cue": "sequence", "sequence": String(e.sequence)})
		"dispatch_usher":
			(ws.d.usher_dispatches as Array).append({"t": ws.t(), "room": _fill(String(e.room), ctx), "reason": _fill(String(e.reason), ctx)})
		_:
			_error("unknown effect type '%s'" % t)
			return
	trace_fn.call({"kind": "effect", "t": ws.t(), "effect": e, "source": String(ctx.get("source", ""))})


func _fill(text: String, ctx: Dictionary) -> String:
	var vars: Dictionary = ctx.get("vars", {})
	for k in vars:
		text = text.replace("{{%s}}" % k, str(vars[k]))
	return text


func _now(on: String) -> int:
	return int(ws.d.beat) if on == "beat" else ws.t()


func _error(msg: String) -> void:
	notes.append({"kind": "error", "text": msg})
	trace_fn.call({"kind": "error", "t": ws.t(), "text": msg})
