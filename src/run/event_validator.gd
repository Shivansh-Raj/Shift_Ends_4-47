class_name EventValidator
extends RefCounted
## gore-chaos section 4 tooling: checks EVERY event against EVERY chunk in BOTH gravity states.
##  - fairness: tell >= RunEvent.MIN_TELL; the three tell channels are checked at runtime (tests/events_test)
##  - where an event says it can run: nothing it spawns overlaps the chunk's geometry; its hazards leave a lane >= 1.2 m
##    wide; the gravity storm's other surface is solid and clear along the lane
##  - at least one chunk accepts each event (in at least one state), so every event can actually happen
## Needs a SceneTree (physics queries): call from a test with a parent Node3D that is inside the tree.

const LANE_MIN := 1.2


static func validate_all(parent: Node3D) -> Dictionary:
	var out := {"bad": [], "ok": {}, "refused": {}}
	var space := parent.get_world_3d().direct_space_state
	for flip in [false, true]:
		for cid: String in ChunkLib.IDS:
			if flip and cid not in ChunkLib.FLIP_OK:
				continue
			for m: float in [1.0, -1.0]:
				var holder := Node3D.new()
				parent.add_child(holder)
				holder.position = Vector3(0, 400.0, 1000.0)          # away from everything else
				var b := ChunkLib.build(cid, holder, m, 0)
				await parent.get_tree().physics_frame
				await parent.get_tree().physics_frame
				for eid: String in EventDirector.IDS:
					var e := EventDirector.make(eid)
					var why := e.can_run(b, flip)
					var key := "%s/%s" % [eid, "flip" if flip else "up"]
					if why != "":
						out.refused[key] = int(out.refused.get(key, 0)) + 1
						e.free()
						continue
					out.ok[key] = int(out.ok.get(key, 0)) + 1
					e._plan_probe(b)
					if e.tell_time < RunEvent.MIN_TELL:
						out.bad.append("%s: tell %.1f s < %.1f" % [eid, e.tell_time, RunEvent.MIN_TELL])
					for sp: Dictionary in e.spawns(b):
						var hit := _overlaps(space, holder, sp.pos, sp.size)
						if hit != "":
							out.bad.append("%s in %s%s (m %+.0f): spawn at %s overlaps %s" % [eid, cid, " (flipped)" if flip else "", m, sp.pos, hit])
					var lanes := _lane_check(e.hazards(b))
					if lanes != "":
						out.bad.append("%s in %s: %s" % [eid, cid, lanes])
					if eid == "gravity_storm":
						var s2 := _other_surface(space, holder, b)
						if s2 != "":
							out.bad.append("gravity_storm in %s: %s" % [cid, s2])
					e.free()
				for en in b.enemies:
					if is_instance_valid(en):
						en.free()
				holder.free()
	for eid: String in EventDirector.IDS:
		if not out.ok.has(eid + "/up") and not out.ok.has(eid + "/flip"):
			out.bad.append("%s: no chunk accepts it" % eid)
	return out


static func _overlaps(space: PhysicsDirectSpaceState3D, holder: Node3D, pos: Vector3, size: Vector3) -> String:
	var q := PhysicsShapeQueryParameters3D.new()
	var bs := BoxShape3D.new()
	bs.size = size - Vector3.ONE * 0.04
	q.shape = bs
	q.transform = Transform3D(holder.global_basis, holder.to_global(pos))
	q.collision_mask = PlayerController.LAYER_WORLD
	var r := space.intersect_shape(q, 4)
	for h in r:
		var n := h.collider as Node3D
		if n and holder.is_ancestor_of(n):
			return str(n.name)
	return ""


## at every z where hazards stand side by side, some x interval of at least LANE_MIN must be free
static func _lane_check(hz: Array) -> String:
	var by_z := {}
	for h: Dictionary in hz:
		var b: AABB = h.box
		var k := snappedf(b.get_center().z, 0.5)
		if not by_z.has(k):
			by_z[k] = []
		by_z[k].append(Vector2(b.position.x, b.end.x))
	for k in by_z:
		var iv: Array = by_z[k]
		iv.sort_custom(func(a: Vector2, c: Vector2) -> bool: return a.x < c.x)
		var x := -ChunkBuilder.HALF_W
		var best := 0.0
		for v: Vector2 in iv:
			best = maxf(best, v.x - x)
			x = maxf(x, v.y)
		best = maxf(best, ChunkBuilder.HALF_W - x)
		if best < LANE_MIN:
			return "no %.1f m lane at z %.1f (widest %.2f)" % [LANE_MIN, k, best]
	return ""


## gravity storm: along the route, a ray up from the floor must hit a solid ceiling at CEIL_Y, with nothing in between
static func _other_surface(space: PhysicsDirectSpaceState3D, holder: Node3D, b: ChunkBuilder) -> String:
	var z := -6.0
	while z > -b.length + 4.0:
		var x := RunEvent.route_x(b, z)
		var a := holder.to_global(Vector3(x, 2.2, z))
		var c := holder.to_global(Vector3(x, ChunkBuilder.CEIL_Y + 1.0, z))
		var r := space.intersect_ray(PhysicsRayQueryParameters3D.create(a, c, PlayerController.LAYER_WORLD))
		if r.is_empty():
			return "no ceiling to land on at z %.0f" % z
		var y := holder.to_local(r.position).y
		if y < ChunkBuilder.CEIL_Y - 0.3:
			return "something hangs at y %.1f (z %.0f): the other surface is not clear" % [y, z]
		z -= 4.0
	return ""
