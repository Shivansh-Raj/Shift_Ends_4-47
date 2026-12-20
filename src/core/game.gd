extends Node
## Global game state shared by all systems (kept deliberately tiny).
## Gravity is a *direction*, so any system can ask "which way is up" and the
## movement code never hard-codes Vector3.UP.

signal gravity_changed(new_dir: Vector3)

var gravity_dir := Vector3.DOWN : set = set_gravity_dir
var debug_visible := false
var tuning_open := false
var is_test := false  ## set by headless tests to skip UI/mouse-capture logic

## --- persistent user settings (user://settings.cfg; works on desktop and web) ---
signal settings_changed
const SETTINGS_PATH := "user://settings.cfg"
var mouse_sens := 1.0 : set = set_mouse_sens   ## multiplier on InputRouter.look_sensitivity (0.25..4)
var hitstop_scale := 1.0 : set = set_hitstop_scale  ## 0 = off .. 1.5
var shake_scale := 1.0 : set = set_shake_scale      ## 0 = off .. 1.5
var shadows_on := true : set = set_shadows_on       ## dynamic light shadows (the biggest GPU cost; off by default on web)
var render_height := 270 : set = set_render_height  ## internal pixel-art resolution height (180/216/270/360)


func _ready() -> void:
	shadows_on = not OS.has_feature("web")   # default; a saved setting overrides below
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		mouse_sens = clampf(float(cf.get_value("input", "mouse_sens", 1.0)), 0.25, 4.0)
		hitstop_scale = float(cf.get_value("feel", "hitstop_scale", 1.0))
		shake_scale = float(cf.get_value("feel", "shake_scale", 1.0))
		shadows_on = bool(cf.get_value("video", "shadows", shadows_on))
		render_height = int(cf.get_value("video", "render_height", 270))


func set_mouse_sens(v: float) -> void:
	mouse_sens = clampf(v, 0.25, 4.0)
	settings_changed.emit()


func set_hitstop_scale(v: float) -> void:
	hitstop_scale = clampf(v, 0.0, 1.5)
	settings_changed.emit()


func set_shake_scale(v: float) -> void:
	shake_scale = clampf(v, 0.0, 1.5)
	settings_changed.emit()


func set_shadows_on(v: bool) -> void:
	shadows_on = v
	settings_changed.emit()


func set_render_height(v: int) -> void:
	render_height = clampi(v, 144, 540)
	settings_changed.emit()


func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("input", "mouse_sens", mouse_sens)
	cf.set_value("feel", "hitstop_scale", hitstop_scale)
	cf.set_value("feel", "shake_scale", shake_scale)
	cf.set_value("video", "shadows", shadows_on)
	cf.set_value("video", "render_height", render_height)
	cf.save(SETTINGS_PATH)


const DEBUG_GRAVITY_CYCLE: Array[Vector3] = [
	Vector3.DOWN, Vector3.UP, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK,
]
var _debug_gravity_index := 0


func set_gravity_dir(d: Vector3) -> void:
	d = d.normalized()
	if d.is_equal_approx(gravity_dir):
		return
	gravity_dir = d
	gravity_changed.emit(d)


func cycle_debug_gravity() -> void:
	_debug_gravity_index = (_debug_gravity_index + 1) % DEBUG_GRAVITY_CYCLE.size()
	set_gravity_dir(DEBUG_GRAVITY_CYCLE[_debug_gravity_index])


func reset_gravity() -> void:
	_debug_gravity_index = 0
	set_gravity_dir(Vector3.DOWN)
