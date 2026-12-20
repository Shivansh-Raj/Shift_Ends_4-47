class_name PixelView
extends Control
## Renders the 3D world into a low-resolution SubViewport and presents it
## upscaled through the post shader. Everything 3D lives inside `viewport`;
## HUD/UI are drawn on top at full resolution.
##
## Compatibility-renderer friendly: lighting/shadows/fog happen in the 3D pass,
## and every full-screen effect is a plain 2D shader on a TextureRect.

@export var internal_height := 270
@export_file("*.tscn") var level_path := "res://scenes/levels/test_arena.tscn"

var viewport: SubViewport
var level: Node
var _rect: TextureRect
var _mat: ShaderMaterial


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	viewport = SubViewport.new()
	viewport.name = "GameViewport"
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.positional_shadow_atlas_size = 2048
	viewport.handle_input_locally = false
	add_child(viewport)

	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/post_pixel.gdshader")
	_mat.set_shader_parameter("screen_tex", viewport.get_texture())
	_rect = TextureRect.new()
	_rect.texture = viewport.get_texture()
	_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_rect.material = _mat
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)

	Game.settings_changed.connect(func() -> void:
		internal_height = Game.render_height
		_update_size())
	internal_height = Game.render_height
	resized.connect(_update_size)
	get_window().size_changed.connect(_update_size)
	_update_size()
	_update_size.call_deferred()

	if level_path != "":
		level = (load(level_path) as PackedScene).instantiate()
		viewport.add_child(level)


func _process(_dt: float) -> void:
	var c := Juice.flash_color
	_mat.set_shader_parameter("flash", Color(c.r, c.g, c.b, Juice.flash_amount))
	_mat.set_shader_parameter("distortion", Juice.distortion)
	_mat.set_shader_parameter("aberration", Juice.aberration)
	_mat.set_shader_parameter("glare", Juice.glare)


func set_fx(param: String, value: Variant) -> void:
	## Juice hook: aberration, distortion, flash, speed_fx, tint...
	_mat.set_shader_parameter(param, value)


func _update_size() -> void:
	if size.y < 2.0:
		return
	var h := internal_height
	var w := maxi(int(round(size.x * h / size.y)), 16)
	viewport.size = Vector2i(w, h)
	_mat.set_shader_parameter("src_size", Vector2(w, h))
	var win := DisplayServer.window_get_size()
	_mat.set_shader_parameter("scale", maxf(float(win.y) / h, 1.0))
