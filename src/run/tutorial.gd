class_name Tutorial
extends Node
## THE FIRST RUN (doc 06 6.5): about 90 s, authored and seeded. No pop-ups: the companions teach. A small gold floor hint
## appears only after you fail the same thing twice. The Usher appears late, and the run ENDS WITH A CATCH near 600 m,
## taught as "that's not death", followed by Fragment 1 and "Again?".
##   0:00 wake   0:08 low seats (jump)   0:18 tall shutter (slide)   0:30 wall-run   0:42 gap (double jump / dash)
##   0:52 first Queue Jumper, slowed (parry or shoot)   1:08 first Rule Glyph   1:20 the Usher's beam   ~600 m the catch

const SEQ := [["vault_row", 1.0], ["shutter_row", 1.0], ["wallrun_pit", 1.0], ["double_gap", 1.0], ["ambush_lane", 1.0], ["rewrite_hall", 1.0],
	["quiet_hall", 1.0], ["quiet_hall", -1.0], ["quiet_hall", 1.0], ["quiet_hall", -1.0], ["quiet_hall", 1.0]]
const BEATS := {"vault_row": "tut_jump", "shutter_row": "tut_slide", "wallrun_pit": "tut_wall", "double_gap": "tut_gap", "ambush_lane": "tut_parry", "rewrite_hall": "tut_glyph"}
const HINT := {"vault": "SPACE  JUMP", "slide": "C  SLIDE", "gap": "SPACE SPACE  or  F  DASH", "wallrun": "HOLD FORWARD ON THE VIOLET WALL"}
const USHER_AT := 470.0          ## metres: the beam appears behind you
const CATCH_AT := 600.0          ## metres: the scripted catch

var level: RunLevel
var active := false
var fails := {}                  ## skill -> count
var hints_shown := 0
var _seen := {}
var _usher_on := false


func begin() -> void:
	active = true
	fails.clear()
	hints_shown = 0
	_seen.clear()
	_usher_on = false
	level.usher.visible = false
	level.usher.set_process(false)          # no beam, no steps, no keys: he has not noticed you yet
	level.voice.queue.clear()
	level.voice.event("tut_wake")


func dist() -> float:
	return -level.player.global_position.z + level.origin_shift


func fail(skill: String) -> void:
	if not active or skill == "":
		return
	fails[skill] = int(fails.get(skill, 0)) + 1
	if fails[skill] == 2 and HINT.has(skill):
		_hint(skill)


## a small gold floor hint at the next place you need that skill
func _hint(skill: String) -> void:
	var acts := {"vault": "jump", "slide": "slide", "gap": "gap", "wallrun": "gap"}
	var pz := level.player.global_position.z
	for ch in level.chunks:
		for st in ch.builder.route:
			var wz: float = ch.z0 + st.z
			if wz < pz - 4.0 and st.act == acts[skill]:
				var l := Label3D.new()
				l.text = "^\n" + HINT[skill]
				l.font_size = 72
				l.pixel_size = 0.008
				l.modulate = Color(1.0, 0.85, 0.35)
				l.outline_size = 10
				l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
				(ch.node as Node3D).add_child(l)
				l.global_position = Vector3(-st.x if ch.get("flip", false) else st.x, 0.9, wz + 4.5)
				l.add_to_group("tutorial_hint")
				hints_shown += 1
				return


func _physics_process(_dt: float) -> void:
	if not active or level.seated:
		return
	var d := dist()
	var ch: String = level.current_chunk().get("id", "")
	if BEATS.has(ch) and not _seen.has(ch):
		_seen[ch] = true
		level.voice.queue.clear()
		level.voice.event(BEATS[ch])
		if ch == "ambush_lane":
			level.voice.event("tut_shoot")
	# the Gap is held until the Usher's beat, then closes so that he catches you near 600 m whatever you do
	var p := level.pursuer
	if d < USHER_AT:
		p.gap = maxf(p.gap, 8.0)
	else:
		if not _usher_on:
			_usher_on = true
			level.usher.visible = true
			level.usher.set_process(true)
			level.voice.queue.clear()
			level.voice.event("tut_usher")
		if d > USHER_AT + 50.0 and not _seen.has("usher2"):
			_seen["usher2"] = true
			level.voice.event("tut_usher2")
		p.gap = minf(p.gap, remap(d, USHER_AT, CATCH_AT, 6.0, 0.0))


## the first Queue Jumper is slowed: a long, dramatic tell
func soften(e: Node) -> void:
	if active and e is QueueJumper:
		e.tele_mult = 2.7                 # about 1.5 s
		e.speed_mult = 1.1


func finish() -> void:
	if not active:
		return
	active = false
	Progress.set_flag("tutorial_done", true)
	Progress.save()
	level.voice.queue.clear()               # the tutorial's own last word replaces the usual seated line
	level.voice.current = {}
	level.voice.event("tut_again")
