class_name HurtFx
extends Control
## First-person hurt feedback (gore-chaos section 2). LOOKS ONLY, and never in the way: the Gap is the real stake.
##  - SPATTER: ink (Extreme: dark blood) on the screen edge the hit came from. Opaque for an instant, gone from everything
##    but the outer edge band in VISION_CLEAR_S (0.3 s); a faint dried residue stays at the very edge a little longer.
##  - CRACKED LENS on a heavy hit or every third hit: hairline cracks from one CORNER, never across the centre.
##  - STAGGER: the view wobbles for a second (CameraRig.stagger). You still run straight: no input is touched.
##  - GLOVES: every hit taken and every kill made stains the cream gloves (rest-space marks on the hand meshes);
##    they accumulate through a run and are clean again at the next start. Torn after four hits.
## Brutality Off: grey paper dust instead of ink, no glove stains. Extreme: dark blood, bigger.

const VISION_CLEAR_S := 0.3          ## after this, nothing covers the centre 60% of the screen
const RESIDUE_S := 1.6
const CRACK_S := 3.0
const CENTRE_CLEAR := 0.6            ## the central fraction of the screen that spatter never touches after VISION_CLEAR_S

var player: PlayerController
var splats: Array = []               ## {p: Vector2, r: float, blobs: Array, col: Color, t: float}
var cracks: Array = []               ## {lines: Array[PackedVector2Array], t: float}
var hits := 0
var glove_marks := {"R": [], "L": []}
var _level: RunLevel


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(dt: float) -> void:
	if player == null or not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as PlayerController
		if player:
			player.damaged.connect(_on_damaged)
			player.combat.hit_landed.connect(func(_k: String, _w: bool, killed: bool) -> void:
				if killed:
					on_kill())
		_level = get_tree().get_first_node_in_group("run_level") as RunLevel
		if _level:
			_level.run_started.connect(reset)
	for s: Dictionary in splats:
		s.t += dt
	for c: Dictionary in cracks:
		c.t += dt
	splats = splats.filter(func(s: Dictionary) -> bool: return s.t < RESIDUE_S)
	cracks = cracks.filter(func(c: Dictionary) -> bool: return c.t < CRACK_S)
	queue_redraw()


func reset() -> void:
	splats.clear()
	cracks.clear()
	hits = 0
	for side: String in glove_marks:
		glove_marks[side] = []
		_apply_glove(side)


func _on_damaged(amount: float) -> void:
	hits += 1
	var cam := player.camera
	var to := player.last_hurt_from - cam.global_position
	var sx := cam.global_basis.x.dot(to)
	var sy := cam.global_basis.y.dot(to)
	var edge := Vector2(signf(sx) if absf(sx) > absf(sy) * 0.6 else 0.0, -signf(sy) if absf(sy) >= absf(sx) * 0.6 else 0.0)
	if edge == Vector2.ZERO:
		edge = Vector2(1.0 if randf() < 0.5 else -1.0, 0.0)
	spatter(edge, amount >= 10.0)
	if amount >= 10.0 or hits % 3 == 0:
		crack()
	if player.camera_rig:
		player.camera_rig.stagger = 1.0
	Juice.play("g_heart", -6.0)
	if Gore.tier() > 0:
		mark_glove("L" if edge.x < 0.0 else "R", hits >= 4)


func _col() -> Color:
	match Gore.tier():
		0: return Color(0.55, 0.55, 0.52)          # paper dust
		2: return Color(0.24, 0.02, 0.03)          # dark blood: never the bright telegraph red
	return Color(0.03, 0.03, 0.06)                 # ink


func spatter(edge: Vector2, heavy: bool) -> void:
	var sz := size
	var n := 9 if heavy else 6
	if Gore.tier() == 2:
		n += 3
	for i in n:
		var along := randf_range(-0.45, 0.45)
		var p := Vector2(0.5, 0.5) + Vector2(edge.x * 0.47, edge.y * 0.47)
		if edge.x != 0.0:
			p.y += along
		if edge.y != 0.0:
			p.x += along
		p += Vector2(randf_range(-0.04, 0.04), randf_range(-0.04, 0.04)) - edge * randf() * 0.12
		var r := randf_range(0.025, 0.07) * (1.3 if heavy else 1.0) * sz.y
		var blobs := []
		for k in 7:
			var a := randf() * TAU
			blobs.append([Vector2(cos(a), sin(a)) * r * randf_range(0.4, 1.3), r * randf_range(0.15, 0.45)])
		splats.append({"p": Vector2(p.x * sz.x, p.y * sz.y), "r": r, "blobs": blobs, "col": _col(), "t": 0.0})
	while splats.size() > 40:
		splats.pop_front()


func crack() -> void:
	var sz := size
	var corner := Vector2(0.0 if randf() < 0.5 else 1.0, 0.0 if randf() < 0.5 else 1.0)
	var o := Vector2(lerpf(0.04, 0.96, corner.x), lerpf(0.05, 0.95, corner.y)) * sz
	var lines: Array[PackedVector2Array] = []
	var inward := (sz * 0.5 - o).normalized()
	for i in 7:
		var a := inward.angle() + randf_range(-1.3, 1.3)
		var pts := PackedVector2Array([o])
		var p := o
		var len := randf_range(0.08, 0.2) * sz.y
		for k in 5:
			a += randf_range(-0.5, 0.5)
			p += Vector2(cos(a), sin(a)) * len / 5.0
			pts.append(p)
		lines.append(pts)
	cracks.append({"lines": lines, "t": 0.0, "o": o})
	while cracks.size() > 2:
		cracks.pop_front()
	Juice.play("g_lens", -9.0)


## vision rule: after VISION_CLEAR_S a splat may only remain if it lies OUTSIDE the centre ellipse
func splat_alpha(s: Dictionary) -> float:
	if s.t < VISION_CLEAR_S:
		return 0.9 * (1.0 - s.t / VISION_CLEAR_S * 0.6)
	var c := size * 0.5
	var d := (s.p as Vector2 - c) / (size * 0.5 * CENTRE_CLEAR)
	if d.length() < 1.0 + s.r / (size.y * 0.3):
		return 0.0
	return 0.22 * (1.0 - (s.t - VISION_CLEAR_S) / (RESIDUE_S - VISION_CLEAR_S))


## the largest fraction of the centre region still covered (tests)
func centre_covered() -> bool:
	for s: Dictionary in splats:
		if splat_alpha(s) > 0.0 and s.t >= VISION_CLEAR_S:
			var d := (s.p as Vector2 - size * 0.5) / (size * 0.5 * CENTRE_CLEAR)
			if d.length() < 1.0:
				return true
	for c: Dictionary in cracks:
		for l: PackedVector2Array in c.lines:
			for p in l:
				if ((p - size * 0.5) / (size * 0.5 * CENTRE_CLEAR)).length() < 0.7:
					return true
	return false


func _draw() -> void:
	for s: Dictionary in splats:
		var a := splat_alpha(s)
		if a <= 0.0:
			continue
		var col: Color = s.col
		col.a = a
		draw_circle(s.p, s.r, col)
		for b: Array in s.blobs:
			draw_circle(s.p + b[0], b[1], col)
	for c: Dictionary in cracks:
		var a: float = 0.75 if c.t < 0.25 else 0.4 * (1.0 - (c.t - 0.25) / (CRACK_S - 0.25))
		for l: PackedVector2Array in c.lines:
			draw_polyline(l, Color(0.92, 0.95, 1.0, a), 1.6, true)
			draw_polyline(l, Color(0.0, 0.0, 0.0, a * 0.6), 0.8, true)


# ------------------------------------------------------------------ gloves

const KNUCKLES := ["f0a", "f1a", "f2a", "f3a", "hand", "thb", "f1b"]

## a stain (or, after enough punishment, a tear) on one glove; when all four slots are used the marks GROW instead
func mark_glove(side: String, tear := false) -> void:
	var hv := _hands()
	if hv == null:
		return
	var rig: FpRig = hv.R if side == "R" else hv.L
	var marks: Array = glove_marks[side]
	if marks.size() < JumperBody.MAX_WOUNDS:
		var b := rig.skel.find_bone(KNUCKLES[randi() % KNUCKLES.size()])
		if b < 0:
			b = rig._hand
		var o := rig.skel.get_bone_global_rest(b).origin + Vector3(randf_range(-0.012, 0.012), randf_range(-0.012, 0.012), randf_range(-0.012, 0.012))
		marks.append(Vector4(o.x, o.y, o.z, -0.025))
	else:
		var i := randi() % marks.size()
		var m: Vector4 = marks[i]
		m.w = -minf(absf(m.w) * 1.25, 0.06)
		marks[i] = m
	if tear and Gore.tier() > 0:
		var j := randi() % marks.size()
		var m2: Vector4 = marks[j]
		m2.w = absf(m2.w) * 0.7                  # a positive radius tears through
		marks[j] = m2
	_apply_glove(side)


## the sword hand gets inked by its own kills
func on_kill() -> void:
	if Gore.tier() > 0 and randf() < 0.6:
		mark_glove("R")


func _apply_glove(side: String) -> void:
	var hv := _hands()
	if hv == null:
		return
	var rig: FpRig = hv.R if side == "R" else hv.L
	var marks: Array = glove_marks[side]
	for mi: MeshInstance3D in rig.meshes:
		for k in JumperBody.MAX_WOUNDS:
			mi.set_instance_shader_parameter("wound%d" % k, marks[k] if k < marks.size() else Vector4.ZERO)


func _hands() -> HandsView:
	if player == null or player.combat == null:
		return null
	return player.combat.viewmodel as HandsView
