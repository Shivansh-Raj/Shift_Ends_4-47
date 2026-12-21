class_name PanelView
extends Control
## One panel on a comic page (doc 18): its art (a camera into the shared 3D set, through shaders/comic.gdshader, OR drawn
## PNG layers with parallax), its ink frame, and its lettering. Only the active panel renders; a finished one is frozen
## on its last frame, like print.

const COMIC := preload("res://shaders/comic.gdshader")
const MAX_W := 1800.0

var panel := {}
var rect := Rect2()
var render_scale := 1.0
var world: World3D
var render_3d := true
var vp: SubViewport
var cam: Camera3D
var art: Control
var lettering: Array[Balloon] = []
var _mat: ShaderMaterial
var _age := 0.0
var _layers: Array[TextureRect] = []
var _lids: Lids
var _veil: Veil


## CONDENSATION on a pane (panel "veil": {"at": world point, "radius": metres}; used by panel 5 with Disturbing imagery off).
## Drawn AFTER the comic pass, like the lettering: through the ink pass its beads turned into black splatter. A ragged pale
## mist, a fine stipple, clear run-off trails and thin-rimmed beads, following the point on the glass as the camera moves.
class Veil extends Control:
	var centre := Vector2.ZERO
	var r := 80.0
	func _draw() -> void:
		var g := RandomNumberGenerator.new()
		g.seed = 447
		var white := Color(0.95, 0.94, 0.9)
		var ink := Color(0.1, 0.11, 0.14)
		for i in 34:                                   # the mist: overlapping puffs, denser in the middle, ragged at the edge
			var a := g.randf() * TAU
			var d := sqrt(g.randf()) * r * 0.85
			draw_circle(centre + Vector2(cos(a) * d, sin(a) * d * 1.15), g.randf_range(0.26, 0.48) * r, Color(white, 0.17))
		for i in 420:                                  # grain
			var a2 := g.randf() * TAU
			var d2 := sqrt(g.randf()) * r * 1.2
			draw_circle(centre + Vector2(cos(a2) * d2, sin(a2) * d2 * 1.15), g.randf_range(0.6, 1.4), Color(white, 0.9))
		for i in 4:                                    # run-off trails: water wiping the mist, a bead at each end
			var x := centre.x + (i - 1.5) * r * 0.36 + g.randf_range(-6.0, 6.0)
			var y := centre.y + g.randf_range(-0.2, 0.3) * r
			var ln := g.randf_range(0.6, 1.1) * r
			var pts := PackedVector2Array()
			for k in 14:
				pts.append(Vector2(x + sin(k * 0.7 + i) * 1.8, y + ln * k / 13.0))
			draw_polyline(pts, Color(ink, 0.30), 5.0, true)
			draw_polyline(pts, Color(white, 0.55), 1.6, true)
			_bead(pts[pts.size() - 1], r * 0.065, white, ink)
		for i in 26:
			var a3 := g.randf() * TAU
			var d3 := sqrt(g.randf()) * r
			_bead(centre + Vector2(cos(a3) * d3, sin(a3) * d3 * 1.15), g.randf_range(0.018, 0.045) * r, white, ink)
	func _bead(at: Vector2, rad: float, white: Color, ink: Color) -> void:
		draw_circle(at, rad, Color(white, 0.55))
		draw_arc(at, rad, 0.0, TAU, 18, Color(ink, 0.55), 1.2, true)
		draw_circle(at + Vector2(-rad, -rad) * 0.3, maxf(rad * 0.3, 0.8), Color(1, 1, 1, 1))


## panel 9: the brackets become closing eyelids over the last part of the panel ("eyelids": true)
class Lids extends Control:
	var k := 0.0
	func _draw() -> void:
		if k <= 0.0:
			return
		var w := size.x
		var h := size.y
		var close := k * 0.5 * h
		for top in [true, false]:
			var pts := PackedVector2Array()
			var n := 40
			for i in n + 1:
				var x := w * i / n
				var bow := (1.0 - pow((2.0 * i / n - 1.0), 2.0)) * h * 0.14 * (1.0 - k * 0.8)
				pts.append(Vector2(x, close + bow if top else h - close - bow))
			pts.append(Vector2(w, 0.0 if top else h))
			pts.append(Vector2(0.0, 0.0 if top else h))
			draw_colored_polygon(pts, Color(0.035, 0.03, 0.04))


func _ready() -> void:
	size = rect.size
	clip_contents = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var clip := Control.new()
	clip.size = rect.size
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(clip)
	if panel.has("layers"):
		_build_layers(clip)
	elif render_3d and world:
		_build_3d(clip)
	else:
		_build_placeholder(clip)
	if panel.get("eyelids", false):
		_lids = Lids.new()
		_lids.size = rect.size
		_lids.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_lids)
	if panel.has("veil"):
		_veil = Veil.new()
		_veil.size = rect.size
		_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip.add_child(_veil)
	var frame := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = Balloon.INK
	sb.set_border_width_all(5)
	frame.add_theme_stylebox_override("panel", sb)
	frame.size = rect.size
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	var specs: Array = []
	for c: Dictionary in panel.get("captions", []):
		var d := c.duplicate()
		d["style"] = "caption"
		specs.append(d)
	for b: Dictionary in panel.get("balloons", []):
		specs.append(b)
	for s: Dictionary in panel.get("sfx", []):
		var d2 := s.duplicate()
		d2["style"] = "sfx"
		specs.append(d2)
	for sp: Dictionary in specs:
		var bl := Balloon.make(sp, rect.size)
		add_child(bl)
		lettering.append(bl)


func _build_3d(parent: Control) -> void:
	vp = SubViewport.new()
	var px := rect.size * render_scale
	if px.x > MAX_W:
		px *= MAX_W / px.x
	vp.size = Vector2i(maxi(64, int(px.x)), maxi(64, int(px.y)))
	vp.world_3d = world
	vp.msaa_3d = Viewport.MSAA_2X
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(vp)
	cam = Camera3D.new()
	cam.current = true
	vp.add_child(cam)
	var tr := TextureRect.new()
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE        # (before size: otherwise size clamps to the texture's)
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.texture = vp.get_texture()
	tr.size = rect.size
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = COMIC
	_mat.set_shader_parameter("src_size", Vector2(vp.size))
	_mat.set_shader_parameter("tone_cell", clampf(vp.size.x / 230.0, 4.5, 9.0))
	_mat.set_shader_parameter("paper_tex", load("res://assets/textures/paper.png"))
	for k: String in ["black_level", "paper_level", "spot", "exposure", "pen", "vignette", "vig_radius", "fill"]:
		if panel.get("ink", {}).has(k):
			_mat.set_shader_parameter(k, float(panel.ink[k]))
	var fo: Array = panel.get("focal", [])
	if fo.size() == 4:          # the focal rect doubles as the falloff's centre: one source of truth for "where to look"
		_mat.set_shader_parameter("vig_center", Vector2(float(fo[0]) + float(fo[2]) * 0.5, float(fo[1]) + float(fo[3]) * 0.5))
	_mat.set_shader_parameter("fade", 1.0)
	tr.material = _mat if OS.get_environment("STORY_RAW") == "" else null     # STORY_RAW=1: the 3D render without the comic pass (dev aid)
	parent.add_child(tr)
	art = tr
	_shot(0.0)


## Illustrator drop-in: PNG layers, back to front, each drifting by its depth across the panel's time.
func _build_layers(parent: Control) -> void:
	for l: Dictionary in panel.layers:
		var tex := load(String(l.png)) as Texture2D
		if tex == null:
			continue
		var tr := TextureRect.new()
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.texture = tex
		tr.size = rect.size * 1.08
		tr.position = -rect.size * 0.04
		tr.set_meta("depth", float(l.get("depth", 0.0)))
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(tr)
		_layers.append(tr)
	art = parent


func _build_placeholder(parent: Control) -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.86, 0.83, 0.76)
	bg.size = rect.size
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(bg)
	var l := Label.new()
	l.text = String(panel.get("note", panel.get("id", "")))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.position = Vector2(20, rect.size.y - 70)
	l.size = Vector2(rect.size.x - 40, 60)
	l.add_theme_color_override("font_color", Color(0.25, 0.23, 0.22))
	l.add_theme_font_size_override("font_size", 18)
	parent.add_child(l)
	art = bg


func start() -> void:
	visible = true
	_age = 0.0
	if vp:
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func freeze() -> void:
	if vp:
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if _mat:
		_mat.set_shader_parameter("fade", 0.0)
	reveal_all()


func reveal_all() -> void:
	for b in lettering:
		b.reveal()


func tick(t: float, dt: float) -> void:
	_age += dt
	if _mat:
		_mat.set_shader_parameter("fade", clampf(1.0 - _age / 0.35, 0.0, 1.0))
	_shot(t)
	if _veil:
		var vl: Dictionary = panel.veil
		var at := _v3(vl.at)
		if cam:
			var k := rect.size.x / float(vp.size.x)
			_veil.centre = cam.unproject_position(at) * k
			_veil.r = maxf(10.0, cam.unproject_position(at + Vector3(0, float(vl.radius), 0)).distance_to(cam.unproject_position(at)) * k)
		else:
			_veil.centre = rect.size * 0.5
		_veil.queue_redraw()
	if _lids:
		_lids.k = smoothstep(0.6, 0.97, t / float(panel.get("dur", 8.0)))
		_lids.queue_redraw()
	for b in lettering:
		b.tick(t, dt)


## The camera move inside the panel: shot.from -> shot.to over the panel's duration (pos, look, fov, roll), eased.
func _shot(t: float) -> void:
	var dur := float(panel.get("dur", 8.0))
	var k := clampf(t / dur, 0.0, 1.0)
	var sh: Dictionary = panel.get("shot", {})
	match String(sh.get("ease", "inout")):
		"in": k = k * k
		"out": k = 1.0 - (1.0 - k) * (1.0 - k)
		"hold": k = 0.0
		"linear": pass
		_: k = k * k * (3.0 - 2.0 * k)
	for tr in _layers:
		var d: float = tr.get_meta("depth")
		tr.position = -rect.size * 0.04 + Vector2(-k * d * rect.size.x * 0.06, 0.0)
	if cam == null or not sh.has("from"):
		return
	var a: Dictionary = sh.from
	var b: Dictionary = sh.get("to", sh.from)
	var pa := _v3(a.pos)
	var pb := _v3(b.pos)
	var la := _v3(a.get("look", [0, 0, 0]))
	var lb := _v3(b.get("look", a.get("look", [0, 0, 0])))
	var pos := pa.lerp(pb, k)
	var look := la.lerp(lb, k)
	cam.fov = lerpf(float(a.get("fov", 50.0)), float(b.get("fov", a.get("fov", 50.0))), k)
	cam.near = float(sh.get("near", 0.05))
	if pos.distance_to(look) > 0.001:
		var up := Vector3.UP if absf((look - pos).normalized().y) < 0.98 else Vector3.FORWARD
		cam.transform = Transform3D(Basis.IDENTITY, pos).looking_at(look, up)
	var roll := lerpf(float(a.get("roll", 0.0)), float(b.get("roll", a.get("roll", 0.0))), k)
	if roll != 0.0:
		cam.rotate_object_local(Vector3.FORWARD, deg_to_rad(roll))


static func _v3(a: Variant) -> Vector3:
	if a is Array and (a as Array).size() >= 3:
		return Vector3(a[0], a[1], a[2])
	return Vector3.ZERO
