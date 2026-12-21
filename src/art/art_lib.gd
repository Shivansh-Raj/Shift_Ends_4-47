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
		m.set_shader_parameter("gore_tier", float(_gore_tier))
		_mats[tex] = m
	return _mats[tex]


## gore tier on every character material (one shader uniform; 0 = no holes, cuts or soak)
static func set_gore_tier(t: int) -> void:
	for m: ShaderMaterial in _mats.values():
		m.set_shader_parameter("gore_tier", float(t))
	_gore_tier = t


static var _gore_tier := 1
