class_name ReachGlove
extends Control
## The Usher's REACH: a white glove rising into the bottom of the frame when the Gap is under 1.5 s.
## DASH or SLIDE knocks it away (Pursuer.try_break_reach). Pure presentation: `amount` 0..1 is read from the
## Pursuer; `knock` is the recoil after a break. Placeholder vector art (drawn, no assets).

var amount := 0.0
var knock := 0.0
var _t := 0.0

const WHITE := Color(0.96, 0.95, 0.9)
const SHADE := Color(0.62, 0.62, 0.58)
const LINE := Color(0.12, 0.12, 0.14)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(dt: float) -> void:
	_t += dt
	knock = maxf(0.0, knock - dt * 2.2)
	visible = (amount > 0.0 or knock > 0.0) and not (Game.new_art and RenderingServer.get_rendering_device() != null)   # the modelled arm replaces it
	if visible:
		queue_redraw()


func _finger(a: Vector2, b: Vector2, r: float) -> void:
	draw_line(a, b, LINE, r * 2.0 + 4.0)
	draw_circle(a, r + 2.0, LINE)
	draw_circle(b, r + 2.0, LINE)
	draw_line(a, b, WHITE, r * 2.0)
	draw_circle(a, r, WHITE)
	draw_circle(b, r, WHITE)


func _draw() -> void:
	var sz := size
	var k := sz.y / 720.0
	var a := clampf(amount, 0.0, 1.0)
	# rises from below the frame; recoils straight back down when broken
	var rise := lerpf(0.0, 1.0, a) * (1.0 - knock)
	var base := Vector2(sz.x * 0.5 + sin(_t * 2.3) * 40.0 * k * (0.4 + a), sz.y + 150.0 * k - rise * sz.y * 0.52 + knock * 260.0 * k)
	var tilt := sin(_t * 3.1) * 0.06 + knock * 0.5
	var xf := Transform2D(tilt, base)
	draw_set_transform_matrix(xf.scaled(Vector2(k, k) * (0.85 + 0.35 * a)))
	# cuff + sleeve
	draw_rect(Rect2(-90, 150, 180, 400), Color(0.07, 0.06, 0.08))
	draw_rect(Rect2(-95, 120, 190, 40), Color(0.75, 0.62, 0.38))
	draw_circle(Vector2(0, 140), 9.0, Color(0.95, 0.85, 0.5))
	# palm
	var palm := PackedVector2Array([Vector2(-80, 120), Vector2(-88, 20), Vector2(-70, -40), Vector2(70, -40), Vector2(88, 20), Vector2(80, 120)])
	draw_colored_polygon(palm, WHITE)
	draw_polyline(PackedVector2Array([palm[0], palm[1], palm[2], palm[3], palm[4], palm[5]]), LINE, 4.0)
	draw_line(Vector2(-40, 10), Vector2(40, 30), SHADE, 3.0)    # a crease
	# fingers: spread when it first appears, curling in as it closes
	var curl := a * 0.35
	var wig := sin(_t * 9.0) * 0.04 * a
	var base_x := [-58.0, -20.0, 20.0, 58.0]
	var lens := [105.0, 130.0, 122.0, 95.0]
	for i in 4:
		var ang := (i - 1.5) * 0.14 + wig * (i - 1.5)
		var p0 := Vector2(base_x[i], -34)
		var p1: Vector2 = p0 + Vector2(sin(ang), -cos(ang)) * lens[i] * 0.55
		var p2: Vector2 = p1 + Vector2(sin(ang - curl), -cos(ang - curl)) * lens[i] * 0.5
		_finger(p0, p1, 17.0)
		_finger(p1, p2, 15.0)
	# thumb
	_finger(Vector2(-78, 70), Vector2(-124, 20), 18.0)
	_finger(Vector2(-124, 20), Vector2(-132, -30 + curl * 40.0), 16.0)
	draw_set_transform_matrix(Transform2D.IDENTITY)
