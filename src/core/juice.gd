extends Node
## "Game feel" hub: hit-stop, screen shake, impact flashes, distortion and a
## pooled one-shot audio player. Systems call these; the camera rig and
## PixelView poll the values each frame, so nothing here knows about them.

var trauma := 0.0            ## 0..1, camera shake amount (squared for the actual shake)
var flash_color := Color.WHITE
var flash_amount := 0.0      ## full-screen colour flash (impact frames)
var distortion := 0.0        ## screen bulge pulse
var aberration := 0.0        ## chromatic aberration pulse
var budget_hits := 0          ## times a flash/shake was clamped by the telegraph budget (tests, tuning)
var _tele_t := 0.0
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
	_tele_t = maxf(0.0, _tele_t - rdt)
	trauma = maxf(0.0, trauma - rdt * 1.6)
	flash_amount = maxf(0.0, flash_amount - rdt * 7.0)
	distortion = maxf(0.0, distortion - rdt * 4.0)
	aberration = maxf(0.0, aberration - rdt * 3.0)


## Play every sound once, silently, so first use of each doesn't hitch.
func prewarm_audio() -> void:
	for id in ["jump", "double_jump", "walljump", "land", "dash", "dash_ready", "swing", "hit", "hit_heavy", "hit_weak", "shot", "parry", "parry_ready", "telegraph", "hurt", "reflect", "launch", "enemy_die", "enemy_shot", "freeze", "ignite", "detonate", "shatter", "vote_open", "vote_pick", "usher_step", "usher_keys", "shutter_warn", "shutter_slam", "seated", "crawler_rattle", "crawler_land", "whistle_inhale", "whistle_blow", "bell", "mattress", "usher_hum", "usher_cough", "reach_in", "reach_break", "rule_low_gravity", "rule_glass", "rule_overclock", "rule_gunslinger", "rule_wildfire", "rule_inversion", "rule_gag_order", "rule_final_audit"]:
		play(id, -80.0)
	for id in GoreSfx.ids():
		play(id, -80.0)


## JUICE BUDGET: while a telegraph (enemy wind-up, shutter warning...) is within 25 m of the player, flashes,
## shake and screen pulses are capped so effects never hide the thing you must react to.
const TELE_RANGE := 25.0
const TELE_FLASH_CAP := 0.16
const TELE_TRAUMA_CAP := 0.3
const TELE_PULSE_CAP := 0.15


func telegraph_ping() -> void:
	_tele_t = 0.2


## Call every physics frame from anything in a telegraph state; pings only if the player is close enough to need it.
func telegraph_at(pos: Vector3) -> void:
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p != null and p.global_position.distance_to(pos) <= TELE_RANGE:
		_tele_t = 0.2


func budget_active() -> bool:
	return _tele_t > 0.0 and Game.run_mode


func shake(amount: float) -> void:
	trauma = minf(1.0, trauma + amount * Game.shake_scale)
	if budget_active() and trauma > TELE_TRAUMA_CAP:
		trauma = TELE_TRAUMA_CAP
		budget_hits += 1


func flash(color: Color, amount: float) -> void:
	if budget_active() and amount > TELE_FLASH_CAP:
		amount = TELE_FLASH_CAP
		budget_hits += 1
	flash_color = color
	flash_amount = maxf(flash_amount, amount)


func pulse(distort: float, aberr := 0.0) -> void:
	if budget_active() and distort > TELE_PULSE_CAP:
		distort = TELE_PULSE_CAP
		aberr = minf(aberr, 0.005)
		budget_hits += 1
	distortion = maxf(distortion, distort)
	aberration = maxf(aberration, aberr)


## Hit-stop on ONE target. In Run Mode the world never stalls (you are running at 14+ m/s): only the thing
## you hit freezes for a beat, so the impact lands but your momentum does not. Gym keeps the global freeze.
func hitstop_on(target: Object, duration: float) -> void:
	if Game.run_mode:
		if target != null and target.has_method("local_hitstop"):
			target.call("local_hitstop", duration * Game.hitstop_scale * 1.6)
		return
	hitstop(duration)


## Freeze the game briefly. Uses real time so the freeze itself isn't slowed.
func hitstop(duration: float) -> void:
	duration *= Game.hitstop_scale
	if Game.run_mode:
		duration = minf(duration, 0.03)   # Run Mode: never stall the run (hits use hitstop_on(): enemy-local)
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
