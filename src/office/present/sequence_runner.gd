class_name SequenceRunner
extends Node
## H1: the SequenceRunner. A sequence is a short scripted moment (content/sequences/*.json) during which the player's body is
## locked: the revolving door turning, the Statement later. THE RULE: CONTROL ALWAYS COMES BACK. Every way a sequence can end
## goes through finish(), which is idempotent and releases the lock: it ran out, it hit its hard cap `max_secs` (required in
## content, at most MAX_SECS), something aborted it, the shift ended, or the node left the tree. The lock is a counter on
## Shift (`locks`), so two things holding it cannot release each other's.
##
## Steps (executed in order of `at`, seconds from the start):
##   {"at": 0.5, "do": "fade", "to": 1.0, "secs": 0.6}      fade the view to black (1) or back (0)
##   {"at": 1.0, "do": "effects", "effects": [...]}         run content effects through Shift (the one pipeline)
##   {"at": 1.2, "do": "teleport", "to": "marker name"}     put the body at a Marker3D of the level (by name)
##   {"at": 1.5, "do": "line", "text": "..."}               a line on the HUD (the PA; "plain": true for narration)
##   {"at": 2.0, "do": "sound", "id": "pr_chime", "db": -8}  a one-shot (SfxSynth id)
##   {"at": 2.4, "do": "look", "yaw": 90}                   turn the head (degrees)
## Pure plan logic (due steps, validation) is static so it is tested without a scene.

signal finished(id: String, reason: String)

const MAX_SECS := 30.0
const STEP_KINDS := ["fade", "effects", "teleport", "line", "sound", "look"]

var player: OfficePlayer
var hud: Node                                  ## shows `line` steps (optional)
var overlay: ColorRect                         ## the fade
var active_id := ""
var _def: Dictionary = {}
var _t := 0.0
var _done: Array = []
var _holding := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	set_process(false)
	Shift.shift_ended.connect(func() -> void: abort("shift_ended"))
	Shift.cue.connect(func(kind: String, args: Dictionary) -> void:
		if kind == "sequence":
			play(String(args.get("sequence", ""))))


func is_playing() -> bool:
	return active_id != ""


func play(id: String) -> bool:
	if active_id != "" or not Content.sequences.has(id):
		return false
	_def = Content.sequences[id]
	active_id = id
	_t = 0.0
	_done = []
	_hold(true)
	Shift.sequence_started(id, float(_def.max_secs))
	set_process(true)
	return true


func abort(reason := "aborted") -> void:
	finish(reason)


## Idempotent. The single exit of every sequence.
func finish(reason: String) -> void:
	_hold(false)                                     # first: control comes back whatever else goes wrong below
	if active_id == "":
		return
	var id := active_id
	active_id = ""
	set_process(false)
	if overlay and is_instance_valid(overlay):
		overlay.color.a = 0.0                          # never leave the screen black
	Shift.sequence_ended(id)
	finished.emit(id, reason)


func _exit_tree() -> void:
	finish("exit")


func _process(dt: float) -> void:
	if active_id == "":
		return
	_t += dt
	var steps: Array = _def.steps
	for i in steps.size():
		if not _done.has(i) and _t >= float(steps[i].at):
			_done.append(i)
			_run(steps[i])
	if _t >= float(_def.get("length", 0.0)) or _t >= float(_def.max_secs):
		finish("done" if _t < float(_def.max_secs) else "capped")


func _hold(on: bool) -> void:
	if on == _holding:
		return
	_holding = on
	Shift.locks = maxi(0, Shift.locks + (1 if on else -1))
	if player and is_instance_valid(player):
		player.set_locked(Shift.locks > 0)


func _run(s: Dictionary) -> void:
	match String(s["do"]):
		"fade":
			if overlay and is_instance_valid(overlay):
				create_tween().tween_property(overlay, "color:a", float(s.get("to", 1.0)), float(s.get("secs", 0.5)))
		"effects":
			Shift.apply_effects(s.get("effects", []), String(_def.get("id", "seq")))
		"teleport":
			var lvl := player.get_tree().current_scene if player else null
			var m: Node = lvl.find_child(String(s.to), true, false) if lvl else null
			if m is Node3D and player:
				player.teleport((m as Node3D).global_position, (m as Node3D).global_rotation_degrees.y, 0.0)
		"line":
			if hud and bool(s.get("plain", false)) and hud.has_method("speak"):
				hud.call("speak", String(s.text))           # H9: narration, not the PA
			elif hud and hud.has_method("say"):
				hud.call("say", String(s.text))
		"sound":
			Juice.play(String(s.id), float(s.get("db", -8.0)))
		"look":
			if player:
				player.teleport(player.global_position, float(s.yaw), 0.0)


# ------------------------------------------------------------------------------------------------------------ content

static func check_sequence(id: String, d: Dictionary, db: Node) -> PackedStringArray:
	var out := PackedStringArray()
	var w := "sequence %s" % id
	if not id.begins_with("seq."):
		out.append("%s: sequence ids start with 'seq.'" % w)
	var cap := float(d.get("max_secs", 0.0))
	if cap <= 0.0 or cap > MAX_SECS:
		out.append("%s: max_secs is required and at most %d (control must always come back)" % [w, int(MAX_SECS)])
	if float(d.get("length", 0.0)) <= 0.0:
		out.append("%s: needs a length in seconds" % w)
	elif float(d.get("length", 0.0)) > cap:
		out.append("%s: length is longer than max_secs" % w)
	var steps: Variant = d.get("steps", [])
	if not (steps is Array):
		out.append("%s: steps must be a list" % w)
		return out
	for s: Variant in steps:
		if not (s is Dictionary) or not (String((s as Dictionary).get("do", "")) in STEP_KINDS):
			out.append("%s: every step needs 'do' from %s" % [w, STEP_KINDS])
			continue
		if float(s.get("at", -1.0)) < 0.0 or float(s.at) > float(d.get("length", 0.0)):
			out.append("%s: step 'at' must be inside the length" % w)
		if s["do"] == "effects":
			for e: Variant in s.get("effects", []):
				out.append_array(Effects.check_shape(e, w))
				out.append_array(db._effect_refs(e, w))
				if e is Dictionary and e.get("type", "") == "sequence":
					out.append("%s: a sequence cannot start another sequence" % w)
	return out
