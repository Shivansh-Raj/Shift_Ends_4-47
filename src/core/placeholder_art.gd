class_name PlaceholderArt
extends RefCounted
## Procedural placeholder materials/textures (no image files needed).
##
## SWAP PIPELINE: every surface kind below resolves through `material(kind)`.
## To use final pixel art, drop PNGs into art/textures/<kind>.png (and
## optionally <kind>_emit.png / <kind>_normal.png). If the file exists it is
## used instead of the procedural texture - no code change needed.
##
## Visual grammar (pillar 5, readability):
##   carpet   = walkable floor        wall     = solid, NOT runnable
##   wallrun  = violet w/ cyan stripes = the ONLY runnable/wall-jumpable surface
##   trim     = bright cream edge line  = ledges / platform edges
##   concrete = platforms             void     = death pits (dark + red edge)
##   hazard   = orange glow            = "you must slide / careful" markers

const TEX := 64
static var _cache := {}
static var debug_old := false     ## stress tool: old surfaces under the new look

## Art spike: painted surfaces, all on shaders/world.gdshader. kind -> [texture, overrides]
const KIT := {
	"carpet": ["w_carpet", {}], "wall": ["w_wall", {"wainscot": 1.0}],
	# THE SHIFT, Floor 2 (administration): the same wallpaper and carpet, aged warmer and darker (formal, restricted)
	"wall_admin": ["w_wall", {"wainscot": 1.0, "tint": Color(0.92, 0.86, 0.74), "floor_y": 4.0}], "carpet_admin": ["w_carpet", {"tint": Color(0.62, 0.48, 0.44)}], "ceiling": ["w_ceiling", {"bow": 0.085}], "concrete": ["w_concrete", {}],
	"hazard": ["w_vinyl", {"emission": Color(1.0, 0.42, 0.08), "emission_energy": 1.1}],
}


static func _kit(kind: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/world.gdshader")
	for k in ["albedo", "normal", "orm"]:
		m.set_shader_parameter(k + "_tex", load("res://assets/textures/%s_%s.png" % [KIT[kind][0], k]))
	m.set_shader_parameter("wood_tex", load("res://assets/textures/w_wood_albedo.png"))
	m.set_shader_parameter("wood_nrm", load("res://assets/textures/w_wood_normal.png"))
	for k: String in KIT[kind][1]:
		m.set_shader_parameter(k, KIT[kind][1][k])
	return m



static func material(kind: String) -> Material:
	if _cache.has(kind):
		return _cache[kind]
	if Game.new_art and not debug_old and KIT.has(kind) and RenderingServer.get_rendering_device() != null:
		_cache[kind] = _kit(kind)
		return _cache[kind]
	var m := StandardMaterial3D.new()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.roughness = 1.0
	m.metallic = 0.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	var tiled := true
	match kind:
		"carpet":
			m.albedo_texture = _tex("carpet", _gen_carpet())
		"wall":
			m.albedo_texture = _tex("wall", _gen_wall())
		"wallrun":
			m.albedo_texture = _tex("wallrun", _gen_wallrun(false))
			m.emission_enabled = true
			m.emission_texture = _tex("wallrun_emit", _gen_wallrun(true))
			m.emission_energy_multiplier = 2.2
		"ceiling":
			m.albedo_texture = _tex("ceiling", _gen_ceiling())
		"concrete":
			m.albedo_texture = _tex("concrete", _gen_concrete())
		"trim":
			tiled = false
			m.albedo_color = Color(1.0, 0.93, 0.62)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.86, 0.45)
			m.emission_energy_multiplier = 1.8
		"light":
			tiled = false
			m.albedo_color = Color(1.0, 0.98, 0.85)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.96, 0.78)
			m.emission_energy_multiplier = 2.4
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		"void":
			tiled = false
			m.albedo_color = Color(0.02, 0.0, 0.05)
			m.emission_enabled = true
			m.emission = Color(0.45, 0.02, 0.1)
			m.emission_energy_multiplier = 0.8
		"hazard":
			tiled = false
			m.albedo_color = Color(1.0, 0.5, 0.1)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.45, 0.08)
			m.emission_energy_multiplier = 2.0
		"marker":
			tiled = false
			m.albedo_color = Color(0.35, 0.9, 1.0)
			m.emission_enabled = true
			m.emission = Color(0.3, 0.85, 1.0)
			m.emission_energy_multiplier = 1.2
		_:
			tiled = false
			m.albedo_color = Color(1, 0, 1)
	if tiled:
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE * 0.5  # one texture tile = 2 m
	_cache[kind] = m
	return m


# --- texture lookup: prefer a real PNG if present ---------------------------

static func _tex(id: String, generated: Image) -> Texture2D:
	var path := "res://art/textures/%s.png" % id
	if ResourceLoader.exists(path):
		return load(path)
	generated.generate_mipmaps()
	return ImageTexture.create_from_image(generated)


static func _img() -> Image:
	var i := Image.create(TEX, TEX, false, Image.FORMAT_RGBA8)
	return i


static func _gen_carpet() -> Image:
	var i := _img()
	var rng := RandomNumberGenerator.new()
	rng.seed = 101
	var base := Color(0.20, 0.30, 0.31)
	for y in TEX:
		for x in TEX:
			var n := rng.randf_range(-0.045, 0.045)
			var c := Color(base.r + n, base.g + n, base.b + n)
			# diamond pattern of the institutional carpet
			var d := absi(x - 32) + absi(y - 32)
			if d % 16 < 2:
				c = c.lightened(0.10)
			# tile seam
			if x < 1 or y < 1:
				c = c.darkened(0.35)
			i.set_pixel(x, y, c)
	return i


static func _gen_wall() -> Image:
	var i := _img()
	var rng := RandomNumberGenerator.new()
	rng.seed = 202
	var base := Color(0.55, 0.60, 0.46)  # sickly waiting-room green
	for y in TEX:
		for x in TEX:
			var n := rng.randf_range(-0.025, 0.025)
			var c := Color(base.r + n, base.g + n, base.b + n)
			if y < 2:
				c = c.darkened(0.3)
			if x == 0:
				c = c.darkened(0.15)
			i.set_pixel(x, y, c)
	return i


static func _gen_ceiling() -> Image:
	var i := _img()
	var rng := RandomNumberGenerator.new()
	rng.seed = 303
	for y in TEX:
		for x in TEX:
			var n := rng.randf_range(-0.03, 0.03)
			var c := Color(0.62 + n, 0.62 + n, 0.55 + n)
			if (x % 32) < 2 or (y % 32) < 2:
				c = Color(0.25, 0.25, 0.22)
			elif rng.randf() < 0.04:
				c = c.darkened(0.25)  # acoustic pin holes
			i.set_pixel(x, y, c)
	return i


static func _gen_concrete() -> Image:
	var i := _img()
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	for y in TEX:
		for x in TEX:
			var n := rng.randf_range(-0.05, 0.05)
			var c := Color(0.42 + n, 0.42 + n, 0.46 + n)
			if x < 1 or y < 1:
				c = c.darkened(0.4)
			i.set_pixel(x, y, c)
	return i


static func _gen_wallrun(emit: bool) -> Image:
	var i := _img()
	var rng := RandomNumberGenerator.new()
	rng.seed = 505
	var cyan := Color(0.35, 0.95, 1.0)
	var violet := Color(0.65, 0.3, 1.0)
	for y in TEX:
		for x in TEX:
			var base := Color(0.13, 0.07, 0.24)
			base = base.lightened(rng.randf_range(0.0, 0.04))
			var glow := Color(0, 0, 0)
			# Bold horizontal run-line + chevron ticks: reads as "run along me"
			if y >= 14 and y < 18:
				glow = cyan
			elif y >= 46 and y < 48:
				glow = violet
			else:
				var cy := 30
				var chev := absi((x % 16) - 8) + (y - cy)  # '<' shaped chevron pointing down-left
				if y > 22 and y < 40 and (chev == 0 or chev == 1):
					glow = violet
			if emit:
				i.set_pixel(x, y, glow)
			else:
				i.set_pixel(x, y, base if glow.v == 0.0 else glow.darkened(0.2))
	return i
