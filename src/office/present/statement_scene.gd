class_name StatementScene
extends Node
## H7: The Statement, played (docs/office/horror_direction.md). The exit statement form at your desk: you type; grey
## suggestions complete your night (Tab accepts). Then, once:
##   1  the building's hum drops out (a missing sound)
##   2  keys move under your resting hands (you are not typing)
##   3  the text goes on by itself: "He stops typing." "He looks at the desk pod." (your view turns, 0.6 s, your look
##      ignored) "He stands up." (your body stands, 0.8 s)
##   4  standing, you see the pod's other monitors wake one by one, each with your statement on it, in your words; one
##      chair rolls at the far end of the pod. Nothing is there.
##   5  "He sits down." Control is yours (sit, or not). The statement is filed in your name (a clock-out requirement, met);
##      suggestions never come back.
## THE RULES: the body is held for at most LOCK_MAX seconds in total, every hold has a timer that releases it, it happens
## once (flag stm.done, saved), and nothing in it touches the work beyond filing the statement.

const LOCK_MAX := 1.5
const ESCALATE_ACCEPTED := 3
const ESCALATE_CHARS := 160
const ESCALATE_SECS := 75.0
const TYPE_SECS := 0.045          ## per character, when the text goes on by itself

var world: OfficeWorld
var hud: OfficeHud
var text := ""
var stage := 0                    ## 0 typing · 1 the hum gone · 2 keys moving · 3 writing itself · 4 done
var accepted := 0
var locked_total := 0.0           ## seconds the body has been held (tests: never more than LOCK_MAX)
var _sug: Array[String] = []
var _sug_i := 0
var _started_ms := -1
var _edit: TextEdit
var _hint: Label
var _lock_t := -1.0               ## > 0 while holding the body (counts down: the guaranteed release)
var _busy := false
var _look_to := Vector3.INF


func _ready() -> void:
	add_to_group("statement_scene")
	Shift.state_restored.connect(_reset)
	Shift.shift_started.connect(_reset)


func _reset() -> void:
	text = String(Shift.ws.d.get("statement", "")) if Shift.ws else ""
	stage = 4 if (Shift.ws and Shift.ws.flag("stm.done")) else 0
	accepted = 0
	_sug.clear()
	_sug_i = 0
	_started_ms = -1
	_release()


func predictive() -> bool:
	return stage == 0 and Shift.active and not Shift.ws.flag("stm.no_predict")


func suggestion() -> String:
	if not predictive():
		return ""
	if _sug.is_empty():
		_sug = Statement.lines(Shift)
	return _sug[_sug_i] if _sug_i < _sug.size() else ""


## The workstation's statement view hands over its widgets each time it is rebuilt (the text lives here, not there).
func bind(edit: TextEdit, hint: Label) -> void:
	_edit = edit
	_hint = hint
	_edit.text = text
	_edit.set_caret_line(_edit.get_line_count() - 1)
	_edit.set_caret_column(_edit.get_line(_edit.get_line_count() - 1).length())
	_edit.editable = stage == 0
	_edit.text_changed.connect(func() -> void:
		if stage == 0:
			text = _edit.text
			if _started_ms < 0:
				_started_ms = Time.get_ticks_msec())
	_edit.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventKey and (e as InputEventKey).pressed and (e as InputEventKey).keycode == KEY_TAB:
			accept()
			_edit.accept_event())
	_show_hint()


func _show_hint() -> void:
	if _hint == null or not is_instance_valid(_hint):
		return
	var s := suggestion()
	_hint.text = ("Tab: " + s) if s != "" else ("Filed in your name." if Shift.active and Shift.ws.flag("stm.filed") else "")


## Tab: the grey suggestion becomes your words.
func accept() -> void:
	var s := suggestion()
	if s == "":
		return
	text = (text.strip_edges() + " " + s).strip_edges() if text.strip_edges() != "" else s
	accepted += 1
	_sug_i += 1
	if _started_ms < 0:
		_started_ms = Time.get_ticks_msec()
	_sync_edit()
	_show_hint()


func _sync_edit() -> void:
	if _edit and is_instance_valid(_edit):
		_edit.text = text
		_edit.set_caret_line(_edit.get_line_count() - 1)
		_edit.set_caret_column(_edit.get_line(_edit.get_line_count() - 1).length())


func _process(dt: float) -> void:
	if _lock_t > 0.0:                                  # the guaranteed release
		_lock_t -= dt
		locked_total += dt
		if _lock_t <= 0.0:
			_release()
	if stage != 0 or not Shift.active or Shift.ws.flag("stm.done"):
		return
	var due := accepted >= ESCALATE_ACCEPTED or text.length() >= ESCALATE_CHARS or (_started_ms >= 0 and (Time.get_ticks_msec() - _started_ms) / 1000.0 >= ESCALATE_SECS)
	if due and not _busy:
		_busy = true
		_escalate()


func _escalate() -> void:
	Shift.ws.set_flag("stm.done")                      # once (saved): from here it plays out
	stage = 1
	_show_hint()
	if _edit and is_instance_valid(_edit):
		_edit.editable = false
	Shift.apply_effects([{"type": "hum", "state": "missing", "secs": 60}])      # 1  the building goes quiet
	await get_tree().create_timer(1.8).timeout
	stage = 2                                          # 2  keys move under your resting hands
	var p := world.player
	for i in 12:
		if p and p.hands:
			p.hands.key_tap(randf())
		if i % 3 == 0:
			Juice.play("pr_type", -20.0, randf_range(0.9, 1.1))
		await get_tree().create_timer(0.13).timeout
	stage = 3                                          # 3  the text goes on by itself
	await _write(Statement.CONTINUATION[0])
	await get_tree().create_timer(0.5).timeout
	await _write(Statement.CONTINUATION[1])
	_look_at_pod()
	await get_tree().create_timer(0.75).timeout
	await _write(Statement.CONTINUATION[2])
	_stand()
	await get_tree().create_timer(1.0).timeout
	await _monitors()                                  # 4  the pod's monitors, one by one; one chair
	await get_tree().create_timer(1.2).timeout
	await _write(Statement.FINAL)                      # 5  and it is filed
	Shift.perform({"verb": "file_statement", "args": {"text": text.substr(0, 2000)}})
	stage = 4
	_show_hint()


func _write(line: String) -> void:
	text = (text.strip_edges() + " ").lstrip(" ")
	for ch in line:
		text += ch
		_sync_edit()
		await get_tree().create_timer(TYPE_SECS).timeout
	text += " "
	_sync_edit()


## Hold the body for `secs` (never past LOCK_MAX in total); the timer in _process always releases it.
func _hold(secs: float) -> void:
	var allowed := maxf(0.0, LOCK_MAX - locked_total)
	if allowed <= 0.0 or world == null or world.player == null:
		return
	_lock_t = minf(secs, allowed)
	world.player.set_locked(true)


func _release() -> void:
	_lock_t = -1.0
	if world and world.player and world.player.state == OfficePlayer.State.LOCKED:
		world.player.set_locked(false)


func _look_at_pod() -> void:
	var p := world.player
	if hud and hud.focus_view and hud.focus_view.visible:
		hud.leave_focus()
	p.set_focus(false)
	_hold(0.6)
	var room := world.rooms.get(StringName(Shift.desk_room())) as Room
	var to := (room.global_position if room else p.global_position) + Vector3(-2.0, 1.1, -1.0)
	var facing := _screens().filter(func(n: Inspectable) -> bool:        # the monitors whose screens you will see wake
		return n.global_basis.z.dot((p.global_position - n.global_position).normalized()) > 0.2)
	if not facing.is_empty():
		var c := Vector3.ZERO
		for n: Inspectable in facing:
			c += n.global_position
		to = c / float(facing.size())
	_look_to = to
	var from := p.camera.global_position - p.camera.global_basis.z * 3.0
	var t := create_tween()
	t.tween_method(func(k: float) -> void: p.look_at_point(from.lerp(to, k)), 0.0, 1.0, 0.6).set_trans(Tween.TRANS_SINE)


func _stand() -> void:
	var p := world.player
	_release()
	if p.seat:
		p.stand_up()
		Juice.play("pr_chairroll", -10.0, 1.0)
	_hold(0.8)
	if _look_to != Vector3.INF:                        # standing, still facing the pod (its monitors)
		var t := create_tween()
		t.tween_interval(0.05)
		t.tween_method(func(_k: float) -> void: p.look_at_point(_look_to), 0.0, 1.0, 0.7)


## The other monitors in the pod wake, one by one, with your statement on them; then one chair, at the far end.
func _screens() -> Array:
	return world.find_children("*", "Inspectable", true, false).filter(func(n: Inspectable) -> bool:
		return n.screen and world.rooms.has(StringName(Shift.desk_room())) and (world.rooms[StringName(Shift.desk_room())] as Room).contains(n.global_position))


func _monitors() -> void:
	var screens: Array = _screens()
	screens.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(world.player.global_position) < b.global_position.distance_to(world.player.global_position))
	for s: Inspectable in screens:
		s.show_statement(text)
		Juice.play("pr_coin", -24.0, 0.5)
		await get_tree().create_timer(0.35).timeout
	if not screens.is_empty():
		var far: Node3D = screens.back()
		var roll := AudioStreamPlayer3D.new()
		roll.stream = SfxSynth.get_sfx("pr_chairroll")
		roll.volume_db = -2.0
		roll.unit_size = 4.0
		far.add_child(roll)
		roll.play()
		roll.finished.connect(roll.queue_free)
