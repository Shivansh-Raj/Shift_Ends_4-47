extends Node
## Writes the run music to build/music/: each layer, plus a 48 s mix as the Gap goes from 9 s to 0.5 s. Listen to judge.
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/music"))
	var a := RunMusic._layer(false)
	var b := RunMusic._layer(true)
	a.save_to_wav("res://build/music/layer_calm.wav")
	b.save_to_wav("res://build/music/layer_wrong.wav")
	var n := a.data.size() / 2
	var out := PackedByteArray()
	out.resize(n * 3 * 2)
	for i in n * 3:
		var t := float(i) / (n * 3)
		var c := clampf(t * 1.15, 0.0, 1.0)            # closeness rises across the clip
		var va := db_to_linear(lerpf(-14.0, -26.0, smoothstep(0.2, 0.9, c)) + 14.0)
		var vb := 0.0 if c < 0.25 else db_to_linear(lerpf(-34.0, -13.0, smoothstep(0.25, 0.95, c)) + 14.0)
		var s := a.data.decode_s16((i % n) * 2) * va + b.data.decode_s16((i % n) * 2) * vb
		out.encode_s16(i * 2, int(clampf(s, -32000, 32000)))
	var m := AudioStreamWAV.new()
	m.format = AudioStreamWAV.FORMAT_16_BITS
	m.mix_rate = RunMusic.RATE
	m.data = out
	m.save_to_wav("res://build/music/gap_closing_48s.wav")
	print("wrote build/music/")
	get_tree().quit()
