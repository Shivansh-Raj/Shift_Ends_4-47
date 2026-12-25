extends Node
## THE SHIFT, Phase 4 tests: the policy engine (docs/office/PLAN.md Phase 4, 8.2). Run with tools/test.sh office_policy.
## Real slice policies (POL-0098 / POL-0117 / FAC-022 / TMP-0051 / the 204 note) on the real greybox, and engine fixtures
## (tests/fixtures/content_policies) for the cases the slice does not exercise.
##   OVERLAPS: compatible policies; higher AUTHORITY permit beats a lower prohibit; same authority, more SPECIFIC scope
##   wins; equal precedence is rejected by the validator · CHANGE DURING AN ASSIGNMENT: POL-0098 before 00:34, POL-0117
##   after, the task outcome untouched · REVOKED · EXPIRED · ROOM-SPECIFIC (FAC-022) · UNVERIFIED notes (never bind,
##   followed is noted, the register does not know them) · BEFORE EFFECTIVE: pending, then active; nothing retroactive
##   · action-based violations are PERMANENT while task mistakes stay fixable · LOCK refuses without a violation
##   · feasibility first · set_env on activation, reverted after · provenance and the register · player feedback (HUD,
##   compliance notices, usher dispatch, record-only still stated) · determinism · save/load across policy states
##   · validator negatives · notices (content text, read action, reader) · ACCEPTANCE in the greybox

const GREYBOX := "res://scenes/office/greybox/office_greybox.tscn"
const FX := "res://tests/fixtures/content_policies"
const BROKEN := "res://tests/fixtures/content_broken"
const SAVE := "user://shift_policytest.json"
const HZ := 120

var failed := 0
var results: Array[String] = []
var world: OfficeWorld
var player: OfficePlayer
var hud: OfficeHud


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
	hud = OfficeHud.new()
	hud.world = world
	hud.player = player
	add_child(hud)
	await step(4)

	_validator()
	_change_during_assignment()
	_room_specific()
	_unverified()
	_expired_and_feedback()
	_feasibility_first()
	_provenance()
	_determinism()
	_saves()
	await _notices()
	await _acceptance()
	Content.load_all(FX)
	_overlaps()
	_revoked()
	_before_effective()
	await _lock()
	_set_env()
	Content.load_all()
	Shift.end()
	Shift.auto_clock = true
	print("\n=== OFFICE POLICY TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func run(script: String) -> Dictionary:
	return ActionScript.run(script, Shift)


func act(verb: String, args: Dictionary) -> Dictionary:
	return Shift.perform({"verb": verb, "args": args})


func comp() -> Array:
	return Shift.ws.d.ledgers.compliance


func status_of(v: Dictionary, ref: String) -> String:
	for tr: Dictionary in v.trace:
		if tr.ref == ref:
			return String(tr.status)
	return "-"


func why_of(v: Dictionary, ref: String) -> String:
	for tr: Dictionary in v.trace:
		if tr.ref == ref:
			return String(tr.why)
	return ""


## Hold n copies of Q4 v3 (OPS-1215), in the corridor.
func hold_q4(n: int) -> void:
	Shift.apply_effects([{"type": "spawn_stack", "doc": "doc.q4_report", "version": "3", "copies": n, "job_ref": "OPS-1215", "at": "rcpt.desk_tray"}])
	act("take", {"from": "rcpt.desk_tray"})
	act("enter", {"room": "room.corridor_a"})


# ----------------------------------------------------------------------------------------------------------------------

func _validator() -> void:
	check("real policies validate (5 + the expansion's FAC-031, SEC-014, ELV-002)", Content.errors.is_empty() and Content.policies.size() == 8, str(Content.errors))
	Content.load_all(BROKEN)
	var has := func(n: String) -> bool: return Array(Content.errors).any(func(x: String) -> bool: return x.contains(n))
	check("broken: unknown authority", has.call("authority must be one of"))
	check("broken: verified policy without a ref", has.call("a verified policy needs a ref"))
	check("broken: unknown scope kind", has.call("scope kind must be one of"))
	check("broken: supersedes an unknown policy", has.call("supersedes unknown policy 'pol.nowhere'"))
	check("broken: require without via", has.call("require needs via"))
	check("broken: unverified note without tells", has.call("must list its tells"))
	check("broken: unknown verb", has.call("verb must be one of"))
	check("broken: EQUAL-PRECEDENCE CONTRADICTION is rejected", has.call("pol.clash_a §a and pol.clash_b §a contradict at equal precedence"))
	Content.load_all(FX)
	check("policy fixtures validate", Content.errors.is_empty(), str(Content.errors))
	Content.load_all()


## POL-0098 governs deliveries before 00:34; POL-0117 supersedes it at 00:34. The assignment's OUTCOME is untouched:
## performance and compliance are separate ledgers. Violations are permanent; task mistakes stay fixable.
func _change_during_assignment() -> void:
	run("begin 1 00:12\neffect assign_task task=task.ops_1215\neffect room_state room=room.conf_204 key=occupied value=true")
	hold_q4(5)
	var v1 := act("place", {"to": "rcpt.tray_204_ext", "n": 4})
	check("00:12 (POL-0098 in force): external tray -> violation POL-0098 §a", v1.violations.size() == 1 and v1.violations[0].ref == "POL-0098", v1.violations)
	check("the trace explains it: tray tags vs inside_table", why_of(v1, "POL-0098").contains("receptacle_tag must be inside_table"), why_of(v1, "POL-0098"))
	check("POL-0117 is not yet issued: it is not in the trace at all", status_of(v1, "POL-0117") == "-")
	check("permanent: the compliance ledger holds it", comp().size() == 1 and comp()[0].ref == "POL-0098" and ShiftTime.format(int(comp()[0].t)) == "00:12")
	run("advance 00:34\neffect issue_policy policy=pol.0117")
	check("00:34: POL-0117 issued, POL-0098 superseded", Shift.fact("pol.0117.state") == "active" and Shift.fact("pol.0098.state") == "superseded")
	act("take", {"from": "rcpt.tray_204_ext"})
	var v2 := act("place", {"to": "rcpt.tray_204_ext", "n": 4})
	check("00:34+: the same placement now satisfies POL-0117 §b", v2.violations.is_empty() and status_of(v2, "POL-0117") == "satisfied", v2.trace)
	check("POL-0098 is traced as superseded, with by whom and when", why_of(v2, "POL-0098") == "superseded by POL-0117 at 00:34", why_of(v2, "POL-0098"))
	check("NO RETROACTIVITY: the 00:12 violation is still the only one", comp().size() == 1)
	act("place", {"to": "rcpt.table_204", "n": 1})
	check("00:34+: the table inside occupied 204 violates POL-0117 §b", comp().size() == 2 and comp()[1].ref == "POL-0117" and comp()[1].rule == "b")
	act("take", {"from": "rcpt.table_204"})
	run("do place to=rcpt.archive_tray_b n=1\neffect revoke_policy policy=pol.0117\nadvance 01:16")
	var objs: Dictionary = Shift.ws.d.tasks["task.ops_1215"].objectives
	check("the delivery mistakes were FIXED in time: deliver 4/4 and archive 1/1 hold at the audit (state-based, correctable)",
		bool(objs.deliver.ok) and bool(objs.archive.ok), "%s | %s" % [objs.deliver.detail, objs.archive.detail])
	check("...but the violations stay on record, even after the policy was revoked (action-based, permanent)", comp().size() == 2)


func _room_specific() -> void:
	run("begin 1 00:12\ndo queue_print doc=doc.q4_report version=3\ndo queue_print doc=doc.q4_report version=3")
	var v1 := act("print", {"printer": "obj.printer_01", "doc": "doc.q4_report", "version": "3", "copies": 1, "job_ref": ""})
	check("FAC-022 (Copy Room): confidential on Printer 01 -> violation", v1.violations.size() == 1 and v1.violations[0].ref == "FAC-022", v1.violations)
	check("the reason names the printer it should have been", String(v1.violations[0].why).contains("printer must be obj.printer_02, was PRINTER 01"), v1.violations[0].why)
	var v2 := act("print", {"printer": "obj.printer_02", "doc": "doc.q4_report", "version": "3", "copies": 1, "job_ref": ""})
	check("...on Printer 02 it is satisfied", v2.violations.is_empty() and status_of(v2, "FAC-022") == "satisfied")
	Shift.register_place("obj.printer_far", {"kind": "printer", "output": "rcpt.desk_tray", "tags": ["printer"], "label": "FAR PRINTER", "room": "room.desk_pod"})
	run("do queue_print doc=doc.q4_report version=3")
	var v3 := act("print", {"printer": "obj.printer_far", "doc": "doc.q4_report", "version": "3", "copies": 1, "job_ref": ""})
	check("a printer OUTSIDE the Copy Room is outside FAC-022's scope", v3.violations.is_empty() and status_of(v3, "FAC-022") == "-")
	Shift.places.erase("obj.printer_far")


func _unverified() -> void:
	run("begin 1 00:12\neffect issue_policy policy=pol.0117\ndo enter room=room.corridor_a")
	var v0 := act("enter", {"room": "room.conf_204"})
	check("UNVERIFIED: entering an EMPTY 204 is legal; following the note is noted", v0.violations.is_empty() and v0.followed_unverified == ["note.204_inside"], v0)
	check("the note never binds (its trace status is 'unverified')", status_of(v0, "note.204_inside") == "unverified")
	run("do enter room=room.corridor_a\neffect room_state room=room.conf_204 key=occupied value=true")
	var v1 := act("enter", {"room": "room.conf_204"})
	check("entering OCCUPIED 204 is decided by the real policy: POL-0117 §a (severity 2)", v1.violations.size() == 1 and v1.violations[0].ref == "POL-0117" and v1.violations[0].severity == 2 and v1.followed_unverified == ["note.204_inside"])
	check("the reason explains the condition it saw", String(v1.violations[0].why).contains("room.conf_204.occupied is true (needs eq true)"), v1.violations[0].why)
	run("do enter room=room.corridor_a")
	var v2 := act("move", {"speed_class": "walk", "room": "room.corridor_a"})
	check("NOT doing what a note says is never a violation", v2.violations.is_empty())
	check("VERIFY: the register knows POL-0117", Shift.lookup_ref("POL-0117").found and Shift.lookup_ref("pol-0117").state == "active")
	check("VERIFY: a handwritten note has no reference to find", not Shift.lookup_ref("").found and not Shift.lookup_ref("NOTE-204").found)


func _expired_and_feedback() -> void:
	run("begin 1 00:40\neffect issue_policy policy=pol.tmp_0051\ndo enter room=room.corridor_a")
	var v1 := act("move", {"speed_class": "hurry", "room": "room.corridor_a"})
	check("TMP-0051 at 00:40: hurrying in Corridor A is a (record-only) violation", v1.violations.size() == 1 and v1.violations[0].ref == "TMP-0051" and v1.violations[0].enforce == "record")
	check("FEEDBACK: even a record-only violation is stated on the HUD", hud.violation_label.text == "TMP-0051 §a · Please walk. Do not hurry in Corridor A while the floor is wet.", hud.violation_label.text)
	check("record-only sends no compliance notice", Shift.ws.d.compliance_notices.is_empty())
	run("advance 00:56")
	var v2 := act("move", {"speed_class": "hurry", "room": "room.corridor_a"})
	check("EXPIRED at 00:55: no violation, traced with its expiry", v2.violations.is_empty() and why_of(v2, "TMP-0051") == "expired at 00:55", why_of(v2, "TMP-0051"))
	check("the clock stopped at the expiry (policy transition logged at 00:55)", Shift.trace.any(func(e: Dictionary) -> bool: return e.kind == "policy" and e.what == "expired" and ShiftTime.format(int(e.t)) == "00:55"))
	run("begin 1 00:40\neffect issue_policy policy=pol.0117\neffect room_state room=room.conf_204 key=occupied value=true\ndo enter room=room.corridor_a\ndo enter room=room.conf_204")
	check("FEEDBACK (inspect): a compliance notice with time, ref, rule and text", Shift.ws.d.compliance_notices.size() == 1 and String(Shift.ws.d.compliance_notices[0].text).begins_with("COMPLIANCE NOTICE 00:40: POL-0117 §a. Employees must not enter occupied meeting rooms."), Shift.ws.d.compliance_notices)
	check("...and an inspection requested for the room it happened in (answered in Phase 10)", Shift.ws.d.usher_dispatches.size() == 1 and Shift.ws.d.usher_dispatches[0].reason == "POL-0117 §a")


func _feasibility_first() -> void:
	run("begin 1 00:40\neffect issue_policy policy=pol.0117\neffect room_state room=room.conf_204 key=occupied value=true\ndo enter room=room.corridor_a")
	var v := act("place", {"to": "rcpt.table_204", "n": 1})
	check("FEASIBILITY FIRST: an impossible action is refused before any policy (no violation)", not v.allowed and v.refused == "hands_empty" and comp().is_empty())


func _provenance() -> void:
	run("begin 1 00:12\nadvance 00:34\neffect issue_policy policy=pol.0117")
	var p: Dictionary = Shift.lookup_ref("POL-0117")
	check("PROVENANCE: ref, issuing authority, channel, issued and effective times", p.ref == "POL-0117" and p.authority == "company" and p.channel == "policy_email"
		and ShiftTime.format(int(p.issued_t)) == "00:34" and ShiftTime.format(int(p.effective_t)) == "00:34" and int(p.expires_t) == -1, p)
	var old: Dictionary = Shift.lookup_ref("POL-0098")
	check("PROVENANCE: the superseded policy says by what and when", old.state == "superseded" and old.superseded_by == "POL-0117" and ShiftTime.format(int(old.superseded_t)) == "00:34", old)
	check("the register lists the rules as written", (p.rules as Array).has("§a Employees must not enter occupied meeting rooms."))
	check("standing policies were in force from the start of the shift", ShiftTime.format(int(Shift.lookup_ref("FAC-022").effective_t)) == "00:12")
	check("facts expose policy state", Shift.fact("pol.0098.state") == "superseded" and Shift.fact("pol.0117.authority") == "company")


func _determinism() -> void:
	var probe := func() -> String:
		run("begin 5 00:40\neffect issue_policy policy=pol.0117\neffect room_state room=room.conf_204 key=occupied value=true\ndo enter room=room.corridor_a")
		return JSON.stringify(act("enter", {"room": "room.conf_204"}), "", true)
	var a: String = probe.call()
	var b: String = probe.call()
	check("DETERMINISTIC: the same state and action give the same verdict, trace included", a == b and a.contains("POL-0117"))


func _saves() -> void:
	run("begin 1 00:12\nadvance 00:34\neffect issue_policy policy=pol.0117\neffect issue_policy policy=pol.tmp_0051\neffect room_state room=room.conf_204 key=occupied value=true\ndo enter room=room.corridor_a")
	var states := func() -> String:
		var ids: Array = Shift.ws.d.policies.keys()
		ids.sort()
		return ",".join(ids.map(func(i: String) -> String: return "%s=%s" % [i, Shift.policies.state_at(i, Shift.ws.t())]))
	var before: String = states.call()
	var verdict_before := JSON.stringify(Shift.policies.evaluate({"verb": "enter", "args": {"room": "room.conf_204"}, "actor": "player"}), "", true)
	Shift.save(SAVE)
	run("advance 01:00")
	Shift.load_from(SAVE)
	check("SAVE/LOAD: every policy state is restored (active, superseded, standing)", states.call() == before, "%s vs %s" % [before, states.call()])
	check("...and the same action gets the same verdict", JSON.stringify(Shift.policies.evaluate({"verb": "enter", "args": {"room": "room.conf_204"}, "actor": "player"}), "", true) == verdict_before)
	run("advance 00:50")
	check("a temporary policy restored mid-life still expires on time", Shift.fact("pol.tmp_0051.state") == "expired")


func _notices() -> void:
	Shift.begin(1, "00:12")
	var note := world.node(&"obj.note_204") as Notice
	var fac := world.node(&"obj.notice_fac_022") as Notice
	check("notice text comes from content (FAC-022)", fac.reader_text().contains("Confidential reports must be printed on Printer 02") and fac.reader_text().contains("Reference FAC-022 · issued by Facilities · stamped"), fac.reader_text())
	check("the note says what it physically is, never 'unverified'", note.reader_text().contains("PLEASE BRING ALL DOCUMENTS INSIDE") and note.reader_text().contains("No reference number. No stamp.") and not note.reader_text().to_lower().contains("unverified"), note.reader_text())
	await _put(Vector3(12.55, 0.05, 0.9), 0.0)
	await _aim(note.global_position)
	check("aiming at the handwritten note", player.interactor.target == note)
	await _press("interact")
	check("E reads it: the read action is recorded", Shift.ws.d.read.has("obj.note_204"))
	check("the reader shows the exact text and locks the body", hud.reader.visible and hud.reader_text.text.begins_with("PLEASE BRING ALL DOCUMENTS INSIDE") and player.state == OfficePlayer.State.LOCKED)
	hud.close_reader()
	check("closing returns control", not hud.reader.visible and player.state == OfficePlayer.State.WALK)


## ACCEPTANCE (PLAN Phase 4): after POL-0117, walking into occupied 204 records a severity-2 violation citing POL-0117 §a
## and the time; placing in the external tray records none; the inspector shows the trace.
func _acceptance() -> void:
	Shift.begin(1, "00:12")
	run("advance 00:34\neffect issue_policy policy=pol.0117\neffect room_state room=room.conf_204 key=occupied value=true")
	hold_q4(4)
	var ext := world.node(&"rcpt.tray_204_ext") as Receptacle
	await _put(Vector3(12.35, 0.05, 1.4), 0.0)
	await _aim(ext.global_position)
	for i in 3:
		await _press("count_up")
	await _press("interact")
	await _press("interact")
	check("ACCEPTANCE: 4 copies in the external tray, no violation", ext.total() == 4 and comp().is_empty(), comp())
	var door := (world.node(&"obj.door_204") as DoorHandle).door
	await _put(Vector3(11.5, 0.05, 1.3), 0.0)
	await _aim(door.handle.global_position)
	await _press("interact")
	check("the door opens (nothing locks it)", door.is_open)
	await step(60)
	InputRouter.sim_hold("move_forward", true)
	for i in int(1.6 * HZ):
		await get_tree().physics_frame
	InputRouter.sim_hold("move_forward", false)
	await step(10)
	check("ACCEPTANCE: walked into 204", world.current_room == &"room.conf_204", world.current_room)
	check("ACCEPTANCE: one severity-2 violation citing POL-0117 §a at 00:34", comp().size() == 1 and comp()[0].ref == "POL-0117" and comp()[0].rule == "a" and int(comp()[0].severity) == 2 and ShiftTime.format(int(comp()[0].t)) == "00:34", comp())
	check("the HUD said so", hud.violation_label.visible and hud.violation_label.text.begins_with("POL-0117 §a · Employees must not enter occupied meeting rooms."))
	var insp := ShiftInspector.compose(Shift, 4)
	check("ACCEPTANCE: the inspector shows the verdict and its trace", insp.contains("VIOLATION 00:34 POL-0117 §a") and insp.contains("governed by POL-0117 §a") and insp.contains("POL-0117 §a APPLIED") and insp.contains("note.204_inside §a UNVERIFIED"), insp)


func _overlaps() -> void:
	run("begin 1 00:12\ndo enter room=room.corridor_a")
	var v1 := act("move", {"speed_class": "hurry", "room": "room.corridor_a"})
	check("SAME AUTHORITY, MORE SPECIFIC SCOPE wins: hurrying in Corridor A is permitted (room permit > global prohibit)", v1.violations.is_empty() and status_of(v1, "FX-WALK") == "outranked" and v1.governing.has("FX-RUSH §a"), v1.trace)
	run("do enter room=room.desk_pod")
	var v2 := act("move", {"speed_class": "hurry", "room": "room.desk_pod"})
	check("...elsewhere the global prohibit applies", v2.violations.size() == 1 and v2.violations[0].ref == "FX-WALK")
	check("the unverified voice is followed (noted), never binding", v2.followed_unverified == ["note.fx_voice"])
	run("advance 00:31")
	var v3 := act("enter", {"room": "room.archive"})
	check("COMPATIBLE but no permit: Archive after 00:30 -> FX-ARC (facilities) violation", v3.violations.size() == 1 and v3.violations[0].ref == "FX-ARC")
	run("effect set_flag flag=records_clearance")
	var v4 := act("enter", {"room": "room.archive"})
	check("HIGHER AUTHORITY wins: company permit (clearance) cancels the facilities prohibit", v4.violations.is_empty() and status_of(v4, "FX-ARC") == "outranked" and why_of(v4, "FX-ARC") == "permitted by FX-ACC §a (higher precedence)", v4.trace)


func _revoked() -> void:
	run("begin 1 00:12")
	var v1 := act("enter", {"room": "room.kitchenette"})
	check("before revocation: FX-REV applies", v1.violations.size() == 1 and v1.violations[0].ref == "FX-REV")
	run("advance 00:20\neffect revoke_policy policy=pol.fx_revocable by=Operations")
	var v2 := act("enter", {"room": "room.kitchenette"})
	check("REVOKED: no longer applies, traced with by whom and when", v2.violations.is_empty() and why_of(v2, "FX-REV") == "revoked by Operations at 00:20", why_of(v2, "FX-REV"))
	check("the violation from before the revocation stays", comp().size() == 1)


func _before_effective() -> void:
	run("begin 1 00:12\nadvance 00:20\neffect issue_policy policy=pol.fx_later")
	check("issued at 00:20, effective +10 min: PENDING until 00:30", Shift.fact("pol.fx_later.state") == "pending" and ShiftTime.format(int(Shift.lookup_ref("FX-LATER").effective_t)) == "00:30")
	run("advance 00:25")
	var v1 := act("enter", {"room": "room.conf_307"})
	check("BEFORE EFFECTIVE: entering at 00:25 is not a violation; the trace says when it starts", v1.violations.is_empty() and why_of(v1, "FX-LATER") == "not effective until 00:30", why_of(v1, "FX-LATER"))
	run("advance 00:31")
	var v2 := act("enter", {"room": "room.conf_307"})
	check("after 00:30 it applies", v2.violations.size() == 1 and v2.violations[0].ref == "FX-LATER")
	check("NO RETROACTIVITY: the 00:25 entry was never re-judged (one violation, at 00:31)", comp().filter(func(e: Dictionary) -> bool: return e.ref == "FX-LATER").size() == 1 and ShiftTime.format(int(comp().back().t)) == "00:31")


func _lock() -> void:
	run("begin 1 00:12\neffect issue_policy policy=pol.fx_lock")
	var door := (world.node(&"obj.door_copy") as DoorHandle).door
	door.close()
	await step(60)
	await _put(Vector3(5.5, 0.05, 1.9), 180.0)
	act("enter", {"room": "room.corridor_a"})
	await _aim(door.handle.global_position)
	await _press("interact")
	check("LOCK: the door stays shut", not door.is_open)
	check("...the HUD says why, with the policy", hud.refusal_label.text == "ACCESS SUSPENDED · FX-LOCK: Copy Room closed for maintenance.", hud.refusal_label.text)
	check("...and it is a refusal, not a violation", comp().is_empty() and Shift.trace.any(func(e: Dictionary) -> bool: return e.kind == "action" and e.verb == "open" and not e.allowed))
	run("effect revoke_policy policy=pol.fx_lock")
	await _press("interact")
	check("revoked: the door opens", door.is_open)


func _set_env() -> void:
	run("begin 1 00:12\neffect room_state room=room.archive key=lights value=normal\nadvance 00:20\neffect issue_policy policy=pol.fx_lights")
	check("SET_ENV on activation: Archive lights emergency", Shift.fact("room.archive.lights") == "emergency")
	run("advance 00:31")
	check("reverted when the policy expires (00:30)", Shift.fact("room.archive.lights") == "normal" and Shift.fact("pol.fx_lights.state") == "expired")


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
