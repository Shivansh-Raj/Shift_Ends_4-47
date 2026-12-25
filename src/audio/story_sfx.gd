class_name StorySfx
extends RefCounted
## THE NIGHT SHIFT sounds (doc 18), synthesised in code like the rest (no files, no licences). Ids are "pr_<name>";
## SfxSynth routes every "pr_" id here. Loops end in "_loop" and are built from whole cycles so they don't click.
##   office:   hvac_loop, tube_loop, lift, type, compressor, coin, vend, printer_loop, paper
##   wrong:    chime (the Now-Serving three notes, reused by the Number Lanes in the run), ding, cold
##   the two:  match (strike + flare), flame_loop (Malice), fold (Azrael: paper folding)
##   the end:  detune (the room's hum slips half a step: the Usher's hum), keys, steps, breath

const RATE := 22050
const G = preload("res://src/audio/gore_sfx.gd")
const IDS := ["pr_hvac_loop", "pr_tube_loop", "pr_lift", "pr_type", "pr_compressor", "pr_coin", "pr_vend", "pr_printer_loop",
	"pr_paper", "pr_chime", "pr_ding", "pr_cold", "pr_match", "pr_flame_loop", "pr_fold", "pr_detune", "pr_keys", "pr_steps", "pr_breath"]


static func make(id: String) -> AudioStreamWAV:
	var r := RandomNumberGenerator.new()
	r.seed = hash(id)
	var s: PackedFloat32Array
	var loop := id.ends_with("_loop")
	match id.substr(3):
		"hvac_loop": s = _hvac(r)
		"tube_loop": s = _tube(r)
		"lift": s = G._mixs(G._sweep(1.4, 70.0, 48.0, 0.45, 1.5), G._delay(G._lp_noise(r, 0.5, 0.35, 0.05, 3.0), 0.6))
		"type": s = _typing(r, 1.6, 11)
		"compressor": s = G._mixs(G._sweep(2.0, 38.0, 52.0, 0.35, 0.6), G._lp_noise(r, 2.0, 0.3, 0.03, 0.5))
		"coin": s = G._mixs(G._bell(0.35, 2900.0), G._delay(G._bell(0.3, 3500.0), 0.09))
		"vend": s = G._cat(G._mixs(G._sweep(1.1, 160.0, 170.0, 0.25, 0.2), G._lp_noise(r, 1.1, 0.2, 0.2, 0.2)), G._mixs(G._sweep(0.25, 90.0, 40.0, 0.8, 7.0), G._lp_noise(r, 0.15, 0.5, 0.3, 9.0)))
		"printer_loop": s = _printer(r)
		"paper": s = G._paper(r, 0.7)
		"chime": s = G._mixs(G._mixs(G._bell(0.9, 659.0), G._delay(G._bell(0.9, 784.0), 0.28)), G._delay(G._bell(1.4, 988.0), 0.56))
		"ding": s = G._bell(1.4, 1175.0)
		"cold": s = G._mixs(G._glass(r, 0.5, 2600.0), G._sweep(0.5, 1800.0, 1200.0, 0.12, 3.0))
		"match": s = G._cat(_scrape(r, 0.18), G._mixs(G._lp_noise(r, 0.7, 0.8, 0.25, 2.5), G._sweep(0.6, 140.0, 300.0, 0.3, 2.0)))
		"flame_loop": s = _flame(r)
		"fold": s = G._mixs(G._paper(r, 0.45), G._delay(G._snap(r, 0.08, 1400.0, 600.0), 0.38))
		"detune": s = _detune()
		"keys": s = G._mixs(G._mixs(G._bell(0.25, 2600.0), G._delay(G._bell(0.2, 3300.0), 0.12)), G._delay(G._bell(0.25, 2900.0), 0.27))
		"steps": s = G._steps(r, 2.4, 4, 0.4)
		"breath": s = _breath(r)
		"phone_loop": s = _phone()
		"hold_loop": s = _hold()
		"chairroll": s = _chairroll(r)
		_: s = G._sweep(0.1, 440.0, 440.0, 0.2, 4.0)
	var w := G._wav(s)
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = s.size()
	return w


## H7: an office chair rolled back on carpet: the casters' low rumble with little clicks (0.9 s)
static func _chairroll(r: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(RATE * 0.9)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (r.randf_range(-1.0, 1.0) - lp) * 0.05
		var env := sin(clampf(t / 0.9, 0.0, 1.0) * PI)
		var click := 0.35 if (i % int(RATE * 0.11)) < 40 else 0.0
		out[i] = (lp * 0.6 + click * r.randf_range(-1.0, 1.0)) * env * 0.5
	return out


## H5: hold music down a phone line: a thin, cheerful little tune, band-limited and a touch too slow (4 s, looped)
static func _hold() -> PackedFloat32Array:
	var n := RATE * 4
	var out := PackedFloat32Array()
	out.resize(n)
	var notes := [523.25, 659.25, 783.99, 659.25, 587.33, 698.46, 880.0, 698.46]
	for i in n:
		var t := float(i) / RATE
		var k := int(t * 2.0) % notes.size()
		var f: float = notes[k] * 0.97
		var env := 1.0 - fmod(t * 2.0, 1.0) * 0.6
		var v := sin(TAU * f * t) * 0.5 + sin(TAU * f * 2.0 * t) * 0.18
		out[i] = clampf(v * 0.16 * env, -0.3, 0.3) * (0.85 + 0.15 * sin(TAU * 0.5 * t))
	return out


## T3: a desk phone: a two-tone electronic trill (twice), then quiet; 3 s, looped while it rings
static func _phone() -> PackedFloat32Array:
	var n := RATE * 3
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var on := (t < 0.42) or (t > 0.55 and t < 0.97)
		if not on:
			continue
		var f := 1320.0 if int(t * 22.0) % 2 == 0 else 1650.0
		var env := minf(1.0, fmod(t, 0.55) * 40.0)
		out[i] = sin(TAU * f * t) * 0.22 * env
	return out


## an office air handler: low rumble with a slow beat (2 s of whole cycles)
static func _hvac(r: RandomNumberGenerator) -> PackedFloat32Array:
	var n := RATE * 2
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var noise := PackedFloat32Array()
	noise.resize(n)
	for i in n:
		lp += (r.randf_range(-1.0, 1.0) - lp) * 0.02
		noise[i] = lp
	for i in n:
		var t := float(i) / RATE
		var k := float(i) / n
		var nz := noise[i] * (1.0 - k) + noise[(i + n / 2) % n] * k         # a crossfaded noise bed: seamless
		out[i] = nz * 1.4 + sin(TAU * 60.0 * t) * 0.05 + sin(TAU * 120.0 * t) * 0.03 * (0.5 + 0.5 * sin(TAU * 0.5 * t))
	return out


## a fluorescent tube: 100 Hz buzz with harmonics, one flicker per loop
static func _tube(_r: RandomNumberGenerator) -> PackedFloat32Array:
	var n := RATE * 2
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var b := sin(TAU * 100.0 * t) * 0.5 + sin(TAU * 200.0 * t) * 0.25 + sin(TAU * 300.0 * t) * 0.18 + sin(TAU * 500.0 * t) * 0.06
		var fl := 1.0 - 0.7 * exp(-pow((t - 1.3) * 30.0, 2.0))
		out[i] = b * 0.09 * fl
	return out


static func _typing(r: RandomNumberGenerator, dur: float, keys: int) -> PackedFloat32Array:
	var out := G._zeros(int(dur * RATE))
	var at := 0.05
	for k in keys:
		var c := G._mixs(G._snap(r, 0.04, 2600.0 + r.randf() * 800.0, 900.0), G._lp_noise(r, 0.03, 0.3, 0.5, 30.0))
		var o := int(at * RATE)
		for i in c.size():
			if o + i < out.size():
				out[o + i] += c[i] * 0.6
		at += r.randf_range(0.08, 0.17)
	return out


## one ka-CHUNK cycle, 0.75 s: the roller (ka), the feed thump (CHUNK), a paper hiss
static func _printer(r: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(0.75 * RATE)
	var out := G._zeros(n)
	var ka := G._mixs(G._snap(r, 0.06, 1500.0, 700.0), G._lp_noise(r, 0.06, 0.4, 0.4, 20.0))
	var chunk := G._mixs(G._sweep(0.16, 110.0, 50.0, 0.9, 10.0), G._lp_noise(r, 0.12, 0.5, 0.15, 12.0))
	var hiss := G._lp_noise(r, 0.3, 0.18, 0.5, 2.0)
	for pair in [[ka, 0.0], [chunk, 0.12], [hiss, 0.3]]:
		var s: PackedFloat32Array = pair[0]
		var o := int(float(pair[1]) * RATE)
		for i in s.size():
			if o + i < n:
				out[o + i] += s[i]
	return out


static func _scrape(r: RandomNumberGenerator, dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / n
		lp += (r.randf_range(-1.0, 1.0) - lp) * 0.6
		out[i] = lp * (0.3 + 0.7 * t) * (0.6 + 0.4 * sin(TAU * 90.0 * t * dur)) * 0.8
	return out


static func _flame(r: RandomNumberGenerator) -> PackedFloat32Array:
	var n := RATE
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / n
		lp += (r.randf_range(-1.0, 1.0) - lp) * 0.08
		out[i] = lp * 0.7 * minf(1.0, minf(t, 1.0 - t) * 20.0)
	var c := G._crackle(r, 1.0)
	for i in mini(n, c.size()):
		out[i] += c[i] * 0.35 * minf(1.0, minf(float(i) / n, 1.0 - float(i) / n) * 20.0)
	return out


## the office hum, then the same hum slipping half a step flat over 3 s, into the Usher's two notes
static func _detune() -> PackedFloat32Array:
	var dur := 4.0
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph1 := 0.0
	var ph2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var k := clampf((t - 0.6) / 3.0, 0.0, 1.0)
		ph1 += TAU * lerpf(116.5, 110.0, k) / RATE
		ph2 += TAU * lerpf(116.5, 104.0, k) / RATE
		var env := minf(1.0, t * 3.0) * minf(1.0, (dur - t) * 1.5)
		out[i] = (sin(ph1) * 0.5 + sin(ph2) * 0.5 * k + sin(ph1 * 2.0) * 0.1) * 0.45 * env
	return out


static func _breath(r: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(1.6 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / n
		var c := lerpf(0.05, 0.2, t)
		lp += (r.randf_range(-1.0, 1.0) - lp) * c
		out[i] = lp * sin(PI * pow(t, 0.7)) * 1.1
	return out
