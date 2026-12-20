class_name SpikePerf extends CanvasLayer
## Frame time by slice against the doc 11 budget table. GPU numbers are real per-pass timestamps from the
## RenderingDevice (needs debug/settings/stdout/print_gpu_profile=true, set in project.godot on this branch).
## Characters and decals are drawn inside the opaque pass, so they cannot be split out here: their cost is
## measured separately by switching them on and off (spike/feasibility.gd).

const BUDGET := {"world": 7.0, "fog": 1.5, "post": 2.0, "vfx": 2.5, "ui": 1.0, "other": 0.0}
const TITLE := {"world": "world+shadows+characters", "fog": "volumetric fog", "post": "SSAO+glow+tonemap", "vfx": "transparent / particles", "ui": "grade+UI", "other": "other"}

var label: Label
var slices := {}          ## smoothed ms per slice
var raw := {}             ## last frame, ms per slice
var passes := {}          ## last frame, ms per engine pass name
var gpu_total := 0.0
var frame_ms := 0.0
var _last := 0
var _hist: PackedFloat32Array = []
var _tick := 0.0


func _ready() -> void:
	layer = 50
	label = Label.new()
	label.position = Vector2(12, 10)
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 5)
	var f := SystemFont.new()
	f.font_names = ["Menlo", "Monaco", "monospace"]
	label.add_theme_font_override("font", f)
	add_child(label)


static func slice_of(n: String) -> String:
	if "Fog" in n: return "fog"
	if "Occlusion" in n and "Buffer" not in n or "SSAO" in n or "Glow" in n or "Tonemap" in n or "Luminance" in n: return "post"
	if "Transparent" in n or "Particles" in n: return "vfx"
	if "Canvas" in n or "2D" in n: return "ui"
	for k in ["Shadow", "Depth", "Opaque", "Sky", "Cluster", "3D Scene", "Cull"]:
		if k in n: return "world"
	return "other"


func _process(dt: float) -> void:
	var now := Time.get_ticks_usec()
	if _last > 0:
		frame_ms = (now - _last) / 1000.0
		_hist.append(frame_ms)
		if _hist.size() > 240:
			_hist.remove_at(0)
	_last = now
	_sample()
	_tick += dt
	if label.visible and _tick > 0.25:
		_tick = 0.0
		_draw_text()


func _sample() -> void:
	var rd := RenderingServer.get_rendering_device()
	raw = {"world": 0.0, "fog": 0.0, "post": 0.0, "vfx": 0.0, "ui": 0.0, "other": 0.0}
	passes = {}
	if rd == null:
		return
	var n := rd.get_captured_timestamps_count()
	gpu_total = 0.0
	if n < 2:
		return
	for i in n - 1:
		var d := (rd.get_captured_timestamp_gpu_time(i + 1) - rd.get_captured_timestamp_gpu_time(i)) / 1e6
		if d < 0.0 or d > 5000.0:
			continue
		var nm := rd.get_captured_timestamp_name(i).trim_prefix("> ").trim_prefix("< ")
		raw[slice_of(nm)] += d
		passes[nm] = passes.get(nm, 0.0) + d
		gpu_total += d
	for k in raw:
		slices[k] = lerpf(slices.get(k, raw[k]), raw[k], 0.08)


static func vram_mb() -> float:
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0


func _draw_text() -> void:
	var s := _hist.duplicate()
	s.sort()
	var avg := 0.0
	for x in s: avg += x
	avg /= maxf(1.0, s.size())
	var t := "%.0f fps   frame avg %.1f ms   p99 %.1f ms   budget 16.6\n" % [1000.0 / maxf(avg, 0.01), avg, s[int(s.size() * 0.99)] if s.size() else 0.0]
	var tot := 0.0
	for k in TITLE:
		var v: float = slices.get(k, 0.0)
		tot += v
		t += "%-26s %5.2f / %3.1f ms %s\n" % [TITLE[k], v, BUDGET[k], "#".repeat(clampi(int(v * 4.0), 0, 40)) + ("  OVER" if BUDGET[k] > 0.0 and v > BUDGET[k] else "")]
	t += "%-26s %5.2f / 14.0 ms\n" % ["GPU total", tot]
	t += "draw calls %d   prims %dk   VRAM %.0f MB" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000, vram_mb()]
	label.text = t
