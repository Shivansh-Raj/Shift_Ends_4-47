class_name Dread
extends Node
## gore-chaos section 3: making the Waiting Room unsettling, not just bloody. Dresses every chunk as it is built.
## LOOKS ONLY: nothing here collides, nothing stands in the route (props sit against the walls or in the ceiling), and the
## run plays the same with all of it off. Game.disturbing (on by default) gates the WORST of it (marked [D]).
## Every detail has a reason in the story (docs/gore/dread_details.md): the Dreamer's memory, or the world editing itself.
##
##  WRONG PEOPLE   seated figures: too still; [D] too many joints; faces turned slightly away; one wearing YOUR number;
##                 a few WATCH you pass (the head follows you, and snaps away when you look at it)
##  BODY HORROR    [D] vents that breathe; [D] chairs with stitched seams; [D] a ceiling tile sagging around a face
##                 pressed into it from above; signs that REWRITE themselves while you are not looking
##  RECURRING      the ( ) eyelids, sometimes OPEN (spike_look); the empty chair with a blanket and slippers; the coat that
##                 moves one chair each chunk; windows showing one more person each time
##  BLOODLESS      (breathers only) the sound drops out; one light panel dies as you reach it; the PA calls your number;
##                 the Usher's beam resting on an empty spot where something is
## CAPS: MAX_SITTERS bodies alive, MAX_BEAMS extra spotlights, <= 5 props per chunk, no shadows from any of it.

const MAX_SITTERS := 2
const MAX_BEAMS := 1
const SIGN_TEXTS := ["PLEASE TAKE A NUMBER", "PLEASE TAKE YOUR NUMBER", "YOUR NUMBER WAS CALLED", "WHY DIDN'T YOU ANSWER?", "PLEASE REMAIN SEATED", "YOU ARE EXPECTED",
	"RE: RE: URGENT", "RE: you", "PLEASE REMAIN SEATED ( )"]          ## story-3: the email thread (doc 18) rewrites itself into the signs
## story-3: the office poster, a little more wrong each time you see it
const POSTERS := ["THERE IS NO \"I\" IN OVERTIME.", "THERE IS NO \"I\" IN OVERTlME.", "THERE IS NO \"YOU\" IN OVERTIME.", "THERE IS NO TIME IN OVERTIME.", "THERE IS NO \"I\". THERE IS OVERTIME.", "THERE IS NO \"I\" IN 04:47."]
## story-3: the wristband, the badge, the PA and the patient wearing your number: always 0447 (04:47, the minute)
const YOUR_NUMBER := 447

var level: RunLevel
var chunk_i := 0
var sitters: Array[JumperBody] = []
var signs: Array[Label3D] = []
var beams := 0
var stats := {}                          ## kind -> count spawned (tests, report)
var log: Array = []                      ## [chunk_i, kind]
var _watchers: Array[JumperBody] = []
var _silence_t := 0.0
var _vol0 := 0.0
var _mat_cache := {}
static var _face_mesh: Mesh


static func player_number() -> int:
	return YOUR_NUMBER


func begin_run() -> void:
	chunk_i = 0
	desk_zone = -1
	desk_zones.clear()
	stats.clear()
	log.clear()


func _mat(key: String, col: Color, emit := 0.0, alpha := 1.0, unshaded := false) -> StandardMaterial3D:
	if not _mat_cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(col.r, col.g, col.b, alpha)
		if alpha < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if emit > 0.0:
			m.emission_enabled = true
			m.emission = col
			m.emission_energy_multiplier = emit
		if unshaded:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat_cache[key] = m
	return _mat_cache[key]


func _note(kind: String) -> void:
	stats[kind] = int(stats.get(kind, 0)) + 1
	log.append([chunk_i, kind])


## DRAW-CALL BUDGET: every box prop of a chunk goes into ONE mesh with vertex colours (one draw for the whole chunk).
## parts = [[size, pos, rot_x], ...] in the prop's own space, placed at `pos` turned by `rot_y`; colour from the material.
var _batch: SurfaceTool
var _batch_n := 0
static var _box_arrays: Array = []
static var _vc_mat: StandardMaterial3D


func _merged(_parent: Node3D, parts: Array, m: Material, pos: Vector3, rot_y := 0.0) -> void:
	if _box_arrays.is_empty():
		var bm := BoxMesh.new()
		_box_arrays = bm.get_mesh_arrays()
	var col: Color = (m as StandardMaterial3D).albedo_color
	var verts: PackedVector3Array = _box_arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = _box_arrays[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = _box_arrays[Mesh.ARRAY_INDEX]
	var place := Transform3D(Basis(Vector3.UP, rot_y), pos)
	for p: Array in parts:
		var xf := place * Transform3D(Basis(Vector3.RIGHT, float(p[2]) if p.size() > 2 else 0.0).scaled(p[0]), p[1])
		for i in idx:
			_batch.set_color(col)
			_batch.set_normal((xf.basis * norms[i]).normalized())
			_batch.add_vertex(xf * verts[i])
		_batch_n += 1


func _commit(holder: Node3D) -> void:
	if _batch_n == 0:
		return
	if _vc_mat == null:
		_vc_mat = StandardMaterial3D.new()
		_vc_mat.vertex_color_use_as_albedo = true
		_vc_mat.roughness = 0.6
	var mi := MeshInstance3D.new()
	mi.mesh = _batch.commit()
	mi.material_override = _vc_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "DreadProps"
	holder.add_child(mi)


func _box(parent: Node3D, size: Vector3, m: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.position = pos
	return mi


## a spot against a wall (x = +-side_x) that is clear of all solids, or null
func _wall_spot(b: ChunkBuilder, side_x: float, size := Vector3(1.0, 1.9, 1.0)) -> Variant:
	var zs := RunEvent.quiet_zs(b, 1.5, 2.0)
	zs.shuffle()
	for z in zs:
		for s: float in [1.0, -1.0]:
			var p := Vector3(s * side_x, 0.0, z)
			if RunEvent.clear(b, AABB(p - Vector3(size.x * 0.5, -0.05, size.z * 0.5), size)):
				return p
	return null


# ------------------------------------------------------------------ dressing (one call per chunk built)

func dress(b: ChunkBuilder, holder: Node3D, chunk_id: String) -> void:
	chunk_i += 1
	if chunk_id in ["start", "rewrite_hall"]:
		return
	_batch = SurfaceTool.new()
	_batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	_batch_n = 0
	var breather := int(ChunkLib.META.get(chunk_id, {"heat": 1}).heat) == 0
	var props := 0
	# the coat: every chunk, one chair further along than last time
	_coat(b, holder)
	props += 1
	# a signs that rewrites itself
	if randf() < 0.6:
		_sign(holder, b)
		props += 1
	# wrong people
	if randf() < 0.45 and sitters.size() < MAX_SITTERS:
		_sitter(b, holder)
		props += 1
	# the empty chair with blanket and slippers (now and then)
	if chunk_i % 3 == 1:
		_empty_chair(b, holder)
		props += 1
	# body horror [D]
	if Game.disturbing and props < 5:
		match randi() % 3:
			0: _vent(holder, b)
			1: _stitched_chair(b, holder)
			2: _sagging_face(holder, b)
		props += 1
	# windows: one more person each time you pass one
	for w in holder.find_children("*", "MeshInstance3D", true, false):
		if w.is_in_group("usher_mirror"):
			_window_people(w as MeshInstance3D)
	if breather:
		_bloodless(b, holder)
		_office_desk(b, holder)
	if randf() < 0.3:
		_poster(holder, b)
	_commit(holder)


func _coat(b: ChunkBuilder, holder: Node3D) -> void:
	var z := -8.0 - float(chunk_i % 30) * 1.2               # one chair further each chunk
	var p := Vector3(-5.3, 0.0, z)
	if not RunEvent.clear(b, AABB(p - Vector3(0.5, -0.05, 0.5), Vector3(1.0, 1.8, 1.0))):
		p.x = 5.3
	_merged(holder, [[Vector3(0.5, 0.06, 0.5), Vector3(0, 0.45, 0)], [Vector3(0.5, 0.6, 0.06), Vector3(0, 0.75, 0.22 * signf(p.x))]], _mat("chair", Color(0.25, 0.27, 0.25)), p)
	_merged(holder, [[Vector3(0.46, 0.9, 0.16), Vector3(0, 0.95, 0.18 * signf(p.x)), 0.12]], _mat("coat", Color(0.33, 0.27, 0.2)), p)
	_note("coat")


## story-3: once per 1000 m zone, at the side of a breather: a lit desk at 4 a.m. (monitor on, lamp, a notepad, the chair
## pushed back). Somebody's. Batched with the other props; the screen is one extra unshaded quad.
var desk_zone := -1
var desk_zones: Array[int] = []          ## (tests) the zones that got a desk this run
var posters_seen := 0

func _office_desk(b: ChunkBuilder, holder: Node3D) -> void:
	var zone := int((-holder.global_position.z + level.origin_shift) / 1000.0)
	if zone == desk_zone:
		return
	var sp: Variant = _wall_spot(b, 5.1, Vector3(1.6, 1.6, 1.2))
	if sp == null:
		return
	desk_zone = zone
	desk_zones.append(zone)
	var p: Vector3 = sp
	var face := -signf(p.x) * PI * 0.5                      # the sitter's side faces the corridor
	var dark := _mat("desk_metal", Color(0.22, 0.23, 0.24))
	_merged(holder, [[Vector3(1.4, 0.03, 0.75), Vector3(0, 0.73, 0)], [Vector3(0.04, 0.72, 0.7), Vector3(-0.67, 0.36, 0)], [Vector3(0.4, 0.7, 0.66), Vector3(0.47, 0.36, 0)],
		[Vector3(0.6, 0.37, 0.04), Vector3(0, 1.08, -0.2)], [Vector3(0.05, 0.3, 0.05), Vector3(0, 0.88, -0.17)]], dark, p, face)
	_merged(holder, [[Vector3(0.15, 0.01, 0.21), Vector3(-0.38, 0.75, 0.12)]], _mat("notepad", Color(0.9, 0.89, 0.84)), p, face)
	_merged(holder, [[Vector3(0.5, 0.08, 0.48), Vector3(0, 0.46, 0.85)], [Vector3(0.46, 0.55, 0.07), Vector3(0, 0.8, 1.1)]], _mat("chair", Color(0.25, 0.27, 0.25)), p, face)
	var scr := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.55, 0.32)
	scr.mesh = q
	scr.material_override = _mat("desk_screen", Color(0.85, 0.9, 1.0), 0.0, 1.0, true)
	scr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(scr)
	scr.transform = Transform3D(Basis(Vector3.UP, face), p) * Transform3D(Basis.IDENTITY, Vector3(0, 1.08, -0.175))
	scr.add_to_group("office_desk")
	_note("office_desk")


func _poster(holder: Node3D, b: ChunkBuilder) -> void:
	var l := Label3D.new()
	l.text = POSTERS[posters_seen % POSTERS.size()]
	posters_seen += 1
	l.font_size = 56
	l.pixel_size = 0.005
	l.modulate = Color(0.12, 0.12, 0.13)
	l.outline_size = 0
	l.shaded = true
	holder.add_child(l)
	var s := 1.0 if randf() < 0.5 else -1.0
	l.position = Vector3(s * 5.95, 2.2, -randf_range(10.0, b.length - 8.0))
	l.rotation.y = -s * PI * 0.5
	var card := _box(holder, Vector3(0.02, 0.6, 1.9), _mat("poster", Color(0.86, 0.84, 0.78)), l.position + Vector3(s * 0.02, 0, 0))
	card.rotation.y = 0.0
	_note("poster")


func _sign(holder: Node3D, b: ChunkBuilder) -> void:
	var l := Label3D.new()
	l.text = SIGN_TEXTS[0]
	l.font_size = 72
	l.pixel_size = 0.008
	l.modulate = Color(0.86, 0.9, 0.82)
	l.outline_size = 0
	l.shaded = false
	holder.add_child(l)
	var s := 1.0 if randf() < 0.5 else -1.0
	l.position = Vector3(s * 5.95, 2.9, -randf_range(10.0, b.length - 8.0))
	l.rotation.y = -s * PI * 0.5
	l.set_meta("i", 0)
	signs.append(l)
	_note("sign")


func _sitter(b: ChunkBuilder, holder: Node3D) -> void:
	var sp: Variant = _wall_spot(b, 5.0)
	if sp == null:
		return
	var p: Vector3 = sp
	var body := JumperBody.new()
	body.kind = "sitter"
	holder.add_child(body)
	body.position = p
	body.rotation.y = PI * 0.5 if p.x < 0.0 else -PI * 0.5          # facing the corridor...
	body.rotation.y += deg_to_rad(randf_range(18.0, 28.0)) * (1.0 if randf() < 0.5 else -1.0)   # ...slightly turned away
	body.set_face(randi() % ArtLib.FACES.size())
	for mi: MeshInstance3D in body.parts.values():
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_merged(holder, [[Vector3(0.55, 0.06, 0.55), Vector3(0, 0.45, 0)]], _mat("chair", Color(0.25, 0.27, 0.25)), p)
	var kinds := ["still", "watcher", "number"]
	if Game.disturbing:
		kinds.append("joints")
	var k: String = kinds[randi() % kinds.size()]
	body.set_meta("dread", k)
	match k:
		"joints":
			body.set_meta("joints", true)                 # stretched in _process (bones), see below
		"number":
			var tag := Label3D.new()
			tag.text = "No. %04d" % player_number()
			tag.font_size = 40
			tag.pixel_size = 0.004
			tag.modulate = Color(0.1, 0.1, 0.1)
			tag.shaded = true
			body.add_child(tag)
			tag.position = Vector3(0, 1.25, 0.2)
		"watcher":
			_watchers.append(body)
	sitters.append(body)
	body.tree_exited.connect(func() -> void:
		sitters.erase(body)
		_watchers.erase(body))
	_note("sitter_" + k)


func _empty_chair(b: ChunkBuilder, holder: Node3D) -> void:
	var sp: Variant = _wall_spot(b, 5.2)
	if sp == null:
		return
	var p: Vector3 = sp
	var ry := PI * 0.5 if p.x < 0.0 else -PI * 0.5
	_merged(holder, [[Vector3(0.55, 0.06, 0.55), Vector3(0, 0.45, 0)], [Vector3(0.55, 0.6, 0.06), Vector3(0, 0.78, -0.25)]], _mat("chair", Color(0.25, 0.27, 0.25)), p, ry)
	_merged(holder, [[Vector3(0.6, 0.05, 0.7), Vector3(0, 0.5, 0.05), 0.25]], _mat("blanket", Color(0.55, 0.42, 0.45)), p, ry)
	_merged(holder, [[Vector3(0.09, 0.05, 0.24), Vector3(-0.09, 0.03, 0.42)], [Vector3(0.09, 0.05, 0.24), Vector3(0.09, 0.03, 0.42)]], _mat("slipper", Color(0.62, 0.55, 0.48)), p, ry)
	_note("empty_chair")


func _vent(holder: Node3D, b: ChunkBuilder) -> void:
	var s := 1.0 if randf() < 0.5 else -1.0
	var v := _box(holder, Vector3(0.08, 0.5, 0.9), _mat("vent", Color(0.12, 0.12, 0.11)), Vector3(s * 5.95, 2.5, -randf_range(10.0, b.length - 8.0)))
	v.add_to_group("dread_vent")
	v.set_meta("phase", randf() * TAU)
	_note("vent")


func _stitched_chair(b: ChunkBuilder, holder: Node3D) -> void:
	var sp: Variant = _wall_spot(b, 5.2)
	if sp == null:
		return
	var p: Vector3 = sp
	var ry := PI * 0.5 if p.x < 0.0 else -PI * 0.5
	var skin := _mat("skin", Color(0.62, 0.48, 0.42))
	skin.roughness = 0.35
	_merged(holder, [[Vector3(0.58, 0.12, 0.58), Vector3(0, 0.47, 0)], [Vector3(0.58, 0.62, 0.1), Vector3(0, 0.8, -0.25)]], skin, p, ry)
	var st := []                                             # the seam: dark stitches across the seat and back
	for i in 6:
		st.append([Vector3(0.012, 0.13, 0.05), Vector3(-0.2 + i * 0.08, 0.53, 0.0)])
		st.append([Vector3(0.012, 0.05, 0.11), Vector3(-0.2 + i * 0.08, 0.95, -0.2)])
	_merged(holder, st, _mat("stitch", Color(0.08, 0.04, 0.04)), p, ry)
	_note("stitched_chair")


func _sagging_face(holder: Node3D, b: ChunkBuilder) -> void:
	# a ceiling tile bulging down around the shape of a face pressed into it from above (the mask head, upside down)
	var z := -randf_range(10.0, b.length - 8.0)
	var x := randf_range(-3.5, 3.5)
	if _face_mesh == null:                                   # once, at the first one (prewarm does it behind the loader)
		var src: Node3D = (load(JumperBody.SCENE) as PackedScene).instantiate()
		for mi: MeshInstance3D in src.find_children("head_mask", "MeshInstance3D", true, false):
			_face_mesh = mi.mesh
		src.free()
	if _face_mesh == null:
		return
	var face := MeshInstance3D.new()
	face.mesh = _face_mesh
	face.material_override = _mat("tile_skin", Color(0.78, 0.76, 0.66))     # tile-coloured: it is the TILE that has a face
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(face)
	face.position = Vector3(x, ChunkBuilder.CEIL_Y + 1.62, z)
	face.rotation = Vector3(PI * 0.5, 0.0, 0.0)              # face DOWN, pressing through
	face.scale = Vector3.ONE * 1.4
	face.add_to_group("dread_face")
	_note("sagging_face")


func _window_people(w: MeshInstance3D) -> void:
	if w.has_meta("people"):
		return
	var n := 1 + (chunk_i / 2) % 4                            # one more, then more again
	w.set_meta("people", n)
	var m := _mat("silhouette", Color(0.02, 0.03, 0.03), 0.0, 0.55, true)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var cm := CapsuleMesh.new()
		cm.radius = 0.22
		cm.height = 1.5
		st.append_from(cm, 0, Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.04)), Vector3(-1.4 + i * 0.9 + randf_range(-0.1, 0.1), -0.7, -0.03)))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	w.add_child(mi)
	_note("window_people")


## breathers only: the bloodless ones. One of them per breather, at most.
func _bloodless(b: ChunkBuilder, holder: Node3D) -> void:
	match randi() % 4:
		0:
			holder.set_meta("silence", true)                       # the sound drops out when you get there (_process)
			_note("silence")
		1:
			holder.set_meta("dying_panel", true)
			_note("dying_panel")
		2:
			var l := Label3D.new()
			l.text = "NOW SERVING\n%04d" % player_number()
			l.font_size = 96
			l.pixel_size = 0.01
			l.modulate = Color(1.0, 0.92, 0.75)
			holder.add_child(l)
			l.position = Vector3(0, 5.6, -b.length * 0.5)
			holder.set_meta("pa", true)
			_note("pa_number")
		3:
			if beams < MAX_BEAMS:
				var s := SpotLight3D.new()
				s.light_color = Color(1.0, 0.95, 0.8)
				s.light_energy = 6.0
				s.spot_angle = 14.0
				s.spot_range = 9.0
				s.shadow_enabled = false
				holder.add_child(s)
				s.position = Vector3(randf_range(-3, 3), ChunkBuilder.CEIL_Y - 0.2, -b.length * 0.5)
				s.rotation.x = -PI * 0.5                           # straight down onto an empty patch of floor
				beams += 1
				s.tree_exited.connect(func() -> void: beams -= 1)
				_note("beam")


# ------------------------------------------------------------------ alive

func _process(dt: float) -> void:
	if level == null or level.player == null:
		return
	var cam := level.player.camera
	var fwd := -cam.global_basis.z
	var pp := level.player.global_position
	var t := Time.get_ticks_msec() / 1000.0
	# signs rewrite themselves only while you are not looking at them
	for i in range(signs.size() - 1, -1, -1):
		var l := signs[i]
		if not is_instance_valid(l):
			signs.remove_at(i)
			continue
		var to := l.global_position - cam.global_position
		if fwd.dot(to.normalized()) < 0.2 and to.length() < 30.0 and randf() < dt * 0.8:
			var k := (int(l.get_meta("i")) + 1) % SIGN_TEXTS.size()
			l.set_meta("i", k)
			l.text = SIGN_TEXTS[k]
	# watchers: the head follows you as you pass; look straight at one and it snaps away
	for w in _watchers:
		if not is_instance_valid(w) or w.skel == null:
			continue
		var d := w.global_position.distance_to(pp)
		var looked := fwd.dot((w.global_position - cam.global_position).normalized()) > 0.93
		if d < 9.0 and not looked:
			var local := w.global_basis.orthonormalized().inverse() * (pp - w.global_position)
			w._add_rotation(w._b_head, Quaternion(Vector3.UP, clampf(atan2(local.x, local.z), -1.4, 1.4)))
	# too many joints [D]: the arms and neck a third too long, the head at a wrong angle
	for s in sitters:
		if is_instance_valid(s) and s.has_meta("joints") and s.skel:
			for nm: String in ["farm.L", "farm.R", "neck"]:
				var bi := s._bone(nm)
				if bi >= 0:
					s.skel.set_bone_pose_scale(bi, Vector3(1.0, 1.4, 1.0))
			s._add_rotation(s._b_head, Quaternion(Vector3(0, 0, 1), 1.2))
	# vents breathe [D]
	for v: Node3D in get_tree().get_nodes_in_group("dread_vent"):
		var k := 1.0 + 0.18 * sin(t * 1.3 + float(v.get_meta("phase")))
		v.scale = Vector3(k * 1.6, 1.0 + (k - 1.0) * 0.5, 1.0)
	# breathers: silence and the dying panel happen when you get there
	var ch := level.current_chunk()
	if not ch.is_empty():
		var node: Node3D = ch.node
		if node.get_meta("silence", false) and not node.has_meta("silenced"):
			node.set_meta("silenced", true)
			_silence_t = 1.6
			_vol0 = AudioServer.get_bus_volume_db(0)
		if node.get_meta("dying_panel", false) and not node.has_meta("died") and level.events.active.is_empty():
			node.set_meta("died", true)
			level.dark_from_z = pp.z - 4.0
			level.dark_to_z = pp.z - 9.0
			Juice.play("g_thud", -12.0, 1.6)
	if _silence_t > 0.0:
		_silence_t -= dt
		AudioServer.set_bus_volume_db(0, _vol0 - 30.0 * clampf(minf(_silence_t, 1.6 - _silence_t) * 4.0, 0.0, 1.0))
		if _silence_t <= 0.0:
			AudioServer.set_bus_volume_db(0, _vol0)
