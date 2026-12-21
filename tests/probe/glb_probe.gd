extends SceneTree
func _init() -> void:
	var s: Node = (load("res://assets/models/queue_jumper.glb") as PackedScene).instantiate()
	var ap: AnimationPlayer = s.find_children("*", "AnimationPlayer", true, false)[0]
	print("clips: ", ap.get_animation_list())
	for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
		var a := mi.mesh.surface_get_arrays(0)
		var col = a[Mesh.ARRAY_COLOR]
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		if col == null or (col as PackedColorArray).is_empty():
			print(mi.name, " NO COLOR"); continue
		var c: PackedColorArray = col
		var err := 0.0
		for i in range(0, v.size(), 7):
			var r := Vector3(c[i].r * 2 - 1, c[i].g * 2.4 - 0.2, c[i].b * 2 - 1)
			err = maxf(err, (r - v[i]).length())
		print(mi.name, " colors ok, max |rest - vertex| = %.4f m  (n=%d)  xform=%s" % [err, v.size(), mi.transform.origin])
	quit()
