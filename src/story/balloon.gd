class_name Balloon
extends Control
## THE NIGHT SHIFT lettering (doc 18 section 3): one Control per balloon, caption or sound effect, drawn with _draw so it stays
## crisp at any page zoom. Styles:
##   caption  the employee's thoughts: a cream box, typewriter face, no tail
##   plain    an ordinary voice (the email reads, the guard)
##   small    the guard: small, polite, lower case
##   ruled    AZRAEL: notepad paper with ruled lines, a neat thin border
##   flame    MALICE: a flickering flame-shaped balloon, ink fill, warm letters
##   fading   MALICE at 4:47: a dashed, broken outline, grey letters (fix 1: cut off mid-word)
##   sfx      lettered sound: big, rotated, outlined
## Positions are fractions of the panel (pos = the balloon's centre, tail = where the tail points).

const INK := Color(0.06, 0.055, 0.07)
const PAPER := Color(0.97, 0.95, 0.9)
const CREAM := Color(0.95, 0.9, 0.74)
const WARM := Color(1.0, 0.55, 0.16)
const AZURE := Color(0.55, 0.66, 0.82)

var style := "plain"
var text := ""
var tail := Vector2(-1, -1)       ## panel fraction; < 0 = no tail
var rot := 0.0                    ## degrees (sfx)
var size_px := 30
var shown_at := 0.0               ## panel time it appears
var who := ""
var _age := -1.0                  ## < 0: not shown yet
var wrap := 0.0                   ## text width as a fraction of the panel (0 = the style's default)
var _font: Font
var _lines: PackedStringArray = []
var _box := Vector2.ZERO
var _panel := Vector2.ZERO
var _pos := Vector2.ZERO


static func make(spec: Dictionary, panel_px: Vector2) -> Balloon:
	var b := Balloon.new()
	b.style = String(spec.get("style", "plain"))
	b.text = String(spec.get("text", ""))
	b.who = String(spec.get("who", ""))
	b.shown_at = float(spec.get("at", 0.0))
	b.rot = float(spec.get("rot", 0.0))
	var p: Array = spec.get("pos", [0.5, 0.2])
	b._pos = Vector2(p[0], p[1])
	if spec.has("tail"):
		b.tail = Vector2(spec.tail[0], spec.tail[1])
	b.size_px = int(spec.get("size", {"sfx": 72, "small": 22, "caption": 24}.get(b.style, 27)))
	b.wrap = float(spec.get("wrap", 0.0))
	b._panel = panel_px
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.size = panel_px
	b._layout()
	b.visible = false
	return b


static func font_for(st: String) -> Font:
	if st == "caption":
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["American Typewriter", "Courier New", "Courier", "Liberation Mono", "DejaVu Sans Mono", "monospace"])
		return f
	var v := FontVariation.new()
	v.base_font = ThemeDB.fallback_font
	v.variation_embolden = {"sfx": 1.2, "flame": 0.7, "fading": 0.0, "small": 0.2}.get(st, 0.55)
	if st == "sfx":
		v.spacing_glyph = 4
	return v


func _layout() -> void:
	_font = font_for(style)
	var t := text if style in ["small", "caption"] else text.to_upper()
	var maxw := _panel.x * (wrap if wrap > 0.0 else (0.42 if style != "sfx" else 0.9))
	_lines = _wrap(t, maxw)
	var w := 0.0
	for l in _lines:
		w = maxf(w, _font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x)
	var h := _lines.size() * size_px * 1.18
	var pad: Vector2 = {"caption": Vector2(18, 12), "sfx": Vector2(0, 0), "flame": Vector2(34, 26)}.get(style, Vector2(28, 20))
	_box = Vector2(w, h) + pad * 2.0


func _wrap(t: String, maxw: float) -> PackedStringArray:
	var out := PackedStringArray()
	for para in t.split("\n"):
		var cur := ""
		for word in para.split(" "):
			var trial := word if cur == "" else cur + " " + word
			if cur != "" and _font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x > maxw:
				out.append(cur)
				cur = word
			else:
				cur = trial
		out.append(cur)
	return out


## Panel time advanced: show (with a quick pop) when its moment comes.
func tick(panel_t: float, dt: float) -> void:
	if _age < 0.0 and panel_t >= shown_at:
		_age = 0.0
		visible = true
	if _age >= 0.0:
		_age += dt
		queue_redraw()


func reveal() -> void:
	if _age < 0.0:
		_age = 0.5
		visible = true
		queue_redraw()


func is_shown() -> bool:
	return _age >= 0.0


func _draw() -> void:
	if _age < 0.0:
		return
	var c := _pos * _panel
	var pop := clampf(_age / 0.14, 0.0, 1.0)
	var s := 0.85 + 0.15 * (1.0 - pow(1.0 - pop, 3.0))
	if style == "sfx":
		s = 1.25 - 0.25 * (1.0 - pow(1.0 - pop, 3.0))
	draw_set_transform(c, deg_to_rad(rot), Vector2(s, s))
	var half := _box * 0.5
	var r := Rect2(-half, _box)
	match style:
		"caption":
			draw_rect(Rect2(r.position + Vector2(5, 5), r.size), Color(0, 0, 0, 0.35))
			draw_rect(r, CREAM)
			draw_rect(r, INK, false, 2.5)
		"flame":
			_tail(c, PAPER, INK, true)
			var pts := _flame_pts(half)
			draw_colored_polygon(pts, INK)
			pts.append(pts[0])
			draw_polyline(pts, WARM, 3.0, true)
		"fading":
			var pts2 := _ellipse_pts(half * 1.08, 40)
			for i in range(0, pts2.size() - 1, 2):
				draw_line(pts2[i], pts2[i + 1], Color(INK, 0.55), 2.0, true)
		"ruled":
			_tail(c, PAPER, INK, false)
			draw_rect(Rect2(r.position + Vector2(4, 4), r.size), Color(0, 0, 0, 0.25))
			draw_rect(r, PAPER)
			var y := r.position.y + size_px * 0.95
			while y < r.end.y - 4:
				draw_line(Vector2(r.position.x + 6, y + _box.y * 0.04), Vector2(r.end.x - 6, y + _box.y * 0.04), Color(AZURE, 0.5), 1.2)
				y += size_px * 1.18
			draw_line(Vector2(r.position.x + 22, r.position.y), Vector2(r.position.x + 22, r.end.y), Color(0.85, 0.4, 0.4, 0.45), 1.2)
			draw_rect(r, INK, false, 1.6)
		_:
			_tail(c, PAPER, INK, false)
			var e := _ellipse_pts(half * 1.12, 48)
			draw_colored_polygon(e, PAPER)
			e.append(e[0])
			draw_polyline(e, INK, 2.6 if style != "small" else 1.8, true)
	var col := INK
	if style == "flame":
		col = WARM
	elif style == "fading":
		col = Color(INK, 0.55)
	elif style == "sfx":
		col = PAPER
	var y0 := -half.y + (_box.y - _lines.size() * size_px * 1.18) * 0.5 + size_px * 0.92
	for i in _lines.size():
		var lw := _font.get_string_size(_lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
		var x := -lw * 0.5 if style != "caption" else -half.x + 18
		var at := Vector2(x, y0 + i * size_px * 1.18)
		if style == "sfx":
			draw_string_outline(_font, at, _lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, 14, INK)
		draw_string(_font, at, _lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, col)
	draw_set_transform(Vector2.ZERO)


func _tail(c: Vector2, fill: Color, edge: Color, jag: bool) -> void:
	if tail.x < 0.0:
		return
	var tip := (tail * _panel - c)
	var dir := tip.normalized()
	var side := Vector2(-dir.y, dir.x) * minf(_box.x, _box.y) * 0.16
	var base := dir * minf(_box.x, _box.y) * 0.3
	var mid := (base + tip) * 0.5 + side * (0.6 if jag else 0.25)
	var pts := PackedVector2Array([base + side, mid, tip, base - side])
	draw_colored_polygon(pts, fill)
	draw_polyline(PackedVector2Array([base + side, mid, tip, base - side]), edge, 2.4, true)


func _ellipse_pts(h: Vector2, n: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		pts.append(Vector2(cos(a) * h.x, sin(a) * h.y))
	return pts


func _flame_pts(h: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n := 30
	var t := _age * 9.0
	for i in n:
		var a := TAU * i / n
		var spike := 1.0 + (0.16 if i % 2 == 0 else -0.02) + 0.05 * sin(t + i * 1.7)
		if sin(a) < -0.3:
			spike += 0.18 * (0.5 + 0.5 * sin(t * 1.3 + i))     # flames lick upward
		pts.append(Vector2(cos(a) * h.x * 1.12 * spike, sin(a) * h.y * 1.15 * spike))
	return pts
