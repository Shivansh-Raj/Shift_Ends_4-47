extends Node
## 2026-12-26: the runner aligned with THE SHIFT (same people, same world). Run with tools/test.sh runner_align.
##   voices      OPERATIONS and FACILITIES everywhere the player reads a name (ids stay azrael / malice)
##   people      the runner's kinds wear the office cast's faces (CastHead), riding the runner's own rig and gore shader
##   world       the office's room signs and filing cabinets are in the corridor dressing

var failed := 0
var results: Array[String] = []


func check(name: String, ok: bool, detail: Variant = "") -> void:
	results.append(("PASS  " if ok else "FAIL  ") + name + ("  " + str(detail) if str(detail) != "" else ""))
	if not ok:
		failed += 1


func _ready() -> void:
	Game.is_test = true
	check("voices: OPERATIONS and FACILITIES", Companions.display_name("azrael") == "OPERATIONS" and Companions.display_name("malice") == "FACILITIES")
	var b: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://config/banter.json"))
	check("...the shoulder portraits say so", String(b.companions.azrael.name) == "OPERATIONS" and String(b.companions.malice.name) == "FACILITIES")
	var lines := FileAccess.get_file_as_string("res://config/lines.json")
	check("...no line calls you 'Boss' any more (you are 0447)", not lines.contains("Boss") and lines.contains("0447"))
	check("...the run card's quip carries the office name", String(IncidentReport.compose({"distance": 10.0}, ["azrael", "Respectable."]).quip).begins_with("OPERATIONS:"))
	for kind: String in ["jumper", "whistle", "crawler"]:
		var body := JumperBody.new()
		body.kind = kind
		add_child(body)
		await get_tree().process_frame
		var hc: MeshInstance3D = body.parts.get("head_cast", null)
		var own_hidden := ArtLib.FACES.all(func(f: String) -> bool: return not (body.parts["head_" + f] as MeshInstance3D).visible)
		check("people: a %s wears an office face (%s)" % [kind, body.cast_who], body.cast_who in (CastHead.KIND_CAST[kind] as Array) and hc != null and hc.visible and own_hidden and body.head_part() == hc)
		var aabb := hc.mesh.get_aabb() if hc else AABB()
		check("...the head sits on the rig's neck (rest space, centred)", absf(aabb.get_center().x) < 0.03 and aabb.position.y > 1.55 and aabb.end.y < 2.0, str(aabb))
		if kind == "jumper":
			var half := JumperBody.new()
			half.frozen_pose = true
			add_child(half)
			await get_tree().process_frame
			half.mirror_from(body)
			check("...a cut half keeps the same face (gore copies it)", half.cast_who == body.cast_who and half.parts.has("head_cast"))
			half.queue_free()
		body.queue_free()
	check("world: the office's rooms are signed along the runner's walls", SpikeLook.OFFICE_ROOMS.has("CONFERENCE 307") and SpikeLook.OFFICE_ROOMS.has("DESK 0447"))
	check("world: the office props are available to the dressing", OfficeProps.has("FilingCabinet") and OfficeProps.has("SignPlate"))
	print("\n=== RUNNER ALIGN TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)
