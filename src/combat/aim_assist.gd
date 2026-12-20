class_name AimAssist
extends RefCounted
## Run-Mode aim assist: at 14+ m/s you cannot place a crosshair like in the Gym. Picks the best target inside a
## cone around where you are LOOKING (lane-forward bias: things ahead of you win over things beside you), with a
## clear line of sight. The gun and the powers are instant, so "lead" is not needed for them; the sword
## uses a wider cone and longer reach instead (see PlayerCombat).

const GROUPS := ["enemy", "assist_target"]


## Returns {target: Object, point: Vector3, weak: bool} or {} if nothing is in the cone.
static func pick(player: PlayerController, cone_deg: float, reach: float, weak_cone_deg := 3.5) -> Dictionary:
	var cam := player.camera
	var eye := cam.global_position
	var look := -cam.global_basis.z
	var space := player.get_world_3d().direct_space_state
	var best: Object = null
	var best_score := 1e9
	var best_p := Vector3.ZERO
	var best_weak := false
	var tree := player.get_tree()
	var seen := {}
	for g in GROUPS:
		for e in tree.get_nodes_in_group(g):
			if seen.has(e) or not (e is Node3D) or not e.has_method("take_hit"):
				continue
			seen[e] = true
			if "dead" in e and e.dead:
				continue
			var p: Vector3 = e.call("aim_point")
			var to := p - eye
			var dist := to.length()
			if dist > reach or dist < 0.5:
				continue
			var ang := rad_to_deg(acos(clampf(look.dot(to / dist), -1.0, 1.0)))
			if ang > cone_deg:
				continue
			# lane bias: a target dead ahead along the run direction scores better than an equally-angled one off to the side
			var fwd := -player.global_basis.z
			var lane := absf((p - player.global_position).dot(fwd.cross(Vector3.UP).normalized()))
			var score := ang + lane * 0.4 + dist * 0.02
			if score >= best_score:
				continue
			var q := PhysicsRayQueryParameters3D.create(eye, p, PlayerController.LAYER_WORLD)
			q.exclude = [player.get_rid()]
			if not space.intersect_ray(q).is_empty():
				continue
			best = e
			best_score = score
			best_p = p
			best_weak = false
			if e.has_method("weak_point"):
				var w: Vector3 = e.call("weak_point")
				var wa := rad_to_deg(acos(clampf(look.dot((w - eye).normalized()), -1.0, 1.0)))
				if wa <= weak_cone_deg:
					best_p = w
					best_weak = true
	if best == null:
		return {}
	return {"target": best, "point": best_p, "weak": best_weak}
