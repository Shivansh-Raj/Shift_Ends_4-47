class_name OfficeHands
extends Node3D
## The employee's first-person hands (design_refinement 5.6, the Phase 5 animation brief): two FpRig arms (the runner's
## procedural rig: springy wrists, per-finger curls) driven by targets, never by baked clips.
##
## A hand TARGET is {pos, dir, up, wrist, pose}: where the wrist is, which way the forearm points (fingers continue it),
## which way the back of the hand faces, the wrist bend and the finger pose. Targets are in CAMERA space (standing: the
## hands move with the view) or WORLD space (seated: a finger on a real key, the palm on the real mouse); world targets are
## converted to camera space every frame, so the hands stay on the desk however the head turns.
## Springs carry the hands between targets (weight, a little overlap); nothing snaps.
##
## STANCES (picked every frame from the player): lowered (empty hands, out of view) · carry (the stack low in the left hand)
## · inspect (one sheet raised) · phone (the phone raised in the left hand) · desk (hands resting on the desk) · work
## (focused: left on the keyboard, right on the mouse).
## ONE-SHOT TRACKS on top (a hand at a time): reach (press / push / grab / place at a world point), drink, rub_eyes,
## forehead. RULE (animation brief section 8): the GAME ACTION HAS ALREADY HAPPENED when a track starts. Tracks only show
## it; routine ones last 0.15-0.35 s, gestures at most 1.2 s, and any input cancels a gesture.
## EXHAUSTION: lower resting hands, slower springs and a faint sway late in the night; `tremor` (0..1, composure from
## Phase 9; never above the noise that would make aiming unreliable) adds a fine shake.

const SHOULDER_R := Vector3(0.20, -0.32, 0.10)
const SHOULDER_L := Vector3(-0.20, -0.32, 0.10)
const LOWERED_R := {"pos": Vector3(0.24, -0.72, -0.30), "dir": Vector3(0.05, 0.5, -1), "up": Vector3(0, 1, 0.3), "wrist": Vector3.ZERO, "pose": "relax"}
const LOWERED_L := {"pos": Vector3(-0.24, -0.72, -0.30), "dir": Vector3(-0.05, 0.5, -1), "up": Vector3(0, 1, 0.3), "wrist": Vector3.ZERO, "pose": "relax"}
const CARRY_L := {"pos": Vector3(-0.06, -0.29, -0.43), "dir": Vector3(0.55, 0.35, -1), "up": Vector3(0.15, 0.55, 1), "wrist": Vector3(-8, 0, 0), "pose": "pinch"}
const CARRY_R := {"pos": Vector3(0.20, -0.40, -0.42), "dir": Vector3(-0.35, 0.5, -1), "up": Vector3(0, 1, 0.4), "wrist": Vector3.ZERO, "pose": "relax"}
const INSPECT_L := {"pos": Vector3(-0.04, -0.13, -0.33), "dir": Vector3(0.45, 0.8, -0.6), "up": Vector3(0.1, 0.1, 1), "wrist": Vector3(-10, 0, 0), "pose": "pinch"}
const PHONE_L := {"pos": Vector3(-0.10, -0.21, -0.27), "dir": Vector3(0.35, 0.9, -0.3), "up": Vector3(0.05, 0.2, 1), "wrist": Vector3(-10, 0, 0), "pose": "cup"}
const GESTURE_T := {"rub_eyes": 1.15, "forehead": 1.1}
const TAP_T := 0.11                    ## a key or click: the finger goes down and comes back

var player: OfficePlayer
var R: FpRig
var L: FpRig
var tremor := 0.0                     ## 0..1 (composure, Phase 9)
var paper: Node3D                     ## the carried stack, in the left hand
var phone_model: Node3D               ## the phone (set by OfficePhone), in the left hand while raised
var phone_up := false
var inspecting := false
var desk: Node                        ## the DeskStation while seated (keyboard and mouse anchors), or null
var _sp := {}                         ## "Rp", "Rd", "Ru", "Rw" / "L..." springs
var _track := {}                      ## hand -> {kind, t, dur, point, pose, back}
var _taps := {"R": [0.0, 0.0, 0.0, 0.0, 0.0], "L": [0.0, 0.0, 0.0, 0.0, 0.0]}
var _noise := FastNoiseLite.new()
var _clock := 0.0
var _paper_label: Label3D
var _stance := "lowered"
var _snap := true                      ## the next frame places the hands at their targets (no fly-in): start, teleport, load


class _Spring:
	var x := Vector3.ZERO
	var v := Vector3.ZERO
	func step(to: Vector3, dt: float, k: float, d: float) -> Vector3:
		dt = minf(dt, 0.033)
		v += ((to - x) * k - v * d) * dt
		x += v * dt
		return x


func _ready() -> void:
	R = FpRig.make("R")
	L = FpRig.make("L")
	add_child(R)
	add_child(L)
	for rig: FpRig in [R, L]:
		rig.set_param("viewmodel", 0.0)        # true world scale: seated hands must land on the real keyboard
		rig.pose = "relax"
	for h in ["R", "L"]:
		for k in ["p", "d", "u", "w"]:
			_sp[h + k] = _Spring.new()
		var low: Dictionary = LOWERED_R if h == "R" else LOWERED_L
		_sp[h + "p"].x = low.pos
		_sp[h + "d"].x = (low.dir as Vector3).normalized()
		_sp[h + "u"].x = (low.up as Vector3).normalized()
		(R if h == "R" else L).position = low.pos          # never at the camera's origin, even before the first frame
	_noise.frequency = 3.0
	_build_paper()
	player.carry.changed.connect(_refresh_paper)
	_refresh_paper()


# ------------------------------------------------------------------ the carried stack

func _build_paper() -> void:
	paper = Node3D.new()
	paper.name = "Paper"
	L.hold.add_child(paper)
	paper.position = Vector3(0.0, 0.06, -0.05)
	paper.rotation_degrees = Vector3(0, 0, -90)
	var sheet := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.21, 0.006, 0.297)
	sheet.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.94, 0.92, 0.86)
	m.roughness = 1.0
	sheet.material_override = m
	sheet.name = "Stack"
	paper.add_child(sheet)
	_paper_label = Label3D.new()
	_paper_label.pixel_size = 0.0009
	_paper_label.modulate = Color(0.1, 0.1, 0.12)
	_paper_label.outline_size = 0
	_paper_label.rotation_degrees = Vector3(-90, 0, 0)
	_paper_label.position = Vector3(0, 0.0045, 0.02)
	paper.add_child(_paper_label)


func _refresh_paper() -> void:
	var c := player.carry
	paper.visible = c.holding() and not phone_up
	if not c.holding():
		inspecting = false
		return
	var s := c.stack
	(paper.get_node("Stack") as MeshInstance3D).mesh.size.y = 0.0018 * clampf(float(c.copies()), 2.0, 20.0)
	_paper_label.position.y = 0.0009 * clampf(float(c.copies()), 2.0, 20.0) + 0.0015
	_paper_label.text = "%s v%s\n%d copies%s" % [s.get("title", "?"), s.get("version", "?"), c.copies(),
		("\n" + String(s.job_ref)) if String(s.get("job_ref", "")) != "" else ""]


# ------------------------------------------------------------------ API (presentation only: actions already happened)

## A hand goes to a world point and back. kind: press | push | grab | place. Returns the track's duration.
func reach(point: Vector3, kind := "press", hand := "") -> float:
	var h := hand if hand != "" else ("R" if not player.carry.holding() or kind != "place" else "L")
	var dur := {"press": 0.24, "push": 0.32, "grab": 0.3, "place": 0.3}.get(kind, 0.28) as float
	dur *= 1.0 + 0.15 * OfficeCameraRig.fatigue()                   # a little slower late at night, never blocking
	var pose := {"press": "point", "push": "open", "grab": "claw", "place": "pinch"}.get(kind, "point") as String
	_track[h] = {"kind": kind, "t": 0.0, "dur": dur, "point": point, "pose": pose}
	return dur


## Seated or carrying: a gesture with both hands (or one). Ignored while working or holding the phone.
func gesture(name: String) -> bool:
	if not GESTURE_T.has(name) or player.focused or phone_up or _track.has("R") or _track.has("L"):
		return false
	_track["R"] = {"kind": name, "t": 0.0, "dur": GESTURE_T[name]}
	if name == "rub_eyes":
		_track["L"] = {"kind": name, "t": 0.0, "dur": GESTURE_T[name]}
	return true


func cancel_gestures() -> void:
	for h in ["R", "L"]:
		if _track.has(h) and GESTURE_T.has(String(_track[h].kind)):
			_track.erase(h)


## Drinking: the right hand takes the cup (a world point), lifts it, tilts, puts it back. `cup` is reparented to the hand
## for the middle of it and returned. Returns the duration.
func drink(cup: Node3D) -> float:
	_track["R"] = {"kind": "drink", "t": 0.0, "dur": 1.45, "point": cup.global_position, "pose": "cup", "cup": cup,
		"cup_parent": cup.get_parent(), "cup_xform": cup.transform}
	return 1.45


## A key press while typing (focused): the finger that would press it taps; the hand drifts toward the key's column.
func key_tap(col: float) -> void:
	var h := "L" if col < 0.5 else "R"
	var fingers := [3, 2, 1, 0] if h == "L" else [0, 1, 2, 3]
	var span := col * 2.0 if h == "L" else (col - 0.5) * 2.0
	var f: int = fingers[clampi(int(span * 4.0), 0, 3)]
	_taps[h][f] = TAP_T
	if desk:
		desk.call("press_key", col)


## A mouse click: the right index finger.
func click() -> void:
	_taps["R"][0] = TAP_T


## Place the hands at their resting targets on the next frame, without the springs (after an instant move).
func snap() -> void:
	_snap = true


func is_busy() -> bool:
	return _track.has("R") or _track.has("L")


func stance() -> String:
	return _stance


# ------------------------------------------------------------------ per frame

func _pick_stance() -> String:
	if player.seat != null:
		return "work" if player.focused else "desk"
	if phone_up:
		return "phone"
	if player.carry.holding():
		return "inspect" if inspecting else "carry"
	return "lowered"


func _world(t: Dictionary) -> Dictionary:
	## world-space target -> camera space (pos, dir, up)
	var inv := get_parent_node_3d().global_transform.affine_inverse()
	return {"pos": inv * (t.pos as Vector3), "dir": inv.basis * (t.dir as Vector3), "up": inv.basis * (t.up as Vector3),
		"wrist": t.wrist, "pose": t.pose}


func _base(h: String) -> Dictionary:
	match _stance:
		"carry":
			return CARRY_L if h == "L" else CARRY_R
		"inspect":
			return INSPECT_L if h == "L" else CARRY_R
		"phone":
			return PHONE_L if h == "L" else LOWERED_R
		"desk", "work":
			if desk:
				return _world(desk.call("hand_anchor", h, _stance == "work"))
	return LOWERED_R if h == "R" else LOWERED_L


func _process(dt: float) -> void:
	if player == null:
		return
	_clock += dt
	var prev := _stance
	_stance = _pick_stance()
	paper.visible = player.carry.holding() and not phone_up
	if prev != _stance and _stance in ["desk", "work"]:
		desk = player.seat.get_meta("desk") if player.seat and player.seat.has_meta("desk") else null
	var f := OfficeCameraRig.fatigue()
	if _any_input() :
		cancel_gestures()
	for h in ["R", "L"]:
		var rig: FpRig = R if h == "R" else L
		var t := _base(h)
		var pos: Vector3 = t.pos
		var dir: Vector3 = (t.dir as Vector3).normalized()
		var up: Vector3 = (t.up as Vector3).normalized()
		var wrist: Vector3 = t.wrist
		var pose: String = t.pose
		if _track.has(h):
			var o := _apply_track(h, dt, pos, dir, up, pose)
			pos = o.pos
			dir = o.dir
			up = o.up
			pose = o.pose
		# exhaustion: resting hands sit a little lower, and sway faintly late at night
		if _stance in ["carry", "lowered", "phone", "inspect"]:
			pos.y -= 0.015 * f
		var sway := Vector3(_noise.get_noise_2d(_clock * 0.4, 7.0 if h == "R" else 21.0), _noise.get_noise_2d(_clock * 0.4, 40.0 if h == "R" else 60.0), 0.0) * 0.006 * f
		var shake := Vector3(_noise.get_noise_2d(_clock * 9.0, 3.0), _noise.get_noise_2d(_clock * 9.0, 5.0), 0.0) * 0.0025 * clampf(tremor, 0.0, 1.0)
		if _snap:
			for k in ["p", "d", "u", "w"]:
				(_sp[h + k] as _Spring).v = Vector3.ZERO
			(_sp[h + "p"] as _Spring).x = pos
			(_sp[h + "d"] as _Spring).x = dir
			(_sp[h + "u"] as _Spring).x = up
			(_sp[h + "w"] as _Spring).x = wrist
		var stiff := 1.0 - 0.25 * f
		var p: Vector3 = (_sp[h + "p"] as _Spring).step(pos + sway + shake, dt, 260.0 * stiff, 26.0)
		var d: Vector3 = (_sp[h + "d"] as _Spring).step(dir, dt, 220.0 * stiff, 24.0)
		var u: Vector3 = (_sp[h + "u"] as _Spring).step(up, dt, 220.0 * stiff, 24.0)
		var w: Vector3 = (_sp[h + "w"] as _Spring).step(wrist, dt, 180.0, 20.0)
		rig.position = p
		if d.length() > 0.01 and absf(d.normalized().dot(u.normalized())) < 0.98:
			rig.basis = Basis.looking_at(d.normalized(), u.normalized())
		rig.wrist = w
		rig.pose = pose
		for i in 5:
			_taps[h][i] = maxf(0.0, float(_taps[h][i]) - dt)
			rig.extra[i] = 38.0 * sin(PI * (1.0 - float(_taps[h][i]) / TAP_T)) if float(_taps[h][i]) > 0.0 else 0.0
		rig.visible = p.y > -0.6 or _stance != "lowered" or _track.has(h)
		rig.tick(dt)
	_snap = false


## A one-shot track blended over the base target: out (0..0.45), hold, back (0.55..1). Returns the blended target.
func _apply_track(h: String, dt: float, pos: Vector3, dir: Vector3, up: Vector3, pose: String) -> Dictionary:
	var tr: Dictionary = _track[h]
	tr.t = float(tr.t) + dt
	var u := clampf(float(tr.t) / float(tr.dur), 0.0, 1.0)
	var out := {"pos": pos, "dir": dir, "up": up, "pose": pose}
	var inv := get_parent_node_3d().global_transform.affine_inverse()
	match String(tr.kind):
		"press", "push", "grab", "place":
			var at: Vector3 = inv * (tr.point as Vector3)
			var shoulder := SHOULDER_R if h == "R" else SHOULDER_L
			var k := smoothstep(0.0, 0.45, u) * (1.0 - smoothstep(0.55, 1.0, u))
			var wrist_at := at - (at - shoulder).normalized() * 0.09         # the wrist stops short: the fingers touch
			out.pos = pos.lerp(wrist_at, k)
			out.dir = dir.lerp((at - shoulder).normalized(), k)
			out.up = up.lerp(Vector3(0, 1, 0.2), k)
			if u > 0.25 and u < 0.7:
				out.pose = String(tr.pose)
			if String(tr.kind) == "grab" and u > 0.42:
				out.pose = "fist"
		"drink":
			var cup_at: Vector3 = inv * (tr.point as Vector3)
			var mouth := Vector3(0.03, -0.09, -0.13)
			var a := smoothstep(0.0, 0.22, u)              # to the cup
			var b := smoothstep(0.22, 0.45, u)             # lift to the mouth
			var c := smoothstep(0.7, 0.9, u)               # back down
			var e := smoothstep(0.9, 1.0, u)               # let go
			var p1 := pos.lerp(cup_at - Vector3(0.06, 0.02, -0.02), a)
			var p2 := p1.lerp(mouth, b)
			out.pos = p2.lerp(cup_at - Vector3(0.06, 0.02, -0.02), c).lerp(pos, e)
			out.dir = dir.lerp(Vector3(-0.4, 0.3, -1).normalized(), a - e)
			out.up = up.lerp(Vector3(0, 1, 0.5).normalized(), a - e)
			out.pose = "cup" if a > 0.9 and e < 0.5 else pose
			_carry_cup(tr, a > 0.95 and c < 0.99)
			if player.camera_rig:
				player.camera_rig.sip = clampf(b - c, 0.0, 1.0)
		"rub_eyes":
			var k2 := smoothstep(0.0, 0.3, u) * (1.0 - smoothstep(0.75, 1.0, u))
			var side := 1.0 if h == "R" else -1.0
			var eye := Vector3(0.06 * side + sin(float(tr.t) * 14.0) * 0.006 * k2, -0.17, -0.2)
			out.pos = pos.lerp(eye, k2)
			out.dir = dir.lerp(Vector3(-0.25 * side, 1.0, -0.15).normalized(), k2)
			out.up = up.lerp(Vector3(0, 0.2, 1).normalized(), k2)
			if player.camera_rig and h == "R":
				player.camera_rig.sip = -0.6 * k2           # the head bows into the hands
			out.pose = "relax" if k2 > 0.5 else pose
		"forehead":
			var k3 := smoothstep(0.0, 0.3, u) * (1.0 - smoothstep(0.72, 1.0, u))
			out.pos = pos.lerp(Vector3(0.02, 0.06, -0.12), k3)
			out.dir = dir.lerp(Vector3(-0.6, 0.6, -0.4).normalized(), k3)
			out.up = up.lerp(Vector3(0, 0, 1), k3)
			out.pose = "open" if k3 > 0.5 else pose
	if float(tr.t) >= float(tr.dur):
		_track.erase(h)
		if String(tr.kind) == "rub_eyes" and player.camera_rig:
			player.camera_rig.sip = 0.0
		if String(tr.kind) == "drink":
			_carry_cup(tr, false)
			if player.camera_rig:
				player.camera_rig.sip = 0.0
	return out


func _carry_cup(tr: Dictionary, in_hand: bool) -> void:
	var cup: Node3D = tr.cup
	if not is_instance_valid(cup):
		return
	if in_hand and cup.get_parent() != R.hold:
		cup.reparent(R.hold, true)
		cup.position = Vector3(0.0, 0.02, -0.06)
		cup.rotation = Vector3.ZERO
	elif not in_hand and cup.get_parent() == R.hold:
		cup.reparent(tr.cup_parent, false)
		cup.transform = tr.cup_xform


func _any_input() -> bool:
	return InputRouter.axis("move_left", "move_right") != 0.0 or InputRouter.axis("move_back", "move_forward") != 0.0 \
		or InputRouter.held("interact") or InputRouter.held("jump") or InputRouter.held("phone")
