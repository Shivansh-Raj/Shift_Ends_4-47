class_name BeamPass
extends Node3D
## THE BEAM PASS (doc 19 2.1): "Please remain still while being served."
## The Usher's search beam comes through an open doorway in a side wall and sweeps ACROSS the corridor: a hard-edged, pale
## white-gold patch (patch_w x patch_d) moving wall to wall and back. Everything lives in the chunk's local frame, so it
## works in both gravity states and mirrored.
##   moving inside the patch   -> NOTICED: Gap gap_caught, and his glove reaches for grip_s (dash/slide breaks it; no reward)
##   still inside the patch    -> SEATED: he takes you for someone waiting and passes on; the Gap does not drain
##   sliding                   -> is moving (Azrael says so, the first time)
## Tell (>= 1.5 s at any speed): the doorway's light and the patch are visible from the chunk's start; keys and his hum from
## the doorway inside tell_m. Period per speed tier, so the dark part is always >= 75% of the width.

const HALF_W := 6.0

static var cfg := {}

var z := -24.0                 ## chunk-local
var side := -1.0               ## which wall the doorway is in (chunk-local x sign, before mirroring is applied by ChunkBuilder)
var period_k := 1.0
var phase := 0.0               ## 0..1 of a sweep cycle
var level: RunLevel
var noticed := 0               ## (tests, score) times caught moving
var seated_t := 0.0            ## (tests) seconds spent still inside it
var passes := 0
var enabled := true            ## a LIGHTS OUT form turns it off (variety-3)
var _caught_here := false      ## one notice per pass through the band
var _inside_band := false
var _patch: MeshInstance3D
var _spot: SpotLight3D
var _shaft: MeshInstance3D
var _rail: MeshInstance3D
var tracker: MeshInstance3D     ## the lit marker on the service rail: where the beam is, readable from far down the hall
var _wash: MeshInstance3D
var _door_glow: MeshInstance3D
var _keys: AudioStreamPlayer3D
var _hum: AudioStreamPlayer3D
var _keys_t := 0.0
var _say: Label3D
var _say_t := 0.0
var _seen_flag := false


static func load_cfg() -> Dictionary:
	if cfg.is_empty():
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://config/mechanics.json"))
		cfg = (j as Dictionary).beam if j is Dictionary else {}
	return cfg


func _ready() -> void:
	load_cfg()
	add_to_group("beam_pass")
	var gold := Color(1.0, 0.93, 0.7)
	# the doorway: a dark frame on the wall, the opening glowing, the door leaf standing open
	var wx := side * (HALF_W - 0.02)
	_frame(Vector3(wx, 1.1, z), gold)
	# the patch on the floor: flat, hard-edged, pale (white-gold is the Usher's and the glyph's colour, never a threat's)
	_patch = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.5
	cm.bottom_radius = 0.5
	cm.height = 0.02
	cm.radial_segments = 40
	_patch.mesh = cm
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.albedo_color = Color(gold.r, gold.g, gold.b, 0.82)       # a solid, hard-edged pale shape: readable down the corridor
	_patch.material_override = pm
	_patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_patch.scale = Vector3(float(cfg.patch_w), 1.0, float(cfg.patch_d))
	add_child(_patch)
	# the shaft: from the doorway to the patch, so the beam reads from the far end of the hall
	_shaft = MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.35
	sm.bottom_radius = 1.5
	sm.height = 1.0
	sm.radial_segments = 16
	sm.cap_top = false
	sm.cap_bottom = false
	_shaft.mesh = sm
	var shm := StandardMaterial3D.new()
	shm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	shm.cull_mode = BaseMaterial3D.CULL_DISABLED
	shm.albedo_color = Color(gold.r, gold.g, gold.b, 0.16)
	_shaft.material_override = shm
	_shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shaft)
	# its light on the far wall: a band facing you as you come down the hall
	_wash = MeshInstance3D.new()
	var wq := BoxMesh.new()
	wq.size = Vector3(0.02, 2.4, float(cfg.patch_d) + 0.6)
	_wash.mesh = wq
	var wm := StandardMaterial3D.new()
	wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	wm.albedo_color = Color(gold.r, gold.g, gold.b, 0.0)
	_wash.material_override = wm
	add_child(_wash)
	_wash.position = Vector3(-side * (HALF_W - 0.03), 1.3, z)
	# THE SERVICE RAIL: hung across the hall above the band (no collision), facing you. Its lit marker slides with the patch,
	# so from far away you see where the band is AND where his light is (a floor shape alone is too flat to read at speed)
	_rail = MeshInstance3D.new()
	var rb := BoxMesh.new()
	rb.size = Vector3(HALF_W * 2.0, 3.9, 0.1)
	_rail.mesh = rb
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(0.012, 0.012, 0.016)
	_rail.material_override = rm
	add_child(_rail)
	_rail.position = Vector3(0, 5.0, z)
	tracker = MeshInstance3D.new()
	var tb := BoxMesh.new()
	tb.size = Vector3(float(cfg.patch_w) + 0.6, 2.3, 0.14)
	tracker.mesh = tb
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.albedo_color = gold
	tracker.material_override = tm
	add_child(tracker)
	_spot = SpotLight3D.new()
	_spot.light_color = gold
	_spot.light_energy = 9.0
	_spot.spot_range = 16.0
	_spot.spot_angle = 16.0
	_spot.shadow_enabled = false
	add_child(_spot)
	_spot.position = Vector3(side * (HALF_W - 0.4), 2.3, z)
	_keys = _audio("usher_keys", -6.0)
	_hum = _audio("usher_hum", -14.0)
	_say = Label3D.new()
	_say.text = "Ah. There you are."
	_say.font_size = 48
	_say.pixel_size = 0.008
	_say.modulate = gold
	_say.outline_size = 8
	_say.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_say.no_depth_test = true
	_say.visible = false
	add_child(_say)
	_say.position = Vector3(side * (HALF_W - 1.0), 2.9, z)
	_place(0.0)


func _frame(at: Vector3, gold: Color) -> void:
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.08, 0.08, 0.09)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = gold * 0.85
	for part: Array in [[Vector3(0.12, 2.3, 0.12), Vector3(0, 0.05, -0.68)], [Vector3(0.12, 2.3, 0.12), Vector3(0, 0.05, 0.68)], [Vector3(0.12, 0.14, 1.5), Vector3(0, 1.2, 0)]]:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = part[0]
		b.mesh = bm
		b.material_override = dark
		add_child(b)
		b.position = at + part[1]
	_door_glow = MeshInstance3D.new()
	var q := BoxMesh.new()
	q.size = Vector3(0.02, 2.2, 1.24)
	_door_glow.mesh = q
	_door_glow.material_override = glow
	add_child(_door_glow)
	_door_glow.position = at + Vector3(-side * 0.01, 0.0, 0.0)
	var leaf := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.05, 2.2, 1.2)
	leaf.mesh = lm
	leaf.material_override = dark
	add_child(leaf)
	leaf.position = at + Vector3(-side * 0.55, 0.0, 0.62 + 0.0)
	leaf.rotation.y = side * 1.1


func _audio(id: String, db: float) -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	a.stream = SfxSynth.get_sfx(id)
	a.volume_db = db
	a.max_distance = 60.0
	add_child(a)
	a.position = Vector3(side * HALF_W, 1.6, z)
	return a


## the patch's centre x (chunk-local) at cycle phase ph: a smooth sweep from wall to wall and back
func patch_x(ph: float) -> float:
	var reach := HALF_W - float(load_cfg().patch_w) * 0.5
	return -cos(TAU * ph) * reach * side          # starts at the doorway's wall


func period_for(speed: float) -> float:
	var c := load_cfg()
	var tier := "cruise"
	if speed >= float(c.tier_speed.overdrive):
		tier = "overdrive"
	elif speed >= float(c.tier_speed.flow):
		tier = "flow"
	return float(c.period[tier]) * period_k


## where the patch will be (chunk-local x) `ahead_s` seconds from now (the bot, the validator)
func patch_x_in(ahead_s: float, speed: float) -> float:
	return patch_x(phase + ahead_s / period_for(speed))


func in_patch(local: Vector3) -> bool:
	var c := load_cfg()
	return absf(local.z - z) < float(c.patch_d) * 0.5 and absf(local.x - patch_x(phase)) < float(c.patch_w) * 0.5 and local.y < 3.0


func _place(_dt: float) -> void:
	_patch.position = Vector3(patch_x(phase), 0.012, z)
	tracker.position = Vector3(patch_x(phase), 4.9, z)
	var a := Vector3(side * (HALF_W - 0.1), 2.0, z)
	var b := _patch.position + Vector3(0, 0.05, 0)
	_shaft.position = (a + b) * 0.5
	_shaft.scale = Vector3(1.0, a.distance_to(b), 1.0)
	_shaft.basis = Basis(Quaternion(Vector3.UP, (a - b).normalized())).scaled(Vector3(1.0, a.distance_to(b), 1.0))
	# the far wall glows when the patch sweeps toward it
	var near_far := clampf((patch_x(phase) * -side) / (HALF_W - 1.5), 0.0, 1.0)
	(_wash.material_override as StandardMaterial3D).albedo_color.a = 0.10 + 0.35 * near_far
	_spot.look_at_from_position(_spot.global_position, _patch.global_position, (get_parent() as Node3D).global_basis.y if get_parent() is Node3D else Vector3.UP)


func _level() -> RunLevel:
	if level == null:
		level = get_tree().get_first_node_in_group("run_level") as RunLevel
	return level


func set_enabled(on: bool) -> void:
	enabled = on
	_patch.visible = on
	_spot.visible = on
	_shaft.visible = on
	_wash.visible = on
	tracker.visible = on
	_door_glow.visible = on


func _physics_process(dt: float) -> void:
	var lv := _level()
	if lv == null or lv.player == null or lv.seated:
		return
	var p := lv.player
	var speed := p.horizontal_speed()
	phase = fmod(phase + dt / period_for(maxf(speed, 1.0)), 1.0)
	_place(dt)
	_say_t -= dt
	_say.visible = _say_t > 0.0
	if not enabled:
		return
	var local := (get_parent() as Node3D).to_local(p.global_position) if get_parent() is Node3D else p.global_position
	var ahead := local.z - z                       # > 0: the band is still ahead of you
	# the tell: keys and the hum from the doorway
	if ahead > 0.0 and ahead < float(cfg.tell_m):
		_keys_t -= dt
		if _keys_t <= 0.0:
			_keys_t = 1.2
			_keys.play()
		if not _hum.playing:
			_hum.play()
			lv.voice.event("beam_ahead")
	elif _hum.playing and ahead < -8.0:
		_hum.stop()
	var band := absf(ahead) < float(cfg.patch_d) * 0.5 + 0.2
	if band and not _inside_band:
		_inside_band = true
		_caught_here = false
	elif not band and _inside_band:
		_inside_band = false
		passes += 1
		if not _seen_flag:
			_seen_flag = true
			Progress.set_flag("seen_beam")
	if not in_patch(local):
		return
	if speed < float(cfg.still_speed) and p.state != PlayerController.State.SLIDE:
		seated_t += dt
		lv.pursuer.beam_hold(dt)                   # seated: he passes on
		if seated_t > 0.4 and seated_t - dt <= 0.4:
			lv.voice.event("beam_still")
		return
	if _caught_here:
		return
	_caught_here = true
	noticed += 1
	lv.pursuer.notice(float(cfg.gap_caught), float(cfg.grip_s), float(cfg.gap_grip))
	_say_t = 2.0
	Juice.play("usher_cough", -6.0)
	lv.telemetry.juice("beam_noticed")
	lv.voice.event("beam_slide" if p.state == PlayerController.State.SLIDE else "beam_caught")


## (bots, tests) the world x to run at to thread the dark part: among the x you can still reach before the band, the one
## that stays farthest from the patch over the whole crossing. NAN when this beam is not the next thing.
func bot_x(p: PlayerController) -> float:
	if not enabled or not (get_parent() is Node3D):
		return NAN
	var par := get_parent() as Node3D
	var local := par.to_local(p.global_position)
	var ahead := local.z - z
	if ahead > 16.0 or ahead < -float(load_cfg().patch_d):
		return NAN
	var v := maxf(p.horizontal_speed(), 6.0)
	var eta := maxf(ahead, 0.0) / v
	var reach := 0.4 * v * eta + 0.6                   # how far sideways we can still get (the bot turns at most ~25 deg)
	var best_x := local.x
	var best := -1.0
	var x := -(HALF_W - 1.4)
	while x <= HALF_W - 1.4 + 0.01:
		if absf(x - local.x) <= reach:
			var worst := 99.0
			for k in 7:
				var t := eta - 0.15 + k * 0.07          # the whole time we are inside the band
				worst = minf(worst, absf(x - patch_x_in(t, v)))
			if worst > best + 0.05 or (absf(worst - best) <= 0.05 and absf(x - local.x) < absf(best_x - local.x)):
				best = worst
				best_x = x
		x += 0.4
	return par.to_global(Vector3(best_x, 0.0, local.z)).x


## (tests) at phase `ph` and speed `v`: is there an x that stays dark for `window` seconds around now?
func dark_lane_exists(ph: float, v: float, window: float) -> bool:
	var per := period_for(v)
	var x := -(HALF_W - 0.4)
	while x <= HALF_W - 0.4:
		var ok := true
		var k := 0
		while k <= 10:
			var t := -window * 0.5 + window * k / 10.0
			if absf(x - patch_x(ph + t / per)) < float(load_cfg().patch_w) * 0.5 + 0.3:
				ok = false
				break
			k += 1
		if ok:
			return true
		x += 0.25
	return false
