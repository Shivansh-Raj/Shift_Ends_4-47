class_name Progress
extends RefCounted
## Everything that survives between runs, in user://progress.json. M5 uses the MEMORY part (counters and flags the
## companions remember); M6 adds Stubs, fragments and the best-run record on top. One file, versioned, and a corrupt or
## missing file falls back to a fresh one (the broken file is kept as progress.json.bad).

const VERSION := 1
static var path := "user://progress.json"         ## tests point this somewhere else
static var data := {}
static var _loaded := false


static func fresh() -> Dictionary:
	return {"version": VERSION, "counters": {}, "flags": {}, "lines": {"played": {}, "last_run": {}}, "best": {"distance": 0, "time": 0.0, "stubs": 0},
		"stubs": 0, "fragments": [], "runs": []}


static func ensure() -> void:
	if not _loaded:
		load_file()


static func load_file() -> bool:
	_loaded = true
	if Game.is_test and path == "user://progress.json":
		path = "user://progress_test.json"      # tests never touch your real save
	data = fresh()
	if not FileAccess.file_exists(path):
		return true
	var f := FileAccess.open(path, FileAccess.READ)
	var j: Variant = JSON.parse_string(f.get_as_text()) if f else null
	if not (j is Dictionary) or int((j as Dictionary).get("version", -1)) != VERSION:
		if f:
			f.close()
		DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(path + ".bad"))
		return false                                   # corrupt: start fresh (and keep the broken file for inspection)
	var base := fresh()
	for k in base:
		if not (j as Dictionary).has(k):
			(j as Dictionary)[k] = base[k]
	data = j
	return true


static func save() -> void:
	ensure()
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data, "  "))
	f.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path))   # atomic: never a half-written file


static func count(key: String) -> int:
	ensure()
	return int(data.counters.get(key, 0))


static func inc(key: String, n := 1) -> int:
	ensure()
	data.counters[key] = count(key) + n
	return data.counters[key]


static func set_count(key: String, v: int) -> void:
	ensure()
	data.counters[key] = v


static func flag(key: String) -> bool:
	ensure()
	return bool(data.flags.get(key, false))


static func set_flag(key: String, v := true) -> void:
	ensure()
	data.flags[key] = v
