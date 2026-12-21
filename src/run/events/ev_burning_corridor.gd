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


## per row: the fire burns on the side AWAY from the authored route, from the wall to LANE_W/2 short of the route
static func _row(b: ChunkBuilder, z: float) -> Dictionary:
	var rx := route_x(b, z)
	var sd := -1.0 if rx > 0.0 else 1.0
	var edge := rx + sd * LANE_W * 0.5
	var x0 := minf(edge, sd * 6.0)
	var x1 := maxf(edge, sd * 6.0)
	return {"side": sd, "x0": x0, "x1": x1, "rx": rx}


func hazards(b: ChunkBuilder) -> Array:
	var out := []
	for z in quiet_zs(b, 1.5, 2.0):
		var r := _row(b, z)
		out.append({"box": AABB(Vector3(r.x0, 0.0, z - 1.0), Vector3(r.x1 - r.x0, 1.2, 2.0)), "kind": "fire"})
	return out


func _init() -> void:
	tell_time = 2.0


func _plan() -> void:
	duration = 7.0 if big else 5.0
	side = 1.0
	var m := RunEvent.flat_mat(Color(1.0, 0.45, 0.1), 3.0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color.a = 0.75
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var zs := quiet_zs(builder, 1.5, 2.0)
	var i := 0
	for z in zs:
		var r := _row(builder, z)
		var fw: float = r.x1 - r.x0
		var mi := mesh_box(Vector3(fw, 1.0, 1.9), m, Vector3((r.x0 + r.x1) * 0.5, 0.5, z))
		mi.visible = false
		patches.append({"z": z, "mi": mi, "on": false, "at": i * 0.25, "side": r.side})
		lane(z, r.rx)
		i += 1


func _tell_tick(dt: float) -> void:
	if not channels.has("audio"):
		tell_audio("g_ev_crackle", -3.0)
		tell_light(Vector3(float(patches[0].side) * 3.0, 1.5, float(patches[0].z)), Color(1.0, 0.5, 0.15), 3.0, 14.0)
		tell_anim()
	if fmod(t, 0.25) < dt:
		Gore.spray("ash", world(Vector3(float(patches[0].side) * 3.0, 1.0, float(patches[0].z))), Vector3(0, 0, 3.0), 2.0, Color(0.25, 0.22, 0.2), 0.5)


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
				for p: Dictionary in patches:
					var mi: MeshInstance3D = p.mi
					if p.on and absf(lp.z - float(p.z)) < 1.0 and absf(lp.x - mi.position.x) < mi.mesh.get_aabb().size.x * 0.5:
						(e as TrainingDummy).apply_ignite(2.5, 8.0)
