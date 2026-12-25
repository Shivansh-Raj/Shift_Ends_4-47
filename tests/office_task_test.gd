extends Node
## THE SHIFT, Phase 3 tests: documents, printing and the task engine (docs/office/PLAN.md Phase 3, 8.1; design_refinement
## 5.2-5.4). Run with tools/test.sh office_task. Headless on the real greybox (it registers the places).
## INVARIANTS checked after EVERY action of the whole suite: copy conservation (nothing appears or vanishes) and evidence
## integrity (no stack's frozen content ever changes).
##   OPS-1215 (real content): perfect · under/over · wrong destination · the table inside 204 also counts · wrong version
##   · missing archive copy · late · fixed before the audit · nothing done · version not yet available · shredding
##   · amendment · save/load mid-task and mid-print · determinism · the work log is factual · scene cross-check
##   · printer panel · ACCEPTANCE: a full simulated play in the greybox, read back through the inspector
##   semantics fixtures: settle world / settle_early / desk (submit, reply, not submitted) / world claims / fail_when
##   / prerequisites / two tasks sharing a document / "latest" resolved when checked · validator negatives · refusals

const GREYBOX := "res://scenes/office/greybox/office_greybox.tscn"
const TASKS := "res://tests/fixtures/content_tasks"
const BROKEN := "res://tests/fixtures/content_broken"
const SAVE := "user://shift_tasktest.json"
const HZ := 120

var failed := 0
var results: Array[String] = []
var world: OfficeWorld
var player: OfficePlayer
var conservation_breaks: Array[String] = []
var evidence_breaks: Array[String] = []
var actions_seen := 0
var _seen_content := {}


func check(name: String, ok: bool, detail: Variant = "") -> void:
	results.append(("PASS  " if ok else "FAIL  ") + name + ("  " + str(detail) if str(detail) != "" else ""))
	if not ok:
		failed += 1


func step(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	Game.is_test = true
	InputRouter.sim = true
	Shift.auto_clock = false
	Content.load_all()
	Shift.begin(1, "00:12")
	world = (load(GREYBOX) as PackedScene).instantiate()
	add_child(world)
	player = world.player
	await step(4)
	Shift.action_performed.connect(_invariants)
	Shift.shift_started.connect(func() -> void: _seen_content.clear())
	Shift.state_restored.connect(func() -> void: _seen_content.clear())

	_validator()
	_scene_cross_check()
	_ops_paths()
	_refusals()
	_amendment()
	_saves()
	_determinism_and_log()
	await _printer_panel()
	await _acceptance_play()
	Content.load_all(TASKS)
	_semantics()
	Content.load_all()
	check("INVARIANT: copies conserved after every one of %d actions" % actions_seen, conservation_breaks.is_empty() and actions_seen > 100, str(conservation_breaks.slice(0, 3)))
	check("INVARIANT: no frozen content ever changed (evidence integrity)", evidence_breaks.is_empty(), str(evidence_breaks.slice(0, 3)))
	Shift.end()
	Shift.auto_clock = true
	print("\n=== OFFICE TASK TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


## After every action: conservation, and every stack's content equal to what it was when that stack id was first seen.
func _invariants(a: Dictionary, _v: Dictionary) -> void:
	actions_seen += 1
	var c: Dictionary = Shift.items.check_conservation()
	if not c.ok:
		conservation_breaks.append("%s %s: %s" % [a.verb, a.args, c])
	for id: String in Shift.ws.d.items:
		var j := JSON.stringify(Shift.ws.d.items[id].content, "", true)
		if _seen_content.has(id) and _seen_content[id] != j:
			evidence_breaks.append("%s changed after %s" % [id, a.verb])
		_seen_content[id] = j


func run(script: String) -> Dictionary:
	return ActionScript.run(script, Shift)


func _outcome(id: String) -> String:
	return String(Shift.fact(id + ".outcome"))


func _obj(id: String, oid: String) -> Dictionary:
	return Shift.ws.d.tasks[id].objectives.get(oid, {})


## OPS-1215 from 00:12: assigned, v3 queued and printed under OPS-1215 (copies), then `then` lines.
func ops(copies: int, then: String, version := "3", seed := 1) -> Dictionary:
	return run("begin %d 00:12\neffect assign_task task=task.ops_1215\ndo queue_print doc=doc.q4_report version=%s\ndo print printer=obj.printer_02 doc=doc.q4_report version=%s copies=%d job_ref=OPS-1215\nadvance +2\ndo take from=rcpt.printer_02_out\n%s" % [seed, version, version, copies, then])


# ----------------------------------------------------------------------------------------------------------------------

func _validator() -> void:
	check("real content validates (docs + tasks)", Content.errors.is_empty() and Content.tasks.has("task.ops_1215") and Content.docs.has("doc.q4_report"), str(Content.errors))
	Content.load_all(BROKEN)
	var e := Content.errors
	var has := func(n: String) -> bool: return Array(e).any(func(x: String) -> bool: return x.contains(n))
	check("broken: unknown objective type", has.call("unknown type 'teleport'"))
	check("broken: settle_early on a desk task", has.call("settle_early has no meaning for a desk task"))
	check("broken: unknown document", has.call("unknown document 'doc.nowhere'"))
	check("broken: unknown source", has.call("source must be one of"))
	check("broken: submit in a world task", has.call("submit/reply objectives need settle: desk"))
	check("broken: audit before deadline", has.call("audit_at is before the deadline"))
	check("broken: bad classification and no versions", has.call("classification must be one of") and has.call("needs at least one version"))
	Content.load_all(TASKS)
	check("task fixtures validate", Content.errors.is_empty(), str(Content.errors))
	Content.load_all()


## Every receptacle, room, printer, inspectable object and send destination that real content refers to exists (PLAN 2.6).
func _scene_cross_check() -> void:
	var missing: Array[String] = []
	for tid: String in Content.tasks:
		for o: Dictionary in Content.tasks[tid].get("objectives", []) + Content.tasks[tid].get("optional", []):
			if String(o.get("type", "")) == "inspect":                # T2: inspect targets are scene objects, not places
				if world.node(StringName(String(o.target))) == null:
					missing.append(String(o.target))
			elif o.has("target") and not Shift.places.has(String(o.target)):
				missing.append(String(o.target))
			if String(o.get("type", "")) == "send" and not Shift.places.has(String(o.to)):
				missing.append(String(o.to))
			if o.has("dest"):
				var served := Shift.places.values().any(func(p: Dictionary) -> bool: return p.get("kind", "") == "receptacle" and p.get("serves_room", "") == String(o.dest))
				if not served:
					missing.append("nothing serves " + String(o.dest))
			if o.has("printer") and not Shift.places.has(String(o.printer)):
				missing.append(String(o.printer))
	check("every place real content refers to exists in the greybox", missing.is_empty(), str(missing))
	check("printers registered with their output trays", Shift.places.get("obj.printer_02", {}).get("output", "") == "rcpt.printer_02_out")
	check("both 204 receptacles serve Room 204", Shift.places["rcpt.tray_204_ext"].serves_room == "room.conf_204" and Shift.places["rcpt.table_204"].serves_room == "room.conf_204")


func _ops_paths() -> void:
	var r := ops(5, "do place to=rcpt.tray_204_ext n=4\ndo place to=rcpt.archive_tray_b n=1\nadvance 01:16\nexpect task.ops_1215.outcome == complete")
	check("PERFECT: 5 printed, 4 to 204, 1 to Tray B -> COMPLETE", r.failed == 0, "\n    ".join(r.lines))
	var res: Array = Shift.ws.d.tasks["task.ops_1215"].result
	check("the result reads like an audit", res.has("OK  deliver: 4/4 Q4 Report v3 at Conference Room 204") and res.has("OK  archive: 1/1 Q4 Report v3 at TRAY B"), str(res))
	check("optional 'done by 00:50' is reported, not decisive", res.has("OK  early: done by 00:50 (optional)"), str(res))
	check("complete outcome effect: performance ledger", (Shift.ws.d.ledgers.performance as Array).back().text == "OPS-1215 completed.")
	check("settled at the 01:15 audit, not before (settle: world)", ShiftTime.format(int(Shift.ws.d.tasks["task.ops_1215"].settled_t)) == "01:15")

	ops(3, "do place to=rcpt.tray_204_ext n=2\ndo place to=rcpt.archive_tray_b n=1\nadvance 01:16")
	check("UNDER: 3 printed -> INCORRECT, print 3/5", _outcome("task.ops_1215") == "incorrect" and String(_obj("task.ops_1215", "print").detail).begins_with("3/5"), _obj("task.ops_1215", "print").detail)
	check("its failure text reaches the ledger through {{objective_failures}}", String((Shift.ws.d.ledgers.performance as Array).back().text).begins_with("OPS-1215: 3/5"))
	ops(6, "do place to=rcpt.tray_204_ext n=4\ndo place to=rcpt.archive_tray_b n=1\nadvance 01:16")
	check("OVER: 6 printed -> INCORRECT (exactly five)", _outcome("task.ops_1215") == "incorrect" and String(_obj("task.ops_1215", "print").detail).begins_with("6/5"))
	ops(5, "do place to=rcpt.tray_204_ext n=5\nadvance 01:16")
	check("OVER-DELIVERED: 5 to 204 -> INCORRECT", _outcome("task.ops_1215") == "incorrect" and String(_obj("task.ops_1215", "deliver").detail).begins_with("5/4"))
	ops(5, "do place to=rcpt.desk_tray n=4\ndo place to=rcpt.archive_tray_b n=1\nadvance 01:16")
	check("WRONG DESTINATION: 4 to the desk tray -> INCORRECT, deliver 0/4", _outcome("task.ops_1215") == "incorrect" and String(_obj("task.ops_1215", "deliver").detail).begins_with("0/4"))
	ops(5, "do place to=rcpt.table_204 n=4\ndo place to=rcpt.archive_tray_b n=1\nadvance 01:16")
	check("the table INSIDE 204 also serves 204 (the method is Phase 4's business)", _outcome("task.ops_1215") == "complete")
	run("begin 1 00:12\neffect assign_task task=task.ops_1215\ndo queue_print doc=doc.q4_report version=2\ndo print printer=obj.printer_02 doc=doc.q4_report version=2 copies=5 job_ref=OPS-1215\nadvance +2\ndo take from=rcpt.printer_02_out\ndo place to=rcpt.tray_204_ext n=4\ndo place to=rcpt.archive_tray_b n=1\nadvance 01:16")
	check("WRONG VERSION: v2 -> INCORRECT, all three objectives see it", _outcome("task.ops_1215") == "incorrect"
		and String(_obj("task.ops_1215", "print").detail).contains("+5 wrong") and String(_obj("task.ops_1215", "deliver").detail).contains("+4 wrong"), str(Shift.ws.d.tasks["task.ops_1215"].result))
	ops(5, "do place to=rcpt.tray_204_ext n=4\nadvance 01:16")
	check("MISSING ITEM: the archive copy stays in hand -> INCORRECT, archive 0/1", _outcome("task.ops_1215") == "incorrect" and String(_obj("task.ops_1215", "archive").detail).begins_with("0/1"))
	ops(5, "advance 01:03\ndo place to=rcpt.tray_204_ext n=4\ndo place to=rcpt.archive_tray_b n=1\nadvance 01:16")
	check("MISSED DEADLINE: all right but at 01:03 -> LATE", _outcome("task.ops_1215") == "late" and (Shift.ws.d.ledgers.performance as Array).back().severity == 1)
	ops(5, "do place to=rcpt.tray_204_ext n=5\nadvance 00:40\ndo take from=rcpt.tray_204_ext\ndo place to=rcpt.tray_204_ext n=4\ndo place to=rcpt.archive_tray_b n=1\nadvance 01:16")
	check("a mistake FIXED before the audit counts as done when it was fixed -> COMPLETE", _outcome("task.ops_1215") == "complete")
	run("begin 1 00:12\neffect assign_task task=task.ops_1215\nadvance 01:16")
	check("NOTHING DONE -> FAILED (severity 2, neglected work counted)", _outcome("task.ops_1215") == "failed" and Shift.fact("counter.neglected_work") == 1 and (Shift.ws.d.ledgers.performance as Array).back().severity == 2)
	var early := run("begin 1 00:05\ndo queue_print doc=doc.q4_report version=3")
	check("v3 cannot be queued before it exists (00:10)", String(early.lines.back()).contains("REFUSED"), early.lines.back())
	run("begin 1 00:12\ndo queue_print doc=doc.q4_report version=3")
	check("...and can after", Shift.printing.queued("doc.q4_report", "3"))
	ops(5, "do place to=rcpt.shredder n=1")
	check("SHREDDING: the copy leaves circulation but still exists (shredded)", Shift.items.held() != "" and int(Shift.items.get_stack(Shift.items.held()).copies) == 4
		and Shift.ws.d.items.values().any(func(st: Dictionary) -> bool: return st.loc.kind == "shredded" and int(st.copies) == 1))
	check("and the work log says so", String((Shift.ws.d.ledgers.work_log as Array).back().text).begins_with("Shredded 1 × Q4 Report v3"))


func _refusals() -> void:
	run("begin 1 00:12\neffect assign_task task=task.ops_1215\ndo queue_print doc=doc.q4_report version=3")
	var before := JSON.stringify(Shift.ws.d.items, "", true)
	var cases := [
		["take from=rcpt.tray_204_ext", "nothing_there"], ["place to=rcpt.tray_204_ext n=1", "hands_empty"],
		["print printer=obj.printer_02 doc=doc.q4_report version=2 copies=1 job_ref=", "not_in_queue"],
		["print printer=rcpt.desk_tray doc=doc.q4_report version=3 copies=1 job_ref=", "not_a_printer"],
		["print printer=obj.printer_02 doc=doc.q4_report version=3 copies=0 job_ref=", "bad_count"],
		["queue_print doc=doc.q4_report version=9", "no_such_document"], ["submit task=task.nope", "no_active_task"],
	]
	for c: Array in cases:
		var v: Dictionary = Shift.perform({"verb": String(c[0]).split(" ")[0], "args": ActionScript._args(String(c[0]).split(" ").slice(1))})
		check("refused %s: %s" % [c[1], c[0]], not v.allowed and v.get("refused", "") == c[1], v.get("refused", "allowed"))
	check("refused actions change nothing", JSON.stringify(Shift.ws.d.items, "", true) == before)
	check("refusals are in the trace with their reason", Shift.trace.any(func(e: Dictionary) -> bool: return e.kind == "action" and e.get("refused", "") == "hands_empty"))
	run("do print printer=obj.printer_02 doc=doc.q4_report version=3 copies=5 job_ref=OPS-1215\ndo queue_print doc=doc.q4_report version=3")
	var busy: Dictionary = Shift.perform({"verb": "print", "args": {"printer": "obj.printer_02", "doc": "doc.q4_report", "version": "3", "copies": 1, "job_ref": ""}})
	check("refused printer_busy while a job runs", busy.get("refused", "") == "printer_busy")
	run("advance +2\ndo take from=rcpt.printer_02_out")
	check("refused does_not_accept: nothing goes back into an output tray", Shift.perform({"verb": "place", "args": {"to": "rcpt.printer_02_out", "n": 1}}).get("refused", "") == "does_not_accept")
	check("refused bad_count: more copies than you hold", Shift.perform({"verb": "place", "args": {"to": "rcpt.desk_tray", "n": 6}}).get("refused", "") == "bad_count")
	Shift.apply_effects([{"type": "spawn_stack", "doc": "doc.q4_report", "version": "2", "copies": 2, "at": "rcpt.archive_tray_c"}])
	check("refused hands_full: different paper on top", Shift.perform({"verb": "take", "args": {"from": "rcpt.archive_tray_c"}}).get("refused", "") == "hands_full")
	Shift.register_place("rcpt.test_small", {"kind": "receptacle", "serves_room": "", "tags": [], "capacity": 2, "accepts": true, "label": "SMALL"})
	check("refused full: a tray's capacity", Shift.perform({"verb": "place", "args": {"to": "rcpt.test_small", "n": 3}}).get("refused", "") == "full")
	Shift.places.erase("rcpt.test_small")


func _amendment() -> void:
	var bad_patch := ops(5, "effect amend_task task=task.ops_1215 patch=x")
	check("a malformed amendment is refused with its reason, never a crash", String(bad_patch.lines.back()).contains("patch must be an object"), bad_patch.lines.back())
	Shift.begin(2, "00:12")
	Shift.apply_effects([{"type": "assign_task", "task": "task.ops_1215"}])
	run("advance 00:30")
	Shift.apply_effects([{"type": "amend_task", "task": "task.ops_1215", "patch": {"objectives.deliver.copies": 3, "deadline": "00:55"}}])
	var am: Array = Shift.ws.d.tasks["task.ops_1215"].amendments
	check("AMENDMENT logged with old -> new and its time", am.size() == 2 and am[0].old == 4 and am[0].new == 3 and ShiftTime.format(int(am[0].t)) == "00:30", str(am))
	check("the definition itself is untouched (amendments live on the instance)", int(Content.tasks["task.ops_1215"].objectives[1].copies) == 4)
	run("do queue_print doc=doc.q4_report version=3\ndo print printer=obj.printer_02 doc=doc.q4_report version=3 copies=5 job_ref=OPS-1215\nadvance +2\ndo take from=rcpt.printer_02_out\ndo place to=rcpt.tray_204_ext n=3\ndo place to=rcpt.archive_tray_b n=1\nadvance 01:16")
	check("the amended task is judged by its amended terms (3 to 204) -> COMPLETE", _outcome("task.ops_1215") == "complete", str(Shift.ws.d.tasks["task.ops_1215"].result))


func _saves() -> void:
	ops(5, "do place to=rcpt.tray_204_ext n=4")
	var items_before := JSON.stringify(Shift.ws.d.items, "", true)
	check("save mid-task (4 delivered, 1 in hand)", Shift.save(SAVE))
	run("do place to=rcpt.archive_tray_b n=1")
	check("load", Shift.load_from(SAVE))
	check("every copy is back exactly where it was", JSON.stringify(Shift.ws.d.items, "", true) == items_before)
	run("do place to=rcpt.archive_tray_b n=1\nadvance 01:16")
	check("and the task completes after the load", _outcome("task.ops_1215") == "complete")
	run("begin 3 00:12\neffect assign_task task=task.ops_1215\ndo queue_print doc=doc.q4_report version=3\ndo print printer=obj.printer_02 doc=doc.q4_report version=3 copies=5 job_ref=OPS-1215")
	Shift.save(SAVE)
	Shift.load_from(SAVE)
	run("advance +2")
	var stacks := Shift.items.at_place("rcpt.printer_02_out")
	check("a print job saved half-way finishes once after the load", stacks.size() == 1 and int(stacks[0].copies) == 5 and Shift.ws.d.print_jobs.size() == 1)


func _determinism_and_log() -> void:
	var golden := "do place to=rcpt.tray_204_ext n=4\ndo place to=rcpt.archive_tray_b n=1\nadvance 01:16"
	ops(5, golden, "3", 7)
	var h1: int = Shift.trace_hash
	var log1 := (Shift.ws.d.ledgers.work_log as Array).map(func(e: Dictionary) -> String: return "%s %s" % [ShiftTime.format(int(e.t)), e.text])
	ops(5, golden, "3", 7)
	check("DETERMINISM: the same playthrough gives the same trace hash", h1 == Shift.trace_hash)
	check("work log: the release", log1.has("00:12 Released 5 × Q4 Report v3 on PRINTER 02 (OPS-1215)"), "\n    ".join(log1))
	var printed := (Shift.ws.d.ledgers.work_log as Array).filter(func(e: Dictionary) -> bool: return String(e.text).begins_with("Printed 5"))
	var job: Dictionary = Shift.ws.d.print_jobs[0]
	check("the print finishes at its own time (20 + 4 × 5 = 40 game s after release)", printed.size() == 1 and int(printed[0].t) == int(job.t_sent) + 40, "%s vs %d" % [str(printed), int(job.t_sent) + 40])
	check("work log: the placement, where and for which ref", log1.any(func(s: String) -> bool: return s.ends_with("Placed 4 × Q4 Report v3 in DELIVERY TRAY · ROOM 204 (OPS-1215)")))
	var judging := log1.filter(func(s: String) -> bool:
		var l := s.to_lower()
		return not l.contains("settled") and (l.contains("correct") or l.contains("wrong") or l.contains("violation")))
	check("work log entries never judge (only the settlement line states the outcome)", judging.is_empty(), str(judging))


func _printer_panel() -> void:
	run("begin 1 00:12\neffect assign_task task=task.ops_1215\ndo queue_print doc=doc.q4_report version=2\ndo queue_print doc=doc.q4_report version=3")
	var panel := world.node(&"obj.printer_02") as PrinterPanel
	var ctx := player.interactor.ctx()
	check("panel offers the first queued document, 1 copy, ITS ASSIGNMENT'S reference pre-selected (gate fix)", String(panel.prompt(ctx).get("primary", "")) == "Release 1 × Q4 Report v2 · job ref OPS-1215", panel.prompt(ctx))
	panel.secondary(ctx)
	check("R changes it: no reference (and the prompt warns those copies count for nothing)", String(panel.prompt(ctx).get("primary", "")).ends_with("job ref NONE")
		and String(panel.prompt(ctx).get("info", "")).contains("count for no assignment"), panel.prompt(ctx))
	panel.secondary(ctx)
	panel.hold(ctx)
	for i in 6:
		panel.wheel(ctx, 1)
	panel.wheel(ctx, -2)
	check("hold = next document, R = job reference, wheel = copies", String(panel.prompt(ctx).get("primary", "")) == "Release 5 × Q4 Report v3 · job ref OPS-1215", panel.prompt(ctx))
	panel.primary(ctx)
	check("E releases it: the job prints under OPS-1215", not Shift.printing.busy("obj.printer_02").is_empty() and String(panel.prompt(ctx).get("info", "")).begins_with("Printing 5 × Q4 Report v3 (OPS-1215)"), panel.prompt(ctx))
	run("advance +2")
	var out := Shift.items.at_place("rcpt.printer_02_out")
	check("the paper appears in Printer 02's output tray with its content frozen", out.size() == 1 and out[0].content.fields.footer == "Q4 REPORT · v3 · FINAL_revised" and out[0].content.job_ref == "OPS-1215")
	check("the other document is still waiting", Shift.ws.d.print_queue.size() == 1 and String(Shift.ws.d.print_queue[0].version) == "2")
	await step(1)


## ACCEPTANCE (PLAN Phase 3): with the console's demo, OPS-1215 is completed in the greybox through the real controls,
## and the inspector shows each objective and the outcome.
func _acceptance_play() -> void:
	Shift.begin(11, "00:05")
	var demo := DevConsole.run_line("demo ops1215")
	check("console demo: OPS-1215 assigned, v2 + v3 queued", Shift.fact("task.ops_1215.status") == "active" and Shift.ws.d.print_queue.size() == 2, demo)
	var panel := world.node(&"obj.printer_02") as PrinterPanel
	panel.sel = 0
	panel.ref_i = -1
	panel.copies = 1
	await _put(Vector3(9.3, 0.05, 6.9), 180.0)
	await _aim(panel.global_position)
	check("aiming at Printer 02's panel", player.interactor.target == panel)
	await _press("interact", int(0.6 * HZ))          # hold: next document (v3)
	# (no R: the panel now starts on the document's assignment reference, OPS-1215; gate fix)
	for i in 4:
		await _press("count_up")
	await _press("interact")                         # release
	check("released 5 × v3 under OPS-1215 with the real controls", not Shift.printing.busy("obj.printer_02").is_empty()
		and int(Shift.printing.busy("obj.printer_02").copies) == 5 and Shift.printing.busy("obj.printer_02").job_ref == "OPS-1215", Shift.ws.d.print_jobs)
	Shift.advance_game(60)
	var out := world.node(&"rcpt.printer_02_out") as Receptacle
	await _aim(out.global_position)
	await _press("interact")
	check("took the 5 copies from the output tray", player.carry.copies() == 5)
	var ext := world.node(&"rcpt.tray_204_ext") as Receptacle
	await _put(Vector3(12.35, 0.05, 1.4), 0.0)
	await _aim(ext.global_position)
	for i in 3:
		await _press("count_up")
	await _press("interact")
	var tray_b := world.node(&"rcpt.archive_tray_b") as Receptacle
	await _put(Vector3(18.95, 0.05, 7.7), 180.0)
	await _aim(tray_b.global_position)
	await _press("interact")
	await _press("interact")
	check("4 in the 204 tray, 1 in Tray B, hands empty", ext.total() == 4 and tray_b.total() == 1 and not player.carry.holding())
	var mid := ShiftInspector.compose(Shift)
	check("the inspector shows the objectives as they stand", mid.contains("TASK task.ops_1215 active") and mid.contains("ok deliver: 4/4") and mid.contains("ok archive: 1/1"), mid)
	Shift.advance_to("01:16")
	var end := ShiftInspector.compose(Shift, 30)
	check("ACCEPTANCE: OPS-1215 COMPLETE, shown in the inspector with its settlement", _outcome("task.ops_1215") == "complete"
		and end.contains("TASK task.ops_1215 settled -> COMPLETE") and end.contains("SETTLED task.ops_1215 -> COMPLETE"), end)


func _semantics() -> void:
	var sp := "begin 1 00:12\n%s\neffect spawn_stack doc=doc.memo version=%s copies=%d at=rcpt.desk_tray\ndo take from=rcpt.desk_tray"
	# settle: world
	run(sp % ["effect assign_task task=task.world", "2", 2] + "\nadvance 00:20\ndo place to=rcpt.archive_tray_a n=2\nadvance 00:41")
	check("WORLD: right at 00:20, settled at the 00:40 audit -> COMPLETE", _outcome("task.world") == "complete" and ShiftTime.format(int(Shift.fact("task.world.settled_t"))) == "00:40")
	run(sp % ["effect assign_task task=task.world", "2", 2] + "\ndo place to=rcpt.archive_tray_a n=2\nadvance 00:35\ndo take from=rcpt.archive_tray_a\nadvance 00:41")
	check("WORLD: right, then undone before the audit -> judged on what the audit finds (nothing: FAILED)", _outcome("task.world") == "failed")
	run(sp % ["effect assign_task task=task.world", "2", 2] + "\ndo submit task=task.world")
	check("WORLD: a submit is only a CLAIM (recorded; the task stays open)", Shift.fact("task.world.status") == "active" and (Shift.fact("task.world.claims") as Array).size() == 1)
	# settle_early
	run(sp % ["effect assign_task task=task.early", "2", 1] + "\nadvance 00:15\ndo place to=rcpt.archive_tray_c n=1")
	check("SETTLE_EARLY: settles the moment every objective holds (00:15, COMPLETE)", _outcome("task.early") == "complete" and ShiftTime.format(int(Shift.fact("task.early.settled_t"))) == "00:15")
	run("do take from=rcpt.archive_tray_c\nadvance 00:41")
	check("...and a settled task is final (removing the copy later changes nothing)", _outcome("task.early") == "complete")
	check("the instance carries its source (colleague)", Shift.fact("task.early.source") == "colleague")
	# settle: desk
	run(sp % ["effect assign_task task=task.desk", "2", 1] + "\ndo place to=rcpt.archive_tray_d n=1\nadvance 00:41")
	check("DESK: the work done but never reported -> FAILED at the audit", _outcome("task.desk") == "failed")
	run(sp % ["effect assign_task task=task.desk", "2", 1] + "\ndo place to=rcpt.archive_tray_d n=1\nadvance 00:20\ndo submit task=task.desk tray=D")
	check("DESK: reported with the right value -> settles at once, COMPLETE", _outcome("task.desk") == "complete" and ShiftTime.format(int(Shift.fact("task.desk.settled_t"))) == "00:20")
	check("a settled task cannot be submitted again", not Shift.perform({"verb": "submit", "args": {"task": "task.desk"}}).allowed)
	run(sp % ["effect assign_task task=task.desk", "2", 1] + "\ndo place to=rcpt.archive_tray_d n=1\ndo submit task=task.desk tray=C")
	check("DESK (T1 correction loop): the wrong value is REJECTED, naming it, and stays open", _outcome("task.desk") == ""
		and Shift.task_status("task.desk").code == "requires_correction" and (Shift.ws.d.tasks["task.desk"].rejection.lines as Array).has("tray: answered C"),
		Shift.task_status("task.desk"))
	run("do submit task=task.desk tray=D")
	check("...corrected and submitted again: ACCEPTED (complete)", _outcome("task.desk") == "complete")
	run(sp % ["effect assign_task task=task.desk", "2", 1] + "\ndo place to=rcpt.archive_tray_d n=1\ndo submit task=task.desk tray=C\nadvance 00:41")
	check("...never corrected: INCORRECT at the audit", _outcome("task.desk") == "incorrect" and String(_obj("task.desk", "reply").detail) == "tray: answered C")
	run(sp % ["effect assign_task task=task.desk", "2", 1] + "\nadvance 00:33\ndo place to=rcpt.archive_tray_d n=1\ndo submit task=task.desk tray=D")
	check("DESK: reported after the deadline -> LATE", _outcome("task.desk") == "late")
	# fail_when
	run("begin 1 00:12\neffect assign_task task=task.fail\nadvance 00:14\neffect set_flag flag=cancelled_by_management")
	check("FAIL_WHEN: fails the moment the condition holds", _outcome("task.fail") == "failed" and ShiftTime.format(int(Shift.fact("task.fail.settled_t"))) == "00:14")
	# prerequisites
	run("begin 1 00:12\neffect assign_task task=task.first\neffect assign_task task=task.second\neffect spawn_stack doc=doc.memo version=1 copies=1 at=rcpt.archive_tray_e\ndo take from=rcpt.archive_tray_e")
	check("PREREQUISITES: the second task waits (pending)", Shift.fact("task.second.status") == "pending")
	run("do place to=rcpt.desk_tray n=1")
	check("...and starts when the first settles", Shift.fact("task.first.outcome") == "complete" and Shift.fact("task.second.status") == "active")
	# two tasks, one document
	var two := "begin 1 00:12\neffect assign_task task=task.share_a\neffect assign_task task=task.share_b\ndo queue_print doc=doc.memo version=2\ndo queue_print doc=doc.memo version=2\ndo print printer=obj.printer_01 doc=doc.memo version=2 copies=2 job_ref=SHR-A\nadvance +1\ndo take from=rcpt.printer_01_out\ndo place to=rcpt.archive_tray_a n=2\ndo print printer=obj.printer_01 doc=doc.memo version=2 copies=3 job_ref=SHR-B\nadvance +1\ndo take from=rcpt.printer_01_out\ndo place to=rcpt.archive_tray_b n=3\nadvance 00:41"
	run(two)
	check("SHARED DOCUMENT: two assignments told apart by job reference -> both COMPLETE", _outcome("task.share_a") == "complete" and _outcome("task.share_b") == "complete")
	run(two.replace("do place to=rcpt.archive_tray_b n=3", "do place to=rcpt.archive_tray_a n=3"))
	check("...and B's copies in A's tray are wrong copies for A", _outcome("task.share_a") == "incorrect" and String(_obj("task.share_a", "file").detail).contains("+3 wrong"))
	# "latest" resolved when checked; evidence frozen
	run(sp % ["effect assign_task task=task.world", "2", 2] + "\ndo place to=rcpt.archive_tray_a n=2")
	check("LATEST = v2 now: the filed copies are right", bool(_obj("task.world", "file").ok))
	run("effect publish_version doc=doc.memo version=3")
	check("v3 published at 00:12: the SAME copies are now the wrong version", not bool(_obj("task.world", "file").ok) and String(_obj("task.world", "file").detail).contains("+2 wrong"), _obj("task.world", "file").detail)
	var filed := Shift.items.at_place("rcpt.archive_tray_a")
	check("EVIDENCE: the filed paper still says v2 (frozen), whatever the file says now", filed.size() == 1 and filed[0].content.fields.footer == "MEMO v2" and filed[0].content.version == "2")


func _put(pos: Vector3, yaw: float) -> void:
	InputRouter.sim_reset()
	player.teleport(pos, yaw)
	await step(4)


func _press(action: String, frames := 2) -> void:
	InputRouter.sim_press(action)
	await step(frames)
	InputRouter.sim_release(action)
	await step(2)


func _aim(p: Vector3) -> void:
	player.look_at_point(p)
	await step(3)
