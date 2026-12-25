class_name Printing
extends RefCounted
## Printing (docs/office/PLAN.md 3.2-3.4, D10). Two steps, because the walk to the copy room is part of the job:
##   1 QUEUE   at the desk: "Send to print queue" (doc + version). WorldState.print_queue. (Phase 3: the queue_print action /
##             effect; the desk's Files app sends it from Phase 5.)
##   2 RELEASE at a printer: choose copies and the JOB REFERENCE (the assignment it is for), and release. A job takes
##             base_s + per_copy_s * copies game seconds, then a stack appears in that printer's output tray with its content
##             FROZEN at release (what you printed is what the paper says, whatever happens to the file later). Content is
##             only what is ON the paper (fields + the job-reference stamp), so two prints of the same thing stack together;
##             when and where it was printed lives in the job record and the work log.
##             A document can carry an `extra` page the printer adds unasked (the 23:00 timesheet's attendance sheet).
## The job reference is what makes "print exactly five" exact: each assignment's print objective counts only its own ref.
## One job at a time per printer. Engine rule: no Node here.

var ws: WorldState
var docs: DocRegistry
var items: Items


func _init(state: WorldState, doc_reg: DocRegistry, item_reg: Items) -> void:
	ws = state
	docs = doc_reg
	items = item_reg


# ------------------------------------------------------------------------------------------------------------ T3: faults
## A printer's own condition (WorldState.printer_state[id], saved): READY or ERROR with a code. A fault is put right by
## the manual's steps IN ORDER (service {printer, step}); the printer itself refuses a step the manual does not allow yet,
## with the reason. After a repair a test page (print_test) proves it. A printer in error refuses print jobs.
##   E-23  paper jam on path A: open cover A · pull out the jammed sheet · close cover A · RESET
const FAULTS := {
	"E-23": {"title": "PAPER JAM · PATH A", "steps": ["open_cover", "clear_jam", "close_cover", "reset"]},
}
const STEPS := ["open_cover", "clear_jam", "close_cover", "reset"]


func pstate(id: String) -> Dictionary:
	if not ws.d.has("printer_state"):
		ws.d["printer_state"] = {}
	if not ws.d.printer_state.has(id):
		ws.d.printer_state[id] = {"state": "ready", "code": "", "cover": "closed", "jam": false, "tested": false, "faults": 0}
	return ws.d.printer_state[id]


func fault(id: String, code: String) -> void:
	var s := pstate(id)
	s.state = "error"
	s.code = code
	s.jam = true
	s.tested = false
	s.faults = int(s.faults) + 1


## Why the printer will not take this step now ("" = it will).
func service_refusal(id: String, step: String) -> String:
	var s := pstate(id)
	match step:
		"open_cover":
			return "cover_already_open" if s.cover == "open" else ""
		"close_cover":
			return "cover_already_closed" if s.cover == "closed" else ""
		"clear_jam":
			if not bool(s.jam):
				return "no_jam"
			return "cover_closed" if s.cover != "open" else ""
		"reset":
			if s.state != "error":
				return "no_fault"
			if bool(s.jam):
				return "still_jammed"
			return "cover_open" if s.cover == "open" else ""
	return "nothing_there"


func service(id: String, step: String) -> void:
	var s := pstate(id)
	match step:
		"open_cover":
			s.cover = "open"
		"close_cover":
			s.cover = "closed"
		"clear_jam":
			s.jam = false
		"reset":
			s.state = "ready"
			s.code = ""


## A test page: one sheet of the printer's own page, no job reference; when it lands the printer counts as tested.
func print_test(printer: String, printer_info: Dictionary) -> Dictionary:
	var dur := int(printer_info.get("base_s", 20)) + int(printer_info.get("per_copy_s", 4))
	var job := {"id": "job.%d" % (ws.d.print_jobs.size() + 1), "printer": printer, "output": String(printer_info.get("output", "")),
		"doc": "doc.test_page", "version": "1", "copies": 1, "job_ref": "", "status": "printing", "test": true,
		"t_sent": ws.t(), "t_done": ws.t() + dur, "content": docs.content_of("doc.test_page", "1", {"job_ref": ""})}
	(ws.d.print_jobs as Array).append(job)
	return job


func queue(doc: String, version: String) -> void:
	(ws.d.print_queue as Array).append({"doc": doc, "version": version, "t": ws.t()})


func queued(doc: String, version: String) -> bool:
	for q: Dictionary in ws.d.print_queue:
		if q.doc == doc and String(q.version) == version:
			return true
	return false


func busy(printer: String) -> Dictionary:
	for j: Dictionary in ws.d.print_jobs:
		if j.printer == printer and j.status == "printing":
			return j
	return {}


## Release a queued document on a printer. `printer_info` comes from Shift.places (base_s, per_copy_s, output).
func release(printer: String, printer_info: Dictionary, doc: String, version: String, copies: int, job_ref: String) -> Dictionary:
	var q: Array = ws.d.print_queue
	for i in q.size():
		if q[i].doc == doc and String(q[i].version) == version:
			q.remove_at(i)
			break
	var dur := int(printer_info.get("base_s", 20)) + int(printer_info.get("per_copy_s", 4)) * copies
	var job := {"id": "job.%d" % (ws.d.print_jobs.size() + 1), "printer": printer, "output": String(printer_info.get("output", "")),
		"doc": doc, "version": version, "copies": copies, "job_ref": job_ref, "status": "printing",
		"t_sent": ws.t(), "t_done": ws.t() + dur,
		"content": docs.content_of(doc, version, {"job_ref": job_ref})}   # only what is ON the paper (when/where: the job record)
	(ws.d.print_jobs as Array).append(job)
	return job


## Finish every job whose time has come. Returns the finished jobs (for the work log).
func tick() -> Array[Dictionary]:
	var done: Array[Dictionary] = []
	for j: Dictionary in ws.d.print_jobs:
		if j.status == "printing" and int(j.t_done) <= ws.t():
			j.status = "done"
			# a document may make the printer add a page nobody asked for (content: "extra"); it is real paper too. It comes out
			# FIRST, so the copies you asked for are on top of it (you take yours; the other page stays in the tray)
			var ex: Dictionary = (docs.defs.get(j.doc, {}) as Dictionary).get("extra", {})
			if not ex.is_empty():
				items.create(String(ex.doc), str(ex.version), int(ex.get("copies", 1)), "", docs.content_of(String(ex.doc), str(ex.version)), {"kind": "place", "id": j.output})
				j["extra"] = String(ex.doc)
			j["stack"] = items.create(j.doc, j.version, int(j.copies), j.job_ref, j.content, {"kind": "place", "id": j.output})
			if bool(j.get("test", false)):
				pstate(String(j.printer)).tested = true
			done.append(j)
	return done


## The next moment a job finishes (Shift stops the clock there, so the paper appears at its own time). -1 = none.
func next_due() -> int:
	var best := -1
	for j: Dictionary in ws.d.print_jobs:
		if j.status == "printing" and (best < 0 or int(j.t_done) < best):
			best = int(j.t_done)
	return best


## Copies printed (done) under a job reference, split by whether they match doc/version (and printer, if given).
func printed_under(job_ref: String, doc: String, version: String, printer := "") -> Dictionary:
	var match_n := 0
	var other_n := 0
	for j: Dictionary in ws.d.print_jobs:
		if j.status != "done" or j.job_ref != job_ref:
			continue
		if j.doc == doc and String(j.version) == version and (printer == "" or j.printer == printer):
			match_n += int(j.copies)
		else:
			other_n += int(j.copies)
	# playtest F4: copies you shredded no longer exist, so they leave the count (an overprint is put right by shredding the extras)
	for id: String in ws.d.items:
		var st: Dictionary = ws.d.items[id]
		if String((st.loc as Dictionary).get("kind", "")) != "shredded" or String(st.get("job_ref", "")) != job_ref:
			continue
		if st.doc == doc and String(st.version) == version:
			match_n -= int(st.copies)
		else:
			other_n -= int(st.copies)
	return {"match": maxi(match_n, 0), "other": maxi(other_n, 0)}
