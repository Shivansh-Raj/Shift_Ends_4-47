extends Node
## THE SHIFT R1: the Replay, lightweight (docs/office/horror_direction.md condition 3), through the real OfficeMain.
##   memory    your route is remembered as sparse breadcrumbs (saved); prints and rides too
##   distant   the figure stands on YOUR route from 15–120 min ago, out of view (no pop-in), seen, then steps on along your
##             route; it never comes toward you; unseen, it lapses by itself
##   desk      seated at YOUR desk while you are far and not looking; seen -> the pod flickers and it is gone
##   printer   your own job again in the printer's log, released by 0447: LOGGED, never printed (counts for nothing)
##   lift      the button for the floor you were about to choose is already lit
##   rules     one sighting per 20 minutes (group gap), never while busy, save/load keeps it all
## Run with tools/test.sh office_r1.

const SAVE := "user://shift_r1test.json"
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
	check("the four Replay beats validate", Content.errors.is_empty() and ["beat.replay_distant", "beat.replay_desk", "beat.replay_printer", "beat.replay_lift"].all(
		func(b: String) -> bool: return Content.beats.has(b)), str(Content.errors))
	check("a replay effect with an unknown stage is rejected", not Effects.check_shape({"type": "replay", "stage": "chase"}, "x").is_empty())
	om = OfficeMain.new()
	add_child(om)
	Shift.auto_clock = false
	await _frames(6)
	world = om.world()
	p = world.player
	p.stand_up(true)
	await _memory()
	await _distant()
	await _unseen()
	await _desk()
	await _printer()
	await _lift()
	_rules()
	Shift.end()
	Shift.auto_clock = true
	print("\n=== OFFICE R1 TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func run(lines: Array) -> void:
	for l: String in lines:
		ActionScript.execute(l, Shift)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Fire a beat now, as the director would at a minute tick (its cues reach the presentation at once).
func fire(id: String) -> void:
	Shift.horror.fire(id)
	Shift._flush_notes()


func rv() -> ReplayView:
	return om.replay_view


## Walk the player (physically) along points, a few frames each, so the ReplayView records breadcrumbs.
func walk(points: Array) -> void:
	for pt: Vector3 in points:
		p.teleport(pt, 90.0)
		await _frames(2)


func corridor_walk() -> void:
	var pts := []
	for i in 12:
		pts.append(Vector3(1.0 + i * 1.6, 0.05, 1.5))     # Corridor A, eastward (toward the Copy Room and the Archive)
	await walk(pts)


func _memory() -> void:
	run(["begin 1 00:00", "do enter room=room.corridor_a"])
	await corridor_walk()
	var tr: Array = Shift.replay.st().track
	check("walking leaves breadcrumbs (about one per 1.5 m, with time and room)", tr.size() >= 10 and String(tr.back()[5]) == "room.corridor_a", tr.size())
	check("not old enough yet: nothing to echo", int(Shift.fact("replay.echo_points")) == 0)
	run(["do enter room=room.desk_pod", "advance 00:20"])
	check("20 minutes later, from the desk pod, the corridor route can be echoed", int(Shift.fact("replay.echo_points")) >= 10, Shift.fact("replay.echo_points"))


func _look_away_at_desk_pod() -> void:
	p.teleport(Vector3(-8.0, 0.05, 0.5), 90.0)           # facing west, away from the corridor
	await _frames(3)


func _distant() -> void:
	await _look_away_at_desk_pod()
	fire("beat.replay_distant")
	await _frames(60)
	var f := rv().figure
	check("DISTANT: a figure is placed (standing, you: 'self')", f != null and f.standing and f.who == "self")
	if f == null:
		return
	var d := Vector2(f.global_position.x - p.global_position.x, f.global_position.z - p.global_position.z).length()
	var on_route := (Shift.replay.echo_points() as Array).any(func(e: Array) -> bool: return Vector3(float(e[1]), float(e[2]), float(e[3])).distance_to(f.global_position) < 0.01)
	check("...on a point of your own route from at least 15 minutes ago, 7-22 m away", on_route and d >= 7.0 and d <= 22.0, d)
	check("...where you were not looking (no pop-in)", rv()._angle_off_view(rv()._figure_head()) >= ReplayView.OUT_OF_VIEW_DEG)
	p.look_at_point(rv()._figure_head())
	var dists: Array[float] = []
	for i in 400:
		await get_tree().physics_frame
		if rv().figure:
			dists.append(Vector2(rv().figure.global_position.x - p.global_position.x, rv().figure.global_position.z - p.global_position.z).length())
		if rv().phase == "leaving":
			break
	check("seen for a moment: it steps on (along your route)", rv().phase == "leaving" or rv().figure == null, rv().phase)
	var log: Array = Shift.replay.st().log
	check("...the sighting is recorded as SEEN, naming what of yours it replayed", not log.is_empty() and bool(log.back().seen) and String(log.back().ref).begins_with("your route at"), log.back() if not log.is_empty() else "")
	for i in 2000:
		await get_tree().physics_frame
		if rv().figure:
			dists.append(Vector2(rv().figure.global_position.x - p.global_position.x, rv().figure.global_position.z - p.global_position.z).length())
		else:
			break
	var never_closer := true
	for i in range(1, dists.size()):
		if dists[i] < dists[i - 1] - 0.06:
			never_closer = false
	check("it never came toward you, and it is gone", never_closer and rv().figure == null, "%d samples" % dists.size())


func _unseen() -> void:
	run(["advance +1"])
	await _look_away_at_desk_pod()
	Shift.replay.st().active = {}
	fire("beat.replay_distant")
	await _frames(60)
	check("UNSEEN: placed out of view", rv().figure != null, [rv().phase, rv().stage, Shift.replay.echo_points().size(), Shift.ws.d.player.room, Shift.fact("replay.active")])
	Shift.advance_game(ReplayEngine.STAGE_SECS.distant + 5)
	await _frames(3)
	var log: Array = Shift.replay.st().log
	check("...never looked at, it lapses by itself (recorded unseen, the figure gone)", rv().figure == null and not bool(log.back().seen) and String(Shift.fact("replay.active")) == "", log.back())


func _desk() -> void:
	run(["advance 01:05", "do enter room=room.corridor_a"])
	p.teleport(Vector3(15.0, 0.05, 1.5), -90.0)          # far down Corridor A, facing east, away from the pod
	await _frames(3)
	fire("beat.replay_desk")
	await _frames(60)
	var f := rv().figure
	var desk := world.find_child("YourDesk", true, false) as DeskStation
	check("DESK: seated at YOUR desk (not standing), while you are far away and not looking", f != null and not f.standing
		and f.global_position.distance_to(desk.seat.global_position) < 0.01, [rv().phase, rv().stage, Shift.fact("replay.active"), p.global_position])
	if f == null:
		return
	p.look_at_point(rv()._figure_head())
	for i in 500:
		await get_tree().physics_frame
		if rv().figure == null:
			break
	check("seen: the pod's lights flicker and the chair is empty", rv().figure == null and String(Shift.fact("room.desk_pod.lightfx")) == "flicker",
		Shift.fact("room.desk_pod.lightfx"))
	check("...recorded as seen at 'your desk'", String((Shift.replay.st().log as Array).back().ref) == "your desk")


func _printer() -> void:
	run(["begin 1 00:12", "advance 00:16", "do queue_print doc=doc.q4_report version=3", "do enter room=room.corridor_a", "do enter room=room.copy",
		"do print printer=obj.printer_02 doc=doc.q4_report version=3 copies=5 job_ref=OPS-1215", "advance +2", "do enter room=room.corridor_a"])
	check("your own print is remembered", (Shift.replay.st().prints as Array).size() == 1)
	run(["advance 01:50"])
	var before := Shift.printing.printed_under("OPS-1215", "doc.q4_report", "3")
	var status_before := String(Shift.task_status("task.ops_1215").code)
	var jobs := (Shift.ws.d.print_jobs as Array).size()
	fire("beat.replay_printer")
	var j: Dictionary = (Shift.ws.d.print_jobs as Array).back()
	check("PRINTER: your job again in the log, released by 0447 now", (Shift.ws.d.print_jobs as Array).size() == jobs + 1 and String(j.by) == "0447"
		and String(j.job_ref) == "OPS-1215" and int(j.copies) == 5 and int(j.t_sent) == Shift.ws.t())
	check("...LOGGED, never printed: no paper, no count, the assignment unchanged",
		JSON.stringify(Shift.printing.printed_under("OPS-1215", "doc.q4_report", "3")) == JSON.stringify(before)
		and String(Shift.task_status("task.ops_1215").code) == status_before and String(j.status) == "logged")
	await _frames(3)
	var printer: Printer = world.find_children("*", "Printer", true, false).filter(func(n: Printer) -> bool: return n.object_id == &"obj.printer_02").front()
	check("...the printer's display says so (USER 0447)", printer.display.text.contains("USER 0447"), printer.display.text)
	var info := String(printer.panel.prompt({}).get("info", ""))
	check("...and its panel log: released at 1:50 AM by user 0447 (reading it is the sighting)", info.contains("user 0447") and info.contains("1:50 AM")
		and bool((Shift.replay.st().log as Array).back().seen), info.replace("\n", " | ") + " " + str((Shift.replay.st().log as Array).back()))


func _lift() -> void:
	run(["begin 1 01:40", "do enter room=room.lobby_1", "do take_item item=item.access_card", "do call_lift lift=obj.lift_a floor=1", "do ride lift=obj.lift_a to=2", "do ride lift=obj.lift_a to=1"])
	check("your rides are remembered", (Shift.replay.st().rides as Array).size() == 2, Shift.replay.st().rides)
	run(["advance 01:50"])
	fire("beat.replay_lift")
	var lift: Elevator = world.find_children("*", "Elevator", true, false).filter(func(n: Elevator) -> bool: return n.object_id == &"obj.lift_a").front()
	lift._place_car(0)
	lift.floor_i = 0
	lift.state = "idle"
	p.teleport(lift.car.global_position + Vector3(0, 0.1, 0), 0.0)
	await _frames(4)
	var lit := lift.buttons[1].material_override as StandardMaterial3D
	check("LIFT: step in and the button for floor 2 is already lit (and chosen)", lift._echo_lit == 1 and lit != null and lit.emission_energy_multiplier >= 2.0 and lift.selected == 1)
	await _frames(150)
	p.teleport(lift.car.global_position + Vector3(0, 0.1, 3.0), 0.0)
	await _frames(3)
	check("...it goes out when you step out (recorded as seen)", lift._echo_lit < 0 and bool((Shift.replay.st().log as Array).back().seen)
		and (Shift.replay.st().lift_echo as Dictionary).is_empty())


func _rules() -> void:
	run(["begin 1 00:00"])
	for i in 30:
		Shift.replay.st().track.append([i * 20, 2.0 + i, 0.05, 1.5, 0.0, "room.corridor_a"])
	run(["do enter room=room.desk_pod", "advance 01:10"])
	Shift.ws.d.replay.track.append([Shift.ws.t() - 400, -6.0, 0.05, 1.5, 0.0, "room.desk_pod"])
	check("away from the desk is a fact the desk stage waits for", int(Shift.fact("replay.away_s")) == 0)
	run(["do enter room=room.corridor_a"])
	check("...(seconds since you were last in the pod)", int(Shift.fact("replay.away_s")) >= 180, Shift.fact("replay.away_s"))
	Shift.horror.fire("beat.replay_distant")
	Shift.replay.report("distant", true)
	Shift.advance_game(600)
	var el := Shift.horror.eligible()
	check("one sighting per 20 minutes: 10 minutes later no Replay beat is eligible", not el.any(func(b: String) -> bool: return b.begins_with("beat.replay")), el)
	Shift.advance_game(700)
	el = Shift.horror.eligible()
	check("...after 20 minutes the next one may come", el.any(func(b: String) -> bool: return b.begins_with("beat.replay")), el)
	Shift.set_busy("workstation", true)
	check("never while you are busy (the director's rule covers the Replay)", Shift.horror.blocked().begins_with("busy"))
	Shift.set_busy("workstation", false)
	om.save_shift(SAVE)
	var track_n := (Shift.replay.st().track as Array).size()
	var log_n := (Shift.replay.st().log as Array).size()
	run(["begin 2 23:00"])
	Shift.load_from(SAVE)
	check("SAVE/LOAD keeps your route, prints, rides and the sightings", (Shift.replay.st().track as Array).size() == track_n and (Shift.replay.st().log as Array).size() == log_n)
