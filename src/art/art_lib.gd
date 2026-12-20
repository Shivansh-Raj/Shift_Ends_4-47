class_name ArtLib
extends RefCounted
## Shared character materials. Every one uses shaders/character.gdshader, so the first-run compile happens once.

const FACES := ["mask", "doll", "clerk"]     ## index = Game.jumper_face
static var _mats := {}


static func mat(tex: String, depth := 1.0) -> ShaderMaterial:
	if not _mats.has(tex):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/character.gdshader")
		for k in ["albedo", "normal", "orm"]:
			m.set_shader_parameter(k + "_tex", load("res://assets/textures/%s_%s.png" % [tex, k]))
		m.set_shader_parameter("normal_depth", depth)
		_mats[tex] = m
	return _mats[tex]
