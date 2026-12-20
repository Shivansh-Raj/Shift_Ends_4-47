class_name RunMusic
extends Node
## Procedural waiting-room MUZAK (M5). Pre-rendered at load into looping AudioStreamWAVs (no per-sample work at runtime):
##   A "muzak": electric-piano chords I-vi-IV-V in C at 60 bpm, a walking bass, brushed hats, a polite melody.
##   B "wrong": the same melody detuned 35 cents flat with a slow wow, plus a SECOND melody a half-step out of key.
## As the Gap closes, A fades and B rises: the music is the Usher getting closer. Ducks under P>=3 dialogue.

const RATE := 22050
const BPM := 60.0
const BARS := 4                                      # 4 bars of 4/4 at 60 bpm = 16 s loop
const CHORDS := [[60, 64, 67], [57, 60, 64], [53, 57, 60], [55, 59, 62]]
const MELODY := [72, 74, 76, 79, 77, 76, 74, -1, 72, 69, 71, 72, 74, -1, 71, 67]      # one note per beat (-1 rest)
const MELODY2 := [-1, 73, -1, 70, -1, 68, -1, 73, -1, 66, -1, 70, 71, -1, 65, -1]

static var _cache := {}
var a: AudioStreamPlayer
var b: AudioStreamPlayer
var level: RunLevel
var voice: LineDirector
var closeness := 0.0
var duck := 0.0
var vol_a := -80.0
var vol_b := -80.0


func _ready() -> void:
	a = _player(_layer(false))
	b = _player(_layer(true))


func _player(s: AudioStreamWAV) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = -80.0
	add_child(p)
	return p


func start() -> void:
	if not a.playing:
		a.play()
		b.play()                                     # same length, started together: they stay in sync


func stop() -> void:
	a.stop()
	b.stop()


static func _hz(n: float) -> float:
	return 440.0 * pow(2.0, (n - 69.0) / 12.0)


static func _layer(wrong: bool) -> AudioStreamWAV:
	var key := "wrong" if wrong else "muzak"
	if _cache.has(key):
		return _cache[key]
	var beat := 60.0 / BPM
	var n := int(RATE * beat * 4 * BARS)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var detune := pow(2.0, -35.0 / 1200.0) if wrong else 1.0
	for bar in BARS:
		var ch: Array = CHORDS[bar % 4]
		for bt in 4:
			var t0 := (bar * 4 + bt) * beat
			if not wrong:
				for k in ch:                                                        # soft chord stab on every beat
					_note(buf, t0, beat * 0.95, _hz(k), 0.055, 3.0)
				_note(buf, t0, beat * 0.9, _hz(ch[0] - 24 + [0, 7, 12, 7][bt]), 0.11, 2.0)    # walking bass
				_noise(buf, t0 + beat * 0.5, 0.06, 0.02)                            # brushed hat on the off-beat
			var m: int = MELODY[(bar * 4 + bt) % MELODY.size()]
			if m > 0:
				_note(buf, t0, beat * 0.85, _hz(m) * detune, 0.07 if not wrong else 0.06, 1.6, 0.0 if not wrong else 0.012)
			if wrong:
				var m2: int = MELODY2[(bar * 4 + bt) % MELODY2.size()]
				if m2 > 0:
					_note(buf, t0 + beat * 0.25, beat * 0.7, _hz(m2), 0.05, 2.2, 0.02)
				_note(buf, t0, beat, _hz(ch[0] - 24) * pow(2.0, -1.0 / 12.0), 0.07, 0.6)   # a bass drone a half-step flat
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 30000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = n
	_cache[key] = s
	return s


## electric-piano-ish: a sine with a decaying 2nd harmonic and a soft attack; `wow` = slow pitch wobble
static func _note(buf: PackedFloat32Array, t0: float, dur: float, f: float, amp: float, decay: float, wow := 0.0) -> void:
	var i0 := int(t0 * RATE)
	var len := int(dur * RATE)
	var ph := 0.0
	var ph2 := 0.0
	for i in len:
		var j := i0 + i
		if j >= buf.size():
			break
		var t := float(i) / RATE
		var env := minf(t / 0.012, 1.0) * exp(-t * decay) * minf((dur - t) / 0.05, 1.0)
		var fw := f * (1.0 + wow * sin(TAU * 0.6 * (t0 + t)))
		ph += TAU * fw / RATE
		ph2 += TAU * fw * 2.0 / RATE
		buf[j] += amp * env * (sin(ph) + 0.35 * exp(-t * 6.0) * sin(ph2))


static func _noise(buf: PackedFloat32Array, t0: float, dur: float, amp: float) -> void:
	var i0 := int(t0 * RATE)
	var len := int(dur * RATE)
	var last := 0.0
	for i in len:
		var j := i0 + i
		if j >= buf.size():
			break
		var w := randf() * 2.0 - 1.0
		var hp := w - last
		last = w
		buf[j] += amp * hp * exp(-float(i) / RATE * 40.0)


func _process(dt: float) -> void:
	if level == null:
		return
	if level.seated:
		closeness = 0.0
		vol_a = move_toward(vol_a, -80.0, dt * 30.0)
		vol_b = move_toward(vol_b, -80.0, dt * 30.0)
	else:
		closeness = level.pursuer.closeness()
		var want_duck := 1.0 if voice and int(voice.current.get("priority", -1)) >= 3 else 0.0
		duck = move_toward(duck, want_duck, dt * 6.0)
		var c := closeness
		vol_a = lerpf(-14.0, -26.0, smoothstep(0.2, 0.9, c)) - 8.0 * duck
		vol_b = (-80.0 if c < 0.25 else lerpf(-34.0, -13.0, smoothstep(0.25, 0.95, c))) - 8.0 * duck
	a.volume_db = vol_a
	b.volume_db = vol_b
