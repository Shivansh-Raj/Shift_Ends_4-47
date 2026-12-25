class_name CoatPile
extends Node3D
## H5 encounter, the Coat Pile (Kitchenette, once, from 01:30). A heap of coats on the chair in the corner: furniture, you
## would think, the twentieth time you pass it. Make a coffee with your back to it; when the brew clicks, the heap SITS UP:
## a colleague asleep under the coats, eyes open: "Is it five already?" They lie back down. Leave the room and come back:
## the chair is empty, and your coat is on it (not on your chair any more).
## State: flags enc.coat_pile (it happened) and enc.coat_gone (you left the room after it): Shift sets both.

var sleeper: Attendee
var coats: Array[Node3D] = []
var your_coat: Node3D
var _rest := {}
var _awake := false


func _ready() -> void:
	sleeper = Attendee.new()
	sleeper.who = "tired"
	sleeper.name = "Sleeper"
	add_child(sleeper)
	sleeper.p = (sleeper.p as Dictionary).duplicate()
	_sleep_pose()
	# the heap: rumpled coats over the head, the back and the lap (fabric shapes; the arms and face are under them)
	var cols := [Color(0.16, 0.18, 0.24), Color(0.30, 0.22, 0.16), Color(0.34, 0.34, 0.33), Color(0.20, 0.16, 0.14)]
	var heap := [                                    # [size, centre, rotation]: soft ellipsoids, a heap of cloth
		[Vector3(0.78, 0.52, 0.72), Vector3(0.0, 0.80, 0.12), Vector3(0.15, 0.1, 0.05)],
		[Vector3(0.62, 0.48, 0.60), Vector3(0.03, 1.00, 0.24), Vector3(-0.2, 0.4, 0.15)],
		[Vector3(0.74, 0.32, 0.62), Vector3(0.0, 0.60, 0.36), Vector3(0.1, 0.2, -0.06)],
		[Vector3(0.52, 0.36, 0.48), Vector3(-0.06, 1.16, 0.02), Vector3(0.2, -0.35, -0.12)],
		[Vector3(0.16, 0.46, 0.14), Vector3(0.26, 0.46, 0.46), Vector3(0.3, 0.0, 0.1)],
		[Vector3(0.86, 0.56, 0.34), Vector3(0.0, 0.52, 0.52), Vector3(0.25, 0.0, 0.0)],    # the front drape, over the hands
	]
	for i in heap.size():
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.5
		sm.height = 1.0
		mi.mesh = sm
		var m := StandardMaterial3D.new()
		m.albedo_color = cols[i % cols.size()]
		m.roughness = 0.95
		mi.material_override = m
		add_child(mi)
		mi.position = heap[i][1]
		mi.rotation = heap[i][2]
		mi.scale = heap[i][0]
		coats.append(mi)
		_rest[mi] = mi.transform
	your_coat = OfficeProps.put(self, "Coat", Vector3(0, 0, 0), 0.0)
	your_coat.visible = false
	Shift.cue.connect(_on_cue)
	Shift.state_changed.connect(func(_p: String) -> void: _sync())
	Shift.state_restored.connect(_sync)
	Shift.shift_started.connect(_sync)
	_sync()


## The hands are under the coats while it sleeps (hidden), out when it sits up.
func _hands(shown: bool) -> void:
	if sleeper.skel == null:
		return
	for b in ["hand.L", "hand.R"]:
		var i := sleeper.skel.find_bone(b)
		if i >= 0:
			sleeper.skel.set_bone_pose_scale(i, Vector3.ONE if shown else Vector3.ONE * 0.01)


func _sleep_pose() -> void:
	_hands.call_deferred(false)
	sleeper.p.slump = 0.75                       # folded forward under the coats: a heap, not a person
	sleeper.p.lower = 0.9
	sleeper.p.watch = 0.0
	sleeper.p.writes = false
	sleeper.p.blink = [0.0, 0.0]
	sleeper.p.lid = 1.0
	sleeper.override_target = Vector3.INF


func _sync() -> void:
	var gone := Shift.active and bool(Shift.ws.flag("enc.coat_gone"))
	sleeper.visible = not gone
	for c in coats:
		c.visible = not gone
	your_coat.visible = gone


## The brew clicked (Shift: make_coffee, the encounter's moment): it sits up, speaks, lies back down.
func _on_cue(kind: String, args: Dictionary) -> void:
	if kind != "encounter" or String(args.get("id", "")) != "coat_pile" or _awake:
		return
	_awake = true
	var cam := get_viewport().get_camera_3d()
	var t := create_tween().set_parallel(true)
	var k := 0
	for c in coats:                                  # the coats slide off its shoulders, to the floor and the lap
		k += 1
		t.tween_property(c, "position", Vector3(c.position.x + (0.35 if k % 2 == 0 else -0.35), maxf(0.12, c.position.y - 0.6), c.position.z + 0.25), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(c, "rotation", c.rotation + Vector3(0.6, 0.0, 0.4 * (1 if k % 2 == 0 else -1)), 0.35)
	Juice.play("pr_fold", -6.0, 0.8)
	sleeper.p.slump = 0.0
	sleeper.p.lower = 0.0
	sleeper.p.lid = 0.05
	_hands(true)
	sleeper.p.speed = 9.0                            # fast: it sits up at once
	if cam:
		sleeper.override_target = cam.global_position
		sleeper.override_speed = 9.0
	await get_tree().create_timer(0.7).timeout
	var hud := get_tree().root.find_child("OfficeHud", true, false)
	if hud and hud.has_method("speak"):
		hud.call("speak", "“Is it five already?”")
	await get_tree().create_timer(2.6).timeout
	_sleep_pose()                                    # and lies back down
	sleeper.p.speed = 0.8
	var back := create_tween().set_parallel(true)
	for c in coats:
		back.tween_property(c, "transform", _rest[c], 1.2).set_trans(Tween.TRANS_SINE)
	_awake = false


func awake() -> bool:
	return _awake
