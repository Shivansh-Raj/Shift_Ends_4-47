extends Node
## Global game state shared by all systems (kept deliberately tiny).
## Gravity is a *direction*, so any system can ask "which way is up" and the
## movement code never hard-codes Vector3.UP.

signal gravity_changed(new_dir: Vector3)

var gravity_dir := Vector3.DOWN : set = set_gravity_dir
var volume := 0.8              ## master volume 0..1 (saved)
var comfort_roll := false      ## accessibility: slower, gentler gravity-rewrite roll (saved with settings)
var debug_visible := false
var tuning_open := false
var new_art := true            ## art spike: modelled enemies/hands instead of the placeholder shapes
var jumper_face := 0           ## index into ArtLib.FACES (0 mask, 1 doll, 2 clerk)
var grade := 1                 ## 0 pixel/dither at 540p, 1 ink/paper at 1080p, 2 plain 1080p
var damage_numbers := false    ## arcade numbers over enemies: off with the new art (they kill the dread)
var brutality := 1             ## 0 off, 1 stylised (paper/ink/stuffing), 2 extreme (wet ichor): looks only, never balance
var disturbing := true         ## gore-chaos: body-horror props and scenes (wrong people, organic walls...). Looks only
var content_notice_seen := false   ## the first-launch content notice was shown and answered
var cutscene := false          ## story-variety: a comic (the prologue) is playing; Main leaves pausing and mouse capture alone
var force_boot := false  ## perf tools: show the staged loader even in test mode
var start_intent := ""        ## what the home screen chose: endless | story | training | gym ("" = no menu was shown)
var menu_skip_once := false    ## the next scene load skips the home screen (F9 mode switch)
var is_test := false  ## set by headless tests to skip UI/mouse-capture logic

## --- Run Mode (endless run) vs Gym (the original movement/combat sandbox) ---
var run_mode := true            ## persisted; F9 on the start screen toggles + reloads
var dev := false                ## dev tools (Gap number, tailwind assist). Debug builds, `--dev`, or `?dev` on the web build. `--nodev` forces off.
var assist_speed := 0.0         ## DEV: tailwind assist target speed (m/s); 0 = off (default)
signal run_mode_changed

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
	dev = OS.is_debug_build() or OS.get_cmdline_user_args().has("--dev") or OS.get_cmdline_args().has("--dev")
	if OS.has_feature("web"):
		var q: Variant = JavaScriptBridge.eval("window.location.search", true)
		dev = q is String and (q as String).contains("dev")
	if OS.get_cmdline_user_args().has("--nodev") or OS.get_cmdline_args().has("--nodev"):
		dev = false
	if OS.get_cmdline_user_args().has("--gym") or OS.get_cmdline_args().has("--gym"):
		run_mode = false
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		mouse_sens = clampf(float(cf.get_value("input", "mouse_sens", 1.0)), 0.25, 4.0)
		hitstop_scale = float(cf.get_value("feel", "hitstop_scale", 1.0))
		shake_scale = float(cf.get_value("feel", "shake_scale", 1.0))
		shadows_on = bool(cf.get_value("video", "shadows", shadows_on))
		render_height = int(cf.get_value("video", "render_height", 270))
		jumper_face = int(cf.get_value("art", "face", 0))
		grade = int(cf.get_value("art", "grade", 1))
		brutality = clampi(int(cf.get_value("art", "brutality", 1)), 0, 2)
		disturbing = bool(cf.get_value("content", "disturbing", true))
		content_notice_seen = bool(cf.get_value("content", "notice_seen", false))
		run_mode = bool(cf.get_value("game", "run_mode", true))
		comfort_roll = bool(cf.get_value("game", "comfort_roll", false))
		volume = float(cf.get_value("audio", "volume", 0.8))
		if OS.get_cmdline_user_args().has("--gym") or OS.get_cmdline_args().has("--gym"):
			run_mode = false
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.001)))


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
	render_height = clampi(v, 144, 1080)
	settings_changed.emit()


## content settings (looks only: no gameplay reads either of them)
signal content_changed
func set_brutality(v: int) -> void:
	brutality = clampi(v, 0, 2)
	ArtLib.set_gore_tier(Gore.tier())
	content_changed.emit()


func set_disturbing(v: bool) -> void:
	disturbing = v
	content_changed.emit()


func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("input", "mouse_sens", mouse_sens)
	cf.set_value("feel", "hitstop_scale", hitstop_scale)
	cf.set_value("feel", "shake_scale", shake_scale)
	cf.set_value("video", "shadows", shadows_on)
	cf.set_value("video", "render_height", render_height)
	cf.set_value("game", "run_mode", run_mode)
	cf.set_value("game", "comfort_roll", comfort_roll)
	cf.set_value("art", "face", jumper_face)
	cf.set_value("art", "grade", grade)
	cf.set_value("art", "brutality", brutality)
	cf.set_value("content", "disturbing", disturbing)
	cf.set_value("content", "notice_seen", content_notice_seen)
	cf.set_value("audio", "volume", volume)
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
