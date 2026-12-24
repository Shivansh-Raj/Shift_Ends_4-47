class_name StoryMusic
extends Node
## The STORY bed: the horror/thriller music from the trailer, rendered in code at load (no files, nothing to license).
## It is the trailer's own ingredients, made to loop: the Usher's two-note hum (55 Hz and 52 Hz, half a step apart) with a slow
## swell, a low heartbeat that ticks over under it, and one wrong bell (a half step out of tune) in each 24 s loop.
## Played from the home screen's STORY: through the prologue, then it fades out as the run takes over (the run has its own muzak).

const RATE := 11025                     ## the bed is all low tones: no need for more
const LOOP := 24.0                      ## every tone below has a whole number of cycles in 24 s, so the loop is seamless
const BASE_DB := -15.0

static var _cache: AudioStreamWAV

var player: AudioStreamPlayer
var _tween: Tween


static func stream() -> AudioStreamWAV:
	if _cache:
		return _cache
	var n := int(LOOP * RATE)
	var xf := RATE                       # 1 s of noise cross-faded across the seam
	var rng := RandomNumberGenerator.new()
	rng.seed = 447
	var noise := PackedFloat32Array()
	noise.resize(n + xf)
	var lp := 0.0
	for i in n + xf:
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.04
		noise[i] = lp
	for i in xf:                         # tail blended into the head
		var k := float(i) / xf
		noise[i] = noise[i] * k + noise[n + i] * (1.0 - k)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / RATE
		var swell := 0.75 + 0.25 * sin(TAU * 3.0 * t / LOOP) + 0.1 * sin(TAU * 9.0 * t / LOOP)
		var hum := sin(TAU * 55.0 * t) * 0.5 + sin(TAU * 52.0 * t) * 0.5 + sin(TAU * 110.0 * t) * 0.1 * (0.5 + 0.5 * sin(TAU * 2.0 * t / LOOP))
		buf[i] = (hum + noise[i] * 3.0) * 0.35 * swell
	# the heartbeat: lub-dub every 3 s (8 per loop)
	for beat in 8:
		for off: Array in [[0.0, 0.55], [0.3, 0.35]]:
			var s0 := int((beat * 3.0 + float(off[0])) * RATE)
			var ph := 0.0
			for j in int(0.35 * RATE):
				var tt := float(j) / RATE
				ph += TAU * lerpf(95.0, 40.0, minf(tt / 0.2, 1.0)) / RATE
				var idx := s0 + j
				if idx < n:
					buf[idx] += sin(ph) * exp(-tt * 11.0) * float(off[1])
	# one wrong bell at 17 s: two tones a half step apart
	var b0 := int(17.0 * RATE)
	for j in int(6.0 * RATE):
		var tt2 := float(j) / RATE
		var idx2 := b0 + j
		if idx2 < n:
			buf[idx2] += (sin(TAU * 392.0 * tt2) + sin(TAU * 415.3 * tt2) * 0.9) * exp(-tt2 * 1.6) * 0.1
	var peak := 0.001
	for v in buf:
		peak = maxf(peak, absf(v))
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		bytes.encode_s16(i * 2, int(clampf(buf[i] / peak * 0.85, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	w.data = bytes
	_cache = w
	return w


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS          # it plays under the paused comic
	player = AudioStreamPlayer.new()
	player.stream = stream()
	player.volume_db = -60.0
	add_child(player)


## fade in over `secs` and play
func start(secs := 2.5) -> void:
	player.play()
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(player, "volume_db", BASE_DB, secs)


## fade out over `secs`, then free
func stop(secs := 6.0) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(player, "volume_db", -60.0, secs)
	_tween.tween_callback(queue_free)
