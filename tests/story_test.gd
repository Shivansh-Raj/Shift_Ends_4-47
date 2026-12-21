extends Node
## THE NIGHT SHIFT (doc 18, stages story-1/2): the prologue's data, player, settings, entry points and set.
## Headless: panels play without SubViewports (render_panels = false); the set is built and driven without a renderer.

var results: Array[String] = []
var failed := 0
var _fin := []
var _handoff := false
var _played: Array = []


func check(name: String, ok: bool, detail := "") -> void:
	results.append("%s  %s%s" % ["PASS" if ok else "FAIL", name, ("   (" + detail + ")") if detail != "" else ""])
	if not ok:
		failed += 1


func _ready() -> void:
	Game.is_test = true
	await get_tree().process_frame
	_data_tests()
	_variant_tests()
	await _play_tests()
	await _skip_tests()
	await _pause_tests()
	_entry_tests()
	_audio_tests()
	await _set_tests()
	await _lighting_tests()
	await _fragment_tests()
	_echo_tests()
	print("\n=== STORY TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func _panels() -> Array:
	var out: Array = []
	for pg: Dictionary in PanelSequence.load_data(Prologue.PATH).pages:
		for p: Dictionary in pg.panels:
			out.append(p)
	return out


func _data_tests() -> void:
	var d := PanelSequence.load_data(Prologue.PATH)
	var ps := _panels()
	check("prologue: 12-20 panels (doc 18: 16)", ps.size() >= 12 and ps.size() <= 20, "%d" % ps.size())
	var total := 0.0
	var ids := {}
	var bad_rect := []
	for p: Dictionary in ps:
		total += float(p.get("dur", 0.0))
		ids[p.id] = true
		var r: Array = p.get("rect", [])
		if r.size() != 4 or float(r[0]) < 0.0 or float(r[1]) < 0.0 or float(r[0]) + float(r[2]) > 1.0 or float(r[1]) + float(r[3]) > 1.0:
			bad_rect.append(p.id)
	check("prologue: 2-3 minutes", total >= 120.0 and total <= 180.0, "%.0f s" % total)
	check("prologue: unique panel ids", ids.size() == ps.size())
	check("prologue: every panel inside its page", bad_rect.is_empty(), str(bad_rect))
	check("prologue: 4 pages", (d.pages as Array).size() == 4)
	# where the companions first appear (doc 18: Malice panel 11, Azrael panel 12) and nobody speaks before
	var first := {}
	for i in ps.size():
		for b: Dictionary in ps[i].get("balloons", []):
			var who := String(b.get("who", ""))
			if not first.has(who):
				first[who] = i + 1
	check("Malice first speaks in panel 11", first.get("malice", 0) == 11, str(first))
	check("Azrael first speaks in panel 12", first.get("azrael", 0) == 12, str(first))
	check("panels 11 and 12 are marked 'first'", ps[10].get("first", "") == "malice" and ps[11].get("first", "") == "azrael")
	check("the guard speaks after the collapse (fix 2: kindness first)", first.get("guard", 0) > 13, str(first.get("guard", 0)))
	# fix 1: Malice is cut off mid-word at 4:47
	var cut := false
	for b: Dictionary in ps[12].get("balloons", []):
		cut = cut or (b.get("who", "") == "malice" and String(b.text).ends_with("—"))
	check("Malice is cut off mid-word in panel 13 (fix 1)", cut)
	check("the last panel hands off into the run", ps[ps.size() - 1].get("handoff", false))
	# styles, sound ids
	var styles := ["plain", "small", "ruled", "flame", "fading"]
	var bad_style := []
	var bad_sfx := []
	for p: Dictionary in ps:
		for b: Dictionary in p.get("balloons", []):
			if not styles.has(String(b.get("style", "plain"))) or String(b.get("text", "")) == "":
				bad_style.append(p.id)
		for a: Dictionary in p.get("audio", []):
			if not StorySfx.IDS.has(String(a.id)):
				bad_sfx.append(a.id)
		for l: Variant in p.get("loops", []):
			if not StorySfx.IDS.has(String(l)):
				bad_sfx.append(l)
	check("prologue: balloon styles valid and lettered", bad_style.is_empty(), str(bad_style))
	check("prologue: every sound id exists", bad_sfx.is_empty(), str(bad_sfx))
	# content rules: no gore at any setting, the collapse is not self-inflicted or instructive
	var words := ["blood", "wound", "gore", "pills", "overdose", "kill yourself", "suicide", "cut"]
	var hits := []
	for p: Dictionary in ps:
		for k in ["captions", "balloons", "sfx"]:
			for b: Dictionary in p.get(k, []):
				for w: String in words:
					if String(b.text).to_lower().contains(w):
						hits.append("%s:%s" % [p.id, w])
	check("content: no gore or self-harm words in the lettering", hits.is_empty(), str(hits))
	check("4:47: the clock in panel 13", String(ps[12].get("set", {}).get("clock", "")) == "4:47")
	check("0447: the board in panel 16", String(ps[15].get("set", {}).get("board", "")).contains("0447"))


func _variant_tests() -> void:
	var ps := _panels()
	var p8 := PanelSequence.resolve(ps[7], false, false)
	var p9 := PanelSequence.resolve(ps[8], false, false)
	var p9on := PanelSequence.resolve(ps[8], true, false)
	var p14 := PanelSequence.resolve(ps[13], true, true)
	check("Disturbing OFF: panel 8 has no long arm", not p8.get("set", {}).get("long_arm", true))
	check("Disturbing OFF: panel 9's eyelids become a cut", not p9.get("eyelids", true) and p9on.get("eyelids", false))
	check("Comfort: panel 14 is dimmer", float(p14.get("ink", {}).get("exposure", 1.0)) < 1.0)
	check("resolved panels carry no variants", not p8.has("variants"))


func _new_seq(replay: bool, speed: float) -> PanelSequence:
	var s := PanelSequence.new()
	s.render_panels = false
	s.replay = replay
	s.setup(Prologue.PATH, null)
	s.speed = speed
	_fin = []
	_handoff = false
	_played = []
	s.panel_started.connect(func(i: int) -> void: _played.append(String(s.panels[i].id)))
	s.finished.connect(func(sk: bool) -> void: _fin.append(sk))
	s.handoff.connect(func() -> void: _handoff = true)
	return s


func _play_tests() -> void:
	Progress.ensure()
	Progress.set_flag("prologue_seen", false)
	var s := _new_seq(false, 40.0)
	add_child(s)
	var t0 := Time.get_ticks_msec()
	for k in 120 * 60:
		await get_tree().process_frame
		if not _fin.is_empty():
			break
	var ids := _played.duplicate()
	check("plays all 16 panels in order", ids.size() == 16 and ids[0] == "p01" and ids[15] == "p16", str(ids))
	check("ends without a skip", _fin == [false], str(_fin))
	check("hands off into the run (first launch)", _handoff)
	check("marks the prologue as seen", Progress.flag("prologue_seen"))
	print("   (played at x40 in %d ms)" % (Time.get_ticks_msec() - t0))
	# replay: no hand-off, and it does not touch the save
	Progress.set_flag("prologue_seen", false)
	var r := _new_seq(true, 60.0)
	add_child(r)
	for k in 120 * 60:
		await get_tree().process_frame
		if not _fin.is_empty():
			break
	check("replay ends without the hand-off zoom", _fin == [false] and not _handoff)
	check("replay leaves the save alone", not Progress.flag("prologue_seen"))
	# SPACE: first press shows the lettering, the next goes on
	var a := _new_seq(true, 0.0)
	add_child(a)
	await get_tree().process_frame
	a.seek(0, 0.1)
	var v: PanelView = a._views.get(0)
	var shown_before := v.lettering.filter(func(b: Balloon) -> bool: return b.is_shown()).size()
	a.advance()
	var shown_after := v.lettering.filter(func(b: Balloon) -> bool: return b.is_shown()).size()
	check("SPACE (1st): reveals the panel's lettering", shown_before == 0 and shown_after == v.lettering.size(), "%d -> %d" % [shown_before, shown_after])
	check("SPACE (1st): stays on the panel", a.index == 0)
	a.advance()
	await get_tree().process_frame
	check("SPACE (2nd): next panel", a.index == 1, str(a.index))
	a.skip_request()
	a.skip_request()


func _skip_tests() -> void:
	var s := _new_seq(true, 1.0)
	add_child(s)
	await get_tree().process_frame
	s.skip_request()
	await get_tree().process_frame
	check("ESC once: only asks", _fin.is_empty() and not s.done)
	var ev := InputEventKey.new()
	ev.keycode = KEY_ESCAPE
	ev.pressed = true
	Input.parse_input_event(ev)
	for k in 5:
		await get_tree().process_frame
	check("ESC twice: skips", _fin == [true], str(_fin))
	# the prompt times out: a lone ESC much later starts over
	var s2 := _new_seq(true, 1.0)
	add_child(s2)
	await get_tree().process_frame
	s2.skip_request()
	s2._skip_t = PanelSequence.SKIP_WINDOW + 0.1
	await get_tree().process_frame
	s2.skip_request()
	check("ESC, wait, ESC: does not skip", not s2.done)
	s2.skip_request()


func _pause_tests() -> void:
	get_tree().paused = false
	var seq := Prologue.play(self, true)
	await get_tree().process_frame
	check("the tree is paused while it plays (the run waits)", get_tree().paused and Game.cutscene)
	check("the comic still runs while paused", seq.process_mode == Node.PROCESS_MODE_ALWAYS)
	seq.skip_request()
	seq.skip_request()
	await get_tree().process_frame
	check("replay restores the pause state afterwards", not get_tree().paused and not Game.cutscene)


func _entry_tests() -> void:
	check("first launch only outside tests", not Prologue.needed())
	var c := CounterView.new()
	add_child(c)
	c.refresh()
	check("THE COUNTER offers Form 0 [0] (not P: that is the perf overlay)", c._list.text.contains("FORM 0") and c._list.text.contains("[0]"))
	c.queue_free()
	var hud_src := FileAccess.get_file_as_string("res://src/ui/hud.gd")
	check("Esc menu has 'Replay the prologue' (source check)", hud_src.contains("\"Replay the prologue\", \"prologue\"") and hud_src.contains("Prologue.play("))
	var main_src := FileAccess.get_file_as_string("res://src/main.gd")
	check("Main plays it on first launch before ready_to_play (source check)", main_src.find("Prologue.needed()") < main_src.find("ready_to_play = true") and main_src.find("Prologue.needed()") > 0)


func _audio_tests() -> void:
	var bad := []
	for id: String in StorySfx.IDS:
		var w := SfxSynth.get_sfx(id)
		if w == null or w.data.size() < 200:
			bad.append(id)
		elif id.ends_with("_loop") and w.loop_mode != AudioStreamWAV.LOOP_FORWARD:
			bad.append(id + "(loop)")
	check("every prologue sound synthesises (loops loop)", bad.is_empty(), str(bad))


func _set_tests() -> void:
	for dist in [true, false]:
		Game.disturbing = dist
		var st := OfficeSet.new()
		add_child(st)
		st.build()
		var ps := _panels()
		for p: Dictionary in ps:
			var rp := PanelSequence.resolve(p, dist, false)
			st.apply(rp)
			for k in 4:
				st.animate(rp, float(rp.dur) * k / 3.0, 0.1)
		var tag := "ON" if dist else "OFF"
		check("set: builds and plays every panel (Disturbing %s)" % tag, st.built and st.clocks.size() >= 3 and st.sitters.size() >= 5)
		if dist:
			check("set: the long arm only with Disturbing ON", st._arm_done)
		else:
			check("set: no long arm with Disturbing OFF", not st._arm_done)
			var p5 := PanelSequence.resolve(_panels()[4], false, false)
			check("set: Disturbing OFF: no ticket on the reflection, condensation drawn over the face", not st.ticket_face.visible and p5.has("veil"))
		if dist:
			check("set: Disturbing ON: the blank ticket-face, no veil", st.ticket_face.visible and not PanelSequence.resolve(_panels()[4], true, false).has("veil"))
		check("set: the board ends on 0447 (%s)" % tag, st.board_text.text.contains("0447"))
		check("set: the flame is Malice's warm colour (%s)" % tag, (st._flame_mat(1.0).albedo_texture as ImageTexture).get_image().get_pixel(48, 124).r > 0.6)
		st.queue_free()
		await get_tree().process_frame
	Game.disturbing = true


func _fragment_tests() -> void:
	Meta.fragments = []
	var frs := Meta.load_fragments()
	check("fragments: 12 in story order (f_001..f_012) + the secrets f_013, f_014", frs.size() == 14 and frs[11].id == "f_012" and frs[6].id == "f_007" and frs[12].get("secret", false) and frs[13].get("secret", false), "%d" % frs.size())
	var titles := frs.map(func(f: Dictionary) -> String: return String(f.title))
	check("fragments: doc 18's six new ones", titles.has("THE EMAIL THREAD") and titles.has("THE MATCHBOOK") and titles.has("THE GUARD'S ROUND") and titles.has("A CARD FROM HOME") and titles.has("THE LIFT THAT ONLY GOES DOWN") and titles.has("YOUR COAT ON THE CHAIR"))
	var bad := []
	for f: Dictionary in frs:
		var ps: Array = f.get("panels", [])
		if ps.size() < 1 or ps.size() > 2 or (f.text as Array).size() != 3 or not (f.voiced_by in ["azrael", "malice"]) or (f.unlock as Dictionary).is_empty():
			bad.append(f.id)
		for p: Dictionary in ps:
			if not p.has("shot") or (p.get("captions", []) as Array).is_empty():
				bad.append(f.id + ":panel")
	check("fragments: 1-2 panels each, a caption, 3 lines, a voice, a condition", bad.is_empty(), str(bad))
	check("fragment 005's ticket stays 47", String(frs[4].title).contains("47"))
	var st := FragmentStrip.new()
	add_child(st)
	await st.show_fragment(frs[8])
	check("FragmentStrip: one view per panel (headless placeholders)", st.views.size() == 2 and st.visible and st.shown_id == "f_009", "%d" % st.views.size())
	var shown := st.views[0].lettering.filter(func(b: Balloon) -> bool: return b.is_shown()).size()
	check("FragmentStrip: captions shown at once", shown == st.views[0].lettering.size() and shown > 0)
	st.show_fragment({})
	check("FragmentStrip: nothing for no fragment", not st.visible and st.views.is_empty())
	st.queue_free()
	var ui_src := FileAccess.get_file_as_string("res://src/run/run_ui.gd")
	var ctr_src := FileAccess.get_file_as_string("res://src/meta/counter_view.gd")
	check("the Seated screen and the Counter show the panels (source check)", ui_src.contains("strip.show_fragment(fr)") and ui_src.contains("strip.modulate.a = _frag.modulate.a") and ctr_src.contains("strip.show_fragment("))


func _echo_tests() -> void:
	check("echo: your number is always 0447", Dread.player_number() == 447 and "%04d" % Dread.player_number() == "0447")
	check("echo: the email thread is in the self-rewriting signs", Dread.SIGN_TEXTS.has("RE: RE: URGENT") and Dread.SIGN_TEXTS.has("RE: you"))
	var wrong := true
	for i in range(1, Dread.POSTERS.size()):
		wrong = wrong and Dread.POSTERS[i] != Dread.POSTERS[0]
	check("echo: the OVERTIME poster, a little wrong each time", Dread.POSTERS.size() >= 4 and wrong)
	var mb := {}
	var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://config/lines.json"))
	for l: Dictionary in j.lines:
		if l.id == "breather_matchbook":
			mb = l
	check("echo: Malice's matchbook line, once, only after the prologue", mb.get("once", false) and mb.get("when", {}).get("flag", "") == "prologue_seen" and mb.who == "malice")
	var look_src := FileAccess.get_file_as_string("res://src/art/spike_look.gd")
	check("echo: run clocks stuck at 4:44, 4:47 when seated (source check)", look_src.contains("47.0 if level.seated else 44.0"))


## The dark-panel fix (panels 1, 5, 13): regressions that made panels murky or warm
func _lighting_tests() -> void:
	var ps := _panels()
	for i in [0, 4, 12]:
		var p: Dictionary = ps[i]
		var f: Array = p.get("focal", [])
		check("lighting: %s names its focal area and has its own ink settings" % p.id, f.size() == 4 and float(f[0]) + float(f[2]) <= 1.0 and float(f[1]) + float(f[3]) <= 1.0 and p.has("ink"))
	var st := OfficeSet.new()
	add_child(st)
	st.build()
	var warm := []
	for mi: MeshInstance3D in st.find_children("*", "MeshInstance3D", true, false):
		if mi.material_override is ShaderMaterial and mi.get_parent() == st:
			var rim: Variant = mi.get_instance_shader_parameter("rim")
			if rim == null or float(rim) > 0.0:
				warm.append(mi.name)
	check("lighting: no office prop carries the shader's warm rim (warm is for threats)", warm.is_empty(), "%d props" % warm.size())
	st.apply(PanelSequence.resolve(ps[12], true, false))
	var a13 := st.env.ambient_light_energy
	var k13 := st.lamp.light_energy
	st.apply({"set": {}})
	check("lighting: a panel's ambient and key light do not carry into the next panel", a13 > 0.5 and st.env.ambient_light_energy < 0.4 and st.lamp.light_energy < k13 and st.lamp.transform.is_equal_approx(st._lamp_default), "%.2f -> %.2f" % [a13, st.env.ambient_light_energy])
	st.queue_free()
	await get_tree().process_frame
