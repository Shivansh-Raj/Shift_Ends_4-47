class_name ChunkValidator
extends RefCounted
## M4 chunk validator. Builds a chunk off-screen and checks the authoring rules every chunk must obey:
##  sockets: full-width floor for the first 6 m and the last 4 m, walls at both ends, length = LEN
##  routes: every threat that needs an action has a route step near it
##  lights: at least two ceiling lights
##  quiet windows: at least 6 m with no threat (for dialogue blackouts and breathing)
##  markers: no route step outside the corridor, no threat outside the chunk
## Both-state traversability is checked by the bot (tests/m3_test, tests/run_bot_test), not here.

const NEEDS := {"bench": ["jump", "none"], "shutter_high": ["slide", "slide_hold"], "shutter_low": ["jump"], "pit": ["gap"], "rail": ["slide"], "wet": ["slide_hold", "beam_wet"], "beam": ["beam"], "fork": ["lane"], "form": ["form"], "doors": ["door"], "staff": ["none"]}


static func validate(id: String, mirror := 1.0, variant := 0) -> Array[String]:
	var bad: Array[String] = []
	var root := Node3D.new()
	var b := ChunkLib.build(id, root, mirror, variant)
	var L := b.length
	if id != "start" and not is_equal_approx(L, ChunkLib.LEN):
		bad.append("length %.0f != %.0f" % [L, ChunkLib.LEN])
	if not _covered(b.floors, 0.0, -6.0):
		bad.append("entry socket: no full floor in the first 6 m")
	if not _covered(b.floors, -L + 4.0, -L):
		bad.append("exit socket: no full floor in the last 4 m")
	for t in b.threats:
		var z := float(t.z)
		if z > 0.0 or z < -L:
			bad.append("threat %s outside the chunk (z %.0f)" % [t.kind, z])
		if z > -6.0 or z < -L + 4.0:
			bad.append("threat %s inside a socket (z %.0f)" % [t.kind, z])
		if NEEDS.has(t.kind):
			var ok := false
			for s in b.route:
				if absf(float(s.z) - z) <= 3.0 and s.act in NEEDS[t.kind]:
					ok = true
				if s.act == "slide_hold" and z <= float(s.z) and z >= float(s.get("until", s.z)) and t.kind == "shutter_high":
					ok = true                      # inside a long held slide
				if s.act == "mattress" and t.kind == "pit" and absf(float(s.z) - z) <= 6.0:
					ok = true                      # bounced over
			if not ok:
				bad.append("threat %s at z %.0f has no route step (%s)" % [t.kind, z, "/".join(NEEDS[t.kind])])
	for s in b.route:
		if absf(float(s.x)) > ChunkBuilder.HALF_W - 0.6:
			bad.append("route step at z %.0f is outside the lane (x %.1f)" % [s.z, s.x])
	var lights := 0
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.material_override == PlaceholderArt.material("light"):
			lights += 1
	if lights < 2:
		bad.append("only %d ceiling lights" % lights)
	var plan := ThreatPlan.of(b)
	if plan.longest_empty_m < 6.0:
		bad.append("no quiet window (longest empty %.1f m)" % plan.longest_empty_m)
	if not _walls_at(root, 0.0) or not _walls_at(root, -L):
		bad.append("missing side walls at an end")
	for e in b.enemies:
		e.free()
	root.free()
	return bad


static func _covered(floors: Array[Vector2], za: float, zb: float) -> bool:
	## is [zb, za] (za > zb) entirely inside the union of floor segments?
	var z := za
	var guard := 0
	while z > zb + 0.01 and guard < 50:
		guard += 1
		var moved := false
		for f in floors:
			var hi := maxf(f.x, f.y)
			var lo := minf(f.x, f.y)
			if z <= hi + 0.01 and z > lo:
				z = lo
				moved = true
		if not moved:
			return false
	return true


static func _walls_at(root: Node3D, z: float) -> bool:
	var sides := {}
	for c in root.find_children("*", "StaticBody3D", true, false):
		if c.get_child_count() == 0 or not (c.get_child(0) is CollisionShape3D):
			continue
		var bs := ((c.get_child(0) as CollisionShape3D).shape as BoxShape3D)
		if bs == null:
			continue
		var p: Vector3 = (c as Node3D).position
		if absf(absf(p.x) - (ChunkBuilder.HALF_W + 0.5)) < 0.1 and z <= p.z + bs.size.z * 0.5 + 0.01 and z >= p.z - bs.size.z * 0.5 - 0.01:
			sides[signf(p.x)] = true
	return sides.size() == 2
