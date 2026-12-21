extends RunEvent
## THE BURNING CORRIDOR (Malice's fire). Tell: crackling (sound), a warm glow growing at the far end (light), smoke and
## embers rolling toward you (motion). Then fire spreads along one side of the corridor, from far to near, leaving a
## clear lane on the other side (the route knows it). Standing in it costs Gap; enemies caught in it burn.
## Fire is warm: it is a threat, and it reads as one. Story: Malice was asked to warm the place up.

var side := 1.0
var lane_x := 0.0
var patches: Array = []               ## {z, mi: MeshInstance3D, on: bool, at: float}
var _in_fire := 0.0
var _cool := 0.0
const LANE_W := 2.6


func can_run(b: ChunkBuilder, _flip: bool) -> String:
	return "" if quiet_zs(b, 1.5, 2.0).size() >= 5 else "no room"


func hazards(b: ChunkBuilder) -> Array:
	var out := []
	for z in quiet_zs(b, 1.5, 2.0):
		out.append({"box": AABB(Vector3(-6.0, 0.0, z - 1.0), Vector3(12.0 - LANE_W, 1.2, 2.0)), "kind": "fire", "lane_w": LANE_W})
	return out


func _init() -> void:
	tell_time = 2.0


func _plan() -> void:
	duration = 7.0 if big else 5.0
	side = 1.0 if randf() < 0.5 else -1.0
	lane_x = -side * (6.0 - LANE_W * 0.5 - 0.2)
	var m := RunEvent.flat_mat(Color(1.0, 0.45, 0.1), 3.0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color.a = 0.75
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var zs := quiet_zs(builder, 1.5, 2.0)
	var i := 0
	var fw := 12.0 - LANE_W - 0.4
	for z in zs:
		var cx := side * (6.0 - fw * 0.5)
		var mi := mesh_box(Vector3(fw, 1.0, 1.9), m, Vector3(cx, 0.5, z))
		mi.visible = false
		patches.append({"z": z, "mi": mi, "on": false, "at": i * 0.25})
		lane(z, lane_x)
		i += 1


func _tell_tick(dt: float) -> void:
	if not channels.has("audio"):
		tell_audio("g_ev_crackle", -3.0)
		tell_light(Vector3(side * 3.0, 1.5, float(patches[0].z)), Color(1.0, 0.5, 0.15), 3.0, 14.0)
		tell_anim()
	if fmod(t, 0.25) < dt:
		Gore.spray("ash", world(Vector3(side * 3.0, 1.0, float(patches[0].z))), Vector3(0, 0, 3.0), 2.0, Color(0.25, 0.22, 0.2), 0.5)


func _active_tick(dt: float) -> void:
	var pl := player_local()
	var inside := false
	for p: Dictionary in patches:
		if not p.on and t >= p.at:
			p.on = true
			(p.mi as MeshInstance3D).visible = true
		if p.on:
			var mi: MeshInstance3D = p.mi
			mi.scale.y = 0.7 + 0.3 * sin(t * 13.0 + float(p.z))
			var half := mi.mesh.get_aabb().size.x * 0.5
			if absf(pl.z - float(p.z)) < 1.0 and absf(pl.x - mi.position.x) < half and pl.y < 1.3:
				inside = true
	_in_fire = _in_fire + dt if inside else 0.0
	_cool -= dt
	if _in_fire > 0.25 and _cool <= 0.0:
		_cool = 1.2
		punish("fire", pl, 8.0)
	if fmod(t, 0.3) < dt:
		for e in get_tree().get_nodes_in_group("enemy"):
			if e is TrainingDummy and not e.dead and (chunk.node as Node3D).is_ancestor_of(e):
				var lp := (chunk.node as Node3D).to_local((e as Node3D).global_position)
				if signf(lp.x) == side and absf(lp.x) > 6.0 - (12.0 - LANE_W):
					(e as TrainingDummy).apply_ignite(2.5, 8.0)
