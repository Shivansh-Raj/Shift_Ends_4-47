class_name PanelSequence
extends CanvasLayer
## THE NIGHT SHIFT player (doc 18): plays a comic made of panels, page by page.
##   * data: a JSON file (config/prologue.json; fragments use the same format, see Fragment panels in story-3)
##   * each panel is a camera into a shared 3D SET (rendered through shaders/comic.gdshader), OR drawn PNG layers
##     (an illustrator's drop-in: "layers": [{"png": "res://...", "depth": 0.0..1.0}]); lettering sits on top
##   * the "page camera" frames the active panel; earlier panels on the page stay, frozen, like a printed page
##   * SPACE / ENTER / click: show the rest of the lettering, then the next panel.  ESC twice: skip.
##   * settings: a panel's "variants" are merged in for Disturbing imagery OFF ("disturbing_off") and Comfort ("comfort")
## The tree is paused while it plays (the run waits behind it); everything here runs with PROCESS_MODE_ALWAYS.

signal finished(skipped: bool)
signal panel_started(index: int)
signal handoff                       ## the last panel's zoom has filled the screen: the caller fades into the game

const PAGE := Vector2(1920, 1080)
const GUTTER_COL := Color(0.93, 0.9, 0.83)
const FRAME_FILL := 0.9              ## the active panel fills this much of the screen (the limiting side)
const MOVE_S := 0.55                 ## page-camera move between panels
const GLANCE_S := 1.1                ## at the end of a page: the whole page, briefly
const TURN_S := 0.45
const SKIP_WINDOW := 2.5             ## the second Esc must come within this

var data := {}
var panels: Array = []               ## resolved (variants applied), in order
var pages: Array = []
var stage: Node                      ## the 3D set: build(world_root), apply(panel), animate(panel, t, dt)
var speed := 1.0                     ## tests run faster
var replay := false                  ## from the Counter / Esc: no hand-off into the run, just back
var render_panels := true            ## false in headless tests: no SubViewports
var index := -1
var t := 0.0                         ## time in the current panel
var skipped := false
var done := false
var played: Array[String] = []       ## what played (tests)

var handoff_on_replay := false       ## THE SHIFT's opening: a replay (no runner flags touched) that still zooms through its last panel
var _root: Control
var _desk: ColorRect
var _page: Control
var _page_i := -1
var _views := {}                     ## panel index -> PanelView
var _world_vp: SubViewport
var _phase := "move"                 ## move | play | glance | turn | handoff | out
var _phase_t := 0.0
var _cam_from := Transform2D()
var _cam_to := Transform2D()
var _skip_t := -1.0
var _hint: Label
var _audio: StoryAudio


static func load_data(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var j: Variant = JSON.parse_string(f.get_as_text())
	return j if j is Dictionary else {}


## Merge a panel's settings variants into it (shallow: a variant's keys replace the panel's).
static func resolve(panel: Dictionary, disturbing: bool, comfort: bool) -> Dictionary:
	var p := panel.duplicate(true)
	var v: Dictionary = panel.get("variants", {})
	if not disturbing and v.has("disturbing_off"):
		p.merge(v.disturbing_off, true)
	if comfort and v.has("comfort"):
		p.merge(v.comfort, true)
	p.erase("variants")
	return p


func setup(path: String, set_node: Node = null) -> void:
	data = load_data(path)
	pages = data.get("pages", [])
	panels.clear()
	for pg: Dictionary in pages:
		for pn: Dictionary in pg.panels:
			var r := resolve(pn, Game.disturbing, Game.comfort_roll)
			r["_page"] = pages.find(pg)
			panels.append(r)
	stage = set_node


func total_time() -> float:
	var s := 0.0
	for p: Dictionary in panels:
		s += float(p.get("dur", 8.0))
	return s


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	_desk = ColorRect.new()
	_desk.color = Color(0.035, 0.035, 0.04)
	_desk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_desk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_desk)
	_hint = Label.new()
	_hint.add_theme_font_size_override("font_size", 16)
	_hint.add_theme_color_override("font_color", Color(0.8, 0.78, 0.72))
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_hint.offset_left = -520; _hint.offset_top = -36; _hint.offset_right = -18; _hint.offset_bottom = -10
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.text = "SPACE  next        ESC  skip"
	_root.add_child(_hint)
	_audio = StoryAudio.new()
	add_child(_audio)
	if render_panels and stage:
		_world_vp = SubViewport.new()
		_world_vp.world_3d = World3D.new()       # shared by every panel's viewport (own_world_3d would hide it)
		_world_vp.size = Vector2i(4, 4)
		_world_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(_world_vp)
		_world_vp.add_child(stage)
		if stage.has_method("build"):
			stage.build()
	if panels.is_empty():
		_finish(false)
		return
	_go(0)


func _go(i: int) -> void:
	if i >= panels.size():
		_finish(false)
		return
	var p: Dictionary = panels[i]
	var prev := index
	if prev >= 0 and prev != i and _views.has(prev):
		(_views[prev] as PanelView).freeze()
	index = i
	t = 0.0
	if int(p._page) != _page_i:
		_new_page(int(p._page))
		_set_cam(_frame_of(i), true)
		_phase = "play"
	else:
		_cam_from = _page.get_transform() if _page else Transform2D()
		_cam_to = _frame_of(i)
		_phase = "move"
		_phase_t = 0.0
	if stage and stage.has_method("apply"):
		stage.apply(p)
	var v: PanelView = _views.get(i)
	if v:
		v.start()
	played.append(String(p.get("id", str(i))))
	_audio.panel(p)
	panel_started.emit(i)


func _new_page(pi: int) -> void:
	if _page:
		_page.queue_free()
	_views.clear()
	_page_i = pi
	_page = Control.new()
	_page.size = PAGE
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_page)
	_root.move_child(_page, 1)
	var paper := ColorRect.new()
	paper.color = GUTTER_COL
	paper.size = PAGE
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.add_child(paper)
	var pg: Dictionary = pages[pi]
	var no := Label.new()
	no.text = "%d" % (pi + 1)
	no.position = Vector2(PAGE.x - 60, PAGE.y - 34)
	no.add_theme_font_size_override("font_size", 18)
	no.add_theme_color_override("font_color", Color(0.3, 0.28, 0.26))
	_page.add_child(no)
	for k in panels.size():
		if int(panels[k]._page) != pi:
			continue
		var r: Array = panels[k].get("rect", [0.05, 0.05, 0.9, 0.9])
		var rect := Rect2(r[0] * PAGE.x, r[1] * PAGE.y, r[2] * PAGE.x, r[3] * PAGE.y)
		var v := PanelView.new()
		v.panel = panels[k]
		v.rect = rect
		v.render_scale = _fit_scale(rect)
		v.world = _world_vp.world_3d if _world_vp else null
		v.render_3d = render_panels and stage != null
		_page.add_child(v)
		v.position = rect.position
		v.visible = false
		_views[k] = v


func _fit_scale(rect: Rect2) -> float:
	var vs := _screen()
	return minf(FRAME_FILL * vs.x / rect.size.x, FRAME_FILL * vs.y / rect.size.y)


func _screen() -> Vector2:
	return _root.get_viewport_rect().size if _root and _root.is_inside_tree() else PAGE


## The page transform that frames panel i (centred, filling FRAME_FILL of the limiting side)
func _frame_of(i: int) -> Transform2D:
	var r: Array = panels[i].get("rect", [0.05, 0.05, 0.9, 0.9])
	var rect := Rect2(r[0] * PAGE.x, r[1] * PAGE.y, r[2] * PAGE.x, r[3] * PAGE.y)
	var s := _fit_scale(rect)
	var vs := _screen()
	var c := rect.get_center() * s
	return Transform2D(0.0, Vector2(s, s), 0.0, vs * 0.5 - c)


func _page_whole() -> Transform2D:
	var vs := _screen()
	var s := minf(vs.x / PAGE.x, vs.y / PAGE.y) * 0.96
	return Transform2D(0.0, Vector2(s, s), 0.0, (vs - PAGE * s) * 0.5)


func _set_cam(tr: Transform2D, _snap: bool) -> void:
	if _page:
		_page.scale = tr.get_scale()
		_page.position = tr.origin


func _process(dt_real: float) -> void:
	if done:
		return
	var dt := dt_real * speed
	if _skip_t >= 0.0:
		_skip_t += dt_real
		if _skip_t > SKIP_WINDOW:
			_skip_t = -1.0
			_hint.text = "SPACE  next        ESC  skip"
	_hint.modulate.a = 1.0 if _skip_t >= 0.0 else clampf(1.0 - (t - 4.0) * 0.5, 0.35, 1.0) if index == 0 else 0.35
	_phase_t += dt
	match _phase:
		"move":
			var k := _ease(clampf(_phase_t / MOVE_S, 0.0, 1.0))
			_set_cam(_cam_from.interpolate_with(_cam_to, k), false)
			if _phase_t >= MOVE_S:
				_phase = "play"
		"play":
			_play(dt)
		"glance":
			var k2 := _ease(clampf(_phase_t / 0.5, 0.0, 1.0))
			_set_cam(_cam_from.interpolate_with(_cam_to, k2), false)
			if _phase_t >= GLANCE_S:
				_phase = "turn"
				_phase_t = 0.0
				_cam_from = _page.get_transform()
		"turn":
			var k3 := _ease(clampf(_phase_t / TURN_S, 0.0, 1.0))
			_set_cam(_cam_from.translated(Vector2(-_screen().x * 1.1 * k3, 0.0)), false)
			if _phase_t >= TURN_S:
				_go(index + 1)
		"handoff":
			var k4 := _ease(clampf(_phase_t / 1.6, 0.0, 1.0))
			var v: PanelView = _views.get(index)
			var s0 := _cam_from.get_scale().x
			var r := v.rect if v else Rect2(Vector2.ZERO, PAGE)
			var vs := _screen()
			var s1 := maxf(vs.x / r.size.x, vs.y / r.size.y) * 1.6       # through the border
			var s := lerpf(s0, s1, k4 * k4)
			_set_cam(Transform2D(0.0, Vector2(s, s), 0.0, vs * 0.5 - r.get_center() * s), false)
			_root.modulate.a = 1.0 - smoothstep(0.55, 1.0, k4)
			if _phase_t >= 1.6:
				handoff.emit()
				_finish(false)
	if stage and stage.has_method("animate") and index >= 0 and _phase in ["play", "move"]:
		stage.animate(panels[index], t, dt)


func _play(dt: float) -> void:
	var p: Dictionary = panels[index]
	t += dt
	var v: PanelView = _views.get(index)
	if v:
		v.tick(t, dt)
	_audio.tick(p, t)
	if t >= float(p.get("dur", 8.0)):
		_next()


func _next() -> void:
	var p: Dictionary = panels[index]
	if index == panels.size() - 1:
		if p.get("handoff", false) and (not replay or handoff_on_replay):
			_phase = "handoff"
			_phase_t = 0.0
			_cam_from = _page.get_transform()
		else:
			_finish(false)
		return
	if int(panels[index + 1]._page) != int(p._page):
		_phase = "glance"
		_phase_t = 0.0
		_cam_from = _page.get_transform()
		_cam_to = _page_whole()
		(_views[index] as PanelView).freeze()
	else:
		_go(index + 1)


## Jump to panel i at time `at` (tools and tests): framed, its set state applied and its motion run up to `at`.
func seek(i: int, at: float, step := 1.0 / 30.0) -> void:
	_go(i)
	_phase = "play"
	_phase_t = 0.0
	_set_cam(_frame_of(i), true)
	var v: PanelView = _views.get(i)
	t = 0.0
	while t < at:
		var d := minf(step, at - t)
		t += d
		if v:
			v.tick(t, d)
		if stage and stage.has_method("animate"):
			stage.animate(panels[i], t, d)


## The whole current page, as a reader would see it at the end of the page.
func show_page() -> void:
	_set_cam(_page_whole(), true)


## SPACE: the first press shows all of this panel's lettering; the next goes on.
func advance() -> void:
	if done:
		return
	match _phase:
		"move":
			_phase_t = MOVE_S
		"play":
			var v: PanelView = _views.get(index)
			var last := _last_lettering(panels[index])
			if t < last:
				t = last
				if v:
					v.reveal_all()
			else:
				_next()
		"glance":
			_phase_t = maxf(_phase_t, GLANCE_S - 0.05)


func _last_lettering(p: Dictionary) -> float:
	var m := 0.0
	for key in ["captions", "balloons", "sfx"]:
		for b: Dictionary in p.get(key, []):
			m = maxf(m, float(b.get("at", 0.0)))
	return m + 0.01


## ESC: once shows the prompt, twice skips.
func skip_request() -> void:
	if done:
		return
	if _skip_t >= 0.0:
		skipped = true
		_finish(true)
	else:
		_skip_t = 0.0
		_hint.text = "ESC again to skip the prologue"


func _finish(was_skipped: bool) -> void:
	if done:
		return
	done = true
	if not replay:
		Progress.ensure()
		Progress.set_flag("prologue_seen")
		Progress.save()
	_audio.stop_all()
	finished.emit(was_skipped)
	queue_free()


func _input(e: InputEvent) -> void:
	if done:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		match (e as InputEventKey).keycode:
			KEY_ESCAPE:
				skip_request()
			KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_RIGHT:
				advance()
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton and e.pressed:
		if (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			advance()
		get_viewport().set_input_as_handled()
	elif e is InputEventJoypadButton and e.pressed:
		if (e as InputEventJoypadButton).button_index == JOY_BUTTON_A:
			advance()
		elif (e as InputEventJoypadButton).button_index in [JOY_BUTTON_B, JOY_BUTTON_START]:
			skip_request()
		get_viewport().set_input_as_handled()


static func _ease(k: float) -> float:
	return k * k * (3.0 - 2.0 * k)
