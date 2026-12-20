extends Node
## "Game feel" hub: hit-stop, screen shake, impact flashes, distortion and a
## pooled one-shot audio player. Systems call these; the camera rig and
## PixelView poll the values each frame, so nothing here knows about them.

var trauma := 0.0            ## 0..1, camera shake amount (squared for the actual shake)
var flash_color := Color.WHITE
var flash_amount := 0.0      ## full-screen colour flash (impact frames)
var distortion := 0.0        ## screen bulge pulse
var aberration := 0.0        ## chromatic aberration pulse
var glare := 0.0            ## Run Mode: warm light from the screen edges as the Usher closes (0..1)
var hitstop_enabled := true

var _token := 0
var _pool: Array[AudioStreamPlayer] = []
var _pool_i := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 12:
		var p := AudioStreamPlayer.new()
		if "playback_type" in p:
			p.set("playback_type", 1)
		add_child(p)
		_pool.append(p)


func _process(dt: float) -> void:
	var rdt := dt / maxf(Engine.time_scale, 0.001)   # decay in real time, even during hit-stop
	trauma = maxf(0.0, trauma - rdt * 1.6)
	flash_amount = maxf(0.0, flash_amount - rdt * 7.0)
	distortion = maxf(0.0, distortion - rdt * 4.0)
	aberration = maxf(0.0, aberration - rdt * 3.0)


## Play every sound once, silently, so first use of each doesn't hitch.
func prewarm_audio() -> void:
	for id in ["jump", "double_jump", "walljump", "land", "dash", "dash_ready", "swing", "hit", "hit_heavy", "hit_weak", "shot", "parry", "parry_ready", "telegraph", "hurt", "reflect", "launch", "enemy_die", "enemy_shot", "freeze", "ignite", "detonate", "shatter", "vote_open", "vote_pick", "usher_step", "usher_keys", "shutter_warn", "shutter_slam", "seated", "usher_hum", "usher_cough", "reach_in", "reach_break", "rule_low_gravity", "rule_glass", "rule_overclock", "rule_gunslinger", "rule_wildfire", "rule_inversion", "rule_gag_order", "rule_final_audit"]:
		play(id, -80.0)


func shake(amount: float) -> void:
	trauma = minf(1.0, trauma + amount * Game.shake_scale)


func flash(color: Color, amount: float) -> void:
	flash_color = color
	flash_amount = maxf(flash_amount, amount)


func pulse(distort: float, aberr := 0.0) -> void:
	distortion = maxf(distortion, distort)
	aberration = maxf(aberration, aberr)


## Freeze the game briefly. Uses real time so the freeze itself isn't slowed.
func hitstop(duration: float) -> void:
	duration *= Game.hitstop_scale
	if Game.run_mode:
		duration = minf(duration, 0.03)   # Run Mode: never stall the run (enemy-local hit-stop arrives in M2)
	if duration <= 0.005 or not hitstop_enabled:
		return
	_token += 1
	var mine := _token
	Engine.time_scale = 0.04
	await get_tree().create_timer(duration, true, false, true).timeout
	if mine == _token:
		Engine.time_scale = 1.0


func play(id: String, db := -8.0, pitch := 1.0) -> void:
	var p := _pool[_pool_i]
	_pool_i = (_pool_i + 1) % _pool.size()
	p.stream = SfxSynth.get_sfx(id)
	p.volume_db = db
	p.pitch_scale = pitch * randf_range(0.95, 1.05)
	p.play()
