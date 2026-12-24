@tool
class_name PrinterPanel
extends Interactable
## A printer's control panel: release a document waiting in the print queue (docs/office/PLAN.md 3.2).
##   E          release the selected document × copies under the selected job reference
##   wheel      copies (1..50)
##   R          change the job reference: it STARTS on the reference of the active assignment the selected document belongs
##              to (gate fix: "No reference" by default made work silently not count); R cycles from there
##              ("No reference", then each active assignment's reference)
##   hold E     next document in the queue
## The panel's selection is local UI state (not saved). The release itself is an action: print {printer, doc, version,
## copies, job_ref}, which the pipeline can refuse (busy, nothing queued) and, from Phase 4, judge (FAC-022).

var printer: Printer
var sel := 0
var copies := 1
var ref_i := -1                ## -1 = automatic (the selected document's assignment); otherwise an index into refs()


func aim_size() -> Vector3:
	return Vector3(0.32, 0.22, 0.2)


func queue() -> Array:
	return Shift.ws.d.print_queue if Shift.active and Shift.ws else []


## "" (no reference) first, then each active assignment's reference, in task-id order.
func refs() -> Array[String]:
	var out: Array[String] = [""]
	if not Shift.active:
		return out
	var ids: Array = Shift.ws.d.tasks.keys()
	ids.sort()
	for id: String in ids:
		if Shift.ws.d.tasks[id].status == "active":
			var r := String((Content.tasks.get(id, {}) as Dictionary).get("ref", ""))
			if r != "" and not out.has(r):
				out.append(r)
	return out


func current_ref() -> String:
	var r := refs()
	if ref_i < 0:
		return auto_ref()
	return r[ref_i % r.size()]


## The reference of the active assignment whose print objective is the selected document ("" if none).
func auto_ref() -> String:
	var s := selected()
	if s.is_empty() or not Shift.active:
		return ""
	var ids: Array = Shift.ws.d.tasks.keys()
	ids.sort()
	for id: String in ids:
		if Shift.ws.d.tasks[id].status != "active":
			continue
		for o: Dictionary in Shift.tasks.def_of(id).get("objectives", []):
			if String(o.type) == "print" and String(o.get("doc", "")) == String(s.doc):
				return String(o.get("job_ref", ""))
	return ""


func selected() -> Dictionary:
	var q := queue()
	return {} if q.is_empty() else q[sel % q.size()]


func prompt(_ctx: Dictionary) -> Dictionary:
	if not Shift.active:
		return {}
	var job := Shift.printing.busy(String(printer.object_id))
	if not job.is_empty():
		return {"info": "Printing %d × %s v%s%s… %ds" % [int(job.copies), Shift.docs.title(job.doc), job.version,
			" (%s)" % job.job_ref if job.job_ref != "" else "", maxi(0, int(job.t_done) - Shift.ws.t())]}
	var s := selected()
	if s.is_empty():
		return {"info": "No documents waiting. Send them from your desk."}
	var ref := current_ref()
	var p := {"primary": "Release %d × %s v%s · job ref %s" % [copies, Shift.docs.title(s.doc), s.version, ref if ref != "" else "NONE"],
		"secondary": "Change job reference", "info": "Wheel: copies" + ("" if ref != "" else " · with no reference, copies count for no assignment")}
	if queue().size() > 1:
		p["hold"] = "Next document (%d waiting)" % queue().size()
	return p


func primary(_ctx: Dictionary) -> void:
	var s := selected()
	if s.is_empty():
		return
	Shift.perform({"verb": "print", "args": {"printer": String(printer.object_id), "doc": String(s.doc), "version": str(s.version),
		"copies": copies, "job_ref": current_ref()}})
	sel = 0
	ref_i = -1


func secondary(_ctx: Dictionary) -> void:
	var r := refs()
	var at := r.find(current_ref()) if ref_i < 0 else ref_i
	ref_i = (maxi(at, 0) + 1) % r.size()


func hold(_ctx: Dictionary) -> void:
	if not queue().is_empty():
		sel = (sel + 1) % queue().size()
		ref_i = -1                              # a different document: back to its own assignment's reference


func wheel(_ctx: Dictionary, dir: int) -> void:
	copies = clampi(copies + dir, 1, 50)
