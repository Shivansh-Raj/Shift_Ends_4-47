class_name IncidentReport
extends RefCounted
## The shareable one-screen card (doc 05 5.5): distance, best chain, three highlights and a companion quip about the run.
## compose() is pure data (tested headless); render() draws it into a PNG in user://incident_reports/ (needs a renderer).

static func compose(run: Dictionary, quip: Array) -> Dictionary:
	var hl: Array = run.get("highlights", [])
	var three: Array[String] = []
	for h in hl.slice(0, 3):
		three.append("%s  (at %.0f s)" % [h.text, h.t])
	while three.size() < 3:
		three.append(["You kept running.", "Nobody saw.", "The chairs were empty."][three.size()])
	return {
		"title": "INCIDENT REPORT  No. %04d" % (int(run.get("run_no", 1)) % 10000),
		"lines": ["DISTANCE   %d m" % int(run.distance), "TIME   %.0f s" % float(run.get("time", 0.0)), "BEST CHAIN   x%d" % int(run.get("best_chain", 0)),
			"KILLS %d    NEAR-MISSES %d    REWRITES %d" % [int(run.get("kills", 0)), int(run.get("near_misses", 0)), int(run.get("rewrites", 0))]],
		"highlights": three,
		"quip": "%s: \"%s\"" % [Companions.display_name(String(quip[0])), quip[1]] if quip.size() == 2 else "",
		"verdict": "SEATED" + (" - PERSONAL BEST" if run.get("pb", false) else ""),
	}


## Renders the card with a temporary SubViewport (call from a node in the tree; needs a real renderer). Returns the PNG path.
static func render(host: Node, card: Dictionary) -> String:
	var vp := SubViewport.new()
	vp.size = Vector2i(1200, 675)
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	host.add_child(vp)
	var bg := ColorRect.new()
	bg.color = Color(0.93, 0.88, 0.76)
	bg.size = Vector2(1200, 675)
	vp.add_child(bg)
	var y := [40.0]                     # (a lambda captures numbers by value: keep the cursor in an array)
	var add := func(t: String, sz: int, col: Color, x := 60.0) -> void:
		var l := Label.new()
		l.text = t
		l.position = Vector2(x, y[0])
		l.add_theme_font_size_override("font_size", sz)
		l.add_theme_color_override("font_color", col)
		vp.add_child(l)
		y[0] += sz * 1.45
	add.call(card.title, 44, Color(0.35, 0.05, 0.04))
	add.call("The Waiting Room  -  " + card.verdict, 24, Color(0.2, 0.18, 0.16))
	y[0] += 12
	for l in card.lines:
		add.call(l, 30, Color(0.08, 0.07, 0.1))
	y[0] += 10
	add.call("HIGHLIGHTS", 22, Color(0.35, 0.05, 0.04))
	for l in card.highlights:
		add.call("-  " + l, 24, Color(0.1, 0.1, 0.12))
	y[0] += 14
	add.call(card.quip, 26, Color(0.18, 0.12, 0.3))
	var stamp := Label.new()
	stamp.text = "( )"
	stamp.position = Vector2(1000, 520)
	stamp.add_theme_font_size_override("font_size", 90)
	stamp.add_theme_color_override("font_color", Color(0.6, 0.1, 0.08, 0.55))
	vp.add_child(stamp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://incident_reports"))
	var path := "user://incident_reports/incident_%s.png" % Time.get_datetime_string_from_system().replace(":", "-")
	img.save_png(path)
	vp.queue_free()
	return ProjectSettings.globalize_path(path)
