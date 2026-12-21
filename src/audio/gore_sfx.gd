class_name GoreSfx
extends RefCounted
## Layered gore sounds, synthesised in code (no files, no licences). Five families, three variants each, so a run of kills
## never repeats the same sample twice in a row:
##   wet   - a squelch: a low resonance that bends down, under thick filtered noise with sticky "clicks"
##   tear  - paper or cloth ripping: noise chopped into rough granules that speed up, then stop
##   snap  - a dry break (card, cane, a finger): a sharp transient plus two short wooden resonances
##   glass - a mask or an ice body breaking: inharmonic partials ringing out over a shard rattle
##   paper - a body's worth of paper settling: soft rustle with a slow tail
## Plus one-offs: crumple (a body crushed like a bag), slice (a blade through stuffing), thud, last (the "last hit" suck:
## a reversed swell that pulls the room in, then silence), heart (the player hurt), lens (a cracked view).
## Ids are "g_<name><variant>" (e.g. g_wet1); SfxSynth routes every "g_" id here.

const RATE := 22050
const FAMILIES := ["wet", "tear", "snap", "glass", "paper"]


static func make(id: String) -> AudioStreamWAV:
	var name := id.substr(2)
	var v := 0
	if name.length() > 0 and name[name.length() - 1].is_valid_int():
		v = int(name[name.length() - 1])
		name = name.substr(0, name.length() - 1)
	var r := RandomNumberGenerator.new()
	r.seed = hash(id)
	var s: PackedFloat32Array
	match name:
		"wet": s = _wet(r, 0.32 + 0.08 * v, 70.0 + 25.0 * v)
		"tear": s = _tear(r, 0.28 + 0.1 * v, 0.55 + 0.1 * v)
		"snap": s = _snap(r, 0.16, 900.0 + 350.0 * v, 380.0 + 120.0 * v)
		"glass": s = _glass(r, 0.7 + 0.15 * v, 2100.0 + 450.0 * v)
		"paper": s = _paper(r, 0.6 + 0.2 * v)
		"crumple": s = _crumple(r, 0.45)
		"slice": s = _slice(r, 0.22)
		"thud": s = _mixs(_sweep(0.3, 90.0, 38.0, 0.9, 4.0), _lp_noise(r, 0.18, 0.4, 0.12, 6.0))
		"last": s = _last(r)
		"heart": s = _mixs(_sweep(0.16, 62.0, 40.0, 0.95, 9.0), _delay(_sweep(0.14, 55.0, 36.0, 0.7, 9.0), 0.2))
		"lens": s = _mixs(_glass(r, 0.35, 3400.0), _snap(r, 0.08, 2600.0, 1400.0))
		# ---- event tells (EventDirector): each tell is SOUND + light + motion
		"ev_powerdown": s = _mixs(_sweep(1.6, 120.0, 22.0, 0.8, 1.2), _lp_noise(r, 1.4, 0.25, 0.05, 2.0))
		"ev_rumble": s = _mixs(_lp_noise(r, 1.8, 0.9, 0.02, 0.8), _sweep(1.8, 42.0, 35.0, 0.5, 0.6))
		"ev_stampede": s = _steps(r, 2.0, 14, 0.55)
		"ev_klaxon": s = _klaxon(1.6, 440.0, 330.0)
		"ev_gurgle": s = _mixs(_wet(r, 1.2, 45.0), _lp_noise(r, 1.8, 0.4, 0.06, 1.0))
		"ev_rise": s = _sweep(1.5, 180.0, 900.0, 0.5, 0.3)
		"ev_chime": s = _mixs(_mixs(_bell(0.9, 784.0), _delay(_bell(0.9, 659.0), 0.35)), _delay(_bell(1.2, 523.0), 0.7))
		"ev_crackle": s = _crackle(r, 1.8)
		"ev_alarm": s = _klaxon(1.6, 620.0, 620.0)
		"ev_grind": s = _mixs(_lp_noise(r, 1.8, 0.7, 0.25, 0.5), _sweep(1.8, 55.0, 70.0, 0.4, 0.4))
		"ev_choir": s = _choir(2.0)
		_: s = _sweep(0.1, 440.0, 440.0, 0.2, 4.0)
	return _wav(s)


const EVENT_IDS := ["ev_powerdown", "ev_rumble", "ev_stampede", "ev_klaxon", "ev_gurgle", "ev_rise", "ev_chime", "ev_crackle", "ev_alarm", "ev_grind", "ev_choir"]


static func _bell(dur: float, f: float) -> PackedFloat32Array:
	return _mixs(_sweep(dur, f, f, 0.5, 3.0), _sweep(dur, f * 2.01, f * 2.0, 0.2, 5.0))


static func _klaxon(dur: float, f0: float, f1: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := _zeros(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := f0 if fmod(t, 0.5) < 0.25 else f1
		ph += TAU * f / RATE
		out[i] = (1.0 if sin(ph) > 0.0 else -1.0) * 0.35 * minf(1.0, i / 200.0) * (1.0 - smoothstep(dur - 0.1, dur, t))
	return out


static func _steps(r: RandomNumberGenerator, dur: float, n_feet: int, vol: float) -> PackedFloat32Array:
	var out := _zeros(int(dur * RATE))
	for k in n_feet * int(dur * 4):
		var at := int(r.randf_range(0.0, dur - 0.15) * RATE)
		var amp := vol * clampf(float(at) / out.size() * 1.6, 0.2, 1.0)      # it grows: they are coming closer
		var st := _sweep(0.09, r.randf_range(90.0, 140.0), 45.0, amp, 8.0)
		for j in st.size():
			if at + j < out.size():
				out[at + j] += st[j]
	return out


static func _crackle(r: RandomNumberGenerator, dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := _lp_noise(r, dur, 0.25, 0.08, 0.2)
	for k in 160:
		var at := r.randi_range(0, n - 60)
		for j in 40:
			out[at + j] += r.randf_range(-1, 1) * exp(-j / 6.0) * 0.6 * float(at) / n
	return out


static func _choir(dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := _zeros(n)
	var fs := [220.0, 233.1, 277.2, 329.6]          # a slightly wrong chord, swelling, then cut
	for i in n:
		var t := float(i) / RATE
		var a := 0.0
		for k in fs.size():
			a += sin(TAU * float(fs[k]) * t * (1.0 + 0.004 * sin(t * (3.0 + k))))
		out[i] = a * 0.18 * smoothstep(0.0, dur * 0.8, t) * (1.0 - smoothstep(dur - 0.05, dur, t))
	return out


static func ids() -> Array[String]:
	var out: Array[String] = []
	for f: String in FAMILIES:
		for v in 3:
			out.append("g_%s%d" % [f, v])
	for o in ["crumple", "slice", "thud", "last", "heart", "lens"]:
		out.append("g_" + o)
	for e: String in EVENT_IDS:
		out.append("g_" + e)
	return out


# ---------------------------------------------------------------- recipes

static func _wet(r: RandomNumberGenerator, dur: float, f0: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := _zeros(n)
	var ph := 0.0
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / n
		var f := f0 * (1.0 + 1.6 * exp(-t * 9.0))                        # starts high, slumps
		ph += TAU * f / RATE
		lp += (r.randf_range(-1, 1) - lp) * 0.08
		lp2 += (lp - lp2) * 0.3
		var env := exp(-t * 5.0) * minf(1.0, i / 60.0)
		var gl := 1.0 + 0.8 * sin(ph * 0.5) * sin(t * 40.0)             # sticky wobble
		out[i] = (sin(ph) * 0.55 * gl + lp2 * 3.2) * env * 0.7
	for k in 5:                                                        # clicks: something letting go
		var at := int(r.randf_range(0.05, 0.7) * n)
		for j in 90:
			if at + j < n:
				out[at + j] += sin(j * 0.9) * exp(-j / 18.0) * 0.35
	return out


static func _tear(r: RandomNumberGenerator, dur: float, bright: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := _zeros(n)
	var lp := 0.0
	var gran := 0.0
	var next := 0
	for i in n:
		var t := float(i) / n
		if i >= next:
			gran = r.randf_range(0.3, 1.0)
			next = i + int(lerpf(420.0, 90.0, t) * r.randf_range(0.6, 1.4))     # the rip accelerates
		lp += (r.randf_range(-1, 1) - lp) * bright
		var env := minf(1.0, t * 12.0) * (1.0 - smoothstep(0.82, 1.0, t))
		out[i] = lp * gran * env * 0.9
	return out


static func _snap(r: RandomNumberGenerator, dur: float, f1: float, f2: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := _zeros(n)
	for i in n:
		var t := float(i) / RATE
		var click := r.randf_range(-1, 1) * exp(-t * 400.0)
		out[i] = click * 0.9 + (sin(TAU * f1 * t) * 0.35 + sin(TAU * f2 * t) * 0.45) * exp(-t * 55.0)
	return out


static func _glass(r: RandomNumberGenerator, dur: float, f0: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := _zeros(n)
	var parts := [1.0, 1.47, 2.09, 2.76, 3.51]
	for i in n:
		var t := float(i) / RATE
		var a := 0.0
		for k in parts.size():
			a += sin(TAU * f0 * float(parts[k]) * t + k) * exp(-t * (6.0 + k * 3.0)) / (1.0 + k * 0.6)
		out[i] = a * 0.32 + r.randf_range(-1, 1) * exp(-t * 30.0) * 0.4
	for k in 9:                                                        # shards landing
		var at := int(r.randf_range(0.08, 0.85) * n)
		var fk := r.randf_range(3000.0, 6000.0)
		for j in 260:
			if at + j < n:
				out[at + j] += sin(TAU * fk * j / RATE) * exp(-j / 40.0) * 0.18
	return out


static func _paper(r: RandomNumberGenerator, dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := _zeros(n)
	var lp := 0.0
	var amp := 0.0
	for i in n:
		var t := float(i) / n
		if i % 300 == 0:
			amp = r.randf_range(0.1, 1.0) * exp(-t * 2.5)
		lp += (r.randf_range(-1, 1) - lp) * 0.5
		out[i] = lp * amp * 0.55
	return out


static func _crumple(r: RandomNumberGenerator, dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := _zeros(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / n
		lp += (r.randf_range(-1, 1) - lp) * 0.35
		var crack := 1.0 if r.randf() < 0.012 * (1.0 - t) else 0.25
		out[i] = lp * crack * exp(-t * 3.0) * 1.2
	return _mixs(out, _sweep(0.25, 110.0, 50.0, 0.5, 6.0))


static func _slice(r: RandomNumberGenerator, dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := _zeros(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / n
		lp += (r.randf_range(-1, 1) - lp) * lerpf(0.9, 0.2, t)          # bright edge, then into the stuffing
		out[i] = lp * sin(PI * minf(t * 3.0, 1.0)) * exp(-t * 3.0) * 0.9
	return _mixs(out, _tear(r, dur * 0.8, 0.4))


## the "last hit": a reversed swell (the room breathing IN), cut dead, then a single low thud
static func _last(r: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(0.55 * RATE)
	var out := _zeros(n)
	var lp := 0.0
	var ph := 0.0
	for i in n:
		var t := float(i) / n
		lp += (r.randf_range(-1, 1) - lp) * lerpf(0.05, 0.6, t)
		ph += TAU * lerpf(60.0, 240.0, t * t) / RATE
		out[i] = (lp * 1.4 + sin(ph) * 0.3) * pow(t, 2.2) * 0.8
	return _cat(out, _cat(_zeros(int(0.05 * RATE)), _sweep(0.35, 70.0, 30.0, 0.95, 5.0)))


# ---------------------------------------------------------------- building blocks

static func _zeros(n: int) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(n)
	return a


static func _sweep(dur: float, f0: float, f1: float, vol: float, decay: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := _zeros(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / n
		ph += TAU * lerpf(f0, f1, t) / RATE
		out[i] = sin(ph) * exp(-t * decay) * minf(1.0, i / 40.0) * vol
	return out


static func _lp_noise(r: RandomNumberGenerator, dur: float, vol: float, c: float, decay: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := _zeros(n)
	var lp := 0.0
	for i in n:
		lp += (r.randf_range(-1, 1) - lp) * c
		out[i] = lp * exp(-float(i) / n * decay) * vol * 2.0
	return out


static func _delay(a: PackedFloat32Array, secs: float) -> PackedFloat32Array:
	return _cat(_zeros(int(secs * RATE)), a)


static func _cat(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var o := a.duplicate()
	o.append_array(b)
	return o


static func _mixs(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var n := maxi(a.size(), b.size())
	var o := _zeros(n)
	for i in n:
		o[i] = (a[i] if i < a.size() else 0.0) + (b[i] if i < b.size() else 0.0)
	return o


static func _wav(s: PackedFloat32Array) -> AudioStreamWAV:
	var peak := 0.01
	for x in s:
		peak = maxf(peak, absf(x))
	var g := minf(1.0, 0.95 / peak)
	var bytes := PackedByteArray()
	bytes.resize(s.size() * 2)
	for i in s.size():
		bytes.encode_s16(i * 2, int(clampf(s[i] * g, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = bytes
	return w
