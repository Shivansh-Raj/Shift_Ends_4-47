class_name NumberLanes
extends Node3D
## NOW SERVING LANES (doc 19 2.2): "Please remember your number."
## A three-lane fork. The board above the fork calls a number; each lane's entrance shows one, huge and lit (cool colours,
## different from each other: warm is for threats). The CALLED lane is clear (Gap +gap_right when you leave it); the other
## two are a QUEUE: benches to vault and a Gap cost. Never deadly: a wrong lane just costs time.
##   memory   the board only says PLEASE REMEMBER YOUR NUMBER: the number was on a PA board in a breather before
##   yours    one lane shows 0447, YOUR number: the Usher's lane, a seat at its end. Gap gap_yours, and a secret fragment
## TWO digits, huge: four were too small to read at 33 m (1.5 s at 22 m/s) in a 4 m lane (measured, tests/readability).
## Digits come from a set with no 2, 5, 6 or 9, so a number still reads correctly upside down (after a glyph).
## Your lane reads 47 in gold (your ticket, fragment 005) with 0447 small beneath it.
## Built in the chunk's local frame (both gravity states). The lane x's are chunk-local (already mirrored by ChunkBuilder).

const DIGITS := ["0", "3", "4", "7", "8"]          ## no 1: its single stroke is too thin to read at 33 m (measured)
const COLORS := [Color(0.92, 0.94, 0.96), Color(0.55, 0.85, 1.0), Color(0.6, 1.0, 0.7)]

static var cfg := {}

var lanes_x: Array[float] = []        ## chunk-local x of each lane's centre
var numbers: Array[String] = []
var called := 0                       ## index of the called lane
var yours := -1                       ## index of the 0447 lane, or -1
var memory := false
var fork_z := -15.0
var exit_z := -40.0
var board_z := -11.0
var taken := -1                       ## (tests) which lane you left by
var level: RunLevel
var _chimed := false
var _done := false


static func load_cfg() -> Dictionary:
	if cfg.is_empty():
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://config/mechanics.json"))
		cfg = (j as Dictionary).lanes if j is Dictionary else {}
	return cfg


const DIGITS_N := 2
const YOURS := "47"

## a number from the unambiguous digits (seeded), no leading zero
static func make_number(rng: RandomNumberGenerator) -> String:
	var t := ""
	for i in DIGITS_N:
		t += DIGITS[rng.randi() % DIGITS.size()] if i > 0 else DIGITS[1 + rng.randi() % (DIGITS.size() - 1)]
	return t


## no digit a reader could take for another upside down
static func unambiguous(n: String) -> bool:
	for ch in n:
		if not DIGITS.has(ch):
			return false
	return true


func _ready() -> void:
	load_cfg()
	add_to_group("number_lanes")
	var gold := Color(1.0, 0.93, 0.7)
	# the board above the fork: lit, facing you from the chunk's start
	# THE GANTRY: one black signage wall over the lane entrances (y 1.95 up to the ceiling, no collision). Every number sits
	# on black, whatever is behind it: that, not glow, is what makes them read at range (tests/readability)
	var gantry := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(12.0, 5.05, 0.1)
	gantry.mesh = bm
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = Color(0.012, 0.012, 0.016)
	gantry.material_override = dark
	gantry.name = "Gantry"
	add_child(gantry)
	gantry.position = Vector3(0, 4.47, fork_z + 0.2)
	board_z = fork_z + 0.2
	var head := _label("PLEASE REMEMBER\nYOUR NUMBER" if memory else "NOW SERVING", Vector3(0, 5.3 if memory else 6.65, board_z + 0.1), 0.013 if memory else 0.0075, gold, 64)
	head.name = "Board"
	if not memory:
		var num := _label(numbers[called], Vector3(0, 5.3, board_z + 0.1), 0.036, gold, 72)
		num.name = "Called"
	# each lane's number over its entrance, as big as the lane allows
	for i in lanes_x.size():
		var l := _label(numbers[i], Vector3(lanes_x[i], 3.1, fork_z + 0.3), 0.036, COLORS[i % COLORS.size()], 72)
		l.name = "Lane%d" % i
		if i == yours:
			l.modulate = Color(gold.r * 2.2, gold.g * 2.2, gold.b * 2.2)
			var full := _label("0447", Vector3(lanes_x[i], 2.25, fork_z + 0.3), 0.008, gold, 64)
			full.name = "YourFull"
	if yours >= 0:
		# the Usher's lane: at its end, a chair waits, lit from above
		var chair := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.7, 0.9, 0.7)
		chair.mesh = cm
		var cmat := StandardMaterial3D.new()
		cmat.albedo_color = Color(0.3, 0.3, 0.32)
		chair.material_override = cmat
		add_child(chair)
		chair.position = Vector3(lanes_x[yours], 0.45, exit_z + 2.0)
		var spot := SpotLight3D.new()
		spot.light_color = gold
		spot.light_energy = 4.0
		spot.spot_angle = 18.0
		spot.spot_range = 8.0
		add_child(spot)
		spot.position = Vector3(lanes_x[yours], 4.5, exit_z + 2.0)
		spot.rotation.x = -PI * 0.5


func _label(t: String, pos: Vector3, px: float, col: Color, fs: int) -> Label3D:
	var l := Label3D.new()
	l.font = FormLectern.bold_font()
	l.text = t
	l.pixel_size = px
	l.font_size = fs
	l.modulate = Color(col.r * 2.2, col.g * 2.2, col.b * 2.2)      # lit lettering (HDR): bright strokes against the hall
	l.outline_size = 14
	l.render_priority = 1                                 # the fill always over its own outline
	l.outline_render_priority = 0
	l.outline_modulate = Color(0.02, 0.02, 0.03)
	l.shaded = false
	add_child(l)
	l.position = pos
	return l


func _level() -> RunLevel:
	if level == null:
		level = get_tree().get_first_node_in_group("run_level") as RunLevel
	return level


func lane_of(local_x: float) -> int:
	var best := 0
	for i in lanes_x.size():
		if absf(local_x - lanes_x[i]) < absf(local_x - lanes_x[best]):
			best = i
	return best


func _physics_process(_dt: float) -> void:
	var lv := _level()
	if lv == null or lv.player == null or lv.seated or _done or not (get_parent() is Node3D):
		return
	var local := (get_parent() as Node3D).to_local(lv.player.global_position)
	var ahead := local.z - fork_z
	if not _chimed and ahead > 0.0 and ahead < float(cfg.tell_m):
		_chimed = true
		Juice.play("pr_chime", -6.0)
		if memory:
			lv.voice.event("lanes_memory")
		elif yours >= 0:
			lv.voice.event("lanes_yours")
		else:
			lv.voice.event("lanes_call", {"number": " ".join(numbers[called].split(""))})
	if local.z < exit_z:
		_done = true
		taken = lane_of(local.x)
		if taken == yours:
			lv.pursuer.change(float(cfg.gap_yours), "your_lane")
			Progress.set_flag("took_your_lane")
			lv.voice.event("lanes_took_yours")
		elif taken == called:
			lv.pursuer.change(float(cfg.gap_right), "lane_right")
			lv.voice.event("lanes_right")
		else:
			lv.pursuer.change(float(cfg.gap_queue), "lane_queue")
			lv.voice.event("lanes_wrong")
		Progress.set_flag("seen_lanes")
		lv.telemetry.juice("lane_" + ("yours" if taken == yours else ("right" if taken == called else "queue")))



## the memory twist's PA board, in a breather: YOUR NUMBER, read aloud as you pass (doc 19 2.2)
class PA extends Node3D:
	var number := "0000"
	var _said := false

	func _ready() -> void:
		var l := Label3D.new()
		l.text = "YOUR NUMBER IS\n%s\nPLEASE REMEMBER IT" % number
		l.pixel_size = 0.012
		l.font_size = 64
		l.modulate = Color(1.0, 0.93, 0.7)
		l.outline_size = 10
		l.outline_modulate = Color(0.02, 0.02, 0.03)
		l.shaded = false
		add_child(l)
		l.position = Vector3(0, 4.6, -26.0)
		add_to_group("number_pa")

	func _physics_process(_dt: float) -> void:
		if _said:
			return
		var lv := get_tree().get_first_node_in_group("run_level") as RunLevel
		if lv == null or lv.player == null or not (get_parent() is Node3D):
			return
		var local := (get_parent() as Node3D).to_local(lv.player.global_position)
		if local.z < -6.0 and local.z > -26.0:
			_said = true
			Juice.play("pr_chime", -10.0)
			lv.voice.event("lanes_remember", {"number": " ".join(number.split(""))})
