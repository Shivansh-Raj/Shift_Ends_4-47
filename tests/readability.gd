extends Node
## READABILITY CAPTURE TABLE (windowed). usage:
##   Godot --path . res://tests/readability.tscn -- <out.md>
## For each hazard class, stands the camera at 10..60 m and measures, in the 270p internal render:
##   size = sqrt(w*h) of the hazard's projected bounding box (px)       threshold >= 10 px
##   contrast = luminance ratio of the box vs a ring around it           threshold >= 3:1
## "first readable" = the largest distance from which every closer sample also passes both. The lead time it
## gives at 12 / 16 / 22 m/s is d/v; we want >= 0.8 s (a reaction ~0.25 s + room to act).
## TEXT metric (rows marked so): for thin lettering the box mean is mostly the dark between strokes, so the box value is the
## 85th-percentile luminance (the strokes) against the ring's mean. Size is the same projected box.
## Shutters are measured in their worst case: OPEN (only the orange housing is visible, no warning ghost yet).

const DIST := [10.0, 12.0, 15.0, 20.0, 25.0, 30.0, 35.0, 40.0, 50.0, 60.0]     ## 35 m: a 1.5 s tell at 22 m/s needs 33 m
const SHOW := [12.0, 15.0, 25.0, 35.0, 40.0]
const SPEEDS := [12.0, 16.0, 22.0]
const NEED_LEAD := 0.8
const MIN_PX := 10.0
const MIN_CONTRAST := 3.0
const MIN_DRGB := 0.30          ## informational "hue-aware" pass: mean sRGB colour distance (0..1.7) box vs ring

## [label, chunk id, gap pin, finder name]
const CLASSES := [
	["bench (vault)", "vault_row", 9.0, "bench"],
	["shutter HIGH housing (open)", "shutter_row", 9.0, "shutter_high"],
	["shutter LOW housing (open)", "shutter_row", 9.0, "shutter_low"],
	["shutter LOW marker bar (hung)", "shutter_row", 9.0, "shutter_low_marker"],
	["pit (lit far face; distance to near edge)", "wallrun_pit", 9.0, "pit"],
	["wet floor lane", "wet_shutters", 9.0, "wet"],
	["Queue Jumper (dormant)", "ambush_lane", 9.0, "jumper"],
	["Queue Jumper (TELL: bib lit)", "ambush_lane", 9.0, "jumper_tell"],
	["Usher window (gap 2 s)", "vault_row", 2.0, "window"],
	["Beam pass: the lit patch (mid-sweep)", "beam_hall", 9.0, "beam_patch"],
	["Beam pass: the doorway's light", "beam_hall", 9.0, "beam_door"],
	["Beam pass: the service-rail marker", "beam_hall", 9.0, "beam_rail"],
	["Lanes: the board's called number (TEXT metric)", "number_fork", 9.0, "lanes_board"],
	["Lanes: a lane's number over its entrance (TEXT metric)", "number_fork", 9.0, "lanes_num"],
	["Form: the lectern's one-word title (TEXT metric)", "form_hall", 9.0, "lanes_form"],
]

var main: Node
var level: RunLevel
var player: PlayerController
var vp: SubViewport
var rows: Array[Dictionary] = []
## gore-chaos: "massacre" = Extreme gore and ~40 stains on floor and walls around every hazard (a long run's worst case)
var massacre := false


func _ready() -> void:
	Game.is_test = true
	Game.dev = true
	var a := OS.get_cmdline_user_args()
	if a.size() > 1:
		Game.grade = int(a[1])
	massacre = a.size() > 2 and a[2] == "massacre"
	if massacre:
		Game.set_brutality(2)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	while not main.get("ready_to_play"):
		await get_tree().process_frame
	level = main.get("view").level
	vp = main.get("view").viewport
	player = level.player
	InputRouter.sim = true
	player.combat.viewmodel.visible = false       # the hands would cover the measured box
	main.get("hud").visible = false
	for c in CLASSES:
		await _measure_class(c)
	_write()
	get_tree().quit()


func _aabb_of(nodes: Array) -> AABB:
	var out := AABB()
	var first := true
	for n in nodes:
		var m := n as VisualInstance3D
		var bb: AABB = m.global_transform * m.get_aabb()
		out = bb if first else out.merge(bb)
		first = false
	return out


## returns [AABB, front_z] for a hazard in the chunk placed at z0
func _find(kind: String, holder: Node3D, z0: float) -> Array:
	match kind:
		"bench":
			var bb := AABB(Vector3(-6.0, 0.0, z0 - 12.7), Vector3(7.0, 0.95, 1.4))
			return [bb, bb.end.z]
		"shutter_high", "shutter_low":
			var shs := holder.find_children("*", "Shutter", true, false)
			for s in shs:
				if s.high == (kind == "shutter_high"):
					var bb := _aabb_of([s._housing])
					return [bb, bb.end.z]
		"shutter_low_marker":
			for s in holder.find_children("*", "Shutter", true, false):
				if not s.high:
					var bb := _aabb_of([s._marker])
					return [bb, bb.end.z]
		"pit":
			## what you actually see across the gap: the lit far-edge face; distance counted to the NEAR edge (where you jump)
			var bb := AABB(Vector3(-6.0, -1.0, z0 - 30.2), Vector3(12.0, 1.06, 1.2))
			return [bb, z0 - 14.0]
		"wet":
			var bb := AABB(Vector3(-3.0, 0.0, z0 - 30.0), Vector3(6.0, 0.05, 24.0))
			return [bb, bb.end.z]
		"jumper", "jumper_tell":
			var meshes: Array = []
			for j in get_tree().get_nodes_in_group("enemy"):
				var jz: float = (j as Node3D).global_position.z
				if jz > z0 - 20.0 and jz < z0 - 8.0:
					j.process_mode = Node.PROCESS_MODE_DISABLED    # hold it where it waits
					if kind == "jumper_tell" and j is QueueJumper and j.body:
						j.global_position.x = 0.0            # in the lane: it always leaves its cover before the tell starts
						j.rotation = Vector3.ZERO
						j.body.play("telegraph", 0.0, 0.0, true)
						j.body.anim.seek(0.5, true)
						j.body.bib = 1.0
						for mi in j.body.parts.values():
							mi.set_instance_shader_parameter("glow", Color(1.0, 0.13, 0.03, 2.4))
					meshes.append_array(j.find_children("*", "MeshInstance3D", true, false).filter(func(m) -> bool: return m.is_visible_in_tree()))
			if not meshes.is_empty():
				var bb := _aabb_of(meshes)
				if kind == "jumper_tell":
					bb = AABB(Vector3(-0.45, 0.85, bb.position.z), Vector3(0.9, 1.05, bb.size.z))
				return [bb, bb.end.z]
		"window":
			var bb := AABB(Vector3(5.9, 1.5, z0 - 32.0), Vector3(0.1, 3.4, 4.0))
			return [bb, bb.end.z]
		"lanes_form":
			for lec: FormLectern in holder.find_children("*", "FormLectern", true, false):
				var w: Node = lec.find_child("Word", false, false)
				if w:
					var bb := _aabb_of([w])
					return [bb, bb.end.z]
		"lanes_board", "lanes_num":
			for nl: NumberLanes in holder.find_children("*", "NumberLanes", true, false):
				var lab: Node = nl.find_child("Called" if kind == "lanes_board" else "Lane0", false, false)
				if lab:
					if OS.get_environment("READ_DIGITS") != "":          # worst-case check: force the number shown
						(lab as Label3D).text = OS.get_environment("READ_DIGITS")
					var bb := _aabb_of([lab])
					return [bb, bb.end.z]
		"beam_patch", "beam_door", "beam_rail":
			for bp: BeamPass in holder.find_children("*", "BeamPass", true, false):
				bp.process_mode = Node.PROCESS_MODE_DISABLED       # hold the sweep mid-corridor
				bp.phase = 0.25
				bp._place(0.0)
				var bb := _aabb_of([{"beam_patch": bp._patch, "beam_door": bp._door_glow, "beam_rail": bp.tracker}[kind]])
				return [bb, bb.end.z]
	return []


func _project(bb: AABB, cam: Camera3D) -> Rect2:
	var mn := Vector2(1e9, 1e9)
	var mx := Vector2(-1e9, -1e9)
	for i in 8:
		var p := bb.get_endpoint(i)
		if cam.is_position_behind(p):
			continue
		var s := cam.unproject_position(p)
		mn = mn.min(s)
		mx = mx.max(s)
	return Rect2(mn, mx - mn)


func _lin(c: Color) -> float:
	var l := c.srgb_to_linear()
	return 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b


func _measure_class(c: Array) -> void:
	# A neutral hall goes FIRST: built straight after the start chunk, every sample beyond ~12 m looked through the start
	# chunk's huge "NOW SERVING 0000" sign (found with READ_OVERLAY). No mechanic can be the first chunk in a real run.
	level.force_sequence([["quiet_hall", 1.0], [c[1], 1.0]])
	level.start_run()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var holder: Node3D = null
	var z0 := -30.0
	for ch in level.chunks:
		if ch.id == c[1] and holder == null:
			holder = ch.node
			z0 = ch.z0
	level.pursuer.dev_pin = c[2]
	var found := _find(c[3], holder, z0)
	if found.is_empty():
		print("NOT FOUND ", c[0])
		return
	var bb: AABB = found[0]
	var front: float = found[1]
	if massacre:
		for i in 40:
			var z := randf_range(bb.position.z - 6.0, bb.end.z + 12.0)
			if i % 3 == 0:
				Gore.stain_at(Vector3(randf_range(-5.5, 5.5), 0.02, z), Vector3.UP, randf_range(1.4, 2.6))
			else:
				var s := 1.0 if i % 2 == 0 else -1.0
				Gore.stain_at(Vector3(s * 5.98, randf_range(0.4, 2.5), z), Vector3(-s, 0, 0), randf_range(1.0, 2.2))
	var samples: Array[Dictionary] = []
	for d in DIST:
		player.teleport(Vector3(0, 0.05, front + d), 0.0, 0.0)
		for i in 12:
			await get_tree().physics_frame
		await RenderingServer.frame_post_draw
		bb = _find(c[3], holder, z0)[0]          # re-read (shutters / enemies move)
		var cam := player.camera
		# measured on the FINAL picture (grade included), brought to 480x270 so the numbers compare with the M1b table
		var r := _project(bb, cam)
		var k := 270.0 / vp.size.y
		r = Rect2(r.position * k, r.size * k)
		var img := get_viewport().get_texture().get_image()
		if OS.get_environment("READ_DUMP") != "" and d == 12.0:
			img.save_png("%s/read_%s.png" % [OS.get_environment("READ_DUMP"), c[3]])
			print("   box ", r, " jumpers ", get_tree().get_nodes_in_group("enemy").map(func(e) -> Vector3: return e.global_position), " cam ", cam.global_position)
		img.resize(480, 270, Image.INTERPOLATE_LANCZOS)
		var W := img.get_width()
		var H := img.get_height()
		var inner := r.intersection(Rect2(0, 0, W, H))
		var size := sqrt(maxf(r.size.x, 0.0) * maxf(r.size.y, 0.0))
		var contrast := 1.0
		var drgb := 0.0
		if inner.size.x >= 1.0 and inner.size.y >= 1.0:
			var pad := maxf(4.0, 0.35 * maxf(r.size.x, r.size.y))
			# the TELL is compared with the room, not with its own limbs and red glow: skip the first 8 px around the box
			var skip := Rect2()
			if c[3] == "jumper_tell":
				pad = 24.0
				skip = r.grow(8.0)
			var outer := Rect2(r.position - Vector2(pad, pad), r.size + Vector2(pad, pad) * 2.0).intersection(Rect2(0, 0, W, H))
			var si := 0.0
			var ni := 0
			var so := 0.0
			var no := 0
			var ci := Vector3.ZERO
			var co := Vector3.ZERO
			var lums: Array[float] = []
			var text_mode := String(c[3]).begins_with("lanes_")     # thin bright strokes: the strokes vs the room, not the box mean
			for y in range(int(outer.position.y), int(outer.end.y)):
				for x in range(int(outer.position.x), int(outer.end.x)):
					var px := img.get_pixel(x, y)
					var l := _lin(px)
					if inner.has_point(Vector2(x, y)):
						si += l
						ni += 1
						lums.append(l)
						ci += Vector3(px.r, px.g, px.b)
					elif not skip.has_point(Vector2(x, y)):
						so += l
						no += 1
						co += Vector3(px.r, px.g, px.b)
			if ni > 0 and no > 0:
				var a := si / ni
				if text_mode:
					lums.sort()
					a = lums[int(lums.size() * 0.85)]
				var b := so / no
				contrast = (maxf(a, b) + 0.05) / (minf(a, b) + 0.05)
				drgb = (ci / ni).distance_to(co / no)
		if OS.get_environment("READ_OVERLAY") != "" and (String(c[3]).begins_with("lanes_") or String(c[3]).begins_with("beam_")) and d in [12.0, 15.0, 25.0, 30.0, 35.0]:
			_overlay(img, r, "%s_%dm" % [c[3], int(d)], contrast)
		samples.append({"d": d, "w": r.size.x, "h": r.size.y, "size": size, "contrast": contrast, "drgb": drgb,
			"ok": size >= MIN_PX and contrast >= MIN_CONTRAST,
			"ok_hue": size >= MIN_PX and (contrast >= MIN_CONTRAST or drgb >= MIN_DRGB)})
	# first readable distance: all samples at or below it pass
	var first := 0.0
	var first_hue := 0.0
	for s in samples:
		if s.ok:
			first = s.d
		else:
			break
	for s in samples:
		if s.ok_hue:
			first_hue = s.d
		else:
			break
	rows.append({"label": c[0], "samples": samples, "first": first, "first_hue": first_hue})
	print("measured ", c[0], " first_readable=", first, " hue-aware=", first_hue)


func _write() -> void:
	var out := "docs/readability_m1b.md"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var t := "# Readability capture: %s\n\nGenerated by `tests/readability.tscn` from the final graded picture, scaled to 480x270 (~90 deg FOV) so sizes compare with M1b.\n" % (["pixel grade", "ink/paper grade", "plain"][Game.grade] if Game.new_art else "placeholder look")
	t += "Pass = size >= %d px (sqrt of projected w*h) AND contrast >= %.0f:1 (luminance, hazard box vs surrounding ring).\n" % [MIN_PX, MIN_CONTRAST]
	t += "The TELL row is compared with the room beyond its own red glow (ring 8-24 px out); every other row uses the ring right next to the hazard.\n"
	t += "Shutters are measured OPEN (worst case: only the orange housing, no red warning ghost yet).\n\n"
	t += "## Per distance (size px / contrast)\n\n| hazard | " + " | ".join(SHOW.map(func(d): return "%d m" % d)) + " |\n|---|" + "---|".repeat(SHOW.size()) + "\n"
	for r in rows:
		var line: String = "| " + r.label + " |"
		for d in SHOW:
			for s in r.samples:
				if s.d == d:
					line += " %s %.0f px (%.0fx%.0f), %.1f:1, dRGB %.2f |" % ["OK" if s.ok else ("hue-only" if s.ok_hue else "FAIL"), s.size, s.w, s.h, s.contrast, s.drgb]
		t += line + "\n"
	t += "\n## First readable distance and lead time (need >= %.1f s)\n\n" % NEED_LEAD
	t += "Strict = the plan's thresholds (size and LUMINANCE contrast). Hue-aware also accepts a mean colour distance >= %.2f (orange on olive reads by hue, not brightness).\n\n" % MIN_DRGB
	t += "| hazard | rule | first readable | " + " | ".join(SPEEDS.map(func(v): return "lead @ %d m/s" % v)) + " |\n|---|---|---|" + "---|".repeat(SPEEDS.size()) + "\n"
	for r in rows:
		for mode in ["strict", "hue-aware"]:
			var fr: float = r.first if mode == "strict" else r.first_hue
			var line: String = "| %s | %s | %s |" % [r.label, mode, ("%d m" % fr) if fr > 0.0 else "never"]
			for v in SPEEDS:
				var lead: float = fr / v
				line += " %.2f s %s |" % [lead, "OK" if lead >= NEED_LEAD else "SHORT"]
			t += line + "\n"
	t += "\n## Full samples\n\n"
	for r in rows:
		t += "**%s**\n\n| m | w x h px | size | contrast | dRGB | strict | hue-aware |\n|---|---|---|---|---|---|---|\n" % r.label
		for s in r.samples:
			t += "| %d | %.0f x %.0f | %.1f | %.1f:1 | %.2f | %s | %s |\n" % [s.d, s.w, s.h, s.size, s.contrast, s.drgb, "yes" if s.ok else "no", "yes" if s.ok_hue else "no"]
		t += "\n"
	var f := FileAccess.open(ProjectSettings.globalize_path("res://" + out) if not out.begins_with("/") else out, FileAccess.WRITE)
	f.store_string(t)
	f.close()
	print(t)


## READ_OVERLAY=<dir>: what the measurement actually sampled. Left: the picture with the hazard box (red) and the ring's
## outer edge (cyan). Right: only the ring, with every pixel brighter than 0.15 linear painted yellow (what lifts the ring
## mean). Prints the inner mean / 85th percentile, the ring mean, the share of bright ring pixels and where they sit.
func _overlay(img: Image, r: Rect2, name: String, contrast: float) -> void:
	var W := img.get_width()
	var H := img.get_height()
	var pad := maxf(4.0, 0.35 * maxf(r.size.x, r.size.y))
	var inner := r.intersection(Rect2(0, 0, W, H))
	var outer := Rect2(r.position - Vector2(pad, pad), r.size + Vector2(pad, pad) * 2.0).intersection(Rect2(0, 0, W, H))
	var a := img.duplicate() as Image
	a.convert(Image.FORMAT_RGB8)
	var b := a.duplicate() as Image
	b.fill(Color(0.05, 0.0, 0.1))
	var il: Array[float] = []
	var rsum := 0.0
	var rn := 0
	var bright := 0
	var bsum := 0.0
	var quad := {"above": 0, "below": 0, "left": 0, "right": 0}
	for y in range(int(outer.position.y), int(outer.end.y)):
		for x in range(int(outer.position.x), int(outer.end.x)):
			var px := img.get_pixel(x, y)
			var l := _lin(px)
			if inner.has_point(Vector2(x, y)):
				il.append(l)
				continue
			rsum += l
			rn += 1
			b.set_pixel(x, y, px)
			if l > 0.15:
				bright += 1
				bsum += l
				b.set_pixel(x, y, Color(1, 0.9, 0.1))
				if y < inner.position.y: quad.above += 1
				elif y >= inner.end.y: quad.below += 1
				elif x < inner.position.x: quad.left += 1
				else: quad.right += 1
	il.sort()
	var im := 0.0
	for v in il:
		im += v
	im /= maxf(il.size(), 1)
	var p85: float = il[int(il.size() * 0.85)] if not il.is_empty() else 0.0
	var ring := rsum / maxf(rn, 1)
	var ring_wo := (rsum - bsum) / maxf(rn - bright, 1)
	print("OVERLAY %s contrast %.2f | inner mean %.3f p85 %.3f | ring mean %.3f, without its bright pixels %.3f | bright ring px %d of %d (%.0f%%) %s" % [name, contrast, im, p85, ring, ring_wo, bright, rn, 100.0 * bright / maxf(rn, 1), str(quad)])
	for i in 2:
		var t: Image = [a, b][i]
		for x in range(int(inner.position.x), int(inner.end.x)):
			t.set_pixel(x, int(inner.position.y), Color.RED)
			t.set_pixel(x, int(inner.end.y) - 1, Color.RED)
		for y in range(int(inner.position.y), int(inner.end.y)):
			t.set_pixel(int(inner.position.x), y, Color.RED)
			t.set_pixel(int(inner.end.x) - 1, y, Color.RED)
		for x in range(int(outer.position.x), int(outer.end.x)):
			t.set_pixel(x, int(outer.position.y), Color.CYAN)
			t.set_pixel(x, int(outer.end.y) - 1, Color.CYAN)
		for y in range(int(outer.position.y), int(outer.end.y)):
			t.set_pixel(int(outer.position.x), y, Color.CYAN)
			t.set_pixel(int(outer.end.x) - 1, y, Color.CYAN)
	# crop around the ring and scale up 6x so single pixels are visible
	var crop := Rect2i(Rect2(outer.position - Vector2(30, 18), outer.size + Vector2(60, 36)).intersection(Rect2(0, 0, W, H)))
	var ca := a.get_region(crop)
	var cb := b.get_region(crop)
	var out := Image.create(crop.size.x * 2 + 4, crop.size.y, false, Image.FORMAT_RGB8)
	out.blit_rect(ca, Rect2i(Vector2i.ZERO, crop.size), Vector2i.ZERO)
	out.blit_rect(cb, Rect2i(Vector2i.ZERO, crop.size), Vector2i(crop.size.x + 4, 0))
	out.resize(out.get_width() * 6, out.get_height() * 6, Image.INTERPOLATE_NEAREST)
	out.save_png("%s/%s.png" % [OS.get_environment("READ_OVERLAY"), name])
