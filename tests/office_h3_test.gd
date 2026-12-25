extends Node
## THE SHIFT H3: The Paperwork (docs/office/horror_direction.md), through the real OfficeMain.
##   pages        documents carry words (pages), validated, frozen on the paper at print, read page by page
##   the arc      read closely, the night's routine documents are your own offboarding (04:47, desk 0447)
##   signature    drawn ONCE (the timesheet, at the print queue), kept, saved; papers you never signed carry it
##   notes        the Handover Notes in your drawer: useful, unsettling, signed with your signature
##   optional     no assignment ever needs reading (nothing in a task refers to it)
## Run with tools/test.sh office_h3.

const SAVE := "user://shift_h3test.json"
var failed := 0
var results: Array[String] = []
var om: OfficeMain
var world: OfficeWorld
var p: OfficePlayer


func check(name: String, ok: bool, detail: Variant = "") -> void:
	results.append(("PASS  " if ok else "FAIL  ") + name + ("  " + str(detail) if str(detail) != "" else ""))
	if not ok:
		failed += 1


func _ready() -> void:
	Game.is_test = true
	InputRouter.sim = true
	Content.load_all()
	check("the documents and their pages validate", Content.errors.is_empty(), str(Content.errors))
	check("pages out of order are rejected", not Paperwork.check_pages("doc.x", {"v": "1", "fields": {"pages": 3}, "text": [{"n": 2, "body": "a"}, {"n": 1, "body": "b"}]}).is_empty())
	check("a page past the document's length is rejected", not Paperwork.check_pages("doc.x", {"v": "1", "fields": {"pages": 3}, "text": [{"n": 9, "body": "a"}]}).is_empty())
	om = OfficeMain.new()
	add_child(om)
	Shift.auto_clock = false
	for i in 6:
		await get_tree().physics_frame
	world = om.world()
	p = world.player
	_optional()
	_arc()
	await _pages()
	await _signature()
	await _notes()
	Shift.end()
	Shift.auto_clock = true
	print("\n=== OFFICE H3 TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func run(lines: Array) -> void:
	for l: String in lines:
		ActionScript.execute(l, Shift)


func desk() -> DeskStation:
	return world.find_child("YourDesk", true, false) as DeskStation


func _text(doc: String, v: String) -> String:
	for ver: Dictionary in Content.docs[doc].versions:
		if String(ver.v) == v:
			return "\n".join((ver.get("text", []) as Array).map(func(pg: Dictionary) -> String: return String(pg.body)))
	return ""


func _optional() -> void:
	var refers := []
	for id: String in Content.tasks:
		var s := JSON.stringify(Content.tasks[id].get("objectives", [])).replace(" ", "")      # what a task checks
		if s.contains("\"fact\":\"read") or s.contains("handover_notes") or s.contains("\"type\":\"read"):
			refers.append(id)
	check("no assignment needs reading: nothing in any task refers to reading or to a document's words", refers.is_empty(), refers)


func _arc() -> void:
	check("the arc: Q4 v2 page 9 says no changes; v3 page 9 vacates desk 0447 at 04:47", _text("doc.q4_report", "2").contains("No changes")
		and _text("doc.q4_report", "3").contains("desk 0447") and _text("doc.q4_report", "3").contains("04:47"))
	check("...HR asks why you were present at 04:47 on 14 November", _text("doc.attendance_query", "1").contains("04:47 on 14 November"))
	check("...your file closes tonight at 04:47, the desk released", _text("doc.personnel_summary", "1").contains("CLOSED tonight, 04:47"))
	check("...the 3:00 AM agenda reallocates desk 0447; contract v4 (by Workstation 0447) transfers it", _text("doc.agenda_review", "1").contains("Desk 0447: reallocation")
		and _text("doc.contract_hollis", "4").contains("transfers to the incoming party at 04:47") and not _text("doc.contract_hollis", "3").contains("0447"))
	check("...the canon holds: 0447 is the employee, never the ticket 0445", not JSON.stringify(Content.docs).contains("0445"))


func _pages() -> void:
	run(["begin 1 00:12", "advance 00:16", "do queue_print doc=doc.q4_report version=3", "do enter room=room.corridor_a", "do enter room=room.copy",
		"do print printer=obj.printer_02 doc=doc.q4_report version=3 copies=5 job_ref=OPS-1215", "advance +2", "do take from=rcpt.printer_02_out"])
	var st := Shift.items.get_stack(Shift.items.held())
	check("PAGES are on the paper (frozen at print, like the fields)", (st.content.text as Array).size() == 3 and String(st.content.text[1].body).contains("VACATED"))
	var saved: Array = (Content.docs["doc.q4_report"].versions[1].text as Array).duplicate(true)
	Content.docs["doc.q4_report"].versions[1].text[1].body = "Rewritten after printing."
	check("...a later change to the file does not change the paper in your hands", String(Shift.items.get_stack(Shift.items.held()).content.text[1].body).contains("VACATED"))
	Content.docs["doc.q4_report"].versions[1].text = saved
	p.inspect_paper()
	await get_tree().process_frame
	check("reading the paper: the cover first, then 'Page 1 of 4'", om.hud.reader.visible and om.hud.reader_foot.text.contains("Page 1 of 4") and om.hud.reader_text.text.contains("Q4 REPORT"))
	om.hud.turn_page(1)
	om.hud.turn_page(1)
	check("turning the page: page 9, Headcount adjustments", om.hud.reader_text.text.contains("PAGE 9 · HEADCOUNT ADJUSTMENTS") and om.hud.reader_foot.text.contains("Page 3 of 4"), om.hud.reader_text.text)
	om.hud.close_reader()
	desk().ui.open_app("files")
	desk().ui.expanded["doc.q4_report|3"] = true
	desk().ui._rebuild()
	await get_tree().process_frame
	var texts := " ".join(desk().ui.body.find_children("*", "RichTextLabel", true, false).map(func(r: RichTextLabel) -> String: return r.get_parsed_text()))
	check("Files (Details) shows the same pages on screen", texts.contains("PAGE 9 · HEADCOUNT ADJUSTMENTS"))


func _signature() -> void:
	run(["begin 1 23:00", "advance 23:02"])
	check("no signature at the start of the night", (Shift.ws.d.signature as Array).is_empty())
	desk().ui.open_app("files")
	desk().ui._queue_print("doc.timesheet", "1")
	check("SIGNATURE: sending the timesheet to print asks for it first (the pad)", desk().ui.pad != null and Shift.ws.d.print_queue.is_empty())
	desk().ui.pad.signed.emit(Signature.normalize([[[0.1, 0.5], [0.3, 0.2], [0.5, 0.7], [0.9, 0.4]]]))
	await get_tree().process_frame
	check("signed: kept once in the state, the timesheet signed and queued", (Shift.ws.d.signature as Array).size() == 1 and Shift.ws.d.signed.has("doc.timesheet")
		and Shift.ws.d.print_queue.size() == 1 and desk().ui.pad == null)
	check("...the drawing is not copied into the action log (kept once)", not JSON.stringify(Shift.trace.filter(func(e: Dictionary) -> bool: return e.kind == "action" and e.verb == "sign")).contains("0.3"))
	desk().ui._queue_print("doc.timesheet", "1")
	check("the second time: no pad (you sign once)", desk().ui.pad == null and Shift.ws.d.print_queue.size() == 2)
	check("a printed timesheet carries your signature", bool(Shift.docs.content_of("doc.timesheet", "1").get("signed", false)))
	check("...and so does the overtime form, which you never signed", bool(Shift.docs.content_of("doc.overtime_form", "1").get("signed", false)))
	var tex := Signature.texture(Signature.current(Shift.ws))
	check("the signature draws as ink (a picture with marks on it)", tex.get_image().get_used_rect().size.x > 100)
	om.save_shift(SAVE)
	run(["begin 2 23:00"])
	Shift.load_from(SAVE)
	check("saved and loaded: the signature is still yours", (Shift.ws.d.signature as Array).size() == 1 and Shift.ws.d.signed.has("doc.timesheet"))
	run(["begin 1 23:00"])
	check("a night with no drawing still has a stand-in signature (never blank)", not Signature.current(Shift.ws).is_empty() and (Shift.ws.d.signature as Array).is_empty())


func _notes() -> void:
	var notes := world.find_children("*", "DeskProp", true, false).filter(func(n: Node) -> bool: return (n as Interactable).object_id == &"obj.handover_notes")
	check("the Handover Notes are in your drawer", notes.size() == 1)
	if notes.is_empty():
		return
	var n: DeskProp = notes[0]
	check("...offered only when the drawer is open", (n.prompt_fn.call({}) as Dictionary).is_empty())
	desk()._drawer_open = true
	check("drawer open: 'Read the handover notes'", String((n.prompt_fn.call({}) as Dictionary).get("primary", "")) == "Read the handover notes")
	n.primary_fn.call(p.interactor.ctx())
	await get_tree().process_frame
	check("reading them: three pages, 'For whoever has this desk next'", om.hud.reader.visible and om.hud.reader_foot.text.contains("Page 1 of 3") and om.hud.reader_text.text.contains("FOR WHOEVER HAS THIS DESK NEXT"))
	check("...useful: the printer steps match the printer's own order", om.hud.reader_text.text.contains("open cover A, pull the sheet, close A, then RESET")
		and Printing.FAULTS["E-23"].steps == ["open_cover", "clear_jam", "close_cover", "reset"])
	check("...no signature until the last page", not om.hud.reader_sig.visible)
	om.hud.turn_page(1)
	om.hud.turn_page(1)
	check("the last page: signed — 0447, 14 November, in your own hand", om.hud.reader_text.text.contains("— 0447, 14 November") and om.hud.reader_sig.visible and om.hud.reader_sig.texture != null)
	om.hud.close_reader()
	desk()._drawer_open = false
	check("the notes never appear in Files (paper only)", not (desk().ui.body.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text.contains("(drawer)"))))
