class_name ReachArm
extends Node3D
## The Usher's reach as a real arm. It comes over your right shoulder, slowly, while your world is fast: the hand keeps a
## different time from you. Broken, it withdraws with a small apologetic shake of the wrist. It never grabs: he is polite.

var pursuer: Pursuer
var cam: Camera3D
var rig: FpRig
var amount := 0.0
var knock := 0.0
var _t := 0.0
var _vis := 0.0

const OUT := [Vector3(0.80, -0.02, -0.30), Vector3(-6, 84, 30)]
const IN := [Vector3(0.26, 0.015, -0.40), Vector3(-4, 66, 14)]


func _ready() -> void:
	rig = FpRig.make("U")
	rig.pose = "relax"
	rig.finger_rate = 2.2                   ## fingers open far more slowly than anything else on screen
	add_child(rig)
	rig.set_param("rim", 0.5)
	visible = false


func _process(dt: float) -> void:
	_t += dt
	knock = maxf(0.0, knock - dt * 1.5)
	var want := pursuer.reach_amount() if pursuer else amount
	_vis = move_toward(_vis, 1.0 if want > 0.0 and knock <= 0.0 else 0.0, dt * (1.5 if want > 0.0 else 3.5))
	visible = _vis > 0.0 or knock > 0.0
	if not visible:
		return
	amount = lerpf(amount, want, 1.0 - exp(-2.5 * dt))
	var k := smoothstep(0.0, 1.0, _vis) * lerpf(0.55, 1.0, amount) * (1.0 - smoothstep(0.0, 1.0, knock) * 0.75)
	var p: Vector3 = (OUT[0] as Vector3).lerp(IN[0], k)
	var r: Vector3 = (OUT[1] as Vector3).lerp(IN[1], k)
	var tremble := Vector3(sin(_t * 21.0), sin(_t * 17.0 + 1.0), 0.0) * 0.0011 * amount
	rig.position = p + tremble + Vector3(0, sin(_t * 0.8) * 0.006, 0)
	rig.basis = Basis.from_euler(Vector3(deg_to_rad(r.x), deg_to_rad(r.y), deg_to_rad(r.z)))
	rig.pose = "relax" if amount < 0.35 else ("open" if amount < 0.8 else "claw")
	rig.spread = lerpf(rig.spread, 1.0, 1.0 - exp(-1.5 * dt))
	rig.wrist = Vector3(10.0 - 22.0 * amount, 0, 0) + Vector3(0, sin(_t * 26.0) * 16.0 * knock, 0)
	rig.tick(dt)
	rig.set_param("viewmodel", tan(deg_to_rad(cam.fov * 0.5)) / tan(deg_to_rad(HandsView.VM_FOV * 0.5)))
