class_name ChunkBuilder
extends RefCounted
## Authoring helper for a run chunk. Local space: entry at z=0, exit at z=-length, x across the
## corridor (+-HALF_W), y up. `mirror` (+1/-1) flips x so six chunks play like twelve.
## Records `threats` (for the chaos check + Director) and `route` (what a bot / the validator walks).

const HALF_W := 6.0
const WALL_H := 8.0
const CEIL_Y := 7.0

var root: Node3D
var length := 48.0
var mirror := 1.0
var threats: Array[Dictionary] = []   # {z, kind, w}
var route: Array[Dictionary] = []     # {z, x, act}   (local z, already mirrored x)
var pits: Array[Vector2] = []         # [z_start, z_end] (z_start > z_end)
var enemies: Array[Node] = []
var variant := 0                ## M4: enemy/layout variant chosen by the Director
var id := ""
var quiet: Array = []            ## M4: [from_m, to_m] stretch reserved for dialogue (breathers)
var floors: Array[Vector2] = []  ## M4: [z0, z1] floor segments (validator)
var glyph: RuleGlyph            ## M3: the glyph chunk's glyph


func _init(parent: Node3D, len: float, mir: float) -> void:
	root = Node3D.new()
	parent.add_child(root)
	length = len
	mirror = mir


func mx(x: float) -> float:
	return x * mirror


## solid box with mirrored x. centre/size in chunk space.
## every solid box inside the corridor (not floor, walls or ceiling), chunk-local AABBs: events place things clear of them
var solids: Array[AABB] = []


func box(center: Vector3, size: Vector3, kind: String, wallrun := false, collide := true) -> Node3D:
	if collide:
		var bb := AABB(Vector3(mx(center.x), center.y, center.z) - size * 0.5, size)
		if bb.end.y > 0.05 and bb.position.y < CEIL_Y - 0.05 and absf(bb.get_center().x) < HALF_W - 0.01 and bb.size.x < HALF_W * 2.0 - 0.01:
			solids.append(bb)
	return LevelBuilder.box(root, Vector3(mx(center.x), center.y, center.z), size, kind, wallrun, Basis.IDENTITY, collide)


func floor_seg(z0: float, z1: float, kind := "carpet") -> void:
	floors.append(Vector2(z0, z1))
	box(Vector3(0, -0.5, (z0 + z1) * 0.5), Vector3(HALF_W * 2.0, 1.0, absf(z1 - z0)), kind)


func pit(z0: float, z1: float) -> void:
	pits.append(Vector2(z0, z1))
	box(Vector3(0, -7.6, (z0 + z1) * 0.5), Vector3(HALF_W * 2.0, 0.4, absf(z1 - z0)), "void", false, false)
	# bright rim on both edges so a gap reads from far away
	# (1 m deep, painted on the SOLID floor beside each edge, plus a lit face on the far edge: that face is
	# what you see from a distance, since the void itself is dark)
	box(Vector3(0, 0.03, z0 + 0.5), Vector3(HALF_W * 2.0, 0.06, 1.0), "hazard", false, false)
	box(Vector3(0, 0.03, z1 - 0.5), Vector3(HALF_W * 2.0, 0.06, 1.0), "hazard", false, false)
	box(Vector3(0, -0.5, z1 + 0.03), Vector3(HALF_W * 2.0, 1.0, 0.04), "light", false, false)


func walls(runs: Array = [], ceiling := true) -> void:
	## side walls for the whole chunk; `runs` = [[z0, z1], ...] stretches that are wall-runnable (violet)
	var cuts: Array[float] = [0.0]
	for r in runs:
		cuts.append(r[0])
		cuts.append(r[1])
	cuts.append(-length)
	var i := 0
	while i < cuts.size() - 1:
		var za := cuts[i]
		var zb := cuts[i + 1]
		var is_run := false
		for r in runs:
			if absf(za - r[0]) < 0.01 and absf(zb - r[1]) < 0.01:
				is_run = true
		for side in [-1.0, 1.0]:
			box(Vector3(side * (HALF_W + 0.5), WALL_H * 0.5 - 1.0, (za + zb) * 0.5), Vector3(1.0, WALL_H + 2.0, absf(zb - za)),
				"wallrun" if is_run else "wall", is_run)
		i += 1
	if ceiling:
		box(Vector3(0, CEIL_Y + 0.5, -length * 0.5), Vector3(HALF_W * 2.0 + 2.0, 1.0, length), "ceiling")


## (Lights are a FIXED rig owned by RunLevel: adding/removing lights at runtime forces shader recompiles = hitches.)
func lights(_color := Color(0.85, 1.0, 0.9)) -> void:
	var z := -8.0
	while z > -length + 4.0:
		box(Vector3(0, CEIL_Y - 0.05, z), Vector3(5.0, 0.1, 2.2), "light", false, false)
		z -= 16.0


func sign(text: String, pos: Vector3, yaw := 0.0, size := 0.02, color := Color(0.85, 0.95, 0.85)) -> void:
	LevelBuilder.sign3d(root, text, Vector3(mx(pos.x), pos.y, pos.z), yaw * mirror, size, color)


func threat(z: float, kind: String, weight := 1.0, span := 0.0) -> void:
	## span: metres the threat occupies running away from `z` (a pit, a wet lane): that stretch is not "empty"
	threats.append({"z": z, "kind": kind, "w": weight, "span": span})


func step(z: float, x: float, act: String, extra := {}) -> void:
	var d := {"z": z, "x": mx(x), "act": act}
	d.merge(extra)
	route.append(d)


# ---------------------------------------------------------------- threats

func bench(z: float, x0: float, x1: float, h := 0.95) -> void:
	## a low solid (jump/vault); warm orange so it reads as a threat
	var cx := (x0 + x1) * 0.5
	box(Vector3(cx, h * 0.5, z), Vector3(absf(x1 - x0), h, 1.4), "hazard")
	threat(z, "bench")


func shutter(z: float, high: bool, phase := 0.0) -> Shutter:
	var s := Shutter.new()
	s.high = high
	s.phase_offset = phase
	s.position = Vector3(0, 0, z)
	root.add_child(s)
	threat(z, "shutter_high" if high else "shutter_low", 1.5)
	return s


func wet(z0: float, z1: float, x0: float, x1: float) -> void:
	var w := WetFloor.new()
	w.size = Vector3(absf(x1 - x0), 3.0, absf(z1 - z0))
	w.position = Vector3(mx((x0 + x1) * 0.5), 0.0, (z0 + z1) * 0.5)
	root.add_child(w)
	UsherMirror.floor_sheen(root, mx((x0 + x1) * 0.5), z0, z1, absf(x1 - x0))
	# yellow "wet floor" signs at the entry
	box(Vector3(x0 + 0.3, 0.45, z0 - 0.6), Vector3(0.6, 0.9, 0.12), "trim", false, false)
	box(Vector3(x1 - 0.3, 0.45, z0 - 0.6), Vector3(0.6, 0.9, 0.12), "trim", false, false)


## Reflective props: a dark window on a side wall (side -1/+1 BEFORE mirroring)
func window(z: float, side: float) -> void:
	UsherMirror.window(root, z, side * mirror)


func queue_jumper(z: float, x: float, trigger := 20.0) -> QueueJumper:
	var e := QueueJumper.new()
	e.trigger_dist = trigger
	e.set_meta("local_pos", Vector3(mx(x), 0.1, z))
	enemies.append(e)
	threat(z, "queue_jumper", 2.0)
	return e


func crawler(z: float, x: float, trigger := 26.0) -> Crawler:
	var e := Crawler.new()
	e.trigger_dist = trigger
	e.set_meta("local_pos", Vector3(mx(x), CEIL_Y - 0.55, z))
	enemies.append(e)
	# the ceiling tile it hides in: a slightly darker square
	box(Vector3(x, CEIL_Y - 0.02, z), Vector3(1.6, 0.04, 1.6), "trim", false, false)
	threat(z, "crawler", 2.0)
	return e


func whistle(z: float, x: float, trigger := 24.0) -> WhistleBlower:
	var e := WhistleBlower.new()
	e.trigger_dist = trigger
	e.set_meta("local_pos", Vector3(mx(x), 0.3, z))
	enemies.append(e)
	threat(z, "whistle", 2.0)
	return e


func bell(z: float, x: float, y := 2.1) -> ParryBell:
	var b := ParryBell.new()
	b.position = Vector3(mx(x), y, z)
	root.add_child(b)
	threat(z, "bell", 0.5)
	return b


## variety-1: a doorway in the side wall (side -1/+1 before mirroring) whose beam sweeps across the corridor at z
func beam(z: float, side: float, period_k := 1.0, phase := 0.0) -> BeamPass:
	var b := BeamPass.new()
	b.z = z
	b.side = signf(mx(side))
	b.period_k = period_k
	b.phase = phase
	root.add_child(b)
	threat(z, "beam", 1.5)
	step(z, 0.0, "beam")
	beams.append(b)
	return b


var beams: Array[BeamPass] = []
var lanes: NumberLanes                ## variety-2: the fork's lanes
var lecterns: Array[FormLectern] = [] ## variety-3
var doors: DoorFork                   ## variety-4
var staff: StaffCorridor              ## variety-5
var ctx := {}                         ## variety: the Director's state for this chunk (rng, memory_number)


## variety-3: a lectern with a form, beside the lane (x before mirroring)
func lectern(z: float, x: float, form: String) -> FormLectern:
	var l := FormLectern.new()
	l.form = form
	l.position = Vector3(mx(x), 0.0, z)
	root.add_child(l)
	threat(z, "form", 0.5)
	step(z, x * 0.5, "form")
	lecterns.append(l)
	solids.append(AABB(l.position - Vector3(0.45, 0.0, 0.35), Vector3(0.9, 1.6, 0.7)))
	return l


func mattress(z: float, x0: float, x1: float) -> BounceMattress:
	var m := BounceMattress.new()
	m.size = Vector3(absf(x1 - x0), 0.5, 3.0)
	m.position = Vector3(mx((x0 + x1) * 0.5), 0.0, z)
	root.add_child(m)
	threat(z, "mattress", 0.5)
	return m
