extends Node
## Screenshots of THE NIGHT SHIFT (doc 18): every panel (at a fraction of its time) and every whole page, through the
## real comic pass. usage: Godot --path . res://spike/story_shots.tscn -- out=build/story_shots [frac=0.7] [only=p05,p11]
##   [pages=1] [disturbing=1] [comfort=0]
var A := {"out": "build/story_shots", "frac": "0.7", "only": "", "pages": "1", "disturbing": "1", "comfort": "0"}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		A[kv[0]] = kv[1] if kv.size() > 1 else ""
	Game.is_test = true
	Game.disturbing = A.disturbing == "1"
	Game.comfort_roll = A.comfort == "1"
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_window().size = Vector2i(1920, 1080)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + A.out))
	if A.get("frags", "0") == "1":
		await _fragments()
		get_tree().quit()
		return
	var seq := PanelSequence.new()
	seq.replay = true
	seq.render_panels = true
	seq.setup(Prologue.PATH, OfficeSet.new())
	seq.speed = 0.0
	add_child(seq)
	await get_tree().process_frame
	var only: Array = [] if A.only == "" else Array(A.only.split(","))
	var tag := "" if A.disturbing == "1" else "_doff"
	var last_page := -1
	for i in seq.panels.size():
		var p: Dictionary = seq.panels[i]
		var pg := int(p._page)
		if A.pages == "1" and pg != last_page and last_page >= 0 and only.is_empty():
			seq.show_page()
			await _frames(4)
			_save("page%d%s" % [last_page + 1, tag])
		last_page = pg
		seq.seek(i, float(p.get("dur", 8.0)) * float(A.frac))
		await _frames(5)
		if only.is_empty() or only.has(String(p.id)):
			_save("%s%s" % [p.id, tag])
		if A.get("measure", "0") == "1":
			_measure(seq, i, tag)
	if A.pages == "1" and only.is_empty():
		seq.show_page()
		await _frames(4)
		_save("page%d%s" % [last_page + 1, tag])
	print("STORY SHOTS done")
	get_tree().quit()


func _frames(n: int) -> void:
	for k in n:
		await RenderingServer.frame_post_draw


func _save(name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_jpg(ProjectSettings.globalize_path("res://%s/%s.jpg" % [A.out, name]), 0.88)


## frags=1: every memory fragment's panels (FragmentStrip), three to a screen
func _fragments() -> void:
	Game.is_test = false                  # FragmentStrip renders only outside tests
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.055, 0.05)
	bg.size = Vector2(1920, 1080)
	add_child(bg)
	var frs := Meta.load_fragments()
	var page := 0
	for i in frs.size():
		var st := FragmentStrip.new()
		add_child(st)
		st.position = Vector2(60 + (i % 2) * 920, 40 + (i / 2 % 3) * 340)
		await st.show_fragment(frs[i])
		var l := Label.new()
		l.text = "%s  %s" % [frs[i].id, frs[i].title]
		l.position = st.position + Vector2(0, 232)
		add_child(l)
		if i % 6 == 5 or i == frs.size() - 1:
			await _frames(3)
			_save("fragments_%d" % page)
			page += 1
			for c in get_children():
				if c is FragmentStrip or c is Label:
					c.queue_free()
	Game.is_test = true


## measure=1: for each panel, on the FINAL picture (comic pass included): mean luminance of the panel, and for panels with a
## "focal" rect (fractions of the panel) the focal mean, the mean of the rest of the panel (the "ring"), their contrast
## ((max+.05)/(min+.05), as the readability tool) and the focal's own luminance spread (detail). Printed as MEASURE lines.
func _measure(seq: PanelSequence, i: int, tag: String) -> void:
	var v: PanelView = seq._views.get(i)
	if v == null:
		return
	var img := get_viewport().get_texture().get_image()
	var r := v.get_global_rect().intersection(Rect2(Vector2.ZERO, Vector2(img.get_size())))
	var p: Dictionary = seq.panels[i]
	var f: Array = p.get("focal", [])
	var fr := Rect2()
	if f.size() == 4:
		fr = Rect2(r.position + Vector2(float(f[0]) * r.size.x, float(f[1]) * r.size.y), Vector2(float(f[2]) * r.size.x, float(f[3]) * r.size.y))
	var sum := 0.0
	var n := 0
	var fs := 0.0
	var fn := 0
	var fq := 0.0
	for y in range(int(r.position.y) + 6, int(r.end.y) - 6, 2):
		for x in range(int(r.position.x) + 6, int(r.end.x) - 6, 2):
			var c := img.get_pixel(x, y)
			var l := 0.2126 * c.srgb_to_linear().r + 0.7152 * c.srgb_to_linear().g + 0.0722 * c.srgb_to_linear().b
			sum += l
			n += 1
			if fr.has_point(Vector2(x, y)):
				fs += l
				fn += 1
				fq += l * l
	var mean := sum / maxf(n, 1)
	if fn > 0:
		var fm := fs / fn
		var ring := (sum - fs) / maxf(n - fn, 1)
		var spread := sqrt(maxf(fq / fn - fm * fm, 0.0))
		print("MEASURE %s%s mean %.3f focal %.3f ring %.3f contrast %.2f spread %.3f" % [p.id, tag, mean, fm, ring, (maxf(fm, ring) + 0.05) / (minf(fm, ring) + 0.05), spread])
	else:
		print("MEASURE %s%s mean %.3f" % [p.id, tag, mean])
