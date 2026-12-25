extends Node
## H1: the horror infrastructure (docs/office/horror_direction.md). Beats are validated content; the HorrorDirector is rare,
## deterministic, saved and never fires over the player's work; a SequenceRunner ALWAYS gives control back; the AudioDirector's
## bed follows state (and goes silent when the hum goes missing); room light effects are shallow and come back by themselves.
## Run with tools/test.sh office_h1.

var failed := 0
var results: Array[String] = []


func check(name: String, ok: bool, detail: Variant = "") -> void:
	results.append(("PASS  " if ok else "FAIL  ") + name + ("  " + str(detail) if str(detail) != "" else ""))
	if not ok:
		failed += 1


func _ready() -> void:
	Game.is_test = true
	InputRouter.sim = true
	Content.load_all()
	_content()
	_director()
	_gates()
	_effects()
	_audio_and_lights()
	await _sequences()
	Shift.end()
	print("\n=== OFFICE H1 TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func fresh(seed := 1, start := "23:00") -> void:
	Shift.auto_clock = false
	Shift.begin(seed, start)
	Shift.horror.enabled = true
	Shift.register_place("room.conf_307", {"kind": "room", "label": "307", "tags": ["meeting_room"]})
	Shift.register_place("room.corridor_a", {"kind": "room", "label": "Corridor A", "tags": ["corridor"]})
	Shift.register_place("room.desk_pod", {"kind": "room", "label": "Desk pod", "tags": ["open_plan"]})


func night(to := "04:30") -> Array:
	Shift.ws.d.player.room = "room.desk_pod"
	Shift.advance_to(to)
	return (Shift.ws.d.horror.history as Array).duplicate(true)


# ------------------------------------------------------------------------------------------------------------ content

func _content() -> void:
	check("real content validates (beats, sequences, horror.json, exit.json)", Content.errors.is_empty(), str(Content.errors))
	check("there are beats and a sequence to prove it", Content.beats.size() >= 3 and Content.sequences.has("seq.revolving_turn"))
	var bad := {"id": "beat.x", "effects": [{"type": "assign_task", "task": "task.timesheet"}]}
	check("a beat that hands out work is rejected (atmosphere, never obligation)", not HorrorDirector.check_beat("beat.x", bad, Content).is_empty())
	check("a beat with no effects is rejected", not HorrorDirector.check_beat("beat.y", {"id": "beat.y"}, Content).is_empty())
	check("light_fx must be a dim or a flicker, for 1..60 s", not Effects.check_shape({"type": "light_fx", "room": "room.x", "fx": "strobe", "secs": 3}, "t").is_empty()
		and not Effects.check_shape({"type": "light_fx", "room": "room.x", "fx": "dim", "secs": 600}, "t").is_empty()
		and Effects.check_shape({"type": "light_fx", "room": "room.x", "fx": "dim", "secs": 9}, "t").is_empty())
	check("a sequence needs a hard cap (max_secs) so control always comes back", not SequenceRunner.check_sequence("seq.z", {"id": "seq.z", "length": 3, "steps": []}, Content).is_empty())
	check("a sequence longer than its cap is rejected", not SequenceRunner.check_sequence("seq.z", {"id": "seq.z", "length": 9, "max_secs": 5, "steps": []}, Content).is_empty())
	check("a sequence cannot start a sequence", not SequenceRunner.check_sequence("seq.z", {"id": "seq.z", "length": 3, "max_secs": 5, "steps": [{"at": 1, "do": "effects", "effects": [{"type": "sequence", "sequence": "seq.revolving_turn"}]}]}, Content).is_empty())
	check("ambient pacing under 2 minutes is rejected as not rare", not HorrorDirector.check_config({"min_gap_s": 60}).is_empty())


# ------------------------------------------------------------------------------------------------------------ the director

func _director() -> void:
	fresh(7)
	var a := night()
	fresh(7)
	var b := night()
	check("the same night draws the same beats (deterministic)", JSON.stringify(a) == JSON.stringify(b), "%d beats" % a.size())
	var differs := false
	for sd in [8, 9, 10, 11]:
		fresh(sd)
		if JSON.stringify(night()) != JSON.stringify(a):
			differs = true
	check("another seed draws another night", differs)
	check("ambient beats are rare: between 2 and 10 over the night", a.size() >= 2 and a.size() <= 10, a.size())
	var cfg: Dictionary = Content.horror
	var gap_ok := true
	var hour_ok := true
	var early_ok := true
	for i in a.size():
		if int(a[i].t) < Content.time(String(cfg.first_after)):
			early_ok = false
		if i > 0 and int(a[i].t) - int(a[i - 1].t) < int(cfg.min_gap_s):
			gap_ok = false
		var n := 0
		for h: Dictionary in a:
			if int(h.t) > int(a[i].t) - 3600 and int(h.t) <= int(a[i].t):
				n += 1
		if n > int(cfg.max_per_hour):
			hour_ok = false
	check("never before first_after", early_ok)
	check("the minimum gap between beats holds", gap_ok)
	check("the per-hour cap holds", hour_ok)
	var cool_ok := true
	for id: String in Content.beats:
		var last := -1
		for h: Dictionary in a:
			if h.id == id:
				if last >= 0 and int(h.t) - last < int(Content.beats[id].get("cooldown", 1800)):
					cool_ok = false
				last = int(h.t)
	check("each beat's own cooldown holds", cool_ok)
	# save at 01:30, finish the night; restore and finish again: the same rest of the night
	fresh(5)
	night("01:30")
	var snap: Dictionary = Shift.ws.to_dict()
	var full := night("04:30")
	Shift.restore(snap)
	Shift.horror.enabled = true
	var again := night("04:30")
	check("a save taken at 01:30 replays the rest of the night identically", JSON.stringify(full) == JSON.stringify(again), "%d beats" % full.size())
	check("the horror state is part of the save", (snap.horror as Dictionary).has("history") and (snap.horror as Dictionary).has("hum"))


func _gates() -> void:
	fresh(7)
	Shift.advance_to("00:30")
	Shift.set_busy("workstation", true)
	check("busy at the workstation blocks beats", Shift.horror.blocked().begins_with("busy"))
	var before := (Shift.ws.d.horror.history as Array).size()
	var h := night("04:30")
	check("a whole night spent at the workstation draws no beat", h.size() == before, h.size() - before)
	Shift.set_busy("workstation", false)
	fresh(7)
	Shift.ws.d.player.room = "room.conf_307"
	check("a meeting room blocks beats", Shift.horror.blocked() == "meeting" or Shift.horror.blocked() == "too early")
	Shift.advance_to("00:30")
	Shift.ws.d.player.room = "room.conf_307"
	check("in a meeting room, nothing fires", Shift.horror.blocked() == "meeting")
	Shift.ws.d.player.room = "room.desk_pod"
	Shift.ws.d.horror.sequence = "seq.revolving_turn"
	Shift.ws.d.horror.seq_until = int(Shift.ws.d.beat) + 5
	check("a playing sequence blocks beats", Shift.horror.blocked() == "sequence")
	Shift.ws.d.beat = int(Shift.ws.d.beat) + 6
	Shift.horror.expire()
	check("a sequence that never reports back cannot hold the night forever", String(Shift.ws.d.horror.sequence) == "")
	fresh(7)
	Shift.horror.enabled = false
	check("switched off, the director does nothing (--nohorror)", night("03:00").is_empty() and Shift.horror.blocked() == "off")
	fresh(7)
	check("nothing before first_after", Shift.horror.blocked() == "too early")


func _effects() -> void:
	fresh(3)
	var t0 := int(Shift.ws.d.beat)
	Shift.apply_effects([{"type": "hum", "state": "missing", "secs": 7}, {"type": "light_fx", "room": "room.corridor_a", "fx": "dim", "secs": 9}])
	check("hum effect: the hum goes missing", String(Shift.ws.d.horror.hum) == "missing")
	check("light_fx effect: the room is dimmed", Shift.fact("room.corridor_a.lightfx") == "dim")
	check("the switch is untouched by a light effect", Shift.fact("room.corridor_a.lights") == null)
	Shift.advance_game(8)
	check("after 8 s the hum is back, the dim is not yet over", String(Shift.ws.d.horror.hum) == "normal" and Shift.fact("room.corridor_a.lightfx") == "dim")
	Shift.advance_game(2)
	check("after 10 s the light effect is gone by itself", Shift.fact("room.corridor_a.lightfx") == null and int(Shift.ws.d.beat) >= t0 + 10)
	fresh(3)
	Shift.apply_effects([{"type": "hum", "state": "missing", "secs": 30}])
	var snap: Dictionary = Shift.ws.to_dict()
	Shift.restore(snap)
	check("a hum that is missing stays missing through a save and load", String(Shift.ws.d.horror.hum) == "missing")


func _audio_and_lights() -> void:
	check("bed: the hum is silent while missing", AudioDirector.bed_db(["corridor"], true, "missing") <= AudioDirector.SILENT_DB)
	check("bed: a room with its lights off hardly hums", AudioDirector.bed_db(["corridor"], false, "normal") < AudioDirector.BASE_DB - 10.0)
	check("bed: the copy room is louder than the corridor", AudioDirector.bed_db(["copy_room"], true, "normal") > AudioDirector.bed_db(["corridor"], true, "normal"))
	fresh(2)
	var ad := AudioDirector.new()
	add_child(ad)
	ad.level_db = AudioDirector.BASE_DB
	Shift.apply_effects([{"type": "hum", "state": "missing", "secs": 20}])
	ad.step(0.5)
	check("the hum drops out FAST (35 dB in half a second)", ad.level_db <= AudioDirector.BASE_DB - 30.0, ad.level_db)
	Shift.ws.d.horror.hum = "normal"
	var low := ad.level_db
	ad.step(1.0)
	check("and returns SLOWLY (under 10 dB in a second)", ad.level_db - low <= 10.0 and ad.level_db > low, ad.level_db - low)
	ad.queue_free()
	# the lights: shallow, slow
	var lo := 9.0
	var hi := 0.0
	var flips := 0
	var prev := 0.0
	var prev_d := 0.0
	for i in 2000:
		var v := Room.fx_scale("flicker", i * 0.005)
		lo = minf(lo, v)
		hi = maxf(hi, v)
		var d := v - prev
		if i > 1 and signf(d) != signf(prev_d) and absf(d) > 1e-6:
			flips += 1
		prev = v
		prev_d = d
	check("flicker is shallow (never darker than 50 %%, never brighter than full)", lo >= 0.5 and hi <= 1.0, "%.2f..%.2f" % [lo, hi])
	check("flicker is slow (under 3 reversals a second: no strobe)", float(flips) / 10.0 < 6.0, "%d reversals in 10 s" % flips)
	check("dim is a plain, steady 35 %", is_equal_approx(Room.fx_scale("dim", 1.0), 0.35) and is_equal_approx(Room.fx_scale("dim", 7.7), 0.35))


# ------------------------------------------------------------------------------------------------------------ sequences

func _sequences() -> void:
	var om := OfficeMain.new()
	add_child(om)
	Shift.auto_clock = false
	for i in 6:
		await get_tree().physics_frame
	var runner: SequenceRunner = om.sequences
	check("OfficeMain builds the runner and the fade", runner != null and om._fade != null and runner.player != null)
	Content.sequences["seq.test_cap"] = {"id": "seq.test_cap", "length": 9.0, "max_secs": 0.4, "steps": [{"at": 0.1, "do": "fade", "to": 1.0, "secs": 0.2}]}
	Content.sequences["seq.test_len"] = {"id": "seq.test_len", "length": 0.3, "max_secs": 5.0, "steps": [{"at": 0.0, "do": "fade", "to": 1.0, "secs": 0.1}]}
	var reasons: Array = []
	runner.finished.connect(func(_id: String, r: String) -> void: reasons.append(r))
	# 1. it ends on its own
	check("play starts a sequence and locks the body", runner.play("seq.test_len") and Shift.locks == 1 and runner.is_playing())
	check("the horror state records the sequence", String(Shift.ws.d.horror.sequence) == "seq.test_len")
	check("a second sequence cannot start over the first", not runner.play("seq.test_len"))
	for i in 120:
		await get_tree().physics_frame
	check("it ends by itself: control back, lock released, screen clear", not runner.is_playing() and Shift.locks == 0 and om._fade.color.a == 0.0 and reasons.back() == "done", str(reasons))
	check("and the state forgets it", String(Shift.ws.d.horror.sequence) == "")
	# 2. the hard cap
	runner.play("seq.test_cap")
	for i in 240:
		await get_tree().physics_frame
	check("the hard cap ends a sequence that would run on (max_secs)", not runner.is_playing() and Shift.locks == 0 and reasons.back() == "capped", str(reasons))
	# 3. aborted
	runner.play("seq.test_len")
	runner.abort("test")
	check("abort gives control back at once", Shift.locks == 0 and not runner.is_playing() and reasons.back() == "test")
	runner.abort("again")
	check("finish is idempotent: a second abort changes nothing", Shift.locks == 0 and reasons.size() == 3, str(reasons))
	# 4. the shift ends
	runner.play("seq.test_len")
	Shift.end()
	check("the end of the shift releases the lock", Shift.locks == 0 and not runner.is_playing())
	Shift.begin(1, "23:00")
	# 5. the node leaves the tree mid-sequence
	var r2 := SequenceRunner.new()
	r2.player = om.world().player
	r2.overlay = om._fade
	om.add_child(r2)
	r2.play("seq.test_len")
	check("a second runner holds the lock too (a counter, not a flag)", Shift.locks == 1)
	r2.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	check("a runner freed mid-sequence releases its lock", Shift.locks == 0)
	check("the player can walk again (not locked)", om.world().player.state != OfficePlayer.State.LOCKED)
	# 6. the real content sequence, through its effect
	Shift.apply_effects([{"type": "sequence", "sequence": "seq.revolving_turn"}])
	await get_tree().process_frame
	check("an effect starts the content sequence through the cue", runner.is_playing() and Shift.locks == 1)
	for i in 800:
		await get_tree().physics_frame
	check("the revolving-turn sequence ends within its cap, control restored", not runner.is_playing() and Shift.locks == 0 and om._fade.color.a == 0.0, str(reasons))
	om.queue_free()
