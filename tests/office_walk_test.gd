extends Node
## THE SHIFT, Phase 1 tests: walk, look, interact (docs/office/PLAN.md Phase 1). Run with tools/test.sh office_walk.
## Driven through InputRouter's sim mode, the same code path as real input, on the real greybox floor.
##   pace (walk / hurry / carrying) and stopping · pitch clamp · room tracking changes exactly once per threshold
##   doors block when closed, open on E, stay shut when locked (and say why) · the aim ray is stopped by glass and walls
##   and limited by reach · paper: pick up, wheel clamps 1..N, place exactly N, placing ALL needs a second press, take back,
##   copies are conserved · tap vs hold · HUD prompt text · registry (ids unique, rooms stamped) · walking-distance budget
## Phase 3: paper lives in WorldState (a shift runs; stacks are spawned into the printers' output trays by effects).

const GREYBOX := "res://scenes/office/greybox/office_greybox.tscn"
const HZ := 120

var failed := 0
var results: Array[String] = []
var world: OfficeWorld
var player: OfficePlayer
var changes: Array = []


class ProbeIt:
	extends Interactable
	var primaries := 0
	var holds := 0
	func prompt(_ctx: Dictionary) -> Dictionary:
		return {"primary": "p", "hold": "h"}
	func primary(_ctx: Dictionary) -> void:
		primaries += 1
	func hold(_ctx: Dictionary) -> void:
		holds += 1


func check(name: String, ok: bool, detail: Variant = "") -> void:
	results.append(("PASS  " if ok else "FAIL  ") + name + ("  " + str(detail) if str(detail) != "" else ""))
	if not ok:
		failed += 1


func step(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func secs(t: float) -> void:
	await step(int(t * HZ))


func _ready() -> void:
	Game.is_test = true
	InputRouter.sim = true
	Shift.auto_clock = false
	Shift.begin(1, "00:20")
	world = (load(GREYBOX) as PackedScene).instantiate()
	world.start_seated = false          # these tests walk from the PlayerSpawn marker (the seated start: office_desk)
	add_child(world)
	player = world.player
	world.room_changed.connect(func(a: StringName, b: StringName) -> void: changes.append([String(a), String(b)]))
	await step(5)
	await _registry()
	await _pace()
	await _pitch()
	await _thresholds()
	await _doors()
	await _occlusion()
	await _paper()
	await _tap_hold()
	await _hud()
	_budget()
	Shift.end()
	Shift.auto_clock = true
	print("\n=== OFFICE WALK TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


## Place the player and let the room volumes settle; forget the room changes the jump caused.
func put(pos: Vector3, yaw: float) -> void:
	InputRouter.sim_reset()
	player.teleport(pos, yaw)
	await step(4)
	changes.clear()


func press(action: String, hold_frames := 2) -> void:
	InputRouter.sim_press(action)
	await step(hold_frames)
	InputRouter.sim_release(action)
	await step(2)


func aim(p: Vector3) -> void:
	player.look_at_point(p)
	await step(3)


func _registry() -> void:
	check("spawned in the desk pod", world.current_room == &"room.desk_pod", world.current_room)
	check("no duplicate or missing object ids", world.duplicate_ids.is_empty(), str(world.duplicate_ids))
	check("all 15 rooms registered (8 on Floor 1 incl. the lift lobby and reception, 6 on Floor 2)", world.rooms.size() == 15, str(world.rooms.keys()))
	for id in ["rcpt.tray_204_ext", "rcpt.table_204", "rcpt.archive_tray_b", "rcpt.desk_tray", "obj.door_204", "obj.door_copy",
			"obj.door_archive", "obj.door_307", "obj.printer_01", "obj.printer_02", "rcpt.printer_02_out", "rcpt.shredder"]:
		check("registered: %s" % id, world.node(id) != null)
	var ext := world.node(&"rcpt.tray_204_ext") as Receptacle
	check("the external tray sits in the corridor but serves Room 204",
		ext.room_id == &"room.corridor_a" and ext.serves_room == &"room.conf_204")
	check("the table inside 204 also serves 204 (logical destination)", (world.node(&"rcpt.table_204") as Receptacle).serves_room == &"room.conf_204")
	var stamped := true
	for r: Room in world.rooms.values():
		for it in r.find_children("*", "Interactable", true, false):
			if (it as Interactable).room_id != r.room_id:
				stamped = false
	check("every interactable inside a room carries that room's id", stamped)
	var bad_prefix: Array[String] = []
	for id: StringName in world.objects:
		if not (String(id).begins_with("obj.") or String(id).begins_with("rcpt.") or String(id).begins_with("seat.") or String(id).begins_with("npc.")):
			bad_prefix.append(String(id))       # npc.: people you can look at (conventions.md lists the prefix)
	check("object ids use the obj./rcpt./seat./npc. prefixes", bad_prefix.is_empty(), str(bad_prefix))


func _pace() -> void:
	var cfg := player.cfg
	await put(Vector3(14, 0.05, 1.5), -90.0)      # corridor, facing +x
	var classes: Array[String] = []
	player.speed_class_changed.connect(func(c: String) -> void: classes.append(c))
	InputRouter.sim_hold("move_forward", true)
	await secs(1.0)
	check("walks at walk_speed", absf(player.horizontal_speed() - cfg.walk_speed) < 0.15, "%.2f" % player.horizontal_speed())
	InputRouter.sim_hold("hurry", true)
	await secs(0.6)
	check("hurries at hurry_speed", absf(player.horizontal_speed() - cfg.hurry_speed) < 0.15, "%.2f" % player.horizontal_speed())
	_hold_paper(2)
	await secs(0.6)
	check("carrying paper caps the pace (even hurrying)", player.carry.holding() and player.horizontal_speed() <= cfg.carry_speed + 0.05, "%.2f" % player.horizontal_speed())
	_drop_paper()
	InputRouter.sim_hold("hurry", false)
	InputRouter.sim_hold("move_forward", false)
	await secs(0.25)
	check("stops within a step", player.horizontal_speed() < 0.4, "%.2f" % player.horizontal_speed())
	check("speed class went walk -> hurry -> ... -> still", classes.has("walk") and classes.has("hurry") and classes.back() == "still", str(classes))


func _pitch() -> void:
	for i in 40:
		InputRouter.sim_look(Vector2(0, -5000))
		await get_tree().process_frame
	check("looking up clamps at +89 deg", player.head.rotation.x <= deg_to_rad(89.0) + 0.001 and player.head.rotation.x > deg_to_rad(80.0), "%.1f" % rad_to_deg(player.head.rotation.x))
	for i in 40:
		InputRouter.sim_look(Vector2(0, 5000))
		await get_tree().process_frame
	check("looking down clamps at -89 deg", player.head.rotation.x >= deg_to_rad(-89.0) - 0.001, "%.1f" % rad_to_deg(player.head.rotation.x))
	player.head.rotation.x = 0.0


func _thresholds() -> void:
	await put(Vector3(-1.4, 0.05, 1.5), -90.0)   # desk pod, just short of the corridor
	check("starts in the desk pod", world.current_room == &"room.desk_pod", world.current_room)
	InputRouter.sim_hold("move_forward", true)
	await secs(1.2)
	InputRouter.sim_hold("move_forward", false)
	await step(10)
	check("crossing into the corridor changes the room exactly once", changes == [["room.desk_pod", "room.corridor_a"]], str(changes))
	InputRouter.sim_hold("move_back", true)
	await secs(1.2)
	InputRouter.sim_hold("move_back", false)
	await step(10)
	check("and back again exactly once", changes == [["room.desk_pod", "room.corridor_a"], ["room.corridor_a", "room.desk_pod"]], str(changes))


func _doors() -> void:
	var door := world.node(&"obj.door_copy").door as Door
	await put(Vector3(5.5, 0.05, 1.9), 180.0)    # corridor, facing the closed Copy Room door (+z)
	InputRouter.sim_hold("move_forward", true)
	await secs(1.5)
	InputRouter.sim_hold("move_forward", false)
	check("a closed door blocks you", player.global_position.z < 2.8 and world.current_room == &"room.corridor_a", "z %.2f" % player.global_position.z)
	await aim(door.handle.global_position)
	check("aiming at the door targets its handle", player.interactor.target == door.handle)
	check("the prompt offers Open", door.handle.prompt(player.interactor.ctx()).get("primary", "") == "Open")
	await press("interact")
	check("E opens it", door.is_open)
	await secs(0.6)
	player.rotation.y = PI
	player.head.rotation.x = 0.0
	InputRouter.sim_hold("move_forward", true)
	await secs(1.5)
	InputRouter.sim_hold("move_forward", false)
	await step(5)
	check("through the open door into the Copy Room", world.current_room == &"room.copy" and player.global_position.z > 3.4, "%s z %.2f" % [world.current_room, player.global_position.z])

	var arch := world.node(&"obj.door_archive").door as Door
	arch.locked = true
	arch.locked_reason = "Locked: Records staff only"
	await put(Vector3(17, 0.05, 2.0), 180.0)
	await aim(arch.handle.global_position)
	var p := arch.handle.prompt(player.interactor.ctx())
	check("a locked door says why, and offers nothing", not p.has("primary") and String(p.get("info", "")).contains("Records"), str(p))
	await press("interact")
	check("E does not open a locked door", not arch.is_open)
	arch.locked = false


## Put paper in the hands through the real path: a stack spawned into the desk tray, then the take action.
func _hold_paper(n: int) -> void:
	Shift.apply_effects([{"type": "spawn_stack", "doc": "doc.q4_report", "version": "2", "copies": n, "at": "rcpt.desk_tray"}])
	Shift.perform({"verb": "take", "args": {"from": "rcpt.desk_tray"}})


func _drop_paper() -> void:
	Shift.perform({"verb": "place", "args": {"to": "rcpt.desk_tray", "n": player.carry.copies()}})


func _probe(pos: Vector3, id: String) -> Receptacle:
	var r := Receptacle.new()
	r.object_id = StringName(id)
	r.display_name = "PROBE"
	world.add_child(r)
	r.global_position = pos
	return r


func _occlusion() -> void:
	# glass: Room 204's glass wall runs x 13..17 on z = 0
	var pr := _probe(Vector3(14.6, 1.2, -0.5), "rcpt.test_probe_glass")
	await put(Vector3(14.6, 0.05, 0.75), 0.0)
	await aim(pr.global_position)
	check("glass stops the aim (cannot reach through the 204 glass)", player.interactor.target == null, str(player.interactor.target))
	pr.global_position = Vector3(14.6, 1.2, 0.3)
	await aim(pr.global_position)
	check("the same object on the near side of the glass is reachable", player.interactor.target == pr)
	# wall: the solid corridor wall between the Copy Room door and its window (x 6.05..7.5; the old probe spot is now the
	# opening onto the lift lobby)
	pr.global_position = Vector3(6.7, 1.2, 3.6)
	await put(Vector3(6.7, 0.05, 2.25), 180.0)
	await aim(pr.global_position)
	check("a wall stops the aim", player.interactor.target == null)
	# reach
	pr.global_position = Vector3(8.5, 1.5, 0.75 - 2.6)
	await put(Vector3(8.5, 0.05, 2.6), 0.0)
	pr.global_position = Vector3(8.5, 1.6, 2.6 - 2.4)
	await aim(pr.global_position)
	check("beyond reach (2.4 m) is not targeted", player.interactor.target == null)
	pr.global_position = Vector3(8.5, 1.6, 2.6 - 1.3)
	await aim(pr.global_position)
	check("within reach (1.3 m) is targeted", player.interactor.target == pr)
	pr.queue_free()
	await step(2)


func _paper() -> void:
	var carry := player.carry
	Shift.apply_effects([
		{"type": "spawn_stack", "doc": "doc.q4_report", "version": "3", "copies": 5, "job_ref": "OPS-1215", "at": "rcpt.printer_02_out"},
		{"type": "spawn_stack", "doc": "doc.q4_report", "version": "2", "copies": 5, "at": "rcpt.printer_01_out"}])
	var p02 := world.node(&"rcpt.printer_02_out") as Receptacle
	var p01 := world.node(&"rcpt.printer_01_out") as Receptacle
	await put(Vector3(9.5, 0.05, 6.8), 180.0)
	await aim(p02.global_position)
	check("aiming at Printer 02's output tray", player.interactor.target == p02)
	await press("interact")
	check("picked up 5 x Q4 Report v3 (OPS-1215) from it",
		carry.copies() == 5 and carry.stack.version == "3" and carry.stack.job_ref == "OPS-1215" and p02.total() == 0)
	check("a printer's output tray takes nothing back", not p02.prompt(player.interactor.ctx()).has("primary"))
	await put(Vector3(6.0, 0.05, 6.8), 180.0)
	await aim(p01.global_position)
	var pp := p01.prompt(player.interactor.ctx())
	check("a different stack (v2) cannot be picked up on top: hands full", not pp.has("primary") and String(pp.get("info", "")).contains("full"), str(pp))

	var ext := world.node(&"rcpt.tray_204_ext") as Receptacle
	await put(Vector3(12.35, 0.05, 1.4), 0.0)
	await aim(ext.global_position)
	check("aiming at the 204 delivery tray", player.interactor.target == ext)
	for i in 8:
		await press("count_up")
	check("wheel up clamps at the copies held (5)", carry.place_n == 5, carry.place_n)
	for i in 8:
		await press("count_down")
	check("wheel down clamps at 1", carry.place_n == 1, carry.place_n)
	for i in 3:
		await press("count_up")
	var prompt_text := String(ext.prompt(player.interactor.ctx()).get("primary", ""))
	check("the prompt states the whole truth", prompt_text.contains("4 of 5") and prompt_text.contains("v3") and prompt_text.contains("OPS-1215"), prompt_text)
	await press("interact")
	check("placed exactly 4 in the 204 tray; 1 left in hand", ext.count_of("doc.q4_report", "3") == 4 and carry.copies() == 1, "%d / %d" % [ext.total(), carry.copies()])

	var tray_b := world.node(&"rcpt.archive_tray_b") as Receptacle
	(world.node(&"obj.door_archive").door as Door).open()
	await put(Vector3(18.95, 0.05, 7.7), 180.0)
	await aim(tray_b.global_position)
	check("aiming at Archive Tray B", player.interactor.target == tray_b)
	await press("interact")
	check("placing the LAST copy asks for confirmation first", carry.copies() == 1 and carry.confirm_all and tray_b.total() == 0)
	check("and the prompt says so", String(tray_b.prompt(player.interactor.ctx()).get("primary", "")).begins_with("Confirm"))
	await press("interact")
	check("second press places it", carry.copies() == 0 and tray_b.count_of("doc.q4_report", "3", "OPS-1215") == 1)
	await press("interact")
	check("empty hands take the stack back", carry.copies() == 1 and tray_b.total() == 0)
	await press("interact")
	await press("interact")
	check("and put it back (confirmed)", carry.copies() == 0 and tray_b.total() == 1)
	check("copies conserved: 4 at 204 + 1 in Tray B = the 5 printed", ext.total() + tray_b.total() + carry.copies() == 5)
	check("WorldState conservation holds (every copy ever created is somewhere)", Shift.items.check_conservation().ok, str(Shift.items.check_conservation()))


func _tap_hold() -> void:
	var probe := ProbeIt.new()
	probe.object_id = &"obj.test_probe_hold"
	world.add_child(probe)
	await put(Vector3(20, 0.05, 1.5), -90.0)
	probe.global_position = Vector3(21.2, 1.55, 1.5)
	await aim(probe.global_position)
	check("probe targeted", player.interactor.target == probe)
	await press("interact", 3)
	check("a tap fires primary (once), not hold", probe.primaries == 1 and probe.holds == 0, "%d/%d" % [probe.primaries, probe.holds])
	await press("interact", int(0.6 * HZ))
	check("holding fires hold (once), not primary", probe.primaries == 1 and probe.holds == 1, "%d/%d" % [probe.primaries, probe.holds])
	probe.queue_free()
	await step(2)


func _hud() -> void:
	check("HUD compose: E, hold E, R lines in order",
		OfficeHud.compose({"primary": "Open", "hold": "Inspect", "secondary": "Read"}) == ["[E] Open", "[hold E] Inspect", "[R] Read"])
	var hud := OfficeHud.new()
	hud.world = world
	hud.player = player
	add_child(hud)
	var tray_b := world.node(&"rcpt.archive_tray_b") as Receptacle
	await put(Vector3(18.95, 0.05, 7.7), 180.0)
	await aim(tray_b.global_position)
	await get_tree().process_frame
	await get_tree().process_frame
	check("HUD shows the live prompt for the target", hud.prompt_label.text.begins_with("[E] Take 1"), hud.prompt_label.text)
	hud.queue_free()


## PLAN Phase 1 risk: layout scale. Path from the desk to the far side of every room (along the corridor) <= 25 s walking.
func _budget() -> void:
	var spawn := (world.get_node("PlayerSpawn") as Node3D).global_position
	var entry := Vector3(0, 0, 1.5)                 # where the desk pod meets the corridor
	var worst := 0.0
	for r: Room in world.rooms.values():
		var c := r.global_position
		var far := c + Vector3(0, 0, signf(c.z - 1.5) * r.shell.size.z * 0.5)
		var d := spawn.distance_to(entry) + absf(far.x - entry.x) + absf(far.z - entry.z)
		worst = maxf(worst, d / player.cfg.walk_speed)
	check("every room is within 25 s of the desk on foot", worst <= 25.0, "%.1f s" % worst)
