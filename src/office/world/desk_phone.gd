class_name DeskPhone
extends Interactable
## T3: the phone on your desk. When a call rings (CallService) it trills and its light blinks; E answers it (the
## answer_call action) and the HUD reader shows what the caller says, word for word, until you close it. A missed call
## goes to voicemail in Mail by itself. Routine work: never a horror cue.

var ring: AudioStreamPlayer3D
var lamp: MeshInstance3D
var _said := ""
var _t := 0.0


func _ready() -> void:
	super._ready()
	if Engine.is_editor_hint():
		return
	ring = AudioStreamPlayer3D.new()                 # the trill is synthesised on the first ring (not at load)
	ring.volume_db = -6.0
	ring.unit_size = 3.0
	add_child(ring)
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
		_said = Shift.calls.transcript(id)
		var w := OfficeWorld.of(self)
		if w:
			w.notice_read.emit(self)                  # the HUD reader: the caller's words until E / Esc


func reader_text() -> String:
	return "CALL · YOUR DESK PHONE\n\n" + _said + "\n\n(A note of this call is in Mail.)"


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
