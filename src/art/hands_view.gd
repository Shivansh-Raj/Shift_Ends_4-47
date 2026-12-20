class_name HandsView
extends Viewmodel
## Modelled first-person hands: APPEAL (letter-opener sword, right) and FINAL NOTICE (revolver, left).
## Same API as the placeholder Viewmodel, so combat code does not know the difference.
##   clips   : key poses below. The combat code passes the real windup/active/recover times, so a contact pose lands
##             exactly on the damage frame. Offsets are added to the stance.
##   stances : idle / run / sprint-tuck / slide / dash / wall-run / air, reached through damped springs (weight, overlap).
##   extras  : landing thump, look lag, recoil, finishers, power gestures, shoving the Usher's glove away.
## A pose is [p wrist position (m, camera space), a forearm angles (pitch, yaw, roll), w wrist (flex, deviation, twist)].

const VM_FOV := 68.0
const BASE_R := [Vector3(0.285, -0.235, -0.47), Vector3(20, 8, -88), Vector3(0, 34, 0)]
const BASE_L := [Vector3(-0.265, -0.225, -0.45), Vector3(4, -5, 82), Vector3(0, -6, 0)]

const CLIPS := {
	# t is in units: 0..1 windup, 1..2 active, 2..3 recover
	"swing1": [["R", 1.0, [Vector3(0.10, 0.10, 0.04), Vector3(10, -26, 6), Vector3(0, -34, 0)], "out"], ["R", 1.45, [Vector3(-0.10, 0.10, -0.10), Vector3(0, 14, 44), Vector3(0, 22, 0)], "in"], ["R", 2.0, [Vector3(-0.30, 0.01, -0.06), Vector3(-6, 38, 62), Vector3(0, 40, 0)], "line"], ["R", 2.3, [Vector3(-0.34, -0.04, 0.0), Vector3(-10, 44, 64), Vector3(0, 34, 0)], "out"]],
	"swing2": [["R", 1.0, [Vector3(-0.28, 0.06, 0.0), Vector3(4, 36, 84), Vector3(0, -20, 0)], "out"], ["R", 1.45, [Vector3(-0.10, 0.10, -0.12), Vector3(4, 10, 104), Vector3(0, 10, 0)], "in"], ["R", 2.0, [Vector3(0.10, 0.07, -0.08), Vector3(4, -18, 112), Vector3(0, 38, 0)], "line"], ["R", 2.3, [Vector3(0.14, 0.04, -0.02), Vector3(2, -26, 112), Vector3(0, 32, 0)], "out"]],
	"swing3": [["R", 1.0, [Vector3(-0.03, 0.16, 0.04), Vector3(22, 4, -4), Vector3(0, -46, 0)], "out"], ["R", 1.5, [Vector3(-0.09, 0.10, -0.16), Vector3(2, 8, 0), Vector3(0, 26, 0)], "in"], ["R", 2.0, [Vector3(-0.12, -0.04, -0.18), Vector3(-18, 10, 4), Vector3(0, 52, 0)], "line"], ["R", 2.3, [Vector3(-0.13, -0.07, -0.14), Vector3(-22, 10, 4), Vector3(0, 48, 0)], "out"]],
	"heavy": [["R", 1.0, [Vector3(0.06, -0.10, 0.04), Vector3(-20, -6, 10), Vector3(0, 60, 0)], "out"], ["R", 1.5, [Vector3(-0.06, 0.03, -0.16), Vector3(4, 8, 0), Vector3(0, 34, 0)], "in"], ["R", 2.0, [Vector3(-0.10, 0.17, -0.12), Vector3(26, 8, -6), Vector3(0, -12, 0)], "line"], ["R", 2.3, [Vector3(-0.11, 0.20, -0.08), Vector3(30, 8, -6), Vector3(0, -20, 0)], "out"],
		["L", 1.0, [Vector3(-0.04, -0.04, 0.04), Vector3(-6, 0, 0), Vector3.ZERO], "out"], ["L", 2.0, [Vector3(-0.05, -0.08, 0.06), Vector3(-10, -6, 0), Vector3.ZERO], "out"]],
	"parry": [["R", 0.35, [Vector3(-0.20, 0.15, -0.08), Vector3(0, 34, 60), Vector3(0, -22, 0)], "out"], ["R", 1.0, [Vector3(-0.20, 0.155, -0.075), Vector3(0, 35, 61), Vector3(0, -22, 0)], "line"],
		["L", 0.35, [Vector3(0.05, 0.05, 0.02), Vector3(8, -20, -10), Vector3.ZERO], "out"], ["L", 1.0, [Vector3(0.05, 0.05, 0.02), Vector3(8, -20, -10), Vector3.ZERO], "line"]],
	"parry_hit": [["R", 0.25, [Vector3(-0.10, 0.24, 0.06), Vector3(24, 10, 40), Vector3(0, -50, 0)], "out"], ["R", 0.55, [Vector3(0.05, 0.14, -0.06), Vector3(14, -14, 0), Vector3(0, 34, 0)], "in"], ["L", 0.2, [Vector3(-0.07, -0.05, 0.07), Vector3(12, -8, 0), Vector3.ZERO], "out"]],
	# finishers: the kill is already done; these are the follow-through, about 0.3 s, never blocking the next action
	"fin_flick": [["R", 0.25, [Vector3(-0.30, -0.06, -0.10), Vector3(-14, 52, 80), Vector3(0, 70, 40)], "out"], ["R", 0.55, [Vector3(0.12, -0.04, -0.06), Vector3(-8, -34, 20), Vector3(0, 80, -60)], "in"]],
	"fin_slide": [["R", 0.3, [Vector3(0.10, -0.10, 0.10), Vector3(-20, -40, 60), Vector3(0, 60, 0)], "out"], ["R", 0.6, [Vector3(-0.02, 0.10, -0.04), Vector3(26, 0, 0), Vector3(0, -30, 120)], "in"]],
	"fin_air": [["R", 0.3, [Vector3(-0.10, -0.30, -0.18), Vector3(-58, 10, 10), Vector3(0, 76, 0)], "out"], ["R", 0.6, [Vector3(0.04, 0.16, 0.02), Vector3(36, -6, -10), Vector3(0, -34, 0)], "in"]],
	"fire": [["L", 0.10, [Vector3(0.02, 0.075, 0.12), Vector3(34, -2, 0), Vector3(0, -24, 0)], "out"], ["L", 0.34, [Vector3(0.01, 0.03, 0.06), Vector3(14, 0, 0), Vector3(0, -8, 0)], "out"], ["R", 0.12, [Vector3(0.03, -0.02, 0.04), Vector3(-4, -5, 0), Vector3.ZERO], "out"]],
	"fire2": [["L", 0.10, [Vector3(-0.03, 0.065, 0.13), Vector3(30, -9, 12), Vector3(0, -24, 0)], "out"], ["L", 0.34, [Vector3(-0.01, 0.02, 0.06), Vector3(12, -4, 6), Vector3(0, -8, 0)], "out"], ["R", 0.12, [Vector3(0.03, -0.02, 0.04), Vector3(-4, -5, 0), Vector3.ZERO], "out"]],
	"twirl": [["L", 0.3, [Vector3(0.05, 0.08, 0.02), Vector3(16, 8, -20), Vector3(0, -20, 0)], "out"], ["L", 0.75, [Vector3(0.03, 0.04, 0.0), Vector3(8, 4, -8), Vector3(0, 8, 0)], "in"]],
	"freeze": [["L", 0.22, [Vector3(0.10, 0.15, -0.14), Vector3(52, 10, -78), Vector3(-52, 0, 0)], "out"], ["L", 0.62, [Vector3(0.10, 0.16, -0.17), Vector3(50, 10, -78), Vector3(-58, 0, 0)], "line"]],
	"ignite": [["L", 0.20, [Vector3(0.11, 0.13, -0.06), Vector3(40, 14, -24), Vector3(10, 0, 0)], "out"], ["L", 0.34, [Vector3(0.12, 0.18, -0.10), Vector3(54, 12, -30), Vector3(-26, 0, 0)], "in"], ["L", 0.60, [Vector3(0.12, 0.17, -0.10), Vector3(52, 12, -30), Vector3(-20, 0, 0)], "line"]],
	"shove": [["L", 0.16, [Vector3(0.02, -0.02, 0.10), Vector3(10, 10, -50), Vector3(20, 0, 0)], "out"], ["L", 0.34, [Vector3(0.22, 0.02, -0.16), Vector3(6, -14, -80), Vector3(-62, 0, 0)], "in"], ["L", 0.62, [Vector3(0.23, 0.03, -0.18), Vector3(6, -16, -80), Vector3(-58, 0, 0)], "line"], ["R", 0.3, [Vector3(0.05, -0.04, 0.08), Vector3(0, -14, 0), Vector3.ZERO], "out"]],
	"flinch": [["R", 0.12, [Vector3(0.05, -0.06, 0.12), Vector3(-10, -18, 12), Vector3(18, 0, 0)], "out"], ["L", 0.12, [Vector3(-0.05, 0.05, 0.13), Vector3(24, 14, -14), Vector3(20, 0, 0)], "out"], ["R", 0.4, [Vector3(0.02, -0.03, 0.05), Vector3(-4, -8, 4), Vector3.ZERO], "out"], ["L", 0.4, [Vector3(-0.02, 0.01, 0.05), Vector3(8, 4, -4), Vector3.ZERO], "out"]],
}

const STANCE := {                      # offsets for [R, L]
	"idle": [[Vector3.ZERO, Vector3.ZERO, Vector3.ZERO], [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]],
	"run": [[Vector3(0.015, -0.012, 0.02), Vector3(2, -4, 4), Vector3(0, 8, 0)], [Vector3(-0.01, -0.01, 0.015), Vector3(4, 3, 0), Vector3.ZERO]],
	"sprint": [[Vector3(0.05, -0.055, 0.05), Vector3(-14, -12, 22), Vector3(0, 34, 0)], [Vector3(-0.02, -0.045, 0.05), Vector3(22, 16, -14), Vector3(0, -10, 0)]],
	"slide": [[Vector3(0.09, -0.035, 0.07), Vector3(-10, -34, 46), Vector3(0, 52, 0)], [Vector3(0.05, 0.02, 0.0), Vector3(16, -12, -26), Vector3.ZERO]],
	"dash": [[Vector3(0.10, -0.08, 0.20), Vector3(-26, -26, 20), Vector3(0, 40, 0)], [Vector3(-0.08, -0.07, 0.18), Vector3(-16, 18, -10), Vector3.ZERO]],
	"air": [[Vector3(0.03, 0.035, -0.01), Vector3(10, -8, -8), Vector3(0, -10, 0)], [Vector3(-0.04, 0.045, 0.01), Vector3(14, 6, 10), Vector3.ZERO]],
	"fall": [[Vector3(0.05, 0.075, 0.02), Vector3(20, -14, -14), Vector3(0, -18, 0)], [Vector3(-0.06, 0.085, 0.03), Vector3(24, 10, 14), Vector3.ZERO]],
	"wall_l": [[Vector3(-0.02, 0.02, 0.0), Vector3(6, 4, -10), Vector3(0, 6, 0)], [Vector3(-0.15, 0.10, -0.02), Vector3(34, 26, 40), Vector3(-30, 0, 0)]],     # wall on the left: that hand brushes it
	"wall_r": [[Vector3(0.12, 0.08, 0.02), Vector3(18, -24, 26), Vector3(0, 46, 0)], [Vector3(0.03, 0.02, 0.0), Vector3(6, -4, -8), Vector3.ZERO]],
}


class _Spring:
	var x := Vector3.ZERO
	var v := Vector3.ZERO
	func step(to: Vector3, dt: float, k: float, d: float) -> Vector3:
		dt = minf(dt, 0.033)
		v += ((to - x) * k - v * d) * dt
		x += v * dt
		return x


var R: FpRig
var L: FpRig
var sword: MeshInstance3D
var gun: Node3D
var hammer: MeshInstance3D
var cyl: MeshInstance3D
var clip_name := ""
var frozen_view := 0.0               ## contact freeze: the hands alone hold still for 1-2 frames
var stance := "idle"
var land := 0.0
var _st := {}                        ## stance springs: key -> _Spring
var _track := {"R": [], "L": []}     ## [[time, pose, ease]...] real seconds
var _tt := {"R": 0.0, "L": 0.0}
var _out := {"R": [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO], "L": [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]}
var _trail_on := 0.0
var _trail: MeshInstance3D
var _trail_mesh := ImmediateMesh.new()
var _trail_pts: Array = []
var _gest := 0.0                     ## >0: left hand is doing a gesture, the gun is tucked away
var _gest_pose := "open"
var _frost := 0.0
var _burnt := 0.0
var _spin := 0.0
var _shots := 0
var _idle_gun := 0.0
var _trig := 0.0
var _ink := 0.0


func _build() -> void:
	R = FpRig.make("R")
	L = FpRig.make("L")
	add_child(R)
	add_child(L)
	sword = R.mount("Appeal")
	sword.rotation_degrees.y = 48.0          # turned so you see the flat of the blade, not its edge
	gun = Node3D.new()
	L.hold.add_child(gun)
	L.mount("Notice", gun)
	cyl = L.mount("Cylinder", gun)
	cyl.position = Vector3(0, 0.0665, -0.047) * 1.12
	hammer = L.mount("Hammer", gun)
	hammer.position = Vector3(0, 0.083, 0.018) * 1.12
	L.pose = "gun"
	_muzzle = Node3D.new()
	_muzzle.position = Vector3(0, 0.0835, -0.275) * 1.12
	gun.add_child(_muzzle)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.vertex_color_use_as_albedo = true
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	fm.no_depth_test = true
	_trail = MeshInstance3D.new()
	_trail.mesh = _trail_mesh
	_trail.material_override = fm
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail.extra_cull_margin = 10.0
	add_child(_trail)
	for k in ["Rp", "Ra", "Rw", "Lp", "La", "Lw"]:
		_st[k] = _Spring.new()
	if player:
		player.landed.connect(func(v: float) -> void: land = clampf(v / 22.0, 0.15, 1.0))
		player.damaged.connect(func(_a: float) -> void: _play("flinch", 0.5))


# ------------------------------------------------------------------ API used by combat

func _play(name: String, total: float, phases: Array = []) -> void:
	## phases [windup, active, recover] map the 0..3 units to seconds; otherwise times are fractions of `total`
	clip_name = name
	var touched := {}
	for k: Array in CLIPS[name]:
		if not touched.has(k[0]):
			touched[k[0]] = true
			_track[k[0]] = [[0.0, _out[k[0]].duplicate(), "line"]]        # start from wherever the hand is now: no pops
			_tt[k[0]] = 0.0
		var t: float = k[1] * total
		if not phases.is_empty():
			var u: float = k[1]
			t = phases[0] * minf(u, 1.0) + phases[1] * clampf(u - 1.0, 0.0, 1.0) + phases[2] * maxf(u - 2.0, 0.0)
		_track[k[0]].append([maxf(t, 0.001), k[2], k[3]])
	for h: String in touched:
		var end: float = total if phases.is_empty() else phases[0] + phases[1] + phases[2]
		_track[h].append([maxf(end, _track[h][-1][0] + 0.08), [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO], "smooth"])


func play_melee(index: int, windup: float, active: float, recover: float) -> void:
	_play("swing%d" % (index % 3 + 1), 0.0, [windup, active, recover])
	_trail_on = windup + active + 0.03
	_glow = 0.0


func play_heavy(windup: float, active: float, recover: float) -> void:
	_play("heavy", 0.0, [windup, active, recover])
	_trail_on = windup + active + 0.03


func play_parry(window: float, recover: float) -> void:
	_play("parry", window)
	for h in ["R", "L"]:
		_track[h][-1][0] = window + recover
	_glow = 1.0


func parry_success() -> void:
	_glow = 1.6
	_play("parry_hit", 0.42)
	frozen_view = 0.05


func play_shot() -> void:
	_shots += 1
	_play("fire" if _shots % 2 == 0 else "fire2", 0.30)
	_cyl_target += TAU / 6.0
	_flash_t = 0.05
	_trig = 0.12
	_idle_gun = 0.0


## freeze: palm out, frost crawls up the glove | ignite: a snap of the fingers
func play_power(kind: String) -> void:
	_play(kind, 0.50)
	_gest = 0.40
	_gest_pose = "open" if kind == "freeze" else "snap"
	if kind == "freeze":
		_frost = 1.0
	else:
		_burnt = 1.0


func contact(big: bool) -> void:
	frozen_view = 0.034 if big else 0.018
	_ink = 1.0


## chosen by how you were moving, as follow-through: the player keeps full control
func finisher() -> void:
	var n := "fin_flick"
	if player:
		if player.state == PlayerController.State.SLIDE: n = "fin_slide"
		elif player.state == PlayerController.State.AIR: n = "fin_air"
	_play(n, 0.36)
	_trail_on = 0.16


func shove() -> void:
	_play("shove", 0.55)
	_gest = 0.42
	_gest_pose = "open"


func muzzle_position() -> Vector3:
	if _cam == null:
		return global_position
	var p := _cam.global_transform.affine_inverse() * _muzzle.global_position        # where it APPEARS, given the hands' own FOV
	var k := _fov_k()
	return _cam.global_transform * Vector3(p.x * k, p.y * k, p.z)


func _fov_k() -> float:
	return tan(deg_to_rad(_cam.fov * 0.5)) / tan(deg_to_rad(VM_FOV * 0.5)) if _cam else 1.0


# ------------------------------------------------------------------ per frame

func _ease(u: float, kind: String) -> float:
	match kind:
		"out": return 1.0 - pow(1.0 - u, 3.0)
		"in": return u * u
		"smooth": return smoothstep(0.0, 1.0, u)
	return u


func _sample_track(h: String) -> void:
	var tr: Array = _track[h]
	if tr.is_empty():
		return
	var t: float = _tt[h]
	for i in range(1, tr.size()):
		if t <= tr[i][0]:
			var a: Array = tr[i - 1]
			var b: Array = tr[i]
			var u := _ease(clampf((t - a[0]) / maxf(b[0] - a[0], 1e-4), 0.0, 1.0), b[2])
			for k in 3:
				_out[h][k] = (a[1][k] as Vector3).lerp(b[1][k], u)
			return
	_track[h] = []
	_out[h] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]


func _pick_stance() -> String:
	if player == null:
		return stance
	var sp := player.horizontal_speed()
	match player.state:
		PlayerController.State.SLIDE: return "slide"
		PlayerController.State.DASH: return "dash"
		PlayerController.State.WALLRUN: return "wall_l" if player.wall_side() < 0.0 else "wall_r"
		PlayerController.State.AIR: return "fall" if player.velocity.dot(player.up) < -7.0 else "air"
	return "sprint" if sp > 18.0 else ("run" if sp > 3.0 else "idle")


func _process(dt: float) -> void:
	_clock += dt
	frozen_view -= dt
	if frozen_view > 0.0:
		return                       # the contact frame, held
	for h in ["R", "L"]:
		_tt[h] += dt
		_sample_track(h)
	stance = _pick_stance()
	var S: Array = STANCE[stance]
	var sp := player.horizontal_speed() if player else 0.0
	var grounded := player == null or player.state == PlayerController.State.GROUND
	# footfall bob: a lazy figure eight that gets shorter and harder with speed
	var amp := clampf(sp / 14.0, 0.0, 1.3) if grounded else 0.0
	_bob_phase += sp * 0.5 * dt
	var bob := Vector3(sin(_bob_phase) * 0.012, -absf(sin(_bob_phase)) * 0.017 + 0.008, cos(_bob_phase) * 0.006) * amp
	var breathe := Vector3(sin(_clock * 1.3) * 0.002, sin(_clock * 1.9) * 0.0035, 0.0)
	if _cam:
		var fwd := -_cam.global_basis.z
		var d := fwd - _prev_fwd
		_prev_fwd = fwd
		_lag = _lag.lerp((Vector2(-d.dot(_cam.global_basis.x), -d.dot(_cam.global_basis.y)) * 1.8).limit_length(0.05), 1.0 - exp(-13.0 * dt))
	land = maxf(0.0, land - dt * 3.6)
	var thump := Vector3(0, -0.07, 0.01) * sin(land * PI) * land
	for h in ["R", "L"]:
		var i := 0 if h == "R" else 1
		var B: Array = BASE_R if h == "R" else BASE_L
		var m := 1.0 if h == "R" else -0.85
		var bb := Vector3(bob.x, bob.y * (1.0 if h == "R" else 0.8), bob.z * m)
		var p: Vector3 = (_st[h + "p"] as _Spring).step(S[i][0] + thump, dt, 240.0, 22.0)
		var a: Vector3 = (_st[h + "a"] as _Spring).step(S[i][1] + Vector3(thump.y * 160.0, 0, 0), dt, 200.0, 19.0)
		var w: Vector3 = (_st[h + "w"] as _Spring).step(S[i][2], dt, 170.0, 17.0)
		var o: Array = _out[h]
		var rig: FpRig = R if h == "R" else L
		rig.position = B[0] + p + o[0] + bb + breathe * m + Vector3(_lag.x, _lag.y, 0.0)
		var e: Vector3 = B[1] + a + o[1] + Vector3(_lag.y * 160.0 + bob.y * 130.0, -_lag.x * 190.0, _lag.x * 120.0)
		rig.basis = Basis.from_euler(Vector3(deg_to_rad(e.x), deg_to_rad(e.y), deg_to_rad(e.z)))
		rig.wrist = B[2] + w + o[2]
	# ---- left hand: gun or gesture
	_gest -= dt
	_trig -= dt
	gun.visible = _gest <= 0.0
	L.pose = _gest_pose if _gest > 0.0 else ("trigger" if _trig > 0.0 else "gun")
	if _gest > 0.0 and _gest_pose == "snap" and _gest < 0.27:
		L.pose = "fist"
	L.spread = move_toward(L.spread, 1.0 if _gest > 0.0 and _gest_pose == "open" else 0.0, dt * 8.0)
	L.finger_rate = 30.0 if _gest > 0.0 else 20.0
	# a cosmetic twirl when the gun has been idle for a while
	_idle_gun += dt
	if _idle_gun > 9.0 and (_track["L"] as Array).is_empty() and _gest <= 0.0:
		_idle_gun = 0.0
		_spin = 1.0
		_play("twirl", 0.7)
	_spin = maxf(0.0, _spin - dt / 0.5)
	gun.rotation = Vector3(-TAU * smoothstep(0.0, 1.0, 1.0 - _spin) if _spin > 0.0 else 0.0, 0, 0)
	_cyl_angle = lerpf(_cyl_angle, _cyl_target, 1.0 - exp(-24.0 * dt))
	cyl.rotation.z = _cyl_angle
	hammer.rotation.x = deg_to_rad(-38.0) * clampf(_trig / 0.12, 0.0, 1.0)
	_flash_t -= dt
	R.tick(dt)
	L.tick(dt)
	# ---- shader state
	_glow = maxf(0.0, _glow - dt * 3.0)
	_frost = maxf(0.0, _frost - dt * 1.6)
	_burnt = maxf(0.0, _burnt - dt * 2.6)
	_ink = maxf(0.0, _ink - dt * 0.4)
	var k := _fov_k()
	R.set_param("viewmodel", k)
	L.set_param("viewmodel", k)
	L.set_param("frost", clampf(_frost * 1.4, 0.0, 0.8))
	L.set_param("burn", _burnt * 0.5)
	sword.set_instance_shader_parameter("rim", 0.12 + 2.2 * minf(_glow, 1.0))
	_draw_trail(dt, k)


## a paper-white arc behind the blade + a star at the muzzle, one small immediate mesh
func _draw_trail(dt: float, k: float) -> void:
	_trail_on -= dt
	var inv := global_transform.affine_inverse()
	var a := inv * (sword.global_transform * Vector3(0, 0.50, 0))
	var b := inv * (sword.global_transform * Vector3(0, 0.86, 0))
	a = Vector3(a.x * k, a.y * k, a.z)
	b = Vector3(b.x * k, b.y * k, b.z)
	if _trail_on > 0.0:
		_trail_pts.append([a, b, 0.0])
	for q: Array in _trail_pts:
		q[2] += dt
	while not _trail_pts.is_empty() and _trail_pts[0][2] > 0.09:
		_trail_pts.pop_front()
	_trail_mesh.clear_surfaces()
	var star := _flash_t > 0.0
	if _trail_pts.size() < 2 and not star:
		return
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in _trail_pts.size() - 1:
		var p: Array = _trail_pts[i]
		var q: Array = _trail_pts[i + 1]
		var cp := Color(1.0, 0.95, 0.82, 0.17 * (1.0 - p[2] / 0.09))
		var cq := Color(1.0, 0.95, 0.82, 0.17 * (1.0 - q[2] / 0.09))
		for v: Array in [[p[0], Color(cp, 0.0)], [p[1], cp], [q[1], cq], [p[0], Color(cp, 0.0)], [q[1], cq], [q[0], Color(cq, 0.0)]]:
			_trail_mesh.surface_set_color(v[1])
			_trail_mesh.surface_add_vertex(v[0])
	if star:
		var m := inv * _muzzle.global_position
		m = Vector3(m.x * k, m.y * k, m.z)
		for j in 7:
			var an := j / 7.0 * TAU + _shots * 1.7
			var r := 0.10 + 0.07 * absf(sin(j * 2.6 + _shots))
			for v: Array in [[m, Color(1.0, 0.95, 0.75, 1.0)], [m + Vector3(cos(an), sin(an), 0) * r, Color(1.0, 0.5, 0.1, 0.0)], [m + Vector3(cos(an + 0.5), sin(an + 0.5), 0) * 0.035, Color(1.0, 0.75, 0.35, 0.9)]]:
				_trail_mesh.surface_set_color(v[1])
				_trail_mesh.surface_add_vertex(v[0])
			for v: Array in [[m, Color(1.0, 0.95, 0.75, 1.0)], [m + Vector3(cos(an), sin(an), 0) * r, Color(1.0, 0.5, 0.1, 0.0)], [m + Vector3(cos(an - 0.5), sin(an - 0.5), 0) * 0.035, Color(1.0, 0.75, 0.35, 0.9)]]:
				_trail_mesh.surface_set_color(v[1])
				_trail_mesh.surface_add_vertex(v[0])
	_trail_mesh.surface_end()
