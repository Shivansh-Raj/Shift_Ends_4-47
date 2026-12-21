extends RunEvent
## CEILING COLLAPSE. Tell: a rumble (sound), a warm warning light at the ceiling (light), the tiles shake and shed dust
## (motion). Then the tiles and fixtures fall in a wave rolling TOWARD you, row by row, leaving one clear lane (the route
## knows it). Where they land they become low rubble you can vault. A tile landing on you costs Gap.
## Story: the waiting room is being taken down around you; the Dreamer is forgetting the ceiling.

var rows: Array = []                   ## {z, lane, pieces: [{mi, x0, x1, y, v, landed, hit}], t_drop}
var lane_x := 0.0
const LANE_W := 2.0
const ROWS := 5
const ROWS_BIG := 8


func can_run(b: ChunkBuilder, _flip: bool) -> String:
	return "" if _rows(b).size() >= 4 else "no clear stretch for the rows"


## rows whose rubble (both sides of the lane) lands on clear floor; the lane follows the route
static func _rows(b: ChunkBuilder) -> Array[float]:
	var out: Array[float] = []
	var zs := quiet_zs(b, 2.0, 3.0)
	if zs.is_empty():
		return out
	var lx := route_x(b, zs[zs.size() / 2])
	for z in zs:
		var ok := true
		for side: float in [-1.0, 1.0]:
			var a := lx + side * LANE_W * 0.5
			var e := side * 6.0
			if not clear(b, AABB(Vector3(minf(a, e), 0.0, z - 0.8), Vector3(absf(e - a), 2.2, 1.6))):
				ok = false
		if ok:
			out.append(z)
	return out


func hazards(b: ChunkBuilder) -> Array:
	var out := []
	var zs := quiet_zs(b, 2.0, 3.0)
	var lx := route_x(b, zs[zs.size() / 2]) if not zs.is_empty() else 0.0
	for z in _rows(b).slice(0, ROWS_BIG):
		for side: float in [-1.0, 1.0]:
			var a := lx + side * LANE_W * 0.5
			var e := side * 6.0
			out.append({"box": AABB(Vector3(minf(a, e), 0.0, z - 0.8), Vector3(absf(e - a), 0.5, 1.6)), "kind": "rubble", "lane": lx})
	return out


func spawns(b: ChunkBuilder) -> Array:
	return hazards(b).map(func(h: Dictionary) -> Dictionary: return {"pos": (h.box as AABB).get_center(), "size": (h.box as AABB).size})


func _init() -> void:
	tell_time = 1.8


func _plan() -> void:
	duration = 4.5 if big else 3.5
	var all := quiet_zs(builder, 2.0, 3.0)
	lane_x = route_x(builder, all[all.size() / 2])
	var zs := _rows(builder).slice(0, ROWS_BIG if big else ROWS)
	var tile := RunEvent.flat_mat(Color(0.78, 0.76, 0.66))
	var i := 0
	for z in zs:                                  # far end first: the wave rolls toward you
		var row := {"z": z, "t_drop": i * 0.28, "pieces": []}
		for side: float in [-1.0, 1.0]:
			var a := lane_x + side * LANE_W * 0.5
			var e := side * 6.0
			var cx := (a + e) * 0.5
			var w := absf(e - a)
			var mi := mesh_box(Vector3(w, 0.12, 1.5), tile, Vector3(cx, ChunkBuilder.CEIL_Y - 0.1, z))
			row.pieces.append({"mi": mi, "x0": minf(a, e), "x1": maxf(a, e), "y": ChunkBuilder.CEIL_Y - 0.1, "v": 0.0, "landed": false, "hit": false, "w": w, "cx": cx})
		rows.append(row)
		lane(z + 1.2, lane_x)
		lane(z - 0.6, lane_x)
		i += 1


func _tell_tick(dt: float) -> void:
	if not channels.has("audio"):
		tell_audio("g_ev_rumble", -2.0)
		tell_light(Vector3(lane_x, ChunkBuilder.CEIL_Y - 1.0, float(rows[0].z)), Color(1.0, 0.55, 0.2), 3.0, 12.0)
		tell_anim()
	for r: Dictionary in rows:
		for pc: Dictionary in r.pieces:
			(pc.mi as MeshInstance3D).position.y = pc.y + sin(t * 47.0 + float(r.z)) * 0.03
	if fmod(t, 0.35) < dt:
		var r: Dictionary = rows[randi() % rows.size()]
		Gore.spray("ash", world(Vector3(randf_range(-5, 5), ChunkBuilder.CEIL_Y - 0.2, r.z)), -level.player.up * 2.0, 1.0, Color(0.7, 0.68, 0.6), 0.4)


func _active_tick(dt: float) -> void:
	var pl := player_local()
	for r: Dictionary in rows:
		if t < r.t_drop:
			continue
		for pc: Dictionary in r.pieces:
			if pc.landed:
				continue
			pc.v += 24.0 * dt
			pc.y -= pc.v * dt
			var mi: MeshInstance3D = pc.mi
			mi.position.y = pc.y
			if not pc.hit and pc.y < 2.1 and pl.y < 2.0 and pl.x > pc.x0 - 0.3 and pl.x < pc.x1 + 0.3 and absf(pl.z - float(r.z)) < 1.0:
				pc.hit = true
				punish("collapse", Vector3(pl.x, pc.y, r.z), 8.0)
			if pc.y <= 0.3:
				pc.landed = true
				mi.position.y = 0.25
				mi.scale = Vector3(1.0, 4.0, 1.0)              # broken tiles and a fixture piled up: 0.5 m of rubble
				var sb := StaticBody3D.new()
				sb.collision_layer = PlayerController.LAYER_WORLD
				var cs := CollisionShape3D.new()
				var bs := BoxShape3D.new()
				bs.size = Vector3(pc.w, 0.5, 1.5)
				cs.shape = bs
				sb.add_child(cs)
				add_child(sb)
				sb.position = Vector3(pc.cx, 0.25, r.z)
				Juice.play("g_thud", -6.0 - absf(pl.z - float(r.z)) * 0.3)
				Gore.spray("ash", world(Vector3(pc.cx, 0.4, r.z)), Vector3.ZERO, 3.0, Color(0.7, 0.68, 0.6), 0.6)
