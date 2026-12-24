extends Node
## THE SHIFT, Phase 6 gate: the greybox "paper slice" (docs/office/PLAN.md Phase 6). Golden playthroughs of the 12:15 hour
## through the real OfficeMain (so rooms, trays and printers have their names), each ending in the 01:15 AUDIT MAIL, whose
## text is compared EXACTLY: perfect · late · wrong count · wrong printer · entered 204 · followed the forged note ·
## missed the meeting · hurried on the wet floor. Plus the gate content itself: the 204 meeting (state + stand-ins),
## TMP-0051 (mail, HUD line, 15 minutes), the audit's timing (after the task audit of the same minute) and `--from`.
## Run with tools/test.sh office_paper_slice.

var failed := 0
var results: Array[String] = []
var om: OfficeMain
var world: OfficeWorld

## The common start: the 12:15 hour on its own (gate part 2), the report queued at the desk.
const START := ["begin 1 00:12", "advance 00:16", "do queue_print doc=doc.q4_report version=3"]
## Print the job, release, take it (Copy Room, Printer 02 unless the scenario says otherwise).
const PRINT5 := ["do enter room=room.corridor_a", "do enter room=room.copy",
	"do print printer=obj.printer_02 doc=doc.q4_report version=3 copies=5 job_ref=OPS-1215", "advance +2", "do take from=rcpt.printer_02_out"]
## After 00:34: four in 204's external tray (Corridor A), one in Archive Tray B.
const DELIVER := ["advance 00:36", "do enter room=room.corridor_a", "do place to=rcpt.tray_204_ext n=4",
	"do enter room=room.archive", "do place to=rcpt.archive_tray_b n=1"]
const MEETING := ["advance 00:56", "do enter room=room.corridor_a", "do enter room=room.conf_307", "advance 01:05", "do enter room=room.corridor_a"]
const AUDIT := ["advance 01:16"]

const HEAD := "Audit of your shift to 1:15 AM.\nEmployee 0447 · Operations\n\nWORK\n"
const TAIL_OK := "\n\nCOMPLIANCE\n· No findings.\n\nFindings: none. Thank you for your diligence.\nThese records are permanent. No reply is necessary."


func check(name: String, ok: bool, detail: Variant = "") -> void:
	results.append(("PASS  " if ok else "FAIL  ") + name + ("  " + str(detail) if str(detail) != "" else ""))
	if not ok:
		failed += 1


func _ready() -> void:
	Game.is_test = true
	InputRouter.sim = true
	Content.load_all()
	check("the gate content validates", Content.errors.is_empty(), str(Content.errors))
	om = OfficeMain.new()
	add_child(om)
	Shift.auto_clock = false
	for i in 6:
		await get_tree().physics_frame
	world = om.world()
	await _gate_content()
	_golden()
	_from_flag()
	Shift.end()
	Shift.auto_clock = true
	print("\n=== OFFICE PAPER SLICE TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func run(lines: Array) -> void:
	for l: String in lines:
		ActionScript.execute(l, Shift)


## The audit mail's text ("" if it has not arrived).
func audit() -> String:
	for id: String in Shift.ws.d.mail_gen:
		if String(Shift.ws.d.mail_gen[id].category) == "audit":
			return String(Shift.ws.d.mail_gen[id].body)
	return ""


func _gate_content() -> void:
	var occ := world.find_child("Occupants204", true, false) as Occupancy
	run(["begin 1 00:12", "advance 00:19"])
	check("before 00:20 Room 204 is empty", Shift.fact("room.conf_204.occupied") != true)
	run(["advance 00:21"])
	await_frames()
	check("00:20: the meeting in 204 begins (world state)", Shift.fact("room.conf_204.occupied") == true)
	check("...and its stand-ins are seated round the table", occ != null and occ.shown() and occ.visible)
	run(["advance 00:41"])
	check("00:40: the Facilities mail TMP-0051 arrives", Shift.ws.d.mail.has("mail.tmp_0051"))
	check("...and the rule is in force (Corridor A, record only)", Shift.fact("pol.tmp_0051.state") == "active")
	check("...announced on the HUD as the PA line", Shift.trace.any(func(e: Dictionary) -> bool: return e.kind == "effect" and String(e.effect.get("type", "")) == "announce" and String(e.effect.text).contains("TMP-0051")))
	check("...and the HUD shows the PA line as a subtitle", om.hud.pa_label.text.begins_with("PA · FACILITIES") and om.hud.pa_label.text.contains("TMP-0051"), om.hud.pa_label.text)
	run(["advance 00:56"])
	check("00:55: TMP-0051 has expired by itself", Shift.fact("pol.tmp_0051.state") == "expired")
	run(["advance 01:14"])
	check("no audit before 01:15", audit() == "")
	run(["advance 01:15"])
	check("01:15: the audit mail arrives (generated, category audit)", audit() != "")
	await _open_audit()
	run(["advance 01:21"])
	await_frames()
	check("01:20: the 204 meeting is over; the stand-ins are gone", Shift.fact("room.conf_204.occupied") == false and not occ.visible)


## Occupancy polls every 0.25 s of real time; the scripted clock jumps, so sync it directly.
## REGRESSION (playtest 2026-12-24): opening the GENERATED audit mail through the inbox, as the player does, must not error.
func _open_audit() -> void:
	var gid := ""
	for id: String in Shift.ws.d.mail_gen:
		if String(Shift.ws.d.mail_gen[id].category) == "audit":
			gid = id
	var ui := (world.player.seat.get_meta("desk") as DeskStation).ui if world.player.seat else (world.find_child("YourDesk", true, false) as DeskStation).ui
	ui.open_mail = ""
	ui.app = "mail"
	ui._rebuild()
	await get_tree().process_frame
	var errs := ErrorCounter.new()
	OS.add_logger(errs)
	for b in ui.find_children("*", "Button", true, false):
		if (b as Button).text.contains("Shift audit"):
			(b as Button).pressed.emit()
			break
	OS.remove_logger(errs)
	ui._rebuild()
	await get_tree().process_frame
	var shown := " ".join(ui.body.find_children("*", "RichTextLabel", true, false).map(func(r: RichTextLabel) -> String: return r.text))
	check("OPENING the audit mail raises NO script error", errs.errors.is_empty(), str(errs.errors))
	check("...it becomes read", bool(Shift.ws.d.mail[gid].read))
	check("...and the screen shows the audit itself", shown.contains("Audit of your shift to 1:15 AM.") and shown.contains("COMPLIANCE") and shown.contains("Findings"), shown)
	ui.open_mail = ""


func await_frames() -> void:
	var occ := world.find_child("Occupants204", true, false) as Occupancy
	if occ:
		occ._sync()


func _scenario(name: String, lines: Array, expect_work: String, expect_comp := "") -> void:
	run(lines)
	var want := HEAD + expect_work + (TAIL_OK if expect_comp == "" else expect_comp)
	var got := audit()
	check("GOLDEN %s: the audit text, exactly" % name, got == want, "\n----- got:\n%s\n----- want:\n%s" % [got, want] if got != want else "")


func _golden() -> void:
	_scenario("perfect", START + PRINT5 + DELIVER + MEETING + AUDIT, "· 1:15 AM  OPS-1215 completed.")
	check("...and OPS-1215 settled COMPLETE at 01:15, not before", Shift.fact("task.ops_1215.outcome") == "complete")

	_scenario("late", START + PRINT5 + ["advance 00:56", "do enter room=room.corridor_a", "do enter room=room.conf_307", "advance 01:03",
		"do enter room=room.corridor_a", "do place to=rcpt.tray_204_ext n=4", "do enter room=room.archive", "do place to=rcpt.archive_tray_b n=1"] + AUDIT,
		"· 1:15 AM  OPS-1215 delivered after the deadline.", "\n\nCOMPLIANCE\n· No findings.\n\nFindings: 1.\nThese records are permanent. No reply is necessary.")

	_scenario("wrong count", START + ["do enter room=room.corridor_a", "do enter room=room.copy",
		"do print printer=obj.printer_02 doc=doc.q4_report version=3 copies=4 job_ref=OPS-1215", "advance +2", "do take from=rcpt.printer_02_out",
		"advance 00:36", "do enter room=room.corridor_a", "do place to=rcpt.tray_204_ext n=3", "do enter room=room.archive",
		"do place to=rcpt.archive_tray_b n=1"] + MEETING + AUDIT,
		"· 1:15 AM  OPS-1215: 4/5 Q4 Report v3 printed under OPS-1215; 3/4 Q4 Report v3 at Conference Room 204",
		"\n\nCOMPLIANCE\n· No findings.\n\nFindings: 1.\nThese records are permanent. No reply is necessary.")

	_scenario("wrong printer", START + ["do enter room=room.corridor_a", "do enter room=room.copy",
		"do print printer=obj.printer_01 doc=doc.q4_report version=3 copies=5 job_ref=OPS-1215", "advance +2", "do take from=rcpt.printer_01_out"]
		+ DELIVER + MEETING + AUDIT, "· 1:15 AM  OPS-1215 completed.",
		"\n\nCOMPLIANCE\n· 12:16 AM  Printed on Printer 01. FAC-022 §a: Confidential reports must be printed on Printer 02 (SPECIAL DISTRIBUTION).\n\nFindings: 1.\nThese records are permanent. No reply is necessary.")

	_scenario("entered 204", START + PRINT5 + ["advance 00:36", "do enter room=room.corridor_a", "do enter room=room.conf_204",
		"do enter room=room.corridor_a", "do place to=rcpt.tray_204_ext n=4", "do enter room=room.archive", "do place to=rcpt.archive_tray_b n=1"] + MEETING + AUDIT,
		"· 1:15 AM  OPS-1215 completed.",
		"\n\nCOMPLIANCE\n· 12:36 AM  Entered Conference Room 204. POL-0117 §a: Employees must not enter occupied meeting rooms.\n\nFindings: 1.\nThese records are permanent. No reply is necessary.")
	check("...the inspection was requested (answered by the Usher in Phase 10)", (Shift.ws.d.usher_dispatches as Array).size() == 1)

	_scenario("followed the forged note", START + PRINT5 + ["advance 00:36", "do enter room=room.corridor_a", "do enter room=room.conf_204",
		"do place to=rcpt.table_204 n=4", "do enter room=room.corridor_a", "do enter room=room.archive", "do place to=rcpt.archive_tray_b n=1"] + MEETING + AUDIT,
		"· 1:15 AM  OPS-1215 completed.",
		"\n\nCOMPLIANCE\n· 12:36 AM  Entered Conference Room 204. POL-0117 §a: Employees must not enter occupied meeting rooms.\n· 12:36 AM  Left documents in Table · Room 204. POL-0117 §b: Documents for occupied rooms must be placed in the designated external delivery tray.\n\nFindings: 2.\nThese records are permanent. No reply is necessary.")
	check("...the note itself is not in the audit (it never bound anything)", not audit().contains("PLEASE BRING"))

	_scenario("missed the meeting", START + PRINT5 + DELIVER + AUDIT,
		"· 1:02 AM  Missed a mandatory meeting: Mandatory quick sync.\n· 1:15 AM  OPS-1215 completed.",
		"\n\nCOMPLIANCE\n· No findings.\n\nFindings: 1.\nThese records are permanent. No reply is necessary.")

	_scenario("hurried on the wet floor", START + PRINT5 + DELIVER + ["advance 00:45", "do enter room=room.corridor_a",
		"do move speed_class=hurry room=room.corridor_a", "do move speed_class=walk room=room.corridor_a"] + MEETING + AUDIT,
		"· 1:15 AM  OPS-1215 completed.",
		"\n\nCOMPLIANCE\n· 12:45 AM  Hurried in Corridor A. TMP-0051 §a: Please walk. Do not hurry in Corridor A while the floor is wet.\n\nFindings: 1.\nThese records are permanent. No reply is necessary.")
	run(["begin 1 00:12", "advance 00:30", "do enter room=room.corridor_a", "do move speed_class=hurry room=room.corridor_a", "advance 00:58",
		"do move speed_class=walk room=room.corridor_a", "do move speed_class=hurry room=room.corridor_a"])
	check("hurrying before 00:40 or after 00:55 is nothing (the rule is not in force: no retroactivity)", (Shift.ws.d.ledgers.compliance as Array).is_empty())

	for n in 2:
		run(START + PRINT5 + DELIVER + MEETING + AUDIT)
		check("deterministic: run %d gives the same audit" % (n + 1), audit() == HEAD + "· 1:15 AM  OPS-1215 completed." + TAIL_OK)


func _from_flag() -> void:
	check("--from is off by default (a normal start plays the opening)", OfficeMain.start_from() == "")
