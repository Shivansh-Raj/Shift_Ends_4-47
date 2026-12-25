class_name DeskPhone
extends Interactable
## T3: the phone on your desk. When a call rings (CallService) it trills and its light blinks; E answers it (the
## answer_call action) and the HUD reader shows what the caller says, word for word, until you close it. A missed call
## goes to voicemail in Mail by itself. Routine work: never a horror cue.

var ring: AudioStreamPlayer3D
var lamp: MeshInstance3D
var _said := ""
var _call := ""
var _hold: AudioStreamPlayer3D
signal reader_changed                              ## H5: the held line connected (the reader shows the new words)
var _t := 0.0


func _ready() -> void:
	super._ready()
	if Engine.is_editor_hint():
		return
	ring = AudioStreamPlayer3D.new()                 # the trill is synthesised on the first ring (not at load)
	ring.volume_db = -6.0
	ring.unit_size = 3.0
	add_child(ring)
	Shift.cue.connect(_on_cue)
	lamp = MeshInstance3D.new()                       # the line light on the handset base
	var bm := BoxMesh.new()
	bm.size = Vector3(0.018, 0.008, 0.018)
	lamp.mesh = bm
	lamp.position = Vector3(0.05, 0.05, 0.04)
	add_child(lamp)
	_lamp(false)


func aim_size() -> Vector3:
	return Vector3(0.26, 0.14, 0.24)


func ringing() -> bool:
	return Shift.active and Shift.calls != null and Shift.calls.ringing() != ""


func prompt(_ctx: Dictionary) -> Dictionary:
	if ringing():
		return {"primary": "Answer the phone", "info": String((Content.calls.get(Shift.calls.ringing(), {}) as Dictionary).get("from", ""))}
	return {"info": "Desk phone. Missed calls go to voicemail (in Mail)."}


func primary(ctx: Dictionary) -> void:
	if not ringing():
		return
	var id := Shift.calls.ringing()
	var p: OfficePlayer = ctx.get("player", null)
	if p:
		p.hands.reach(global_position, "press")
	if bool(Shift.perform({"verb": "answer_call", "args": {}}).allowed):
		_call = id
		var d: Dictionary = Content.calls.get(id, {})
		if d.has("hold_secs"):                          # H5 (Hold Music): on hold; the engine connects the line later
			_said = "%s\n\n“%s”\n\nON HOLD · Your call is important to us." % [String(d.from), "”\n“".join(d.get("lines", []))]
			_hold_player().play()
		else:
			_said = Shift.calls.transcript(id)
		var w := OfficeWorld.of(self)
		if w:
			w.notice_read.emit(self)                  # the HUD reader: the caller's words until E / Esc


func reader_text() -> String:
	var quiet := bool((Content.calls.get(_call, {}) as Dictionary).get("quiet", false))
	return "CALL · YOUR DESK PHONE\n\n" + _said + ("" if quiet else "\n\n(A note of this call is in Mail.)")


func _hold_player() -> AudioStreamPlayer3D:
	if _hold == null:
		_hold = AudioStreamPlayer3D.new()
		_hold.stream = SfxSynth.get_sfx("pr_hold_loop")
		_hold.volume_db = -8.0
		_hold.unit_size = 2.0
		add_child(_hold)
	return _hold


## H5: the engine says the held line connected: the hold music stops; the room on the other end; the reader updates.
func _on_cue(kind: String, args: Dictionary) -> void:
	if kind != "phone" or String(args.get("call", "")) != _call or String(args.get("state", "")) != "connected":
		return
	if _hold:
		_hold.stop()
	var d: Dictionary = Content.calls.get(_call, {})
	_said = "%s\n\n%s" % [String(d.from), "\n".join((d.get("connected_lines", []) as Array).map(func(l: String) -> String: return l))]
	Juice.play("pr_breath", -10.0, 0.95)
	reader_changed.emit()


func _process(dt: float) -> void:
	if Engine.is_editor_hint() or ring == null:
		return
	var on := ringing()
	if on and not ring.playing:
		if ring.stream == null:
			ring.stream = SfxSynth.get_sfx("pr_phone_loop")
		ring.play()
	elif not on and ring.playing:
		ring.stop()
	_t += dt
	_lamp(on and fmod(_t, 0.8) < 0.4)


func _lamp(on: bool) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.95, 0.35, 0.2) if on else Color(0.2, 0.1, 0.08)
	m.emission_enabled = on
	m.emission = Color(1.0, 0.35, 0.2)
	m.emission_energy_multiplier = 2.0
	lamp.material_override = m
