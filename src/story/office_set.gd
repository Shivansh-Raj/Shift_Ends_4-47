class_name OfficeSet
extends Node3D
## THE NIGHT SHIFT set (doc 18): one open-plan office floor at night, built once from assets/models/office.glb (+ the
## Waiting Room props), shared by every panel's camera. A panel's JSON "set" block puts it in a state (what the clocks read,
## what the email says, who is sitting where...) and its "anim" names a little motion that runs over the panel's time.
##
## Layout (metres, Godot axes): the employee's desk at the origin, sitter on +Z facing -Z (the screen). Rows of dark desks
## run to the back wall at z = -12.5 (clocks, posters, the lifts with the floor display = the Now-Serving board, the
## vending machine in the far-left corner). The copier is 2.6 m to the right of the employee.
##
## Settings: Disturbing imagery OFF -> no long arm (panel 8), the reflection's ticket-face becomes a blur (panel 5).
## Brutality does nothing here: there is no gore in the prologue at any setting.

const KIT := "res://assets/models/office.glb"
const PROPS := "res://assets/models/props.glb"
const WALL_Z := -12.5
const DESKS := [Vector2(-3.2, 0.0), Vector2(3.2, 0.0), Vector2(-6.4, 0.0), Vector2(6.4, 0.0),
	Vector2(0.0, -3.4), Vector2(-3.2, -3.4), Vector2(3.2, -3.4), Vector2(-6.4, -3.4), Vector2(6.4, -3.4),
	Vector2(0.0, -6.8), Vector2(-3.2, -6.8), Vector2(3.2, -6.8), Vector2(-6.4, -6.8), Vector2(6.4, -6.8),
	Vector2(-3.2, 3.4), Vector2(3.2, 3.4), Vector2(0.0, 3.4)]
const SITTER_DESKS := [5, 4, 6, 1, 0, 10]          ## indices into DESKS for panel 8's colleagues (left to right along the pan)

var pieces := {}                     ## kit piece name -> Mesh
var clocks: Array[Node3D] = []
var screen_text: Label3D
var board_text: Label3D
var sold_out: Label3D
var lamp: SpotLight3D
var screen_light: OmniLight3D
var employee: JumperBody
var sitters: Array[JumperBody] = []
var long_arm: JumperBody
var reflection: Node3D
var ticket_face: MeshInstance3D
var _lamp_default := Transform3D()
var backdrop: MeshInstance3D
var sheets: Array[MeshInstance3D] = []
var printer: Node3D
var circle: MeshInstance3D
var azrael: Node3D
var flame: MeshInstance3D
var flame_light: OmniLight3D
var match_node: Node3D
var guard: Node3D
var torch: SpotLight3D
var torch_beam: MeshInstance3D
var torch_glow: MeshInstance3D
var glove: FpRig
var hands: Array[FpRig] = []
var coin: MeshInstance3D
var badge: Node3D
var coat: Node3D
var card: Node3D
var seat_card: Label3D
var lift_arrows: Array[Label3D] = []
var desk_clock: Label3D
var troffers: Array[MeshInstance3D] = []
var env: Environment
var night_lights: Array[SpotLight3D] = []
var state := {}
var built := false
var _mats := {}


func build() -> void:
	if built:
		return
	built = true
	var kit: Node = (load(KIT) as PackedScene).instantiate()
	for mi: MeshInstance3D in kit.find_children("*", "MeshInstance3D", true, false):
		pieces[String(mi.name)] = mi.mesh
	kit.free()
	var pr: Node = (load(PROPS) as PackedScene).instantiate()
	for mi: MeshInstance3D in pr.find_children("*", "MeshInstance3D", true, false):
		pieces[String(mi.name)] = mi.mesh
	pr.free()
	_environment()
	_room()
	_employee_desk()
	for i in DESKS.size():
		_desk(Vector3(DESKS[i].x, 0, DESKS[i].y), i)
	_back_wall()
	_people()
	_guard()
	_story_props()


# ------------------------------------------------------------------ building

## The office is neutral: the shared character materials, with their albedo turned to grey (cool, slightly blue). So the
## Waiting Room's red vinyl and the Queue Jumper's red bib don't read as threats here: the match is the first warm colour.
static var _greys := {}

static func grey(tex: String) -> ShaderMaterial:
	if _greys.has(tex):
		return _greys[tex]
	var m := ArtLib.mat(tex).duplicate() as ShaderMaterial
	var src := load("res://assets/textures/%s_albedo.png" % tex) as Texture2D
	var img := src.get_image() if src else null
	if img:
		if img.is_compressed():
			img.decompress()
		if not img.is_compressed():
			img.convert(Image.FORMAT_RGBA8)
			img.adjust_bcs(1.0, 1.05, 0.0)
			m.set_shader_parameter("albedo_tex", ImageTexture.create_from_image(img))
	_greys[tex] = m
	return m


static func grey_body(b: JumperBody) -> void:
	for nm: String in b.parts:
		var mi: MeshInstance3D = b.parts[nm]
		var head := nm.begins_with("head_")
		mi.material_override = grey(nm if head else "jumper_body")
		mi.set_instance_shader_parameter("rim", 0.0)


func _put(piece: String, pos: Vector3, yaw := 0.0, parent: Node3D = null, scl := 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = pieces.get(piece)
	mi.material_override = grey("props")
	mi.set_instance_shader_parameter("rim", 0.0)        # the shader's default is a WARM rim (threats): nothing in the office has one
	(parent if parent else self).add_child(mi)
	mi.position = pos
	mi.rotation.y = yaw
	mi.scale = Vector3.ONE * scl
	return mi


func _flat(col: Color, unshaded := false, emit := 0.0) -> StandardMaterial3D:
	var k := "%s%s%s" % [col, unshaded, emit]
	if _mats.has(k):
		return _mats[k]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.9
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emit
	_mats[k] = m
	return m


func _box(pos: Vector3, size: Vector3, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	(parent if parent else self).add_child(mi)
	mi.position = pos
	return mi


func _label(text: String, pos: Vector3, px: float, col: Color, parent: Node3D = null, fs := 48, width := 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = fs
	l.pixel_size = px
	l.modulate = col
	l.outline_size = 0
	l.shaded = false
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	if width > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.width = width
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	(parent if parent else self).add_child(l)
	l.position = pos
	return l


func _environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.012, 0.015)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.52, 0.6)
	env.ambient_light_energy = 0.32
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_light_color = Color(0.02, 0.025, 0.03)
	env.fog_density = 0.02
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.6, 0.7, 0.85)
	moon.light_energy = 0.25
	moon.rotation_degrees = Vector3(-35, -60, 0)
	add_child(moon)


func _room() -> void:
	var carpet := StandardMaterial3D.new()
	carpet.albedo_texture = load("res://assets/textures/w_carpet_albedo.png")
	carpet.uv1_scale = Vector3(14, 12, 1)
	carpet.roughness = 1.0
	_box(Vector3(0, -0.05, -3), Vector3(26, 0.1, 22), carpet)
	var wall := _flat(Color(0.34, 0.36, 0.36))
	_box(Vector3(0, 1.5, WALL_Z - 0.1), Vector3(26, 3.2, 0.2), wall)
	_box(Vector3(-12.6, 1.5, -3), Vector3(0.2, 3.2, 22), wall)
	_box(Vector3(12.6, 1.5, -3), Vector3(0.2, 3.2, 22), wall)
	_box(Vector3(0, 2.95, -3), Vector3(26, 0.1, 22), _flat(Color(0.5, 0.5, 0.5)))
	# windows on the right wall: the city is dark too
	for z in [-9.0, -5.0, -1.0, 3.0]:
		_box(Vector3(12.48, 1.6, z), Vector3(0.05, 1.4, 2.6), _flat(Color(0.32, 0.36, 0.44), true))     # the night sky
	for x in [-7.0, -2.3, 2.3, 7.0]:
		for z in [-9.0, -4.0, 1.0, 5.5]:
			var t := _put("Troffer", Vector3(x, 2.9, z), 0.0, null, 0.55)
			troffers.append(t)
	# night lighting: the few fittings a building leaves on (cool). They give the ink pass shapes to draw.
	for spot: Array in [[Vector3(-6.0, 2.8, -11.0), 2.6, -55.0], [Vector3(0.0, 2.8, -11.2), 3.0, -55.0], [Vector3(-4.0, 2.8, -11.2), 3.0, -55.0], [Vector3(4.0, 2.8, -11.2), 3.0, -55.0],
			[Vector3(8.3, 2.8, -10.6), 4.5, -50.0], [Vector3(-10.0, 2.8, -10.4), 4.0, -70.0],
			[Vector3(-3.2, 2.8, -2.8), 4.0, -90.0], [Vector3(0.0, 2.8, -2.8), 4.0, -90.0], [Vector3(3.2, 2.8, -2.8), 4.0, -90.0], [Vector3(2.0, 2.8, -0.4), 4.0, -90.0]]:
		var l := SpotLight3D.new()
		l.light_color = Color(0.82, 0.9, 1.0)
		l.light_energy = float(spot[1])
		l.spot_range = 7.0
		l.spot_angle = 48.0
		l.spot_attenuation = 0.7
		add_child(l)
		l.position = spot[0]
		l.rotation_degrees = Vector3(float(spot[2]), 0, 0)
		night_lights.append(l)


func _employee_desk() -> void:
	_put("Desk", Vector3.ZERO)
	var mon := _put("Monitor", Vector3(0, 0.74, -0.2))
	var scr := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.55, 0.32)
	scr.mesh = q
	scr.material_override = _flat(Color(0.9, 0.93, 0.98), true)
	mon.add_child(scr)
	scr.position = Vector3(0, 0.32, -0.026)
	screen_text = _label("", Vector3(-0.17, 0.46, -0.022), 0.00034, Color(0.05, 0.05, 0.08), mon, 32, 1000.0)
	screen_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	screen_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	screen_light = OmniLight3D.new()
	screen_light.light_color = Color(0.75, 0.85, 1.0)
	screen_light.light_energy = 0.9
	screen_light.omni_range = 2.2
	mon.add_child(screen_light)
	screen_light.position = Vector3(0, 0.32, 0.25)
	_put("Keyboard", Vector3(0, 0.74, 0.12))
	_put("Notepad", Vector3(-0.38, 0.74, 0.12), 0.25).material_override = _flat(Color(0.93, 0.92, 0.87))
	_put("Mug", Vector3(0.36, 0.74, -0.02))
	_put("DeskLamp", Vector3(-0.56, 0.74, -0.2), 0.5)
	_put("OfficeChair", Vector3(0, 0, 0.62), PI)
	_put("Bin", Vector3(0.75, 0, 0.3))
	lamp = SpotLight3D.new()
	lamp.light_color = Color(1.0, 0.94, 0.82)
	lamp.light_energy = 9.0
	lamp.spot_range = 4.0
	lamp.spot_angle = 52.0
	lamp.shadow_enabled = true
	add_child(lamp)
	lamp.position = Vector3(-0.45, 1.1, -0.05)
	lamp.rotation_degrees = Vector3(-80, -20, 0)
	_lamp_default = lamp.transform
	printer = _put("Printer", Vector3(2.4, 0, -0.6), -PI * 0.5)
	_put("Partition", Vector3(-1.6, 0, -1.6), 0.0)
	_put("Partition", Vector3(1.6, 0, -1.6), 0.0)


var desk_screens: Array[MeshInstance3D] = []

func _desk(at: Vector3, i: int) -> void:
	_put("Desk", at)
	var mon := _put("Monitor", at + Vector3(0, 0.74, -0.2))
	if SITTER_DESKS.has(i):
		var scr := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.55, 0.32)
		scr.mesh = q
		scr.material_override = _flat(Color(0.82, 0.86, 0.92), true)
		mon.add_child(scr)
		scr.position = Vector3(0, 0.32, -0.026)
		scr.visible = false
		desk_screens.append(scr)
	_put("Keyboard", at + Vector3(0, 0.74, 0.12))
	_put("OfficeChair", at + Vector3(0, 0, 0.62), PI + (i % 3 - 1) * 0.3)
	if i % 2 == 0:
		_put("Partition", at + Vector3(0, 0, -0.5))


func _back_wall() -> void:
	for x in [-4.0, 0.0, 4.0]:
		var c := Node3D.new()
		add_child(c)
		c.position = Vector3(x, 2.25, WALL_Z + 0.02)
		c.rotation.x = PI * 0.5
		var face := _put("Clock", Vector3.ZERO, 0.0, c, 0.7)
		face.rotation.x = -PI * 0.5
		var hh := _put("HandHour", Vector3.ZERO, 0.0, c, 0.7)
		var mm := _put("HandMin", Vector3.ZERO, 0.0, c, 0.7)
		hh.rotation.x = -PI * 0.5
		mm.rotation.x = -PI * 0.5
		c.set_meta("h", hh)
		c.set_meta("m", mm)
		clocks.append(c)
		_clock_lamp(c)
	# side-wall clocks too (panel 6's pull back reveals more and more of them)
	for z in [-9.0, -5.0, -1.0]:
		var c2 := Node3D.new()
		add_child(c2)
		c2.position = Vector3(-12.48, 2.25, z)
		c2.rotation = Vector3(PI * 0.5, 0, 0)
		c2.rotate_y(PI * 0.5)
		var f2 := _put("Clock", Vector3.ZERO, 0.0, c2, 0.6)
		f2.rotation.x = -PI * 0.5
		var h2 := _put("HandHour", Vector3.ZERO, 0.0, c2, 0.6)
		var m2 := _put("HandMin", Vector3.ZERO, 0.0, c2, 0.6)
		h2.rotation.x = -PI * 0.5
		m2.rotation.x = -PI * 0.5
		c2.set_meta("h", h2)
		c2.set_meta("m", m2)
		clocks.append(c2)
		_clock_lamp(c2)
	var posters := [["THERE IS NO \"I\"\nIN OVERTIME.", -6.9], ["SMILE!\nTHE CLIENT\nCAN HEAR IT.", -5.4], ["TEAMWORK\nmakes the\nDEADLINE\nwork.", 2.0]]
	for p: Array in posters:
		_box(Vector3(p[1], 1.65, WALL_Z + 0.015), Vector3(0.66, 0.9, 0.03), _flat(Color(0.05, 0.05, 0.06)))
		_box(Vector3(p[1], 1.65, WALL_Z + 0.032), Vector3(0.58, 0.82, 0.005), _flat(Color(0.9, 0.88, 0.82)))
		_label(p[0], Vector3(p[1], 1.68, WALL_Z + 0.06), 0.0011, Color(0.08, 0.08, 0.1), null, 48)
	_put("Lift", Vector3(7.2, 0, WALL_Z + 0.06))
	_put("Lift", Vector3(9.4, 0, WALL_Z + 0.06))
	var board := _put("NowServing", Vector3(8.3, 2.55, WALL_Z + 0.12))
	board.material_override = _flat(Color(0.04, 0.045, 0.05))          # (its atlas face carries the Waiting Room's own number)
	board.scale = Vector3(1.3, 1.0, 0.75)
	board_text = _label("", Vector3(8.3, 2.55, WALL_Z + 0.32), 0.0036, Color(0.72, 1.0, 0.82), null, 56)
	board_text.shaded = false
	board_text.font = FormLectern.bold_font()                       # heavy: the ink pen ate the thin number
	var vend := _put("Vending", Vector3(-10.2, 0, WALL_Z + 0.45))
	vend.material_override = _flat(Color(0.2, 0.22, 0.25))              # panel 5 is about ONE thing: the face in the glass. A flat cabinet
	_box(Vector3(0, -0.4, 1.8), Vector3(0.86, 0.05, 0.1), _flat(Color(0.8, 0.92, 0.88), true), vend)      # (the lit header strip)
	var glass := _put("VendingGlass", Vector3.ZERO, 0.0, vend)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.08, 0.1, 0.13, 0.55)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.metallic_specular = 0.0              # (a mirror-smooth glass turned the machine's own light into a bullseye on the figure)
	gm.roughness = 0.9
	glass.material_override = gm
	sold_out = _label("SOLD OUT", Vector3(0.0, 1.8, 0.47), 0.0016, Color(0.05, 0.08, 0.07), vend, 32)
	var vglow := OmniLight3D.new()
	vglow.light_color = Color(0.8, 0.9, 1.0)
	vglow.light_energy = 1.2
	vglow.omni_range = 3.0
	vend.add_child(vglow)
	vglow.position = Vector3(0, 1.2, 0.9)
	coin = _put("Coin", Vector3(-9.86, 1.24, WALL_Z + 0.88))
	coin.rotation.x = PI * 0.5


## a small cool lamp on each clock face ("clock_lit": panel 6, where the clocks ARE the subject)
var clock_lamps: Array[OmniLight3D] = []

func _clock_lamp(c: Node3D) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color(0.85, 0.92, 1.0)
	l.light_energy = 1.6
	l.omni_range = 0.9
	l.visible = false
	c.add_child(l)
	l.position = Vector3(0, 0.4, 0)
	clock_lamps.append(l)


func _people() -> void:
	employee = _sitter(Vector3(0, 0, 0.6), PI, 2)         # the short-haired head: a head, not a mask strapped to one (face never shown)
	for k in SITTER_DESKS.size():
		var d: Vector2 = DESKS[SITTER_DESKS[k]]
		var s := _sitter(Vector3(d.x, 0, d.y + 0.6), PI + deg_to_rad([24.0, -20.0, 28.0, -26.0, 22.0, -18.0][k]), k + 1)
		sitters.append(s)
	var bib := _label("47", Vector3(0, 1.15, 0.2), 0.006, Color(0.05, 0.05, 0.06), sitters[2], 64)
	bib.rotation.y = 0.0
	long_arm = sitters[1]
	# the reflection in the vending machine's glass: you, standing, with a blank ticket for a face
	reflection = Node3D.new()
	add_child(reflection)
	reflection.position = Vector3(-10.3, 0.12, WALL_Z + 0.58)
	reflection.scale = Vector3.ONE * 0.8
	var rb := JumperBody.new()
	rb.kind = "sitter"
	reflection.add_child(rb)
	rb.rotation.y = 0.0
	rb.set_face(0)
	grey_body(rb)
	rb.play("dormant", 0.0)
	rb.anim.advance(0.4)
	for mi: MeshInstance3D in rb.parts.values():
		mi.material_override = _flat(Color(0.07, 0.075, 0.09), true)          # a silhouette: no bib, no texture, nothing to read but its shape
	backdrop = _box(Vector3(-10.3, 1.05, WALL_Z + 0.46), Vector3(0.62, 1.3, 0.02), _flat(Color(0.6, 0.66, 0.72), true))
	backdrop.name = "GlassBackdrop"
	var rim_ticket := _box(Vector3(0, 1.8, 0.158), Vector3(0.21, 0.27, 0.01), _flat(Color(0.05, 0.05, 0.06), true), reflection)
	rim_ticket.name = "TicketBorder"
	ticket_face = _box(Vector3(0, 1.8, 0.166), Vector3(0.17, 0.23, 0.01), _flat(Color(0.97, 0.95, 0.9), true), reflection)
	# the hands (panel 3, 11): the employee's own, from the rig the player uses
	for w in ["R", "L"]:
		var h := FpRig.make(w)
		add_child(h)
		h.pose = "relax"
		h.visible = false
		hands.append(h)


func _sitter(pos: Vector3, yaw: float, i: int) -> JumperBody:
	var b := JumperBody.new()
	b.kind = "sitter"
	add_child(b)
	b.position = pos
	b.rotation.y = yaw
	b.set_face(i % ArtLib.FACES.size())
	(b.parts["ticket"] as MeshInstance3D).visible = false
	grey_body(b)
	return b


func _guard() -> void:
	guard = Node3D.new()
	add_child(guard)
	_put("Guard", Vector3.ZERO, 0.0, guard, 1.08)
	torch = SpotLight3D.new()
	torch.light_color = Color(1.0, 0.92, 0.66)
	torch.light_energy = 14.0
	torch.spot_range = 16.0
	torch.spot_angle = 14.0
	torch.spot_attenuation = 0.6
	torch.shadow_enabled = true
	guard.add_child(torch)
	torch.position = Vector3(0, 1.3, 0.72)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.03
	cone.bottom_radius = 0.9
	cone.height = 9.0
	torch_beam = MeshInstance3D.new()
	torch_beam.mesh = cone
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bm.albedo_color = Color(1.0, 0.9, 0.6, 0.07)
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	torch_beam.material_override = bm
	torch.add_child(torch_beam)
	torch_beam.rotation.x = -PI * 0.5
	torch_beam.position = Vector3(0, 0, -4.5)
	var g := SphereMesh.new()
	g.radius = 0.07
	g.height = 0.14
	torch_glow = MeshInstance3D.new()
	torch_glow.mesh = g
	torch_glow.material_override = _flat(Color(1.0, 0.95, 0.75), true, 4.0)
	torch.add_child(torch_glow)
	glove = FpRig.make("U")
	add_child(glove)
	glove.pose = "open"
	glove.visible = false


func _story_props() -> void:
	# the circle on the notepad: doodled over and over, never closed (Azrael's halo, before she is anyone)
	circle = MeshInstance3D.new()
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(0.03, 0.03, 0.06)
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	circle.material_override = cmat
	add_child(circle)
	circle.position = Vector3(-0.38, 0.751, 0.12)
	circle.rotation.y = 0.25
	set_circle(0.94)
	# Azrael: the paper folds itself up into a small ash-white figure with letterhead wings
	azrael = _paper_figure()
	add_child(azrael)
	azrael.position = Vector3(-0.38, 0.752, 0.12)
	azrael.visible = false
	# the matchbook and the match; Malice's flame (a warm billboard with a face, and its light)
	_put("Matchbook", Vector3(0.3, 0.745, 0.2), 0.4)
	match_node = Node3D.new()
	add_child(match_node)
	match_node.position = Vector3(0.18, 0.86, 0.2)
	match_node.rotation_degrees = Vector3(0, 0, -18)
	_put("Match", Vector3.ZERO, 0.0, match_node, 1.6)
	match_node.visible = false
	flame = MeshInstance3D.new()
	var fq := QuadMesh.new()
	fq.size = Vector2(0.09, 0.135)
	flame.mesh = fq
	flame.material_override = _flame_mat(0.0)
	match_node.add_child(flame)
	flame.position = Vector3(0, 0.12, 0)
	flame_light = OmniLight3D.new()
	flame_light.light_color = Color(1.0, 0.45, 0.12)
	flame_light.light_energy = 0.0
	flame_light.omni_range = 2.4
	match_node.add_child(flame_light)
	flame_light.position = Vector3(0, 0.12, 0.05)
	# the fountain pen, set down across the notepad
	var pen := MeshInstance3D.new()
	var pcm := CylinderMesh.new()
	pcm.top_radius = 0.0045
	pcm.bottom_radius = 0.0035
	pcm.height = 0.14
	pen.mesh = pcm
	pen.material_override = _flat(Color(0.05, 0.05, 0.07))
	add_child(pen)
	pen.position = Vector3(-0.3, 0.756, 0.17)
	pen.rotation = Vector3(0, 0.9, PI * 0.5)
	# story-3 fragments: your coat on the chair (f_012), a card from home (f_010), lifts that only go down (f_011)
	coat = _put("Coat", Vector3(0, 0.02, 0.62), PI)
	coat.visible = false
	card = Node3D.new()
	add_child(card)
	card.position = Vector3(0.22, 0.75, -0.08)
	card.rotation.y = -0.25
	var c1 := _box(Vector3(0, 0.07, 0.02), Vector3(0.13, 0.14, 0.004), _flat(Color(0.93, 0.91, 0.86)), card)
	c1.rotation.x = -0.25
	var c2 := _box(Vector3(0, 0.07, -0.02), Vector3(0.13, 0.14, 0.004), _flat(Color(0.9, 0.88, 0.82)), card)
	c2.rotation.x = 0.25
	_label("Don't work\ntoo hard,\nlove. x", Vector3(0, 0.075, 0.04), 0.00028, Color(0.08, 0.08, 0.12), card, 40).rotation.x = -0.25
	card.visible = false
	seat_card = _label("RESERVED\n0447", Vector3(0, 0.98, 0.9), 0.0011, Color(0.95, 0.93, 0.86), null, 48)
	seat_card.visible = false
	for lx in [7.2, 9.4]:
		var a := _label("DOWN", Vector3(lx, 2.48, WALL_Z + 0.12), 0.0022, Color(0.75, 1.0, 0.82), null, 64)
		a.visible = false
		lift_arrows.append(a)
	# the badge on its lanyard: No. 04_7 (smudged: the 4 of 4:47 will be the minute they went down)
	badge = Node3D.new()
	add_child(badge)
	badge.position = Vector3(-0.12, 0.752, 0.3)
	badge.rotation.y = -0.3
	_box(Vector3.ZERO, Vector3(0.055, 0.002, 0.085), _flat(Color(0.92, 0.9, 0.84)), badge)
	_label("No. 04_7", Vector3(0, 0.002, 0.01), 0.00035, Color(0.06, 0.06, 0.07), badge, 32).rotation.x = -PI * 0.5
	_box(Vector3(0, 0.001, -0.2), Vector3(0.012, 0.001, 0.32), _flat(Color(0.12, 0.13, 0.16)), badge)
	badge.visible = false
	# the desk clock (green LCD: cool, not a threat colour)
	desk_clock = _label("23:58", Vector3(0.48, 0.8, -0.12), 0.0012, Color(0.6, 1.0, 0.72), null, 48)
	desk_clock.rotation.y = -0.4
	_box(Vector3(0.48, 0.775, -0.135), Vector3(0.12, 0.06, 0.03), _flat(Color(0.05, 0.05, 0.06)))
	# the copier's pages: PLEASE REMAIN SEATED
	for i in 14:
		var s := _put("Sheet", Vector3.ZERO, 0.0)
		s.material_override = _flat(Color(0.94, 0.93, 0.9))
		_label("PLEASE REMAIN\nSEATED.", Vector3(0, 0.004, 0), 0.0011, Color(0.05, 0.05, 0.06), s, 40).rotation.x = -PI * 0.5
		s.visible = false
		sheets.append(s)


## Malice's flame: a teardrop that licks upward, two slit eyes, and (grin 0 / 0.5 / 1) a grin. Drawn once into an image and
## shown on a billboard. Saturated red-orange so the comic pass keeps it as the WARM spot colour (the first in the prologue).
var _flames := {}

func _flame_mat(grin: float) -> StandardMaterial3D:
	if _flames.has(grin):
		return _flames[grin]
	var W := 96
	var H := 144
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	for y in H:
		for x in W:
			var px := (float(x) / W) * 2.0 - 1.0
			var py := 1.0 - (float(y) / H) * 2.0
			var w := 0.62 * (1.0 - smoothstep(-0.9, 1.0, py))
			var sway := 0.1 * sin(py * 3.0) * smoothstep(-0.3, 1.0, py)
			var d := absf(px - sway) - w * (0.55 + 0.45 * sqrt(maxf(0.0, 1.0 - pow((py + 0.35) / 1.25, 2.0))))
			var body := (1.0 - smoothstep(-0.02, 0.04, d)) * smoothstep(-1.0, -0.85, py)
			if body < 0.03:
				continue
			var core := 1.0 - smoothstep(-0.25, 0.0, d + 0.12 * (py + 0.4))
			var c := Color(0.78, 0.1, 0.02).lerp(Color(1.0, 0.42, 0.04), core)
			var ex := absf(px) - 0.17
			var ey := py + 0.12 - (absf(px) - 0.17) * 0.7
			var eyes := absf(ey) < 0.035 * (1.0 - smoothstep(0.0, 0.11, absf(ex))) + 0.008 and absf(ex) < 0.11
			var gy := -0.42 + 0.2 * px * px / 0.2
			var mouth := grin > 0.0 and absf(py - gy) < 0.012 + 0.035 * grin and absf(px) < 0.3 * grin
			if eyes or mouth:
				c = Color(0.1, 0.02, 0.01)
			c.a = body
			img.set_pixel(x, y, c)
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_flames[grin] = m
	return m


func _paper_figure() -> Node3D:
	var n := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tris := [
		# body: a folded cone (4 faces)
		[Vector3(0, 0.0, 0.02), Vector3(-0.02, 0.0, -0.01), Vector3(0, 0.08, 0)],
		[Vector3(-0.02, 0.0, -0.01), Vector3(0.02, 0.0, -0.01), Vector3(0, 0.08, 0)],
		[Vector3(0.02, 0.0, -0.01), Vector3(0, 0.0, 0.02), Vector3(0, 0.08, 0)],
		# wings: two creased sheets (letterhead)
		[Vector3(0, 0.065, 0), Vector3(-0.075, 0.1, -0.02), Vector3(-0.05, 0.04, -0.01)],
		[Vector3(0, 0.065, 0), Vector3(0.075, 0.1, -0.02), Vector3(0.05, 0.04, -0.01)],
		[Vector3(0, 0.065, 0), Vector3(-0.05, 0.04, -0.01), Vector3(-0.02, 0.03, 0.0)],
		[Vector3(0, 0.065, 0), Vector3(0.05, 0.04, -0.01), Vector3(0.02, 0.03, 0.0)],
	]
	for t: Array in tris:
		var nrm := ((t[1] as Vector3) - (t[0] as Vector3)).cross((t[2] as Vector3) - (t[0] as Vector3)).normalized()
		for v: Vector3 in t:
			st.set_normal(nrm)
			st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := _flat(Color(0.86, 0.88, 0.92))
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	n.add_child(mi)
	var head := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.012
	sm.height = 0.024
	head.mesh = sm
	head.material_override = m
	n.add_child(head)
	head.position = Vector3(0, 0.092, 0)
	var halo := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.014
	tm.outer_radius = 0.017
	halo.mesh = tm
	halo.material_override = _flat(Color(0.03, 0.03, 0.06), true)
	n.add_child(halo)
	halo.position = Vector3(0, 0.112, 0)
	return n


## The pen circle: `loops` turns of a slightly wobbly ink line; the last loop stops short unless `closed` >= 1.
func set_circle(closed: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var loops := 4
	var segs := 64
	var w := 0.0022
	for k in loops:
		var r := 0.036 + 0.0025 * sin(k * 2.1)
		var a0 := 0.35 * k
		var span := TAU * (0.9 + 0.02 * k) if k < loops - 1 else TAU * clampf(closed, 0.0, 1.0)
		var prev := Vector3.ZERO
		for i in segs + 1:
			var a := a0 + span * i / segs
			var rr := r + 0.0012 * sin(a * 3.0 + k)
			var p := Vector3(cos(a) * rr, 0, sin(a) * rr)
			if i > 0:
				var d := (p - prev).normalized()
				var side := Vector3(-d.z, 0, d.x) * w * 0.5
				for v: Vector3 in [prev - side, prev + side, p + side, prev - side, p + side, p - side]:
					st.set_normal(Vector3.UP)
					st.add_vertex(v)
			prev = p
	circle.mesh = st.commit()


# ------------------------------------------------------------------ panel states and motion

## A panel's "set" block (missing keys keep the previous panel's state, so the night carries on).
func apply(panel: Dictionary) -> void:
	var s: Dictionary = panel.get("set", {})
	state.merge(s, true)
	_set_clock(String(state.get("clock", "23:58")))
	screen_text.text = String(state.get("email", ""))
	board_text.text = String(state.get("board", "3"))
	var on_sitters := bool(state.get("sitters", false))
	for b in sitters:
		b.visible = on_sitters
	for sc in desk_screens:
		sc.visible = on_sitters                 # their screens are on: heads in silhouette
	_long_arm(on_sitters and bool(state.get("long_arm", false)) and Game.disturbing)
	reflection.visible = bool(state.get("reflection", false))
	backdrop.visible = reflection.visible
	# ON: a blank ticket for a face. OFF: no ticket; the panel draws condensation over the head (the panel's "veil", PanelView)
	ticket_face.visible = Game.disturbing
	reflection.get_node("TicketBorder").visible = Game.disturbing
	lamp.visible = bool(state.get("lamp", true))
	# LIGHTING IS PER PANEL (read from this panel's own "set", never carried over): ambient, lamp_k, screen_k, key
	lamp.light_energy = 9.0 * float(s.get("lamp_k", 1.0))                # the key light
	# "key": {"from": [x,y,z], "at": [x,y,z], "angle": deg}: where the key light stands and what it pools on (default: the desk lamp)
	var key: Dictionary = s.get("key", {})
	if key.has("from") and key.has("at"):
		lamp.position = Vector3(key.from[0], key.from[1], key.from[2])
		lamp.look_at(Vector3(key.at[0], key.at[1], key.at[2]), Vector3.UP)
		lamp.spot_angle = float(key.get("angle", 52.0))
	else:
		lamp.transform = _lamp_default
		lamp.spot_angle = 52.0
	screen_light.light_energy = 0.9 * float(s.get("screen_k", 1.0))
	_head_down(bool(state.get("head_down", false)))
	employee.visible = bool(state.get("employee", true))
	guard.visible = String(state.get("guard", "off")) != "off"
	match String(state.get("guard", "off")):
		"far":
			guard.position = Vector3(3.2, 0, -10.5)
			guard.rotation.y = deg_to_rad(-12.0)
		"close":
			guard.position = Vector3(0.6, 0, 1.9)
			guard.rotation.y = PI + 0.2
	torch_beam.visible = guard.visible
	glove.visible = bool(state.get("glove", false))
	match_node.visible = bool(state.get("match", false))
	flame.visible = false
	flame_light.light_energy = 0.0
	azrael.visible = false
	set_circle(0.94)
	var hv: Variant = state.get("hands", false)
	var where := String(hv) if hv is String else ""
	for h in hands:
		h.visible = where != ""
	if where == "notepad":
		_hands_on_notepad()
	badge.visible = bool(state.get("badge", false))
	coat.visible = bool(state.get("coat", false))
	card.visible = bool(state.get("card", false))
	seat_card.visible = bool(state.get("seat_card", false))
	for a in lift_arrows:
		a.visible = bool(state.get("lift_down", false))
	desk_clock.text = String(state.get("desk_clock", state.get("clock", "23:58")))
	torch.position = Vector3(0, 1.95, 0.32) if bool(state.get("torch_high", false)) else Vector3(0, 1.3, 0.72)
	for s2 in sheets:
		s2.visible = bool(state.get("sheets", false))
	if bool(state.get("sheets", false)):
		for i in sheets.size():
			_sheet_rest(i)
	var tro := bool(state.get("troffers", false))
	for t in troffers:
		t.visible = true
		t.set_instance_shader_parameter("glow", Color(1, 1, 1, 0.6 if tro else 0.0))
	env.ambient_light_energy = float(s.get("ambient", 0.32))
	for cl in clock_lamps:
		cl.visible = bool(s.get("clock_lit", false))
	coin.visible = bool(state.get("coin", false))
	sold_out.visible = coin.visible or bool(state.get("sold_out", false))


func animate(panel: Dictionary, t: float, dt: float) -> void:
	var dur := float(panel.get("dur", 8.0))
	match String(panel.get("anim", "")):
		"coin":
			var k := clampf((t - 0.8) / 0.9, 0.0, 1.0)
			coin.position = Vector3(-9.86, 1.24 - 0.0 * k, WALL_Z + 0.88 - 0.02 * k)
			coin.visible = t < 1.7 or t > 3.2
			if t > 3.2:
				coin.position = Vector3(-9.85, 0.95, WALL_Z + 0.88)
		"printer":
			for i in sheets.size():
				var ph := fmod(t * 0.9 + i * 0.55, 6.0)
				if ph < 1.4 and t > i * 0.4:
					var k2 := ph / 1.4
					var out := printer.global_position + Vector3(-0.3 - k2 * 0.9, 0.62 * (1.0 - k2 * k2) + 0.01, (sin(i * 2.7) * 0.4) * k2)
					sheets[i].position = out
					sheets[i].rotation = Vector3(sin(t * 3.0 + i) * 0.5 * (1.0 - k2), i * 0.7 + k2 * 2.0, cos(t * 2.0 + i) * 0.4 * (1.0 - k2))
				else:
					_sheet_rest(i)
		"board":
			var n := 444 + mini(int(t / maxf(dur * 0.28, 0.1)), 2)
			board_text.text = "NOW SERVING\n%04d" % n
		"match":
			var lit := t > 0.9
			flame.visible = lit
			var f := clampf((t - 0.9) / 0.5, 0.0, 1.0)
			flame.scale = Vector3.ONE * (0.4 + 0.6 * f + (0.5 * exp(-(t - 0.9) * 6.0) if lit else 0.0))
			flame_light.light_energy = (2.2 + 0.5 * sin(t * 23.0) + 0.3 * sin(t * 37.0)) * f if lit else 0.0
			flame.material_override = _flame_mat(1.0 if t > 2.2 else (0.5 if t > 1.8 else 0.0))
		"fold":
			set_circle(0.94 + 0.06 * clampf(t / 1.4, 0.0, 1.0))
			var rise := clampf((t - 1.6) / 1.8, 0.0, 1.0)
			azrael.visible = rise > 0.0
			azrael.scale = Vector3(1.0, maxf(rise, 0.05), 1.0) * (0.6 + 0.4 * rise)
			azrael.position.y = 0.752 + 0.02 * rise
			azrael.rotation.y = 0.4 + rise * 0.6
			match_node.visible = true
			flame.visible = true
			flame_light.light_energy = 1.8 + 0.4 * sin(t * 21.0)
			flame.material_override = _flame_mat(1.0)
		"sweep":
			var a := sin(t * (0.55 if Game.comfort_roll else 0.85)) * 0.6
			torch.rotation = Vector3(-0.22, PI + a, 0)
			torch.light_energy = 9.0 if Game.comfort_roll else 14.0
			guard.position.z = -10.5 + t * 0.25
		"reach":
			glove.visible = true
			var k3 := clampf(t / (dur * 0.8), 0.0, 1.0)
			glove.global_position = Vector3(0.35, 1.7 - 0.45 * k3, 1.25 - 0.3 * k3)
			glove.rotation = Vector3(-1.1 - 0.3 * k3, PI + 0.3, 0.2)
			glove.tick(dt)
			torch.rotation = Vector3(-0.5, PI + 0.15, 0)
		"dive":
			var k4 := clampf(t / dur, 0.0, 1.0)
			for tr in troffers:
				tr.set_instance_shader_parameter("glow", Color(1, 1, 1, 0.6 * k4))
			env.ambient_light_energy = lerpf(0.32, 0.6, k4)
			board_text.text = "NOW SERVING\n0447"
	if hands[0].visible:
		for h in hands:
			h.tick(dt)


func _set_clock(hm: String) -> void:
	var p := hm.split(":")
	if p.size() < 2:
		return
	var h := float(p[0])
	var m := float(p[1])
	for c in clocks:
		(c.get_meta("h") as Node3D).rotation.y = 0.0
		(c.get_meta("h") as Node3D).rotation = Vector3(-PI * 0.5, 0, 0)
		(c.get_meta("h") as Node3D).rotate_object_local(Vector3.FORWARD, -TAU * (fmod(h, 12.0) + m / 60.0) / 12.0)
		(c.get_meta("m") as Node3D).rotation = Vector3(-PI * 0.5, 0, 0)
		(c.get_meta("m") as Node3D).rotate_object_local(Vector3.FORWARD, -TAU * m / 60.0)


func _sheet_rest(i: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = i * 31 + 7
	sheets[i].position = printer.global_position + Vector3(-1.0 - r.randf() * 0.9, 0.003 + i * 0.0015, r.randf_range(-0.6, 0.6))
	sheets[i].rotation = Vector3(0, r.randf() * TAU, 0)


func _hands_on_notepad() -> void:
	var r := hands[0]
	hands[1].visible = false
	r.global_position = Vector3(-0.31, 0.80, 0.27)
	r.rotation = Vector3(-0.45, 0.15, 0.0)
	r.pose = "relax"
	if not r.has_meta("pen"):
		var pen := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.005
		cm.bottom_radius = 0.0035
		cm.height = 0.14
		pen.mesh = cm
		pen.material_override = _flat(Color(0.06, 0.06, 0.08))
		r.hold.add_child(pen)
		pen.rotation = Vector3(0.6, 0, 0)
		r.set_meta("pen", pen)


var _arm_done := false
var _head_done := false

## [D] one colleague's arm a third too long, resting across onto the next desk
func _long_arm(on: bool) -> void:
	if not on or _arm_done or long_arm.skel == null:
		return
	_arm_done = true
	for nm: String in ["farm.L", "uarm.L"]:
		var b := long_arm._bone(nm)
		if b >= 0:
			long_arm.skel.set_bone_pose_scale(b, Vector3(1.0, 1.9, 1.0))
	long_arm._add_rotation(long_arm._bone("uarm.L"), Quaternion(Vector3(0, 0, 1), -1.2))


## 4:47. A slump, not a fold: the curve runs through the spine, the shoulders round, the cheek turns onto the forearms,
## which are placed on the desk (two-bone IK) with the elbows out.
const SLUMP := {"spine": 0.66, "chest": 0.56, "neck": 0.30, "head": 0.14}

func _head_down(on: bool) -> void:
	if not on or _head_done or employee.skel == null:
		return
	_head_done = true
	for nm: String in SLUMP:
		employee._add_rotation(employee._bone(nm), Quaternion(Vector3.RIGHT, float(SLUMP[nm])))
	# shoulders rounded up and forward
	employee._add_rotation(employee._bone("uarm.L"), Quaternion(Vector3(0, 0, 1), 0.25))
	employee._add_rotation(employee._bone("uarm.R"), Quaternion(Vector3(0, 0, 1), -0.25))
	# cheek on the arm: the head rolls to one side and turns away from the room
	employee._add_rotation(employee._bone("neck"), Quaternion(Vector3(0, 0, 1), 0.28))
	employee._add_rotation(employee._bone("head"), Quaternion(Vector3(0, 0, 1), 0.55))
	employee._add_rotation(employee._bone("head"), Quaternion(Vector3.UP, -0.5))
	# forearms across each other on the desk, under the head
	_arm_to("L", Vector3(-0.33, 0.80, 0.22), Vector3(0.06, 0.80, 0.02))
	_arm_to("R", Vector3(0.33, 0.80, 0.24), Vector3(-0.08, 0.83, 0.10))


## put the elbow at `elbow_w` and the hand towards `hand_w` (world points)
func _arm_to(side: String, elbow_w: Vector3, hand_w: Vector3) -> void:
	_aim_bone(employee._bone("uarm." + side), employee._bone("farm." + side), elbow_w)
	_aim_bone(employee._bone("farm." + side), employee._bone("hand." + side), hand_w)


func _aim_bone(b: int, child: int, target_w: Vector3) -> void:
	if b < 0 or child < 0:
		return
	var sk := employee.skel
	var from := sk.get_bone_global_pose(b).origin
	var cur := (sk.get_bone_global_pose(child).origin - from).normalized()
	var want := (sk.global_transform.affine_inverse() * target_w - from).normalized()
	if cur.cross(want).length() > 0.001:
		employee._add_rotation(b, Quaternion(cur, want))
