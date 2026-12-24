@tool
class_name PrinterPanel
extends Interactable
## A printer's control panel: release a document waiting in the print queue (docs/office/PLAN.md 3.2).
##   E          release the selected document × copies under the selected job reference
##   wheel      copies (1..50)
##   R          next job reference: "No reference", then the refs of your active assignments (in order)
##   hold E     next document in the queue
## The panel's selection is local UI state (not saved). The release itself is an action: print {printer, doc, version,
## copies, job_ref}, which the pipeline can refuse (busy, nothing queued) and, from Phase 4, judge (FAC-022).

var printer: Printer
var sel := 0
var copies := 1
var ref_i := 0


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
	return r[ref_i % r.size()]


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
	var p := {"primary": "Release %d × %s v%s · %s" % [copies, Shift.docs.title(s.doc), s.version, ref if ref != "" else "No reference"],
		"secondary": "Job reference", "info": "Wheel: copies"}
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


func secondary(_ctx: Dictionary) -> void:
	ref_i = (ref_i + 1) % refs().size()


func hold(_ctx: Dictionary) -> void:
	if not queue().is_empty():
		sel = (sel + 1) % queue().size()


func wheel(_ctx: Dictionary, dir: int) -> void:
	copies = clampi(copies + dir, 1, 50)
