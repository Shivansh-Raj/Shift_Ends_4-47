extends Node
## THE SHIFT, Phase 0 smoke tests (docs/office/PLAN.md Phase 0). Run with tools/test.sh office_smoke.
##  * the two new autoloads exist; content loads and validates; the two numbers stay distinct (design_refinement 1.1)
##  * the validator catches each class of broken content it claims to catch
##  * ShiftTime: the night is monotonic across midnight
##  * OfficeMain boots the office level headless: player camera current, HUD wired, the board reads the ticket number from content
##  * the home screen offers THE SHIFT only in dev builds, without changing the runner's launch plans or default focus
##  * the office input actions exist
##  * BANNED DEPENDENCIES: no code under src/office references the runner (docs/office/conventions.md)

const BANNED := ["\\bRules\\.", "\\bRunLevel\\b", "\\bPlayerCombat\\b", "\\bTrainingDummy\\b", "\\bPursuer\\b",
	"Game\\.run_mode", "Game\\.gravity_dir", "Game\\.assist_speed", "Game\\.brutality"]

var failed := 0
var results: Array[String] = []


func check(name: String, ok: bool, detail := "") -> void:
	results.append(("PASS  " if ok else "FAIL  ") + name + ("  " + detail if detail != "" else ""))
	if not ok:
		failed += 1


func _ready() -> void:
	Game.is_test = true
	_autoloads_and_content()
	_validator_catches()
	_time()
	_input_actions()
	_banned_dependencies()
	await _office_boot()
	await _menu()
	print("\n=== OFFICE SMOKE TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func _autoloads_and_content() -> void:
	check("autoload Content exists", get_node_or_null("/root/Content") != null)
	check("autoload Shift exists", get_node_or_null("/root/Shift") != null)
	Content.load_all()
	check("content validates", Content.errors.is_empty(), str(Content.errors))
	check("employee ID is 0447", Content.employee_id() == "0447")
	check("ticket number is 0445", Content.ticket_number() == "0445")
	check("employee ID and ticket number are distinct", Content.employee_id() != Content.ticket_number())
	check("authority ranks: company > facilities > unverified",
		Content.authority_rank("company") > Content.authority_rank("facilities") and Content.authority_rank("facilities") > Content.authority_rank("unverified"))
	check("department:<id> authorities rank as department", Content.authority_rank("department:operations") == Content.authority_rank("department"))


## Feed the validator broken data through a scratch copy of its state, then restore the real content.
func _validator_catches() -> void:
	var real_files := Content.files.duplicate(true)
	var real_narr := Content.narrative.duplicate(true)
	var real_clock := Content.clock.duplicate(true)
	Content.files = {"res://content/x.json": {"id": "task.x"}}
	check("validator: missing _doc is reported", _has(Content.validate(), "missing _doc"))
	Content.files = {"res://content/x.json": {"_doc": "", "id": "banana"}}
	check("validator: unknown id prefix is reported", _has(Content.validate(), "no known prefix"))
	Content.files = {}
	Content.narrative = {"employee_id": "0447", "ticket_number": "0447"}
	check("validator: merged numbers are reported", _has(Content.validate(), "must stay distinct"))
	Content.narrative = real_narr
	Content.clock = {"shift_start": "25:00", "stall_at": "04:44", "collapse_at": "04:47", "real_seconds_per_game_minute": 12.0}
	check("validator: bad clock time is reported", _has(Content.validate(), "shift_start"))
	Content.files = real_files
	Content.narrative = real_narr
	Content.clock = real_clock
	check("validator: real content still validates after the probes", Content.validate().is_empty())


func _has(errs: PackedStringArray, needle: String) -> bool:
	for e in errs:
		if e.contains(needle):
			return true
	return false


func _time() -> void:
	var start := Content.shift_start_s()
	check("shift starts at 23:00 = 82800", start == 82800)
	check("23:00 -> 82800", Content.time("23:00") == 82800)
	check("00:15 is after midnight -> 87300", Content.time("00:15") == 87300)
	check("01:00 -> 90000", Content.time("01:00") == 90000)
	check("04:47 (collapse) -> 103620", Content.time("04:47") == 103620)
	check("the night is monotonic: 23:59 < 00:00 < 04:44 < 04:47",
		Content.time("23:59") < Content.time("00:00") and Content.time("00:00") < Content.time("04:44") and Content.time("04:44") < Content.time("04:47"))
	check("relative +00:10 from 00:15", Content.time("+00:10", Content.time("00:15")) == Content.time("00:25"))
	check("bad time -> -1", Content.time("7pm") == -1 and Content.time("24:00") == -1 and Content.time("12:60") == -1)
	check("format 90000 -> 01:00", ShiftTime.format(90000) == "01:00")
	check("format 12h 87300 -> 12:15 AM", ShiftTime.format_12h(87300) == "12:15 AM")
	check("format 12h 82800 -> 11:00 PM", ShiftTime.format_12h(82800) == "11:00 PM")


func _input_actions() -> void:
	for a in ["interact", "secondary", "phone", "put_away", "hurry", "count_up", "count_down"]:
		check("input action %s exists" % a, InputMap.has_action(a))


func _banned_dependencies() -> void:
	var offenders: Array[String] = []
	var res: Array[RegEx] = []
	for pat: String in BANNED:
		var r := RegEx.new()
		r.compile(pat)
		res.append(r)
	var files := _gd_files("res://src/office")
	for path in files:
		var n := 0
		for line in FileAccess.get_file_as_string(path).split("\n"):
			n += 1
			var code := line.split("#")[0]          # comments may name the runner (to say "never use it")
			for r in res:
				if r.search(code) != null:
					offenders.append("%s:%d %s" % [path, n, line.strip_edges()])
	var probe := ["var g := Rules.mod(\"gravity_scale\")", "var l: RunLevel", "Game.run_mode = true", "if p is TrainingDummy:"]
	var caught := 0
	for line: String in probe:
		for r in res:
			if r.search(line) != null:
				caught += 1
				break
	check("the scan really catches runner references (self-check)", caught == probe.size(), "%d/%d" % [caught, probe.size()])
	var clean := ["## never use Rules or RunLevel here", "var rules_text := \"Rules\""]
	var false_hits := 0
	for line: String in clean:
		for r in res:
			if r.search(line.split("#")[0]) != null:
				false_hits += 1
	check("the scan ignores comments and plain words", false_hits == 0)
	check("src/office has scripts to scan", files.size() >= 4, str(files.size()))
	check("no src/office code references the runner", offenders.is_empty(), "\n    ".join(offenders))


func _gd_files(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var d := DirAccess.open(dir_path)
	if d == null:
		return out
	for sub in d.get_directories():
		out.append_array(_gd_files(dir_path + "/" + sub))
	for f in d.get_files():
		if f.ends_with(".gd"):
			out.append(dir_path + "/" + f)
	return out


func _office_boot() -> void:
	var om := OfficeMain.new()
	add_child(om)
	for i in 5:
		await get_tree().process_frame
	check("OfficeMain builds a PixelView", om.view != null and om.view.viewport != null)
	var lvl := om.level()
	check("the office level is loaded inside the view", lvl != null and lvl.get_parent() == om.view.viewport)
	var w := om.world()
	check("the level is the office world with a player", w != null and w.player != null)
	check("the player's camera is current", w != null and w.player.camera.current)
	check("OfficeMain built the HUD for that player", om.hud != null and om.hud.player == w.player)
	var boards := lvl.find_children("*", "ServingBoard", true, false) if lvl else []
	check("NOW SERVING board reads the ticket number from content",
		boards.size() == 1 and (boards[0] as Label3D).text.ends_with(Content.ticket_number()), str(boards.size()))
	check("Shift is active while the office runs", Shift.active)
	om.set_paused(true)
	check("pause card pauses the tree", get_tree().paused and om.pause_card.visible)
	om.set_paused(false)
	check("resume unpauses", not get_tree().paused and not om.pause_card.visible)
	om.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	check("leaving the office ends the shift", not Shift.active)


func _menu() -> void:
	var dev0 := Game.dev
	Progress.path = "user://progress_officesmoke.json"
	Progress.load_file()
	Game.dev = true
	var m1 := MainMenu.new()
	add_child(m1)
	await get_tree().process_frame
	await get_tree().process_frame
	check("dev build: THE SHIFT is on the home screen", m1._buttons.has("shift"))
	check("default focus is THE SHIFT (the main game, 2026-12-26)", (m1._buttons.shift as Button).has_focus())
	var got: Array[String] = []
	m1.chosen.connect(func(i: String) -> void: got.append(i))
	(m1._buttons.shift as Button).pressed.emit()
	check("choosing THE SHIFT emits intent 'shift'", got == ["shift"])
	m1.queue_free()
	Game.dev = false
	var m2 := MainMenu.new()
	add_child(m2)
	await get_tree().process_frame
	check("release build: THE SHIFT is there too (finalised), with no DEV label", m2._buttons.has("shift") and not (m2._buttons.shift as Button).text.to_lower().contains("dev"))
	m2.queue_free()
	Game.dev = dev0
	check("runner launch plans unchanged",
		MainMenu.resolve("endless") == {"run_mode": true, "prologue": false, "tutorial": false}
		and MainMenu.resolve("story") == {"run_mode": true, "prologue": true, "tutorial": false})
	await get_tree().process_frame
