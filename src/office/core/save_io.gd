class_name SaveIO
extends RefCounted
## Shift saves and the profile on disk (docs/office/PLAN.md 3.11). The runner's Progress pattern: one JSON file, versioned,
## written ATOMICALLY (tmp file + rename: never a half-written save), and a corrupt or wrong-version file is kept as
## <path>.bad for inspection while the caller starts fresh.
## normalize(): JSON reads every number back as a float. Integral floats become ints on save AND on load, so
## save -> load -> save is byte-identical (tested). Values that must stay exact beyond 2^53 (RNG state) are stored as strings.


static func normalize(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			var f: float = v
			if is_finite(f) and f == floorf(f) and absf(f) < 9.0e15:
				return int(f)
			return f
		TYPE_DICTIONARY:
			var out := {}
			for k in (v as Dictionary):
				out[k] = normalize((v as Dictionary)[k])
			return out
		TYPE_ARRAY:
			var arr := []
			for x in (v as Array):
				arr.append(normalize(x))
			return arr
		TYPE_VECTOR3:
			var p: Vector3 = v
			return [normalize(p.x), normalize(p.y), normalize(p.z)]
	return v


static func encode(data: Dictionary) -> String:
	return JSON.stringify(normalize(data), "  ", true)


static func save(data: Dictionary, path: String) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(encode(data))
	f.close()
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path)) == OK


## {"ok": bool, "data": Dictionary, "error": String}. A file that is missing is not an error (ok, empty data).
static func load_file(path: String, version: int) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": true, "data": {}, "error": ""}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var err := ""
	if not (parsed is Dictionary):
		err = "not valid JSON"
	elif int((parsed as Dictionary).get("version", -1)) != version:
		err = "version %s, expected %d" % [str((parsed as Dictionary).get("version", "?")), version]
	if err != "":
		DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(path + ".bad"))
		return {"ok": false, "data": {}, "error": err}
	return {"ok": true, "data": normalize(parsed), "error": ""}
